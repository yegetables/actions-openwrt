# OpenWrt 25.12 的 apk 第三方软件源（调研）

> 调研日期：2026-12-29。记的是「25.12 上第三方源怎么装、老 ipk 源怎么办、有哪些 apk 源」，
> 以及几个转换工具。不涉及本项目配置；结论已实测验证过的会标 ✅。

## 1. 背景：25.12 换掉了 opkg

OpenWrt 25.12 起包管理器从 **opkg** 换成 Alpine 的 **apk**（apk-tools 3.x）。

| | opkg（≤24.10） | apk（25.12+） |
| --- | --- | --- |
| 包里格式 | `.ipk`（gzip tar，内含 control+data） | `.apk`（APKv3 / ADB 容器，magic `ADBd`） |
| 索引 | `Packages` / `Packages.gz` | `packages.adb`（`apk mkndx` 生成） |
| 源配置 | `/etc/opkg/distfeeds.conf`、`customfeeds.conf` | `/etc/apk/repositories.d/distfeeds.list`、`customfeeds.list` |
| 安装命令 | `opkg install` | `apk add`（本地包 `apk add --allow-untrusted /tmp/x.apk`） |
| 更新 | `opkg update` | `apk update` |

✅ 实测：拿我们 25.12.7 源码编出的 `apk-tools 3.0.5` 解析一个 `.ipk` 会直接报
`ERROR: <file>.ipk: v2 package format error` —— **两代格式互不兼容，没有官方兼容层**。

## 2. 25.12 第三方源怎么装（通行做法）

1. **找 apk 版的插件**：多数主流插件已发布 `.apk`；在项目 Release 页看有没有 `.apk` 版
   （老版本目录放的是 .ipk，SNAPSHOT/新版目录才是 .apk）。
2. **加 apk 源**：写进 `/etc/apk/repositories.d/customfeeds.list`（LuCI「系统→软件包→配置」里可编辑），
   一行一个地址，**指向 `packages.adb`**（不是目录）。
3. **签名**：apk 源要签名 —— 官方源用 OpenWrt 的公钥，第三方源要导入它自己的公钥（或
   `apk add --allow-untrusted` 跳过）。
4. `apk update` → `apk add <包名>`。

### 常见坑

- **时间不对 → `apk update` 直接失败**（SSL 证书校验挂掉）。新刷的机器先校时间。
- 换国内源的老脚本（改 `/etc/opkg/distfeeds.conf`）在 25.12 上全失效，因为 opkg 的目录没了。
- 本地装包要先 `scp` 到 `/tmp`，再 `apk add --allow-untrusted /tmp/x.apk`。
- apk 源地址要写到 **`packages.adb` 文件本身**，不是目录。

## 3. 老的 ipk 源怎么办

**没有“兼容旧 ipk 源”的官方做法**。25.12 只吃 apk 源。已确认：

- kwrt / kiddin9 的 `dl.openwrt.ai/packages-25.12/x86_64/kiddin9/`
  ✅ 实测：1259 个文件**全是 `.ipk`**，索引是 `Packages`（opkg 格式），**没有 `packages.adb`**（404）
  → 25.12 上不能用。
- kenzok8/openwrt-packages、kenzok8/small-package、281677160/openwrt-package、sirpdboy/luci-app-ddns-go
  → 只有**源码包**（buildroot 源码，要编译），不是可粘贴的 apk 源。

### 只有 .ipk 时的转换工具（社区方案）

