# 盒子助手网页版 BoxADB（Docker 版）

来自 [wukongdaily/boxadb](https://github.com/wukongdaily/boxadb)（MIT）——一个
轻量网页版 ADB 助手，专为电视盒子 / Android TV 设计：一个网页连上局域网里的
盒子，装 APK / 终端 / 遥控器 / 截图 / 重启。

本仓库保存**在飞牛 fnOS 上以 Docker 方式部署**的配置。

## 部署（已在 NAS 完成）

```bash
docker run -d --name boxadb --restart unless-stopped \
  --network host \
  -e BRIDGE_HOST=0.0.0.0 \
  -e BRIDGE_PORT=8765 \
  -e BRIDGE_HTTPS_PORT=8766 \
  -e BRIDGE_PRIVATE_ONLY=1 \
  -e BRIDGE_STATE_DIR=/data \
  -e BRIDGE_TLS_HOSTS=192.168.10.100 \
  -v boxadb-data:/data \
  wukongdaily/boxadb:latest
```

要点：

- **必须 host 网络**：桥接的 SNAT 会让盒子把 adb 授权记到 docker0 虚拟 IP，而
  tcpip 5555 同一时刻只容一个来源，会忽好忽坏的 offline/未授权。host 网络下
  盒子看到的是真实局域网 IP。
- **`BRIDGE_PRIVATE_ONLY=1`**：只允许隧道打到私网地址（防被当内网代理）。
- **`BRIDGE_TLS_HOSTS`**：填 NAS 局域网 IP，证书自签覆盖该地址。
- **`-v boxadb-data:/data`**：证书落盘，重启不换证书，不必反复点「继续访问」。
- **`--restart unless-stopped`**：NAS 重启后自动拉起。

## 使用

- 地址：`https://192.168.10.100:8766/`（第一次提示“连接不是私密连接”→ 高级 →
  继续访问，仅一次）。
- `http://192.168.10.100:8765/` 会自动跳转到上面的加密地址（浏览器只在加密页面
  开放“生成连接盒子密钥”的能力，所以必须用 https 打开）。
- 填盒子 IP（端口 5555 自动补）→「连接设备」→ 装 APK / 终端 / 遥控 / 截图 / 重启。

> ⚠️ **boxadb 固定使用 ADB 5555 端口**（前端输入框只填 IP）。盒子 adbd 若在其它
> 端口（如本机创维 E9000V22C 原为 60001），需先切到 5555：
> `adb connect <box>:60001 && adb -s <box>:60001 tcpip 5555`。

### 本机盒子（已切到 5555）

- **创维 E9000V22C**：`192.168.10.165:5555`（原 60001，已 `tcpip 5555`）。
- 若提示“设备未授权”，到盒子屏幕上允许调试授权（RSA 指纹弹窗）。

## 运维

- 状态：`docker ps --filter name=boxadb`；日志：`docker logs -f boxadb`
- 重启：`docker restart boxadb`；停止：`docker stop boxadb && docker rm boxadb`
- 重新部署：`bash deploy.sh`（NAS root）

> ⚠️ 服务本身无登录密码，且默认只允许连接局域网设备。**不要把 8765/8766 开放到
> 公网**，只在家庭网络用。

## 更新

```bash
docker pull wukongdaily/boxadb:latest
docker rm -f boxadb && bash deploy.sh
```

## 其它形态

- 电脑本机桥：`https://wukongdaily.github.io/boxadb/` + 桥接程序
  `https://github.com/wukongdaily/boxadb/releases`
- 飞牛 fnOS 原生版（fpk 包，桌面图标）：`https://github.com/wukongdaily/boxadb-fnos`
