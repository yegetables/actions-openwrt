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
FALLBACK_CONFIG="${FALLBACK_CONFIG:-$SCRIPT_DIR/config-kmod-compat.conf}"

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
# （kmods 源行由 CONFIG_BUILDBOT=y 在构建时自动写入 distfeeds.list，不用这里再补）
cat > package/base-files/files/etc/uci-defaults/98-set-repo-mirror <<'EOF'
#!/bin/sh
[ -f /etc/apk/repositories.d/distfeeds.list ] || exit 0
sed -i.bak 's,https://downloads.openwrt.org,https://mirrors.tencent.com/openwrt,g' \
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
grep -q 'jihebube' /etc/apk/repositories.d/customfeeds.list && exit 0
cat >> /etc/apk/repositories.d/customfeeds.list <<'FEED_EOF'

# 第三方 apk 源（jihebube）—— 去掉下面行首的 # 即启用（同时需要 /etc/apk/keys/jihe-feed.pem）
# wget -q -O /etc/apk/keys/jihe-feed.pem https://jihebube.github.io/openwrt-apk-feed/keys/jihe-feed.pem
# https://jihebube.github.io/openwrt-apk-feed/25.12/x86_64/packages.adb
FEED_EOF
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/98-set-custom-feed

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
#
# [ttyd] 免密登录（-f root，仅装了 ttyd 才生效）—— 去掉下一行行首的 # 即开启
# [ -x /usr/bin/ttyd ] && sed -i "s|\(option command '/bin/login\)'|\1 -f root'|" /etc/config/ttyd
#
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

# smartdns：换成 lwb1978/openwrt-smartdns 的 Makefile（比官方多 smartdns-ui 包 → 配出 WebUI 开关）
# 官方 feeds 的 smartdns 只有 Package/smartdns，没有 Package/smartdns-ui；
# luci-app-smartdns 的「Enable Web UI」开关只在 /usr/lib/smartdns_ui.so 存在时才显示。
# 只编包、不编进固件：.config 里设为 =m（只产 apk，不烧进镜像）
SMARTDNS_SRC="${SMARTDNS_SRC:-/tmp/openwrt-smartdns-src}"
if [ ! -d "$SMARTDNS_SRC/.git" ]; then
	git clone --depth=1 https://github.com/lwb1978/openwrt-smartdns.git "$SMARTDNS_SRC"
fi
cp "$SMARTDNS_SRC/Makefile" feeds/packages/net/smartdns/Makefile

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

# SmartDNS + WebUI（=m：只编包不烧进固件；smartdns-ui 带 /usr/lib/smartdns_ui.so）
set_pkg smartdns m
set_pkg smartdns-ui m

# ---------- 处理冲突 ----------
# 当前没有冲突包需要处理；以后加 nikki 等第三方包有冲突时按参考仓库写法：
#   rm -rf feeds/.../luci-app-xxx
