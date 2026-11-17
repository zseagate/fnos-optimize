# fnOS 深度定制与优化

专门用于**飞牛OS（fnOS）深度定制 / 优化**的仓库。后期会持续把对 fnOS 的定制、
优化、排查、自动化脚本沉淀到这里，按模块组织。

> 本仓库只放代码 / 配置 / 文档，不放任何真实凭据、密码、密钥。
> 部署时通过环境变量或本机临时文件（如 `/tmp/opencode/nas_pass`）读取敏感信息。

## 结构

```
fnos-optimize/
├── README.md                 # 本文件
├── AGENTS.md                 # 仓库规则
├── fnmovie/                  # fnMovie（飞牛影视）IPTV 优化模块
│   ├── README.md             # 模块说明与架构
│   ├── deploy.sh             # NAS 侧安装脚本（root）
│   ├── deploy_from_mac.sh    # Mac 侧一键同步+部署
│   ├── bin/                  # 运行脚本（同步 / 本地 HLS 网关 / 启停）
│   ├── systemd/              # systemd 单元与定时器
│   └── srv/                  # 播放列表（chinese.m3u8 / gala.m3u8）
└── docs/                     # 更详细的排查/架构文档
```

## 模块

- **fnmovie/** —— 飞牛影视电视直播优化（2026-11 首版）。核心：直接写库绕过
  不可靠的 IPTV 导入、本地 HLS 网关解决 master 相对路径 / 国外 CDN 不可达、
  每日自动探活剔除失效频道。详见 `fnmovie/README.md`。
- **boxadb/** —— 盒子助手网页版（Docker 版，`wukongdaily/boxadb`），面向电视/
  盒子的网页 ADB 助手，NAS 常驻。详见 `boxadb/README.md`。

## 约定

- 每新增一个优化模块，放一个独立子目录，内含自己的 `README.md` 说明改动与
  回滚方式，以及 `deploy.sh` / 回滚脚本。
- 所有对 NAS 的改动尽量通过 systemd 单元 + 脚本固化，确保重启/升级后仍生效。
- 不把 NAS 密码、token 等写入任何会提交的文件。
