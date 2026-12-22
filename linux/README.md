# X99D3M4FanInit — Linux 版（Kubuntu / Ubuntu 等）

面向 **科脑 Keno X99D3M4 v1.11 + Nuvoton NCT5532D (C56x)** 的 Linux 等价实现。
作用与 Windows 版一致：**开机把 `SYS_FAN` 的电气输出类型从 DC 切换为 PWM**，
之后 FanControl / CoolerControl / fancontrol 之类的软件才能正常驱动四线 PWM 风扇。

> 与非官方 Windows 版一样，这是社区工具，不是科脑 / Nuvoton / 风扇软件的官方项目。
> 修改 Super I/O 相关设置存在风险，请先阅读本文「安全边界」。

## 原理（和 Windows 版一一对应）

NCT5532D 用 `Bank 0 / Index 0x04 / bit 0` 选择 `SYSFANOUT` 类型：

```text
bit0 = 1  -> DC 输出
bit0 = 0  -> PWM 输出
```

Linux 内核的 `nct6775` 驱动接管该 Super I/O 后，这个寄存器就是：

```text
/sys/class/hwmon/hwmonX/pwm1_mode      # 0 = DC, 1 = PWM
```

所以 **Windows 版“清除 bit0” == Linux 版“`pwm1_mode` 写 1”**。

`nct6775` 驱动本身已完成芯片探测与 ID 校验（内核日志会显示
`nct6775: Found NCT6779D or compatible chip ...`），因此本脚本不再重复做 ISA 端口探测，
只校验 `hwmon` 名称属于 `nct67xx` 家族且 `pwm1_mode` 可写，然后只写这一个属性。

## 目录内容

| 文件 | 说明 |
|---|---|
| `x99d3m4-fan-init.sh` | 开机把 `pwm1_mode` 置为 1（PWM）。幂等、写后回读校验、写日志 |
| `x99d3m4-fan-init.service` | systemd oneshot 服务（开机运行一次） |
| `x99-sysfan-curve.sh` | 可选：SYS_FAN 温度曲线（开环，无测速） |
| `x99-sysfan-curve.service` | 可选曲线服务 |
| `install-linux.sh` | 安装脚本 + 开机加载 nct6775 + 启用服务 |
| `uninstall-linux.sh` | 卸载 |

## 安装

前置条件：Linux 内核带 `nct6775` 驱动（主流发行版默认都有）；`root` 权限。

```bash
# 只做“开机把 SYS_FAN 置 PWM”（推荐，与 Windows 版职责一致）
sudo bash install-linux.sh

# 需要时再额外装 SYS_FAN 温度曲线（无测速，开环）
sudo bash install-linux.sh --with-curve
```

安装后验证：

```bash
systemctl status x99d3m4-fan-init.service
cat /var/log/x99d3m4-fan-init.log

# 找到 nct67xx 的 hwmon，并确认 pwm1_mode=1
for h in /sys/class/hwmon/hwmon*; do printf '%s %s\n' "$h" "$(cat $h/name 2>/dev/null)"; done
cat /sys/class/hwmon/hwmon*/pwm1_mode
```

- `pwm1_mode` 输出 `1` 表示已切到 PWM；`0` 表示仍是 DC。
- 若 `SYS_FAN` 没有测速线，`fan1_input` 恒为 0 属于正常，不影响调速。

## 谁负责占空比 / 温控曲线

本工具只切换“电气输出类型”，**不接管转速曲线**（和 Windows 版一致）。
占空比与温控请交给：

- **fancontrol**（lm-sensors，命令行）：适合有测速的风扇；
- **CoolerControl**（Qt/KDE 图形界面，最接近 Windows FanControl）：可在图形里给 `pwm1` 配曲线；
- 或本目录可选的 `x99-sysfan-curve.sh`（开环，适合无测速的 SYS_FAN）。

> 注意：`nct6775` 上游驱动只允许在 `pwm1` 上切 DC/PWM（`pwm2..pwm5` 写 DC 会返回
> `EINVAL`）。若你的风扇不在 `pwm1` 对应的针脚上，请参考驱动/主板实际接线另行处理。

## 卸载

```bash
sudo bash uninstall-linux.sh
```

会移除服务、脚本与 `modules-load` 配置；`SYS_FAN` 回到 BIOS 默认（DC）。驱动不受影响。

## 安全边界

- 只写 `pwm1_mode` 一个属性；不写占空比、不碰温度/其他通道。
- 幂等：已是 PWM 直接返回 0。
- 写后回读校验，失败返回非零并记录日志。
- 仅适用于已确认的 X99D3M4 v1.11 / NCT5532D 平台；不同主板即使同芯片也可能接三线 DC 风扇，请勿盲目套用。
