#!/bin/bash
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2-base.sh
# Description: OpenWrt DIY script part 2 (After Update feeds) — x86-64 base 配置
#
# 参考 Action-237 的 diy-part2 写法：改配置 / 加软件 / 处理冲突
# 可重复执行：每一步都幂等。
set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# 本地单独跑脚本时（openwrt/.config 还没拷进来）的兜底配置（workflow 会自己先 cp .config）
FALLBACK_CONFIG="${FALLBACK_CONFIG:-$SCRIPT_DIR/config-v1.conf}"

# ---------- 修改配置 ----------
# Modify default IP
sed -i 's/192\.168\.1\.1/192.168.6.3/g' package/base-files/files/bin/config_generate

# 默认时区 -> 上海（CST-8）
sed -i "s/timezone='GMT0'/timezone='CST-8'/" package/base-files/files/bin/config_generate
sed -i "s/zonename='UTC'/zonename='Asia\/Shanghai'/" package/base-files/files/bin/config_generate

# 默认主题（我们自己的 uci-defaults，编号 99 晚于主题自带的 30_*，会覆盖它）
# 换默认主题只改这一行
DEFAULT_THEME=maofan
mkdir -p package/base-files/files/etc/uci-defaults
cat > package/base-files/files/etc/uci-defaults/99-set-default-theme <<EOF
#!/bin/sh
if [ -d "/www/luci-static/${DEFAULT_THEME}" ]; then
	uci set luci.main.mediaurlbase="/luci-static/${DEFAULT_THEME}"
	uci commit luci
fi
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/99-set-default-theme

# 初次启动：LuCI 诊断默认目标改 taobao.com（只在首启写一次，之后用户自己改的我们不碰）
# 用 uci（比 sed /etc/config/luci 干净）；luci 自带的 50_luci-mod-admin-full 会先把 luci.diag 设成 openwrt.org，
# 我们的 98- 编号在它之后执行 → 覆盖掉
cat > package/base-files/files/etc/uci-defaults/98-set-diag-host <<'EOF'
#!/bin/sh
uci -q batch <<-UCI_EOF
	set luci.diag=internal
	set luci.diag.dns='taobao.com'
	set luci.diag.ping='taobao.com'
	set luci.diag.route='taobao.com'
	commit luci
UCI_EOF
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/98-set-diag-host

# 软件源换腾讯镜像（首启一次，跑完自删）
# distfeeds.list 是构建时生成的（package/base-files/Makefile），diy-part2 时还不存在；
# 所以用 uci-defaults 首启时 sed 掉默认源域名。
# 只换 OpenWrt 官方内置源（5 个官方 feed + targets 下的 packages/kmods），
# 源地址带 /releases/<版本>/ 路径段，正则按该形式匹配；
# 不碰第三方 feed（CONFIG_FEED_xxx 生成的 fakehttp/fakesip 等），
# 腾讯镜像没有那些路径，保持 downloads.openwrt.org 原样。
# （kmods 源行由 CONFIG_BUILDBOT=y 在构建时自动写入 distfeeds.list，不用这里再补）
cat > package/base-files/files/etc/uci-defaults/98-set-repo-mirror <<'EOF'
#!/bin/sh
[ -f /etc/apk/repositories.d/distfeeds.list ] || exit 0
# 只替换官方内置源（带 /releases/<版本>/ 路径），第三方 feed 保持原样
sed -i.bak -E \
	-e 's,^https://downloads\.openwrt\.org(/releases/[0-9][^/]*)/(packages/x86_64/(base|packages|luci|routing|telephony|video)/packages\.adb)$,https://mirrors.tencent.com/openwrt\1/\2,' \
	-e 's,^https://downloads\.openwrt\.org(/releases/[0-9][^/]*/targets/),https://mirrors.tencent.com/openwrt\1,' \
	/etc/apk/repositories.d/distfeeds.list
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/98-set-repo-mirror

# 第三方软件源（jihebube apk feed）：首启时把源写进 customfeeds.list，但默认注释掉
# 用户要用的就自己取消注释（同时取消下面那行公钥下载）；默认配置 = 不启用
# 不启用公钥下载（注释掉）时，用户需先取消注释、执行 wget 下载公钥，再 apk update
cat > package/base-files/files/etc/uci-defaults/98-set-custom-feed <<'EOF'
#!/bin/sh
[ -f /etc/apk/repositories.d/customfeeds.list ] || exit 0

# 第三方 apk 源（jihebube）—— 默认注释；去掉行首 # 即启用（同时需要公钥）
grep -q 'jihebube' /etc/apk/repositories.d/customfeeds.list || cat >> /etc/apk/repositories.d/customfeeds.list <<'FEED_EOF'

