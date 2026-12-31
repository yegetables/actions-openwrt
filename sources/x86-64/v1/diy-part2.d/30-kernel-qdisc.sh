#!/bin/bash
# diy-part2 子脚本：内核默认 qdisc 改为 fq（与 BBR 配套）
# 追加到 x86 的 kernel config（kconfig 合并时覆盖 generic 的 DEFAULT_FQ_CODEL=y），
# 这样 eth0 创建时每队列子 qdisc 直接就是 fq，不用开机脚本再 tc 重建 mq
for kcfg in target/linux/x86/config-6.*; do
	[ -f "$kcfg" ] || continue
	grep -q '^CONFIG_DEFAULT_FQ=y$' "$kcfg" && continue
	cat >> "$kcfg" <<'EOF'
CONFIG_DEFAULT_FQ=y
# CONFIG_DEFAULT_FQ_CODEL is not set
EOF
done
