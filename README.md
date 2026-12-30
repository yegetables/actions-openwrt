# OpenWrt 固件构建

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](LICENSE)

按**目标架构**分目录的 OpenWrt 源码编译仓库。每个架构一套独立配置 + 脚本 + workflow，互不影响。

## 目录结构

```
.
├── .github/workflows/
│   └── build-x86-64.yml            # x86_64 的构建流程
├── sources/
│   ├── x86-64/                     # 一个架构一个目录
│   │   └── v1/                     #   按 profile 分子目录
│   │       ├── config-v1.conf      #     构建配置
│   │       ├── feeds-official-pin.conf # feeds 列表（固定 commit）
│   │       ├── diy-part1-feeds.sh  #     feeds update 之前
│   │       └── diy-part2-base.sh   #     feeds update 之后
│   ├── x86-64-lite/                # 同架构可并存另一套（示例）
│   │   └── config-lite.conf ...
├── docs/                           # 调研文档
├── .gitignore
├── LICENSE                         # MITNC-1.0
└── README.md
```

**新增一个架构 / 多套配置** = 建 `sources/<名字>/` 放一套文件（文件名按用途区分，比如 `config-v1.conf` / `config-lite.conf`，`diy-part2-base.sh` / `diy-part2-nikki.sh`） + 复制 `.github/workflows/build-x86-64.yml` 改 `FEEDS_CONF` / `CONFIG_FILE` / `DIY_P1_SH` / `DIY_P2_SH` / `ARTIFACT_NAME` 等变量。同一个 `sources/<名字>/<profile>/` 目录里多套 config + 多个 diy 脚本（或按 profile 再分子目录）可以自由组合出多套构建。

本地构建产物 / 源码树（`openwrt/`、`dl/`、`bin/`、`tools/`、`.build-logs/`）经 `.gitignore` 排除，不提交。

## sources/x86-64

基于 OpenWrt 官方 `v25.12.7` 源码构建 x86_64 固件：**与官方 release 保持一致的 kernel vermagic**，因此可以直接安装官方仓库的 `kmod-*` 内核模块。

按 profile 分子目录，新配置在 `sources/x86-64/<profile>/` 下新建。

| 文件 | 作用 |
| --- | --- |
| `sources/x86-64/v1/config-v1.conf` | OpenWrt 构建配置（官方 x86/64 基线 + 对齐项 + 自定义包） |
| `sources/x86-64/v1/diy-part1-feeds.sh` | feeds update **之前**执行（当前不改 feeds） |
| `sources/x86-64/v1/diy-part2-base.sh` | feeds update **之后**：改默认 IP / 时区 / 主题 / 诊断目标 / 软件源镜像 / rc.local / 克隆主题包 |
| `sources/x86-64/v1/feeds-official-pin.conf` | 固定到 v25.12.7 官方 commit 的 feeds 列表 |

### 与官方 kmod 兼容的关键

openwrt 的 `kernel` 包版本形如 `6.12.122~4ccadfe0a10b67abfe7925d582844108-r1`，后半段就是 **vermagic** —— `include/kernel-defaults.mk` 里对内核 `.config.set` 的 `=[ym]` 行排序后取 md5：

```
grep '=[ym]' $(LINUX_DIR)/.config.set | LC_ALL=C sort | md5sum > $(LINUX_DIR)/.vermagic
```

要让它等于官方值（`4ccadfe0a10b67abfe7925d582844108`），需要同时满足：

- **`.config` 对齐项**（`config.buildinfo` 里的关键几条）
  - `CONFIG_ALL_KMODS=y`、`CONFIG_ALL_NONSHARED=y`、`CONFIG_DEVEL=y`
  - `# CONFIG_KERNEL_KALLSYMS is not set`
  - `CONFIG_KERNEL_BUILD_USER="builder"`、`CONFIG_KERNEL_BUILD_DOMAIN="buildhost"`
  - 且 `.config` 里不能留 `# CONFIG_PACKAGE_kmod-* is not set`（会被 `ALL_KMODS` 的 `default m` 压住）
- **feeds 必须精确在官方 pin 的 commit 上** —— `.packageinfo` → `.config.override` → 内核 `.config.set` 这条链会因为 kmod 元数据变化而改变 md5。`feeds.conf.default` 里的 `^commit` 就是为此固定的。
- 不要改 `target/linux/` 下的内核配置/补丁，也不要显式选 `kmod-*` 包。

验证：构建后 `cat build_dir/target-*/linux-*/linux-*/.vermagic` 应输出 `4ccadfe0a10b67abfe7925d582844108`。

