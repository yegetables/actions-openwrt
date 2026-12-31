#!/bin/bash
# x86-64 base 的 diy-part2：瘦 orchestrator，幂等
# 1. 默认系统配置（config_generate 的 IP/时区）
# 2. overlay 同步：sources/x86-64/v1/files -> openwrt/files（uci-defaults / sysctl.conf / rc.local，构建时覆盖进 rootfs）
# 3. 本地包同步：sources/x86-64/v1/packages/ookla-speedtest -> openwrt/package/
# 4. 按序 source diy-part2.d/*.sh（10-packages 第三方源码、20-config 包选择）
set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
export FALLBACK_CONFIG="${FALLBACK_CONFIG:-$SCRIPT_DIR/config-v1.conf}"

# ==================== 1. 默认系统配置 ====================
sed -i 's/192\.168\.1\.1/192.168.6.3/g' package/base-files/files/bin/config_generate
sed -i "s/timezone='GMT0'/timezone='CST-8'/" package/base-files/files/bin/config_generate
sed -i "s/zonename='UTC'/zonename='Asia\/Shanghai'/" package/base-files/files/bin/config_generate

# ==================== 2. overlay 同步 ====================
# Actions 里 workflow 已 cp 过一份，这里重复无妨；本地跑也能叠上
cp -rT "$SCRIPT_DIR/files" files

# ==================== 3. 本地包同步 ====================
rm -rf package/ookla-speedtest && cp -a "$SCRIPT_DIR/packages/ookla-speedtest" package/

# ==================== 4. 拆分子脚本 ====================
for f in "$SCRIPT_DIR"/diy-part2.d/*.sh; do
	. "$f"
done
