# 飞牛 NAS 折腾记（二）：风扇智能温控，告别「起飞」噪音

> 上一篇《把铁威马 NAS 改装成飞牛 NAS，这才是我想要的家庭存储》发布后，很多朋友私信问：「**风扇噪音大怎么办？**」今天这篇，专门聊聊如何让 fnOS 的风扇安静下来。

---

## 🎬 问题现场

改装完成后，fnOS 系统跑得很稳，但有一个细节让人抓狂：**风扇会莫名其妙「起飞」**。

- 平时待机温度 45-50°C，风扇却突然狂转到 2000+ RPM
- 晚上安静时能听到明显的风切声
- 重启后风扇全速狂转 10 秒以上才降下来
- `sensors` 看风扇转速：`fan1: 0 RPM, fan2: 0 RPM, fan3: 404 RPM` —— 只有 CPU 风扇在转，且没有任何智能调速逻辑

![问题现象：风扇满速运行却温度不高](images/01-fan-issue.png)
> *图 1：风扇满速运行但 CPU 温度仅 50°C 左右*

---

## 🔍 根因排查：为什么风扇「失控」？

登录 SSH，先看硬件监控：

```bash
sensors
```

```
it8772-isa-0a30
Adapter: ISA adapter
fan1:        0 RPM    (min =   12 RPM)  ALARM
fan2:        0 RPM    (min =   13 RPM)  ALARM
fan3:       404 RPM   (min =   42 RPM)
temp1:      +33.0°C   (high = -66.0°C)  ALARM  sensor = thermal diode
temp2:      +47.0°C   (high = +90.0°C)  sensor = thermal diode
temp3:     -128.0°C   (high = +127.0°C) ALARM
```

再看内核模块：

```bash
lsmod | grep it87
# 无输出 —— 模块根本没加载！
```

**核心原因有三个：**

| # | 问题 | 后果 |
|---|------|------|
| 1 | `it87` 内核模块未自动加载 | 系统无法识别 Super I/O 芯片，风扇控制寄存器不可用 |
| 2 | `/boot/board.json` 配置文件缺失 | fnOS 自带的 `pwm-fancontrol.service` 读不到配置，直接退出 |
| 3 | 硬件默认温控曲线极其激进 | 24°C 启动、32°C 中间、34°C 满速 —— 正常待机温度就已触发全速 |

![硬件默认温控曲线 vs 优化后曲线](images/02-temp-curve.png)
> *图 2：原厂默认曲线（红）vs 优化后曲线（绿）—— 启动温度提高 16°C，满速推迟 26°C*

---

## 🛠️ 解决方案：三步走

### Step 1：加载内核模块，让系统「看见」风扇控制器

```bash
# 立即加载
sudo modprobe it87

# 开机自动加载（写入 /etc/modules）
echo "it87" | sudo tee -a /etc/modules
```

加载后，`/sys/class/hwmon/` 下会多出 `hwmon6 (it8772)`，且出现 `pwm3`、`fan3_input` 等控制接口。

### Step 2：创建配置文件，定义「温柔」的温控曲线

fnOS 的风扇控制脚本 `/usr/trim/bin/pwm-fancontrol.sh` 读取 `/boot/board.json`，按 JSON 配置启动 `fancontrol` 守护进程。

创建 `/boot/board.json`：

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

**关键参数解读：**

| 参数 | 值 | 含义 |
|------|-----|------|
| `tsysfs` | `temp2_input` | **用 CPU 温度 (temp2, ~47-51°C) 做控制源**，而非主板温度 temp1 |
| `fsysfs` | `fan3_input` | 监控 CPU 风扇转速 |
| `start_speed` | `32` | 最小 PWM (32/255 ≈ 12%)，风扇刚转动的最低转速 |
| `start_temp` | `40` | **40°C 才启动风扇**（原 24°C） |
| `max_speed` | `255` | 最大 PWM (100%) |
| `temp_div` | `16` | 温度斜率，**转速随温度上升更平缓**（原 24） |

### Step 3：重启服务，让配置生效

```bash
sudo systemctl restart pwm-fancontrol.service
```

---

## ✅ 效果验证：安静了！

运行检查脚本（已放入 `/usr/local/bin/fan-status.sh`）：

```bash
/usr/local/bin/fan-status.sh
```

```
=== Fan Control Status ===
Module loaded: 2
HWMon devices:
  hwmon6: it8772

=== CPU Fan (PWM3/FAN3) ===
Enable mode: 2          # 硬件自动模式 ✓
Current PWM: 32         # 低速运行
Fan RPM: 211            # 安静！
Control temp (temp2): 51000 m°C  # CPU 51°C

=== Auto Config ===
Point1 (start): 40000 m°C
Point2: 50000 m°C
Point3 (max): 60000 m°C
Start PWM: 32
Slope: 16
Temp channel: 2         # 使用 CPU 温度
```

**对比数据：**