### 固件里的自定义

- 默认 LAN IP：`192.168.6.3`
- 默认时区：`CST-8` / `Asia/Shanghai`
- 默认主题：`maofan`（附带 vantage / argon 两个主题包）
- LuCI 诊断目标：`taobao.com`（仅首次启动写一次）
- 软件源镜像：首次启动把 `distfeeds.list` 的 `downloads.openwrt.org` 换成 `mirrors.tencent.com/openwrt`
- `rc.local` 里预置了一段**注释掉**的开关（`allow-untrusted` 跳过 apk 签名校验），需要时去掉行首 `#`
- ttyd（LuCI 终端）默认编进固件，免密登录（`/bin/login -f root`）由首启脚本 `98-set-ttyd-nopass` 自动配置
- 中文语言包（`luci-i18n-*` 全部）

### GitHub Actions 构建

**手动触发**（唯一触发方式，不监听 push / tag / 定时）：

1. 推到 GitHub 仓库
2. Actions → **Build x86-64** → `Run workflow` → 选 **profile**（`v1`）→ Run
3. 完成后在该 run 的 Artifacts 里下载 `openwrt-x86-64-v1-<短commit哈希>`，内容为整理后的产物（平铺在同一目录）：
   - 4 个固件：`openwrt-x86-64-generic-{ext4,squashfs}-combined{,-efi}.img.gz`
   - 构建信息：`openwrt-x86-64-generic.manifest`、`config.buildinfo`、`feeds.buildinfo`、`version.buildinfo`、`profiles.json`
   - `kmods.tar.gz`：官方仓库布局的 `targets/x86/64/kmods/`（按 vermagic 分目录，带 `packages.adb` 等索引）+ `targets/x86/64/packages/`
   - `packages.tar.gz`：官方仓库布局的 `packages/x86_64/`（各 feed）
   - `sha256sums.txt`：以上文件的 SHA256 校验和

**Release**：任何方式的成功构建（main 或 tag 触发都行）都会自动发一个 Release，tag 名 `<profile>-<短sha>`，名称 `Build x86-64 (<profile>) <短sha>`，body `profile: <profile>`，assets 与 artifact 相同（`/tmp/release/*`）；同一 commit 重跑会覆盖同名 asset。
同一 profile 的 Release 只保留最近 5 个（`dev-drprasad/delete-older-releases`，`delete_tags: true`，`delete_tag_pattern: ^<profile>-`）。
不再需要移动 v1 tag；直接用 `main` 触发即可（CLI：`gh workflow run build-x86-64.yml --ref main -f profile=v1`）。

`profile` 决定用哪套 `config-*.conf` + `diy-part2-*.sh`（映射在 workflow 的 `Resolve profile` 一步的 `case` 里）。新增一个变体：在 `sources/x86-64/<profile>/` 建新 profile 目录放 config / diy 脚本，然后 ① `on.workflow_dispatch.inputs.profile.options` 加一个选项 ② `Resolve profile` 的 `case` 加一段。

流程：checkout → 解析 profile → 释放磁盘 → 装依赖 → clone `openwrt` `v25.12.7` → 覆盖 feeds → `feeds update -a` / `install -a` → 覆盖 `.config` + 跑 `diy-part2` → `defconfig` → `download` → `make -j$(nproc)` → 整理产物（拆 kmods、重建索引、打包 `kmods.tar.gz` / `packages.tar.gz`、生成 `sha256sums.txt`）→ 上传 artifact / Release。

> 首次编译约 1 小时，`ALL_KMODS` 会编译全部内核模块。

### 本地构建

```bash
git clone https://github.com/openwrt/openwrt && cd openwrt && git checkout v25.12.7
# 把 sources/x86-64/v1/ 下的 feeds-official-pin.conf / config-v1.conf 拷进 openwrt/，依次执行：
./scripts/feeds update -a && ./scripts/feeds install -a
bash <仓库>/sources/x86-64/v1/diy-part2-base.sh
make defconfig
make download -j8
make -j$(nproc)
```

产物在 `openwrt/bin/targets/x86/64/`。

## docs

- `docs/actions-openwrt-通用写法调研.md` — GitHub Actions 编译 OpenWrt 的社区通用写法
- `docs/openwrt-25.12-apk-第三方源调研.md` — OpenWrt 25.12 的 apk 包格式与第三方源调研

## 许可

[`MITNC-1.0`](LICENSE)（MIT + No Claude）。
