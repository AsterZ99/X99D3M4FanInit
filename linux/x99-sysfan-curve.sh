#!/usr/bin/env bash
# =============================================================================
# x99-sysfan-curve.sh — （可选）SYS_FAN 温度曲线（开环，无测速）
#
# 说明：X99D3M4 的 SYS_FAN 通常没有测速线（fan1_input 恒为 0），
#       所以不能用 fancontrol 做闭环。本脚本在把 SYS_FAN 设为 PWM 后，
#       按温度开环写 pwm1 占空比，并周期性确认 pwm1_mode 仍为 PWM。
#       CPU 风扇（有测速的 pwmN）请继续交给 fancontrol/CoolerControl。
#
# 依赖：x99d3m4-fan-init 已让 pwm1_mode 可切；本脚本会自行确保 PWM 类型。
# 可调环境变量：TEMP_NAME / MINT / MAXT / MINPCT / MAXPCT / INTERVAL
# =============================================================================
set -u
LOG=/var/log/x99-sysfan.log
TEMP_NAME=${TEMP_NAME:-temp2_input}     # CPUTIN；用 SYSTIN 改成 temp1_input
MINT=${MINT:-40}; MAXT=${MAXT:-80}
MINPCT=${MINPCT:-40}; MAXPCT=${MAXPCT:-100}
INTERVAL=${INTERVAL:-15}
log(){ echo "$(date '+%F %T') $*" >>"$LOG" 2>/dev/null; }

find_hwmon(){
    local h name
    for h in /sys/class/hwmon/hwmon*; do
        [ -r "$h/name" ] || continue
        name=$(cat "$h/name" 2>/dev/null)
        case "$name" in
            nct6775|nct6776|nct6779|nct6791|nct6792|nct6793|nct6795|\
            nct6796|nct6797|nct6798|nct6799) echo "$h"; return 0 ;;
        esac
    done
    return 1
}

H=""; for _ in $(seq 1 30); do H=$(find_hwmon) && break; sleep 1; done
[ -n "$H" ] || { log "nct67xx hwmon 未出现，退出"; exit 1; }
log "start: hwmon=$H"

ensure_mode(){
    if [ "$(cat "$H/pwm1_mode" 2>/dev/null)" != "1" ]; then
        if echo 1 > "$H/pwm1_mode" 2>/dev/null; then log "pwm1_mode -> PWM OK"; else log "pwm1_mode -> PWM 失败"; fi
    fi
}
ensure_mode
echo 1 > "$H/pwm1_enable" 2>/dev/null && log "pwm1_enable=manual"

TF="$H/$TEMP_NAME"; [ -r "$TF" ] || TF="$H/temp2_input"
trap 'log "stop"; exit 0' TERM INT

while true; do
    ensure_mode
    raw=$(cat "$TF" 2>/dev/null || echo "")
    if [ -z "$raw" ]; then sleep "$INTERVAL"; continue; fi
    t=$(( raw/1000 ))
    if   [ "$t" -le "$MINT" ]; then pct=$MINPCT
    elif [ "$t" -ge "$MAXT" ]; then pct=$MAXPCT
    else pct=$(( MINPCT + (t-MINT)*(MAXPCT-MINPCT)/(MAXT-MINT) )); fi
    v=$(( pct*255/100 ))
    echo "$v" > "$H/pwm1" 2>/dev/null
    sleep "$INTERVAL"
done
