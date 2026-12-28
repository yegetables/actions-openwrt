# 通过 GitHub Actions 编译 OpenWrt 的流程与常见用法（调研）

> 只记录和观察社区里「用 GitHub Actions 编译 OpenWrt」的通用写法，不涉及本项目的任何文件或配置。
> 调研日期：2026-12-29。

## 1. 这套东西是什么

本质是 **OpenWrt buildroot（整棵源码编译）+ 云端 GitHub Actions**：

用一份仓库当模板，把 buildroot 的整套流程（clone 源码 → 改 feeds → 放 .config → diy 脚本 → make）写成 GitHub Actions workflow，推上去就自动全量编译、自动上传固件。

它是「整棵源码编译」，不是 SDK 编译，也不是 ImageBuilder。

## 2. 来源仓库

| 仓库 | 说明 | 星数 |
| --- | --- | --- |
| [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) | **模板鼻祖**，绝大多数同类仓库都是从这里 fork 的 | 7.5k |
| [lgs2007m/Actions-OpenWrt](https://github.com/lgs2007m/Actions-OpenWrt) | 按设备分目录（`padavanonly-24.10/<设备>/`），workflow 带 inputs | 861 |
| [Lenyu2020/Actions-OpenWrt-x86](https://github.com/Lenyu2020/Actions-OpenWrt-x86) | x86 专用，结构干净 | 169 |
| [esirplayground/AutoBuild-OpenWrt](https://github.com/esirplayground/AutoBuild-OpenWrt) | 配置集中在 `customize.sh`；每个设备一个 workflow | 1.8k |
| [gd0772/AutoBuild-OpenWrt](https://github.com/gd0772/AutoBuild-OpenWrt) | `settings.ini` + matrix 多 target | 342 |

上面这些（除 P3TERX 原始模板外）都是 P3TERX 模板的变体。

## 3. 仓库的通用文件结构

```
├── .github/workflows/*.yml     # 一个或多个 workflow（每设备一个 / 一个通用）
├── .config                       # 完整的 OpenWrt .config（由 make menuconfig 生成后提交）
├── diy-part1.sh                  # 在 feeds update 之前执行（改 feeds）
├── diy-part2.sh                  # 在 feeds update 之后执行（改配置/加包/删冲突）
├── files/                        # 可选：直接进镜像的 overlay（放 /etc/config 等）
└── (可选) feeds.conf.default     # 自定义 feeds 列表，会替换源码里的同名文件
```

有些仓库把 diy 脚本按设备分目录（`2410-diy-part1.sh`、`2410-diy-part2-*.sh`），workflow 里用变量指定用哪一个。

## 4. workflow 的通用步骤（P3TERX 系）

环境变量区（`env:`）一般有这些：

| 变量 | 含义 |
| --- | --- |
| `REPO_URL` | 源码仓库地址（P3TERX 默认 `coolsnowwolf/lede`；可改成 `openwrt/openwrt`、`padavanonly/immortalwrt-mt798x` 等） |
| `REPO_BRANCH` | 源码分支/tag，比如 `master`、`v25.12.7`、`openwrt-24.10-6.6` |
| `FEEDS_CONF` | feeds 配置文件路径（默认 `feeds.conf.default`），会 `cp/mv` 覆盖源码里的同名文件 |
| `CONFIG_FILE` | `.config` 的路径 |
| `DIY_P1_SH` / `DIY_P2_SH` | 两个 diy 脚本路径 |
| `OP_FILE` | overlay 目录（`files/`） |
| `UPLOAD_BIN_DIR` / `UPLOAD_FIRMWARE` / `UPLOAD_RELEASE` | 上传范围 |
| `TZ` | 时区，一般 `Asia/Shanghai` |

主流程 step：

1. **Checkout**：`actions/checkout@main`（或 `@v4`/`@v5`）
2. **初始化编译环境**：安装一大堆 apt 依赖；较新的写法是 `bash <(curl -sL https://build-scripts.immortalwrt.org/init_build_environment.sh)`
3. **清理磁盘**（可选，lgs2007m / Lenyu2020 用）：
   ```yaml
   - uses: jlumbroso/free-disk-space@main
     with:
       tool-cache: true
       android: true        # 默认 true
       dotnet: true
       haskell: true
       large-packages: true
       docker-images: true
       swap-storage: false
   ```
   （ubuntu runner 磁盘约 14G，buildroot 容易不够）
4. **Clone 源码**：
   ```bash
   git clone $REPO_URL -b $REPO_BRANCH openwrt --depth=1
   ln -sf /workdir/openwrt $GITHUB_WORKSPACE/openwrt
   ```
   有的会把工作目录放 `/workdir`（`sudo mkdir -p /workdir && sudo chown $USER:$GROUPS /workdir`）
5. **加载 feeds 配置 + diy-part1**：
   ```bash
   [ -e $FEEDS_CONF ] && cp $FEEDS_CONF openwrt/feeds.conf.default
   chmod +x $DIY_P1_SH
   cd openwrt && $GITHUB_WORKSPACE/$DIY_P1_SH
   ```
6. **feeds update / install**：
   ```bash
   cd openwrt
   ./scripts/feeds update -a
   ./scripts/feeds install -a
   ```
   （有的把 diy-part2 放在 update 之后、install 之前执行，比如 lgs2007m）
7. **放 .config / files**：
   ```bash
   [ -e $OP_FILE ] && cp -r $OP_FILE openwrt/files
   [ -e $CONFIG_FILE ] && cp $CONFIG_FILE openwrt/.config
   ```
8. **diy-part2**：`cd openwrt && $GITHUB_WORKSPACE/$DIY_P2_SH`
9. **defconfig + download**：
   ```bash
   make defconfig
   make download -j8
   find dl -size -1024c -exec ls -l {} \;      # 检查有无 0 字节的坏下载
   ```
10. **编译**：
    ```bash
    make -j$(nproc) || make -j1 || make -j1 V=s
    ```
11. **上传产物**：`actions/upload-artifact` + `softprops/action-gh-release`（发 Release）

### 触发方式
- `workflow_dispatch`（手动点 Run workflow）
- `repository_dispatch`（被外部事件触发）
- `schedule: - cron: ...`（定时）
- 有的带 `workflow_dispatch.inputs`（选设备、IP、主题等参数）

## 5. diy-part1.sh 的常见写法（改 feeds）

diy-part1 在 `feeds update` **之前**跑，是唯一改 `feeds.conf.default` 的地方：

```bash
# 删掉某一行 feed（按名字删）
sed -i "/helloworld/d" feeds.conf.default

# 追加第三方 feed
echo "src-git helloworld https://github.com/fw876/helloworld.git" >> feeds.conf.default
echo "src-git passwall https://github.com/Openwrt-Passwall/openwrt-passwall.git;main" >> feeds.conf.default
echo "src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main" >> feeds.conf.default
echo "src-git smpackage https://github.com/kenzok8/small-package" >> feeds.conf.default

# 在指定行前插入 feed
sed -i '1i src-git smpackage https://github.com/kenzok8/small-package' feeds.conf.default
```

常见 feed 地址（来自各仓库的 diy-part1）：

| feed | 地址 |
| --- | --- |
| helloworld | `https://github.com/fw876/helloworld` |
| passwall | `https://github.com/xiaorouji/openwrt-passwall` / `openwrt-passwall-packages` |
| kenzok8 大包 | `https://github.com/kenzok8/small-package` |
| kwrt | `https://github.com/kiddin9/kwrt-packages;main` |
| nikki | `https://github.com/nikkinikki-org/OpenWrt-nikki.git;main` |

有的 diy-part1 还顺手：
- 建 `files/` 目录、往里面写文件
- 往 `/etc/sysupgrade.conf` 追加要保留的配置路径（`cat >> /etc/sysupgrade.conf <<EOF ... EOF`）

## 6. diy-part2.sh 的常见写法（改配置 / 加包 / 删冲突）

在 `feeds update && feeds install` **之后**跑。

### 6.1 改默认配置（sed）

```bash
# 改默认 LAN IP —— 最常见
sed -i 's/192.168.1.1/192.168.6.1/g' package/base-files/files/bin/config_generate
# （ImmortalWrt 有的目录是 package/base-files/luci2/bin/config_generate）

# 改默认主题（换 luci 集合里的依赖）
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile

# 改 hostname
sed -i "s|hostname='OpenWrt'|hostname='myrouter'|g" package/base-files/files/bin/config_generate

# 给镜像文件名加日期前缀
sed -i 's|IMG_PREFIX:=$(VERSION_DIST_SANITIZED)|IMG_PREFIX:=$(shell TZ="Asia/Shanghai" date +"%Y%m%d")-$(VERSION_DIST_SANITIZED)|' include/image.mk

# 改内核版本
sed -i 's/KERNEL_PATCHVER:=5.15/KERNEL_PATCHVER:=6.1/g' target/linux/x86/Makefile
```

### 6.2 加软件（git clone 到 package/）

```bash
git clone --depth=1 https://github.com/xxx/yyy.git package/yyy
```

仓库带多个包的（多包仓库）也可以整仓 clone 进 `package/<名>`，OpenWrt 会扫描其下所有 Makefile。
也可以 clone 进 `feeds/<feed>/...` 再 `./scripts/feeds install -f -p luci xxx`。

### 6.3 删冲突包（rm -rf feeds 下的）

```bash
# 第三方大 feed（如 smpackage）里有些重复/冲突的包，删掉
rm -rf feeds/smpackage/luci-app-fchomo
rm -rf feeds/smpackage/{base-files,dnsmasq,firewall*,fullconenat,libnftnl,nftables,ppp,opkg,ucl,upx,vsftpd*,miniupnpd-iptables,wireless-regdb}
rm -rf feeds/packages/net/vlmcsd
rm -rf feeds/luci/applications/luci-app-natmap
rm -rf feeds/packages/net/mosdns feeds/smpackage/luci-app-mosdns
```

### 6.4 换包（删旧包 + clone 新包 + feeds install -f）

```bash
rm -rf feeds/packages/net/smartdns feeds/luci/applications/luci-app-smartdns
git clone --depth=1 https://github.com/lwb1978/openwrt-smartdns feeds/packages/net/smartdns
git clone --depth=1 https://github.com/pymumu/luci-app-smartdns feeds/luci/applications/luci-app-smartdns
./scripts/feeds install -f -p luci luci-app-smartdns
./scripts/feeds install -f -p packages smartdns
```

## 7. 其他常见技巧

- **默认主题另法**：写一份 `package/base-files/files/etc/uci-defaults/99-set-default-theme`（lgs2007m 的做法），用 `uci set luci.main.mediaurlbase=/luci-static/<theme>` 设默认，比 sed collections 更可控。
- **patch**：把 `.patch` 放进仓库，`git apply fix.patch`（lgs2007m 在 feeds update 之后 apply）。
- **dl 缓存**：`actions/cache` + `hashFiles('...config')` 作为 key 缓存 `openwrt/dl`。
- **ssh2actions**：`P3TERX/ssh2actions@v1.0.0`，配合 `workflow_dispatch.inputs.ssh`，出错时可 SSH 进 runner 现场看。
- **磁盘**：ubuntu runner 14G，`jlumbroso/free-disk-space` 可省 6G+。
- **编译命令**：`make -j$(nproc) || make -j1 || make -j1 V=s`（失败时降级重试）。
- **0 字节下载检查**：`find dl -size -1024c -exec ls -l {} \;`（下载失败的小文件会被后续 make 当已下载，要清）。

## 8. 第三方应用 / 软件包：以它们自己的 GitHub 文档为准

接入第三方包时，**优先照抄对方 README/文档里写的做法**，不要凭感觉。常见几种形态：

### 8.1 只提供「feed」的（例：Nikki / daeuniverse）

- [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) README「Install from Feed (Recommended)」：
  在路由器上跑 `feed.sh` 加 feed；编译方式在「Compilation」段：
  `echo "src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main" >> feeds.conf.default` →
  `./scripts/feeds update -a` → `./scripts/feeds install -a` → `make package/luci-app-nikki/compile`
- [daeuniverse/openwrt-packages](https://github.com/daeuniverse/openwrt-packages)：README 里的 feed 用法（apk 仓库、`dae` / `honk` / `luci-app-*`）。它的 README 里明确：**只支持 OpenWrt 25.12（apk）**；24.10 不支持（opkg 没仓库标签、内核 6.6 对 honk 太老）。

> 结论：这类包在 buildroot 里就是「diy-part1 加的 feed」+ `.config` 里选包。

### 8.2 提供「源码包目录」的（例：LuCI 主题）

| 仓库 | README 里写的源码编译方式 |
| --- | --- |
| [anothaDev/luci-theme-vantage](https://github.com/anothaDev/luci-theme-vantage) | `docs/INSTALL.md` 的 **Build from source**：`dev/build/sdk-build.sh`，用官方 OpenWrt SDK 容器镜像（podman + `ghcr.io/openwrt/sdk`）里跑 `make package/.../compile`；也可以在固件源码树里直接 `make package/luci-theme-vantage/compile` |
| [huladabang/luci-theme-maofan](https://github.com/huladabang/luci-theme-maofan) | README **「集成到固件源码编译」**：把 `packages/` 下的目录复制到 OpenWrt 源码树 `package/maofan/`，`make menuconfig` 勾选 `CONFIG_PACKAGE_maofan-data=y` / `maofan-stun` / `luci-app-maofan` / `luci-theme-maofan` / `nlbwmon=y`，再 `make` |
| [jerrykuku/luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon) | `docs/DEVELOPMENT_ZH.md` **源码构建**：`cd package && git clone https://github.com/jerrykuku/luci-theme-argon.git` → `cd ..` → `make menuconfig` → `make package/luci-theme-argon/compile V=s`（该 README 还明确：**不要再同时引入旧版独立 `luci-app-argon-config`**，会与主题内置文件冲突） |

> 共同点：`git clone --depth=1 <repo> package/<name>` 或直接进 `feeds/luci/applications/`，再靠 `.config` 勾选。
> 注意「多包仓库」：一个 repo 里可能有多个 `Makefile`（vantage 6 个包、maofan 4 个包），
> 整仓 clone 进 `package/<name>/` 没问题 —— scan 深度是 5 层递归，但**只编 `.config` 里 `=y` 的那几个**。

### 8.3 各自的「默认主题」脚本

- 有的主题在 `root/etc/uci-defaults/30_luci-theme-xxx` 里自带「全新安装时把自己设为默认」的脚本（vantage 就是这样，会 `uci set luci.main.mediaurlbase=/luci-static/vantage`）。
- 有的只注册不激活（maofan、argon），需要自己设：`sed -i 's/luci-theme-bootstrap/luci-theme-xxx/g' feeds/luci/collections/luci/Makefile` 或者写一个 `uci-defaults/99-set-default-theme`（lgs2007m 的写法）。
- 多个主题同时装是可以的（包名不同、不冲突），但 `luci.main.mediaurlbase` 同时只有一个生效。

### 8.4 依赖里的「真坑」（都是别人踩过的）

- 系统提示 `WARNING: Makefile 'xxx/Makefile' has a dependency on 'libffi', which does not exist`：
  说明对应的 feed 没拉全（例：`feeds/video` 里的包依赖 `feeds/packages` 里的 libffi）。`feeds update -a` 要把全部 feed 拉齐。
- `make defconfig` 里的 `error: recursive dependency detected!`：Kconfig 循环依赖警告，**只要 `.config` 还是生成了就行**（多半来自 video feed 的 qt5 系列）。
- 主题的 Makefile 里有 `include $(TOPDIR)/feeds/luci/luci.mk`：**必须在 `feeds update` 之后才能扫描到**；如果 defconfig 在 feed 没拉到时跑过，会留下空包记录 → 之后要清 `tmp/info/.packageinfo-<pkg>` 再重跑 defconfig。

## 9. 官方文档（源头）

- [OpenWrt README（quickstart）](https://github.com/openwrt/openwrt#quickstart)：`./scripts/feeds update -a` → `./scripts/feeds install -a` → `make menuconfig` → `make`
- [OpenWrt Wiki: use-buildsystem](https://openwrt.org/docs/guide-developer/toolchain/use-buildsystem)
- [OpenWrt Wiki: feeds](https://openwrt.org/docs/guide-developer/feeds)
- [OpenWrt Wiki: install-buildsystem](https://openwrt.org/docs/guide-developer/build-system/install-buildsystem)
- [OpenWrt Wiki: ImageBuilder](https://openwrt.org/docs/guide-user/additional-software/imagebuilder)（注：ImageBuilder 是另一种方式，不属于本文的 buildroot 路线）


## 10. 结论（通用套路总结）

1. 一份 `.config`（从 `make menuconfig` 出来的完整版）+ 两个 diy 脚本 + 一个 workflow，就是全部。
2. **改 feeds 归 diy-part1（feeds update 之前）**，**改配置/加包/删冲突归 diy-part2（feeds update 之后）**。
3. 改默认 IP 用 `sed` 改 `package/base-files/files/bin/config_generate`（最经典的一行）。
4. 加第三方的包：`git clone --depth=1 <repo> package/<name>`；删冲突：`rm -rf feeds/.../xxx`。
5. workflow 主流程永远是：clone → diy1 → feeds update → feeds install → .config → diy2 → defconfig → download → make → upload。

## 11. 参考来源

- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) — 模板与 README
- [lgs2007m/Actions-OpenWrt](https://github.com/lgs2007m/Actions-OpenWrt) — workflow（free-disk-space、uci-defaults 默认主题、inputs）
- [Lenyu2020/Actions-OpenWrt-x86](https://github.com/Lenyu2020/Actions-OpenWrt-x86) — diy-part1/2、build-openwrt.yml（dl cache key）
- [esirplayground/AutoBuild-OpenWrt](https://github.com/esirplayground/AutoBuild-OpenWrt) — customize.sh
- [gd0772/AutoBuild-OpenWrt](https://github.com/gd0772/AutoBuild-OpenWrt) — settings.ini + matrix
- [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki) README — feed / Compilation
- [daeuniverse/openwrt-packages](https://github.com/daeuniverse/openwrt-packages) README — feed / 版本支持
- [anothaDev/luci-theme-vantage](https://github.com/anothaDev/luci-theme-vantage) `docs/INSTALL.md`
- [huladabang/luci-theme-maofan](https://github.com/huladabang/luci-theme-maofan) README「集成到固件源码编译」
- [jerrykuku/luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon) `docs/DEVELOPMENT_ZH.md`「源码构建」