# 第三方 apk 源（jihebube）—— 去掉下面行首的 # 即启用（同时需要 /etc/apk/keys/jihe-feed.pem）
# wget -q -O /etc/apk/keys/jihe-feed.pem https://jihebube.github.io/openwrt-apk-feed/keys/jihe-feed.pem
# https://jihebube.github.io/openwrt-apk-feed/25.12/x86_64/packages.adb
FEED_EOF

# daeuniverse apk 源（dae / honk）—— 默认注释；普通源（不带 @tag），取消注释后 apk update 即可
grep -q 'daeuniverse' /etc/apk/repositories.d/customfeeds.list || cat >> /etc/apk/repositories.d/customfeeds.list <<'FEED_EOF'

# daeuniverse apk 源（dae / honk）—— 去掉下面源行行首的 # 即启用，然后 apk update
# 公钥已内置 /etc/apk/keys/daeuniverse.pem，不用再下载
# 用法：apk add dae luci-app-dae
# https://openwrt.daeuniverse.org/25.12/packages/x86_64/packages.adb
# https://openwrt.daeuniverse.org/25.12/kmods/25.12.7/x86/64/packages.adb
FEED_EOF

# nikki apk 源（nikkinikki-org/OpenWrt-nikki）—— 默认注释；源地址按 DISTRIB_RELEASE 分支
#   https://nikkinikki.pages.dev/<openwrt-25.12|x86_64>/nikki/packages.adb
# 公钥已内置 /etc/apk/keys/nikki.pem
grep -q 'nikkinikki' /etc/apk/repositories.d/customfeeds.list || cat >> /etc/apk/repositories.d/customfeeds.list <<'FEED_EOF'

# nikki apk 源（nikkinikki-org/OpenWrt-nikki）—— 去掉下面源行行首的 # 即启用，然后 apk update
# 公钥已内置 /etc/apk/keys/nikki.pem
# 用法：apk add nikki luci-app-nikki luci-i18n-nikki-zh-cn
# https://nikkinikki.pages.dev/openwrt-25.12/x86_64/nikki/packages.adb
FEED_EOF
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/98-set-custom-feed

# ttyd 免密登录（-f root）：首启把 /etc/config/ttyd 的 /bin/login 改成 /bin/login -f root
cat > package/base-files/files/etc/uci-defaults/98-set-ttyd-nopass <<'EOF'
#!/bin/sh
[ -x /usr/bin/ttyd ] && sed -i "s|\(option command '/bin/login\)'|\1 -f root'|" /etc/config/ttyd
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/98-set-ttyd-nopass

# BBR 配套：默认 qdisc 设 fq（kmod-tcp-bbr 自带 /etc/sysctl.d/12-tcp-bbr.conf 设 tcp_congestion_control=bbr）
# 放进 /etc/sysctl.conf（OpenWrt 注释说要用户自定义放这里，/etc/sysctl.d 不随 sysupgrade 备份）
grep -q '^net.core.default_qdisc=fq' package/base-files/files/etc/sysctl.conf || cat >> package/base-files/files/etc/sysctl.conf <<'EOF'

# BBR 配套 qdisc
net.core.default_qdisc=fq
EOF

# daeuniverse 源公钥：预置进镜像 /etc/apk/keys/daeuniverse.pem（这样用户取消注释源就能直接用）
# 公钥内容取自 https://openwrt.daeuniverse.org/public-key.pem（2026-12-29）
mkdir -p package/base-files/files/etc/apk/keys
cat > package/base-files/files/etc/apk/keys/daeuniverse.pem <<'KEY_EOF'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAERf20tmNBwLDuBwz+xqRCdbC2ZaRb
NFtMWyDs1/vKUNWxLZ0gfHU0jxR9TV8vs6dGFXaoMeOBxD4S5ZYCYpMicQ==
-----END PUBLIC KEY-----
KEY_EOF

# nikki 源公钥：预置进镜像 /etc/apk/keys/nikki.pem
# 公钥内容取自 https://nikkinikki.pages.dev/public-key.pem（2026-12-29）
cat > package/base-files/files/etc/apk/keys/nikki.pem <<'KEY_EOF'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAETOwt83tzTFqyvjwimjuuvslR40t6
XnROMwxZsC0iQAr2hHjuXX8qyhf5WaD2Hd897+Gc1/+4W4DMqroNp5w2Dg==
-----END PUBLIC KEY-----
KEY_EOF

