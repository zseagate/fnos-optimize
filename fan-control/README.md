# 飞牛 NAS (fnOS) 风扇控制优化

## 问题
风扇偶尔会狂转（全速运行），噪音大，且缺乏智能温控。

## 原因分析
1. **内核模块未加载**：主板使用 ITE IT8772E Super I/O 芯片控制风扇，但 `it87` 内核模块未自动加载
2. **配置文件缺失**：fnOS 的风扇控制服务 (`pwm-fancontrol.service`) 依赖 `/boot/board.json` 配置文件，但该文件不存在
3. **默认温控曲线过激进**：硬件默认在 24°C 启动、34°C 满速，导致正常温度下风扇频繁全速运行

## 解决方案

### 1. 加载 it87 内核模块
```bash
# 立即加载
sudo modprobe it87

# 开机自动加载
echo "it87" | sudo tee -a /etc/modules
```

### 2. 创建风扇配置文件 `/boot/board.json`
```json
{
  "fan": [
    {
      "name": "cpu_fan",
      "tsysfs": "/sys/class/hwmon/hwmon6/temp2_input",
      "fsysfs": "/sys/class/hwmon/hwmon6/fan3_input",
      "start_speed": 32,
      "start_temp": 40,
      "max_speed": 255,
      "temp_div": 16,
      "verbose": false
    }
  ]
}
```

**配置说明**：
- `tsysfs`: 使用 temp2 (CPU 温度，约 47-51°C) 作为控制温度源
- `fsysfs`: 监控 fan3 转速
- `start_speed`: 32 (约 12% PWM，最低转速)
- `start_temp`: 40°C 启动风扇
- `max_speed`: 255 (100% PWM)
- `temp_div`: 16 (温度斜率，控制转速随温度上升的快慢)

### 3. 重启风扇控制服务
```bash
sudo systemctl restart pwm-fancontrol.service
```

## 温控曲线对比

| 阶段 | 原默认值 | 优化后 |
|------|----------|--------|
| 启动温度 | 24°C | 40°C |
| 中间温度 | 32°C | 50°C |
| 满速温度 | 34°C | 60°C |
| 最小 PWM | 48 | 32 |
| 斜率 | 24 | 16 |

## 效果验证

运行检查脚本：
```bash
/usr/local/bin/fan-status.sh
```

正常输出示例：
```
=== CPU Fan (PWM3/FAN3) ===
Enable mode: 2          # 自动模式
Current PWM: 32         # 当前 PWM 值 (32/255 ≈ 12%)
Fan RPM: 211            # 当前转速
Control temp (temp2): 51000 m°C  # CPU 温度 51°C

=== Auto Config ===
Point1 (start): 40000 m°C
Point2: 50000 m°C
Point3 (max): 60000 m°C
Start PWM: 32
Slope: 16
Temp channel: 2         # 使用 temp2 (CPU温度)
```

## 重启后自动生效

以下配置已持久化，重启后自动生效：
1. `/etc/modules` 包含 `it87` 模块
2. `/boot/board.json` 存在风扇配置
3. `pwm-fancontrol.service` 已启用 (`systemctl enable pwm-fancontrol.service`)

## 手动调整风扇曲线

如需调整，修改 `/boot/board.json` 后重启服务：
```bash
sudo systemctl restart pwm-fancontrol.service
```

或直接运行配置脚本：
```bash
sudo /usr/trim/bin/pwm-fancontrol.sh
```

## 故障排查

### 风扇不转 / 报警
检查风扇是否物理连接：
```bash
sensors | grep fan
# fan1/fan2 为 0 RPM 通常表示未接风扇，fan3 为 CPU 风扇
```

### 配置不生效
1. 确认 `it87` 模块已加载：`lsmod | grep it87`
2. 确认 `/boot/board.json` 语法正确：`jq . /boot/board.json`
3. 查看服务日志：`journalctl -u pwm-fancontrol.service -n 50`

### hwmon 编号变化
重启后 `hwmon6` 可能变为其他编号。配置使用 sysfs 路径，需根据实际情况调整 `tsysfs` 和 `fsysfs` 路径，或使用 udev 规则固定编号。

## 相关文件
- `/usr/trim/bin/pwm-fancontrol.sh` - fnOS 风扇控制脚本
- `/etc/systemd/system/pwm-fancontrol.service` - systemd 服务
- `/boot/board.json` - 风扇配置 (需手动创建)
- `/etc/modules` - 内核模块自动加载列表
- `/usr/local/bin/fan-status.sh` - 状态检查脚本 (本优化新增)