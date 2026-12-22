#!/usr/bin/env bash
# =============================================================================
# uninstall-linux.sh — 卸载 Linux 版 X99D3M4FanInit
#   会禁用并删除 systemd 服务、脚本与 modules-load 配置。
#   注意：这会让 SYS_FAN 恢复为 BIOS 默认（DC）；驱动本身不会被卸载。
# =============================================================================
set -u
[ "$(id -u)" -eq 0 ] || { echo "请用 sudo 运行： sudo bash $0"; exit 1; }

for svc in x99-sysfan-curve.service x99d3m4-fan-init.service; do
    systemctl disable --now "$svc" 2>/dev/null || true
    rm -f "/etc/systemd/system/$svc"
done
rm -f /usr/local/sbin/x99d3m4-fan-init.sh /usr/local/sbin/x99-sysfan-curve.sh
rm -f /etc/modules-load.d/x99d3m4-nct6775.conf
systemctl daemon-reload
echo "已卸载 x99d3m4-fan-init（及可选的 curve）。SYS_FAN 将回到 BIOS 默认(DC)。"
