#!/bin/bash
# diy-part2 子脚本：第三方包源码（在 openwrt 根目录下执行/source）
set -e

# 三个主题仓库：git clone 默认分支（目录已存在就跳过，幂等）
clone_pkg() {
	[ -d "$2" ] || git clone --depth=1 "$1" "$2"
}
clone_pkg https://github.com/anothaDev/luci-theme-vantage.git package/luci-theme-vantage
clone_pkg https://github.com/huladabang/luci-theme-maofan.git package/luci-theme-maofan
clone_pkg https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon

# natter2：来自 Hyy2001X/AutoBuild-Packages（只取 natter2 两目录到 package/natter2/，不整仓库当 feed）
NATTER2_SRC="${NATTER2_SRC:-/tmp/autobuild-packages-src}"
[ -d "$NATTER2_SRC/.git" ] || git clone --depth=1 https://github.com/Hyy2001X/AutoBuild-Packages.git "$NATTER2_SRC"
mkdir -p package/natter2
cp -a "$NATTER2_SRC/natter2" package/natter2/natter2
cp -a "$NATTER2_SRC/luci-app-natter2" package/natter2/luci-app-natter2

# netspeedtest：muink 原版（MIT；sirpdboy fork 有 DMCA 问题且 ACL 残缺）；单包 clone（保留 .git，.prepare.sh 要读）
[ -d package/netspeedtest/luci-app-netspeedtest/.git ] || git clone --depth=1 https://github.com/muink/luci-app-netspeedtest.git package/netspeedtest/luci-app-netspeedtest

# smartdns：官方仓库整目录替换 feeds（https://github.com/smartdns/openwrt-smartdns → feeds/packages/net/smartdns；https://github.com/smartdns/luci-app-smartdns → feeds/luci/applications/luci-app-smartdns）
# 官方 feeds 缺 smartdns-ui（Web UI 开关需 /usr/lib/smartdns_ui.so，而它要 rust/host 编 LLVM+rustc 几小时，不选）；=m 只产 apk 不烧进固件
SDNS_PKG_DIR="${SDNS_PKG_DIR:-/tmp/smartdns-openwrt-smartdns-src}"
SDNS_LUCI_DIR="${SDNS_LUCI_DIR:-/tmp/smartdns-luci-app-smartdns-src}"
[ -d "$SDNS_PKG_DIR/.git" ] || git clone --depth=1 https://github.com/smartdns/openwrt-smartdns.git "$SDNS_PKG_DIR"
[ -d "$SDNS_LUCI_DIR/.git" ] || git clone --depth=1 https://github.com/smartdns/luci-app-smartdns.git "$SDNS_LUCI_DIR"
rm -rf feeds/packages/net/smartdns feeds/luci/applications/luci-app-smartdns
cp -a "$SDNS_PKG_DIR" feeds/packages/net/smartdns && rm -rf feeds/packages/net/smartdns/.git
cp -a "$SDNS_LUCI_DIR" feeds/luci/applications/luci-app-smartdns && rm -rf feeds/luci/applications/luci-app-smartdns/.git

# bind 修复：补 PKG_FIXUP:=libtool（上游 PR 31278 未合入 25.12），避免 relink 链到宿主 libssl；详见 docs/踩坑-openwrt-本地构建.md
BIND_MK=feeds/packages/net/bind/Makefile
if [ -f "$BIND_MK" ] && ! grep -q '^PKG_FIXUP:=libtool' "$BIND_MK"; then
	sed -i '/^PKG_BUILD_PARALLEL:=1$/a PKG_FIXUP:=libtool' "$BIND_MK"
fi
