#!/bin/bash
# fnOS 风扇智能温控一键部署脚本
# 适用于：飞牛 NAS (fnOS) + ITE IT8772E Super I/O 主板
# 使用：sudo bash deploy.sh

set -euo pipefail

LOG() { echo -e "\033[1;32m[$(date '+%H:%M:%S')]\033[0m $*"; }
ERR() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; }

# 检查 root
[[ $EUID -eq 0 ]] || { ERR "请用 sudo 运行"; exit 1; }

LOG "=== fnOS 风扇智能温控部署开始 ==="

# 1. 加载 it87 模块
LOG "加载 it87 内核模块..."
modprobe it87 2>/dev/null || { ERR "modprobe it87 失败，请检查 BIOS 设置"; exit 1; }
grep -q "^it87$" /etc/modules || echo "it87" >> /etc/modules
LOG "it87 已加载并写入 /etc/modules"

# 2. 等待 hwmon 设备就绪
LOG "等待硬件监控设备就绪..."
for i in {1..10}; do
    if ls /sys/class/hwmon/hwmon*/name 2>/dev/null | xargs grep -l it8772 >/dev/null; then
        break
    fi
    sleep 1
done

# 3. 自动检测 hwmon 编号
HWMON_PATH=$(ls /sys/class/hwmon/hwmon*/name 2>/dev/null | xargs grep -l it8772 | head -1 | xargs dirname)
[[ -n "$HWMON_PATH" ]] || { ERR "未找到 it8772 设备"; exit 1; }
HWMON_NUM=$(basename "$HWMON_PATH" | sed 's/hwmon//')
LOG "检测到风扇控制器: $HWMON_PATH (hwmon$HWMON_NUM)"

# 4. 验证风扇通道（通常 PWM3/FAN3 是 CPU 风扇）
if [[ ! -f "$HWMON_PATH/pwm3" ]] || [[ ! -f "$HWMON_PATH/fan3_input" ]]; then
    ERR "未找到 PWM3/FAN3 通道，请检查硬件连接"
    exit 1
fi
LOG "确认使用 PWM3 (CPU 风扇)"

# 5. 生成 board.json
LOG "生成 /boot/board.json..."
cat > /boot/board.json <<EOF
{
  "fan": [
    {
      "name": "cpu_fan",
      "tsysfs": "/sys/class/hwmon/hwmon${HWMON_NUM}/temp2_input",
      "fsysfs": "/sys/class/hwmon/hwmon${HWMON_NUM}/fan3_input",
      "start_speed": 32,
      "start_temp": 40,
      "max_speed": 255,
      "temp_div": 16,
      "verbose": false
    }
  ]
}
EOF
LOG "board.json 写入完成"

# 6. 重启风扇控制服务
LOG "重启 pwm-fancontrol.service..."
systemctl restart pwm-fancontrol.service
sleep 2

# 7. 验证
LOG "=== 验证结果 ==="
if pgrep -f fancontrol >/dev/null; then
    LOG "✅ fancontrol 进程已运行 (PID: $(pgrep -f fancontrol))"
else
    ERR "❌ fancontrol 进程未运行"
fi

if [[ -f "$HWMON_PATH/pwm3_enable" ]]; then
    MODE=$(cat "$HWMON_PATH/pwm3_enable")
    PWM=$(cat "$HWMON_PATH/pwm3")
    RPM=$(cat "$HWMON_PATH/fan3_input")
    TEMP=$(cat "$HWMON_PATH/temp2_input")
    LOG "风扇模式: $MODE (2=自动)"
    LOG "当前 PWM: $PWM / 255"
    LOG "风扇转速: $RPM RPM"
    LOG "控制温度: $((TEMP/1000))°C"
fi

LOG "=== 部署完成 ==="
echo
echo "后续管理："
echo "  查看状态: /usr/local/bin/fan-status.sh"
echo "  修改配置: 编辑 /boot/board.json 后执行 systemctl restart pwm-fancontrol.service"
echo "  查看日志: journalctl -u pwm-fancontrol.service -f"