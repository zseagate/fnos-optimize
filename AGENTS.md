# fnOS 优化仓库规则

## 安全与脱敏（必守）

- 本仓库**绝不提交**任何真实密码、密钥、令牌、内网凭据。
  - 部署类脚本通过环境变量或本机临时文件读取敏感信息，例如
    `NAS_PASS_FILE=/tmp/opencode/nas_pass`、`NAS_HOST`、`NAS_USER`。
  - 示例 / 占位符一律用 `<your_password>`、`<your_token>`。
- 不要将 NAS 的 root/zxj 密码写入任何文件。

## 内容与结构

- 每个优化模块一个独立子目录（如 `fnmovie/`），包含：
  - `README.md`：改动内容、架构、部署方式、回滚方式；
  - 实际脚本 / 配置；
  - `deploy.sh`（NAS 侧安装）+ `deploy_from_mac.sh`（Mac 侧同步部署，可选）。
- 模块之间互相独立，不复用跨模块内部变量，避免耦合。
- 对 NAS 的改动优先用 systemd 单元 + 脚本固化，保证重启/升级后仍生效。

## 命名与风格

- 文件、脚本、单元名使用小写 `-` 或 `_` 分隔（如 `fnmovie-iptv-sync.timer`、
  `fnmovie_sync.py`）。
- Python 脚本：`python3`，`from __future__ import annotations`，类型标注，
  `def log()` 统一带时间戳日志，错误时清晰报错并保证服务被拉起。
- Shell 脚本：`set -euo pipefail`（或 `set -u`，若预期有非零但需继续），关键
  步骤带 `echo`/`log` 说明。

## 运维

- 改动 NAS 前先确认服务状态，改完验证（`systemctl is-active`、`ss -ltn`、
  实际请求播放列表等）。
- 涉及停影视的操作务必保证**最终重启影视**（哪怕失败也要拉起）。
- 不要提交构建产物 / 日志 / 临时文件（见 `.gitignore`）。

## 关键约定（fnMovie 影视模块）

- **影视（trim.media）停/启必须走 App Center**：
  `appcenter-cli stop/start trim.media`。App Center 以 pid 文件
  （`/usr/local/apps/@appdata/trim.media/trim.media.pid`）+ 状态为准；用 `pkill` +
  `setsid nohup ./trim-media ...` 自己拉起会导致影视显示"未启动"、需手动点开启。
  `restart_fnmovie.sh` 已按此约定实现。
- **改影视库前先备份**：
  `cp /usr/local/apps/@appdata/trim.media/database/trimmedia.db /root/fnmovie-backup/trimmedia.db.<ts>`。
- **播放列表约定**：写 `srv/*.m3u8` 时去 `tvg-logo/tvg-id/...` 元数据（否则 fnMovie
  逐台下台标 403 重试风暴）、按 URL 去重、`group-title` 归一化为已知中文分组
  （与 `fnmovie_sync.py` 的 `GROUP_GENRE` 对应）。
- **探活约定**：40 并发 / 8s 超时 / `Range: bytes=0-2047`，只保留可播，剔除 404/死链/403。
- **电视直播源**：来自 `zseagate/hypnotix`（公开）`playlists/iptvorg*.m3u`，由
  `fnmovie/merge_live.py` 合并为 `srv/live.m3u8`；Mac 侧 `fetch_live_source.sh` 一键生成。
