#!/bin/bash
# diy-part2 子脚本：写入 .config 包选择（set_pkg；在 openwrt 根目录下执行/source）
set -e

FALLBACK_CONFIG="${FALLBACK_CONFIG:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config-v1.conf}"

# 把要编进固件的包写进 .config（幂等）；本地单独跑时先补上 .config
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

set_pkg luci-theme-vantage
set_pkg luci-app-vantage
set_pkg luci-app-vantage-traffic
set_pkg luci-app-vantage-updater
set_pkg luci-theme-maofan
set_pkg luci-app-maofan
set_pkg maofan-data
set_pkg maofan-stun
set_pkg nlbwmon
set_pkg luci-theme-argon
# SmartDNS（=m 只产 apk；smartdns-ui 不选：要 rust/host 编 LLVM+rustc 几小时）
set_pkg smartdns m
set_pkg luci-app-smartdns m
set_pkg natter2 m
set_pkg luci-app-natter2 m
# NetSpeedTest（=y 烧进固件；iperf3/librespeed-go/ca-certificates/curl 由 defconfig 自动 =y）
set_pkg luci-app-netspeedtest y
set_pkg luci-i18n-netspeedtest-zh-cn y
# ttyd（LuCI 终端，免密见 98-set-ttyd-nopass）
set_pkg luci-app-ttyd y
set_pkg ttyd y
# kmod-sched（sch_fq.ko 配合 sysctl default_qdisc=fq，否则写入报 ENOENT）
set_pkg kmod-sched y
set_pkg ookla-speedtest y
# FakeHTTP / FakeSIP（killadm feed，diy-part1 加的 src-git；=y 烧进固件）
set_pkg fakehttp y
set_pkg luci-app-fakehttp y
set_pkg fakesip y
set_pkg luci-app-fakesip y

# ==================== 冲突处理 ====================
# 当前无冲突包；以后加 nikki 等有冲突时按参考仓库写法：rm -rf feeds/.../luci-app-xxx