| 指标 | 优化前 | 优化后 | 改善 |
|------|--------|--------|------|
| 待机风扇转速 | ~2000 RPM | ~210 RPM | **降低 90%** |
| 待机噪音 | 明显风切声 | 几乎无声 | ✅ |
| 启动温度 | 24°C | 40°C | +16°C |
| 满速温度 | 34°C | 60°C | +26°C |
| 重启狂转时长 | 10+ 秒 | 2 秒内进入自动模式 | ✅ |

![优化后风扇状态](images/03-fan-status.png)
> *图 3：优化后 CPU 51°C 时风扇仅 211 RPM，PWM 32 (12%)*

---

## 🔧 进阶：如果 hwmon 编号变了怎么办？

重启后内核设备枚举顺序可能变化，`hwmon6` 可能变成 `hwmon5` 或 `hwmon7`。

**方案 A：用 udev 规则固定 symlink（推荐）**

创建 `/etc/udev/rules.d/99-fan-hwmon.rules`：

```udev
# 固定 it8772 为 hwmon-fan
SUBSYSTEM=="hwmon", ATTR{name}=="it8772", SYMLINK+="hwmon-fan"
```

然后配置里用 `/sys/class/hwmon/hwmon-fan/temp2_input`。

**方案 B：启动脚本动态查找**

在 `/usr/trim/bin/pwm-fancontrol.sh` 中加入查找逻辑，按 name 定位路径。

---

## 📦 一键部署脚本

把以上步骤打包成脚本，放在仓库 `fan-control/deploy.sh`：

```bash
#!/bin/bash
set -euo pipefail

# 1. 加载模块
modprobe it87
grep -q it87 /etc/modules || echo it87 >> /etc/modules

# 2. 写配置
cat > /boot/board.json <<'EOF'
{
  "fan": [{
    "name": "cpu_fan",
    "tsysfs": "/sys/class/hwmon/hwmon6/temp2_input",
    "fsysfs": "/sys/class/hwmon/hwmon6/fan3_input",
    "start_speed": 32,
    "start_temp": 40,
    "max_speed": 255,
    "temp_div": 16,
    "verbose": false
  }]
}
EOF

# 3. 重启服务
systemctl restart pwm-fancontrol.service

# 4. 验证
/usr/local/bin/fan-status.sh
```

---

## 💡 避坑指南

| 坑 | 症状 | 解决 |
|----|------|------|
| `board.json` 语法错误 | 服务启动成功但风扇不受控 | 用 `jq . /boot/board.json` 校验 JSON |
| `it87` 模块加载报错 | `modprobe: ERROR: could not insert 'it87'` | BIOS 里关闭 "Hardware Monitor" 或 "Fan Control by BIOS" |
| 双风扇机型 | 只有 fan3 转，fan1/2 报警 | `board.json` 里只配置接了风扇的 PWM 通道，未接的忽略 |
| 温度读数异常 | `temp3: -128°C` | 该通道无传感器，属正常现象，忽略即可 |

---

## 📂 代码仓库

完整配置、脚本、文档已开源：

> **GitHub: [zseagate/fnos-optimize](https://github.com/zseagate/fnos-optimize)**
> 
> 目录：`fan-control/`
> - `README.md` — 详细部署文档
> - `fan-status.sh` — 状态检查脚本
> - `deploy.sh` — 一键部署脚本

---

## 🎯 总结

| 动作 | 命令 |
|------|------|
| 加载模块 | `sudo modprobe it87 && echo it87 | sudo tee -a /etc/modules` |
| 写配置 | `sudo tee /boot/board.json < fan-control/board.json` |
| 重启服务 | `sudo systemctl restart pwm-fancontrol.service` |
| 查看状态 | `/usr/local/bin/fan-status.sh` |

**一句话：加载驱动、给配置、重启服务——风扇瞬间安静下来。**

---

## 📝 后记

折腾 NAS 的乐趣，不在于买多贵的硬件，而在于**把系统调教到「不存在感」**。

上一篇解决了「能用」，这篇解决了「好用」。下一篇，聊聊 **fnMovie 影视库自动化 + IPTV 直播源聚合**，把 NAS 真正变成家庭媒体中心。

---

> **关注公众号「xxx」，回复「fnOS」获取完整配置文件与一键脚本。**

---

## 🖼️ 配图清单（需自行替换）

| 文件名 | 说明 | 建议尺寸 |
|--------|------|----------|
| `images/01-fan-issue.png` | sensors 输出截图 + 风扇满速照片 | 1080×800 |
| `images/02-temp-curve.png` | 温控曲线对比图（Excel/绘图工具生成） | 1080×600 |
| `images/03-fan-status.png` | fan-status.sh 运行输出截图 | 1080×800 |
| `images/04-deploy.gif` | 部署过程录屏 GIF（可选） | 1080×600 |
| `images/cover.png` | 文章封面图 | 900×500 |

> ⚠️ **注意**：正文中的 `images/xxx.png` 为相对路径，发布到公众号时请上传图片并替换为微信 CDN 链接。