| 工具 | 作用 |
| --- | --- |
| [rychly/openwrt-ipk2apk](https://github.com/rychly/openwrt-ipk2apk) | Python：IPK → APK v2 → APK v3（`apk mkpkg`）。README 提到 `apk mkndx` 可能拒 v2，要多一步转 v3 |
| [gonav8/Openwrt-IPK-to-APK](https://github.com/gonav8/Openwrt-IPK-to-APK) | 网页版转换器：上传 ipk → 下载 apk |
| [dhxdltx/IPK-installer](https://github.com/dhxdltx/IPK-installer) | **设备端**转换+安装：LuCI「系统 → IPK/APK 安装器」页面上传 .ipk → 设备上转 APKv3 → `apk add --allow-untrusted`；也有 CLI `pkg-installer`；本身是个 feed（`src-git pkgfeed ...`） |

## 4. 已发现的第三方 apk 源（按热度）

| 仓库 | 星 | 说明 | 粘贴链接 |
| --- | --- | --- | --- |
| [yizhixiaoheigou/openwrt-dashplay](https://github.com/yizhixiaoheigou/openwrt-dashplay) | 26 | DashPlay（CarPlay 投屏）的 OpenWrt 25.12 apk 包与 feed；aarch64/x86_64 | （按 README 下载 release `.apk` 到 /tmp 后安装，不是 paste 源） |
| [hello-yunshu/yun-openwrt-packages](https://github.com/hello-yunshu/yun-openwrt-packages) | 1 | 规范化签名源：`25.12.6/<arch>/packages.adb`，x86_64 有 11 个包（cloudflare-ip、mosdns、nginx-manager、openclash、performance-manager-all、upnp-nat-relay、rill-runtime 等） | `https://hello-yunshu.github.io/yun-openwrt-packages/x86_64/packages.adb` ← ✅ 实测 200，ADB 索引有效（adbdump 出 11 个包） |
| [Nikitid/openwrt-feed](https://github.com/Nikitid/openwrt-feed) | 0 | Nikitid 的 LuCI 应用签名 apk feed，带 install.sh | 见仓库 README |
| [jihebube/openwrt-apk-feed](https://github.com/jihebube/openwrt-apk-feed) | 0 | 非官方：第三方 LuCI 插件移植到 apk 并签名 | 见仓库 README |
| [SouHanaQiao/openwrt-packages](https://github.com/SouHanaQiao/openwrt-packages) | 0 | 个人 25.12 apk + 24.10 ipk feed | 见仓库 README |
| [mineextremely/openwrt-feed](https://github.com/mineextremely/openwrt-feed) | 0 | 签名 feed（24.10 opkg / 25.12 apk） | 见仓库 README |
| [B1ays/detour-dependencies-feed](https://github.com/B1ays/detour-dependencies-feed) | 0 | Detour 依赖的 apk feed | 见仓库 README |
| [MinimaxFlora/luci-app-honk](https://github.com/MinimaxFlora/luci-app-honk) | 0 | honk 打包 feed（honk+luci-app-honk+vmlinux-btf） | 见仓库 README |
| [bjin/phantun-dkms-openwrt](https://github.com/bjin/phantun-dkms-openwrt) | 0 | kmod-phantun 的 apk feed | 见仓库 README |
| [farmall856/luci-app-restic](https://github.com/farmall856/luci-app-restic) | 0 | luci-app-restic 的签名 apk feed | 见仓库 README |

> 结论：**25.12 的 apk 第三方生态还很早期**——按星数排最高的才 26 星，而且大多是「某个插件自己的 feed」
> （只含 1~10 个包），没有像 24.10 时代 kenzok8 那种「大而全」的第三方源。
> 目前已验证可用的 x86_64 通用源就是 **yun-openwrt-packages** 那个地址。

## 5. ddns-go 现状（结论）

- 官方 25.12 源只有 `ddns-scripts` / `luci-app-ddns`（旧版 ddns），**没有 ddns-go**。
- 第三方：sirpdboy/luci-app-ddns-go（源码，含 ddns-go + luci-app-ddns-go 两个包）、kenzok8 两个仓（源码）、
  kwrt 的 `packages-25.12` 目录里是 **ipk**（不能用）。
- apk 源里没找到 ddns-go 的现成包。
- **要装只有：编进固件**（`git clone https://github.com/sirpdboy/luci-app-ddns-go.git package/ddns-go` +
  `.config` 里 `CONFIG_PACKAGE_luci-app-ddns-go=y`）→ 编出来就是 apk。

## 6. 参考

- [OpenWrt Wiki: apk（advisory）](https://openwrt.org/docs/guide-user/additional-software/apk)（被反爬拦，内容没抓到）
- 实测：`apk adbdump`、`apk index` 对 ipk 的报错
- 搜索到的中文科普文（什么值得买等）：「25.12 没了 opkg：老教程的命令全失灵」
