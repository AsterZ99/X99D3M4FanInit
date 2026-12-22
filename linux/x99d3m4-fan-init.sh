#!/usr/bin/env bash
# =============================================================================
# x99d3m4-fan-init.sh — Linux 版 X99D3M4FanInit
#
# 目标主板：科脑 Keno X99D3M4 v1.11 / Nuvoton NCT5532D (C56x)
# 作用：把 SYS_FAN 的电气输出类型从 DC 切换为 PWM。
#
# 原理（与 Windows 工具一致）：
#   NCT5532D 用 Bank0 / Index 0x04 / bit0 选择 SYSFANOUT 类型：
#       bit0 = 1 -> DC 输出
#       bit0 = 0 -> PWM 输出
#   Linux 下由内核 nct6775 驱动接管该 Super I/O，这个寄存器即
#   /sys/class/hwmon/hwmonX/pwm1_mode：
#       pwm1_mode = 0 -> DC
#       pwm1_mode = 1 -> PWM
#   因此“清除 bit0”等价于把 pwm1_mode 写为 1。
#
# 安全边界：
#   * 只写 pwm1_mode 这一个属性；不修改占空比、不碰其他风扇/温度通道。
#   * 幂等：已经是 PWM 则直接返回 0，不重复写。
#   * 写后回读校验，失败返回非零。
#   * 芯片识别的“重活”交给内核 nct6775 驱动完成（它已校验芯片 ID）；
#     本脚本再校验 hwmon 名称属于 nct67xx 家族且 pwm1_mode 可写。
#
# 退出码：0 成功/已是PWM；2 未找到驱动/hwmon；3 pwm1_mode 不可写；4 回读失败。
# =============================================================================
set -u

LOG=/var/log/x99d3m4-fan-init.log
log() { echo "$(date '+%F %T') $*" >>"$LOG" 2>/dev/null; }

[ "$(id -u)" -eq 0 ] || { echo "必须以 root 运行（sudo）"; exit 1; }

find_hwmon() {
    local h name
    for h in /sys/class/hwmon/hwmon*; do
        [ -r "$h/name" ] || continue
        name=$(cat "$h/name" 2>/dev/null)
        case "$name" in
            nct6775|nct6776|nct6779|nct6791|nct6792|nct6793|nct6795|\
            nct6796|nct6797|nct6798|nct6799)
                echo "$h"; return 0 ;;
        esac
    done
    return 1
}

# 若驱动没加载，尝试加载（发行版正常应已通过 modules-load.d 加载）
H=$(find_hwmon) || {
    modprobe nct6775 2>/dev/null || true
    H=""
    for _ in $(seq 1 30); do H=$(find_hwmon) && break; sleep 1; done
}

if [ -z "${H:-}" ]; then
    log "未找到 nct6775/nct67xx 的 hwmon（驱动未加载或芯片不受支持）"
    echo "ERROR: nct6775 hwmon not found (is the kernel driver loaded?)"
    exit 2
fi

MODE="$H/pwm1_mode"
if [ ! -e "$MODE" ] || [ ! -w "$MODE" ]; then
    log "$MODE 不存在或不可写（hwmon=$H）"
    echo "ERROR: $MODE missing or not writable"
    exit 3
fi

before=$(cat "$MODE" 2>/dev/null)
if [ "$before" = "1" ]; then
    log "already PWM (hwmon=$H, pwm1_mode=$before)"
    echo "SYS_FAN already PWM (nothing to do)."
    exit 0
fi

echo 1 > "$MODE" 2>/dev/null
after=$(cat "$MODE" 2>/dev/null)
if [ "$after" = "1" ]; then
    log "ok: pwm1_mode $before -> 1 (PWM), hwmon=$H"
    echo "SYS_FAN switched to PWM (pwm1_mode $before -> 1)."
    exit 0
fi

log "FAILED: wrote 1 to $MODE but readback=$after"
echo "ERROR: readback=$after (write did not stick)"
exit 4