# rc.local：每次开机执行；幂等（用标记注释判断是否已写过，重复跑不会重复加）
# rc.local 原文结尾有 exit 0 —— 每次写之前先把那行去掉，写完再补回去
RC=package/base-files/files/etc/rc.local

# 从 rc.local 里去掉上一轮写的块（幂等），保留其余内容
sed -i '/>>> 自定义开始/,/>>> 自定义结束/d' "$RC" 2>/dev/null || true
grep -v '^exit 0$' "$RC" > "$RC.new" || true

cat >> "$RC.new" <<'RCEOF'

# >>> 自定义开始（diy-part2.sh 写入，重复跑会覆盖本块）
#
# [apk] 跳过签名校验（第三方源用）—— 去掉下一行行首的 # 即开启
# [ -f /lib/apk/config ] && cp /lib/apk/config /etc/apk/config; grep -q '^allow-untrusted' /etc/apk/config 2>/dev/null || echo allow-untrusted >> /etc/apk/config
# >>> 自定义结束
RCEOF



echo 'exit 0' >> "$RC.new"
cat -s "$RC.new" > "$RC.new.s" && mv "$RC.new.s" "$RC.new"   # 压掉多余空行
mv "$RC.new" "$RC"

# ---------- 添加软件 ----------
# 三个主题仓库：git clone 默认分支（目录已存在就跳过，幂等）
clone_pkg() {
	[ -d "$2" ] || git clone --depth=1 "$1" "$2"
}
clone_pkg https://github.com/anothaDev/luci-theme-vantage.git package/luci-theme-vantage
clone_pkg https://github.com/huladabang/luci-theme-maofan.git package/luci-theme-maofan
clone_pkg https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon

# natter2 + luci-app-natter2：来自 Hyy2001X/AutoBuild-Packages（该仓库还有别的包、会重名，
# 所以只取 natter2 两个目录放到 package/natter2/ 下，不整仓库当 feed）
NATTER2_SRC="${NATTER2_SRC:-/tmp/autobuild-packages-src}"
[ -d "$NATTER2_SRC/.git" ] || git clone --depth=1 https://github.com/Hyy2001X/AutoBuild-Packages.git "$NATTER2_SRC"
mkdir -p package/natter2
cp -a "$NATTER2_SRC/natter2" package/natter2/natter2
cp -a "$NATTER2_SRC/luci-app-natter2" package/natter2/luci-app-natter2

# netspeedtest：sirpdboy/netspeedtest（含 luci-app-netspeedtest / homebox / ookla-speedtest）
# 按 README 的写法：整个仓库 clone 到 package/netspeedtest
NETSPEEDTEST_SRC="${NETSPEEDTEST_SRC:-/tmp/netspeedtest-src}"
[ -d "$NETSPEEDTEST_SRC/.git" ] || git clone --depth=1 https://github.com/sirpdboy/netspeedtest.git "$NETSPEEDTEST_SRC"
mkdir -p package/netspeedtest
cp -a "$NETSPEEDTEST_SRC/luci-app-netspeedtest" package/netspeedtest/luci-app-netspeedtest
cp -a "$NETSPEEDTEST_SRC/homebox" package/netspeedtest/homebox
cp -a "$NETSPEEDTEST_SRC/ookla-speedtest" package/netspeedtest/ookla-speedtest

# smartdns：用 smartdns 官方组织的两个仓库整目录替换 feeds 里的
#   https://github.com/smartdns/openwrt-smartdns   → feeds/packages/net/smartdns
#   https://github.com/smartdns/luci-app-smartdns  → feeds/luci/applications/luci-app-smartdns
# 官方 feeds 的 smartdns 只有 Package/smartdns，没有 Package/smartdns-ui；
# luci-app-smartdns 的「Enable Web UI」开关只在 /usr/lib/smartdns_ui.so 存在时才显示。
# 只编包、不编进固件：.config 里设为 =m（只产 apk，不烧进镜像）
SDNS_PKG_DIR="${SDNS_PKG_DIR:-/tmp/smartdns-openwrt-smartdns-src}"
SDNS_LUCI_DIR="${SDNS_LUCI_DIR:-/tmp/smartdns-luci-app-smartdns-src}"
[ -d "$SDNS_PKG_DIR/.git" ] || git clone --depth=1 https://github.com/smartdns/openwrt-smartdns.git "$SDNS_PKG_DIR"
[ -d "$SDNS_LUCI_DIR/.git" ] || git clone --depth=1 https://github.com/smartdns/luci-app-smartdns.git "$SDNS_LUCI_DIR"
# 整目录替换（只排除 .git），这样 Makefile / htdocs / root 全用官方仓库的
rm -rf feeds/packages/net/smartdns feeds/luci/applications/luci-app-smartdns
cp -a "$SDNS_PKG_DIR" feeds/packages/net/smartdns && rm -rf feeds/packages/net/smartdns/.git
cp -a "$SDNS_LUCI_DIR" feeds/luci/applications/luci-app-smartdns && rm -rf feeds/luci/applications/luci-app-smartdns/.git

