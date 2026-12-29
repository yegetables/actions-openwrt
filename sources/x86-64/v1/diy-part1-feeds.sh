#!/bin/bash
#
# OpenWrt DIY script part 1 (before update feeds)
# 参考 P3TERX/Actions-OpenWrt 模板
#
# 这一段是「改软件源」的位置：往 feeds.conf.default 里加/改 feed。
# 官方 feeds.conf.default 原样使用（git.openwrt.org 可达）。
#
# 幂等：grep 过就不重复追加（重复跑脚本不会出现重复行）
#

add_feed() {
	local line="$1"
	grep -qF "$line" feeds.conf.default || echo "$line" >> feeds.conf.default
}

# killadm/luci-app-fakehttp（含 fakehttp + luci-app-fakehttp 两个包）
add_feed 'src-git fakehttp https://github.com/killadm/luci-app-fakehttp.git'
# killadm/luci-app-fakesip（含 fakesip + luci-app-fakesip 两个包）
add_feed 'src-git fakesip https://github.com/killadm/luci-app-fakesip.git'
# EasyTier/luci-app-easytier（含 easytier / easytier-noweb / luci-app-easytier）
add_feed 'src-git easytier https://github.com/EasyTier/luci-app-easytier.git'
