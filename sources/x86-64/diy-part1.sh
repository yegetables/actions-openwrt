#!/bin/bash
#
# OpenWrt DIY script part 1 (before update feeds)
# 参考 P3TERX/Actions-OpenWrt 模板
#
# 这一段是「改软件源」的位置：往 feeds.conf.default 里加/改 feed。
# 本次不动：官方 feeds.conf.default 原样使用（git.openwrt.org 可达）。
#
# 以后要加第三方 feed 就在下面取消注释/追加，例如：
# echo 'src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main' >> feeds.conf.default
#