# ---------- 修 bind 的 host 库泄漏（详见 docs/踩坑-openwrt-本地构建.md）----------
# bind 源码自带一份老 ltmain.sh（libtool 2.5.4），不走 OpenWrt 自己的 host libtool
# （tools/libtool 的 120-strip-unsafe-dirs-for-relinking.patch 会把 relink 命令里的
# -L/usr/lib 删掉）。于是 relink 时带着 -L/usr/lib，在 Arch 上会链到宿主
# /usr/lib/libssl.so（openssl 4.x）→ libdns/libns/libisccfg 的 DT_NEEDED 变成
# libssl.so.4/libcrypto.so.4，打包时报 missing dependencies。Ubuntu(multiarch) 的
# libssl 在 /usr/lib/x86_64-linux-gnu，没这个坑，所以 Actions 能过。
# 上游修复：openwrt/packages PR 31278（2026-11-21，master），一行 PKG_FIXUP:=libtool
# —— 让它 autoreconf、用 OpenWrt 的 libtool（带 120 补丁）重新生成 ltmain.sh。
# openwrt-25.12 分支还没这行，这里本地补上（幂等）。
BIND_MK=feeds/packages/net/bind/Makefile
if [ -f "$BIND_MK" ] && ! grep -q '^PKG_FIXUP:=libtool' "$BIND_MK"; then
	sed -i '/^PKG_BUILD_PARALLEL:=1$/a PKG_FIXUP:=libtool' "$BIND_MK"
fi

# 把要编进固件的包写进 .config（幂等：有就改 y，没有就追加）
# 本地单独跑 diy-part2 时 .config 可能还没拷进来，先补上
[ -f .config ] || cp "$FALLBACK_CONFIG" .config

set_pkg() {
	local pkg="$1" val="${2:-y}"
	if grep -q "^CONFIG_PACKAGE_${pkg}=" .config; then
		sed -i "s/^CONFIG_PACKAGE_${pkg}=.*/CONFIG_PACKAGE_${pkg}=${val}/" .config
	elif grep -q "^# CONFIG_PACKAGE_${pkg} is not set" .config; then
		sed -i "s/^# CONFIG_PACKAGE_${pkg} is not set/CONFIG_PACKAGE_${pkg}=${val}/" .config
	else
		echo "CONFIG_PACKAGE_${pkg}=${val}" >> .config
	fi
}

# Vantage
set_pkg luci-theme-vantage
set_pkg luci-app-vantage
set_pkg luci-app-vantage-traffic
set_pkg luci-app-vantage-updater

# MaoFan
set_pkg luci-theme-maofan
set_pkg luci-app-maofan
set_pkg maofan-data
set_pkg maofan-stun
set_pkg nlbwmon

# Argon
set_pkg luci-theme-argon

# SmartDNS（=m：只编包不烧进固件）
# smartdns-ui 不选：它 PKG_BUILD_DEPENDS 里要 rust/host → 从源码编 LLVM+rustc（几个小时）
set_pkg smartdns m
set_pkg luci-app-smartdns m

# Natter2（Hyy2001X/AutoBuild-Packages 的 natter2 + luci-app-natter2）—— =m：只产 apk
set_pkg natter2 m
set_pkg luci-app-natter2 m

# NetSpeedTest（sirpdboy/netspeedtest）—— =y：烧进固件；依赖（homebox/ookla-speedtest/python3-* /jq/iperf3）defconfig 会自动带出 =y
set_pkg luci-app-netspeedtest y
set_pkg luci-i18n-netspeedtest-zh-cn y

# ttyd（LuCI 终端，首启脚本 98-set-ttyd-nopass 设免密）
set_pkg luci-app-ttyd y
set_pkg ttyd y

# FakeHTTP / FakeSIP（killadm 的 feed，diy-part1 里加的 src-git）—— =y：烧进固件
set_pkg fakehttp y
set_pkg luci-app-fakehttp y
set_pkg fakesip y
set_pkg luci-app-fakesip y

# ---------- 处理冲突 ----------
# 当前没有冲突包需要处理；以后加 nikki 等第三方包有冲突时按参考仓库写法：
#   rm -rf feeds/.../luci-app-xxx
