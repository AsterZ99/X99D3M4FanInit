#!/usr/bin/env bash
# =============================================================================
# install-linux.sh — 安装 Linux 版 X99D3M4FanInit（systemd）
#
# 用法：
#   sudo bash install-linux.sh               # 仅安装开机 PWM 初始化
#   sudo bash install-linux.sh --with-curve  # 额外安装 SYS_FAN 温度曲线服务
#
# 做的事：
#   * 安装脚本到 /usr/local/sbin/
#   * modules-load.d 让 nct6775 开机加载
#   * 安装并启用 systemd 服务
# =============================================================================
set -euo pipefail

SUDO=""
[ "$(id -u)" -eq 0 ] || { echo "请用 sudo 运行： sudo bash $0 $*"; exit 1; }

DIR="$(cd "$(dirname "$0")" && pwd)"
WITH_CURVE=0
for a in "$@"; do
    case "$a" in
        --with-curve) WITH_CURVE=1 ;;
        *) echo "未知参数：$a"; exit 2 ;;
    esac
done

echo "==> [1/4] 安装脚本到 /usr/local/sbin"
install -m 0755 "$DIR/x99d3m4-fan-init.sh" /usr/local/sbin/x99d3m4-fan-init.sh

echo "==> [2/4] 让 nct6775 开机自动加载"
install -d /etc/modules-load.d
echo nct6775 > /etc/modules-load.d/x99d3m4-nct6775.conf

echo "==> [3/4] 安装 systemd 服务"
install -m 0644 "$DIR/x99d3m4-fan-init.service" /etc/systemd/system/x99d3m4-fan-init.service

if [ "$WITH_CURVE" -eq 1 ]; then
    echo "    + 可选：安装 SYS_FAN 温度曲线服务"
    install -m 0755 "$DIR/x99-sysfan-curve.sh" /usr/local/sbin/x99-sysfan-curve.sh
    install -m 0644 "$DIR/x99-sysfan-curve.service" /etc/systemd/system/x99-sysfan-curve.service
fi

systemctl daemon-reload

echo "==> [4/4] 启用并运行"
systemctl enable --now x99d3m4-fan-init.service
if [ "$WITH_CURVE" -eq 1 ]; then
    systemctl enable --now x99-sysfan-curve.service
fi

echo
echo "完成。验证："
echo "  systemctl status x99d3m4-fan-init.service"
echo "  cat /var/log/x99d3m4-fan-init.log"
echo "  for h in /sys/class/hwmon/hwmon*; do echo \$h \$(cat \$h/name); done   # 找 nct67xx 后看 pwm1_mode"
echo
echo "默认只做“开机把 SYS_FAN 置 PWM”；占空比/温控曲线请交给 fancontrol、CoolerControl 或 --with-curve 的服务。"
