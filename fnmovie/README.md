# fnMovie（飞牛影视）IPTV 优化模块

在飞牛OS（fnOS）的 fnMovie 影视应用里维护电视直播媒体库，并解决两个真实痛点：

1. **fnMovie 自带的 IPTV 导入/刷新不可靠** —— 直接按它的数据库导入格式写库，
   关掉它的自动刷新（`iptv_refresh_enabled=0`），避免被上游覆盖。
2. **部分 HLS 源在 fnMovie 里播不了** —— 上游 master 播单用相对路径
   （`../../../manifest/...`），fnMovie 解析失败；且某些 CDN（Turner）从国内
   直连会被网络重置。用**本地 HLS 网关**把 master 拉平成单一媒体播单并代理分片。

## 目标态（本模块维护的媒体库）

| 媒体库 | 频道 | 分类(Genre) |
|---|---|---|
| 综合直播 | BBC News（akamaized 直连）+ CNN International（本地代理） | 32（新闻） |
| 春节联欢晚会 | 1987—2025 各年春晚，探活保留可播 | 106（其他/默认） |
| 电视直播 | `zseagate/hypnotix` 公开仓库 `playlists/iptvorg*.m3u` 合并（1487 条，电影/体育/央视/卫视/新闻/综合/纪录/少儿/音乐，URL 无重复） | 按分组映射（新闻32/体育101/电影16/少儿31/纪录6/音乐12/综合105/央视/卫视105） |

其余历史遗留库（电影频道 / 体育直播 / 国际频道）一律删除。

电视直播源：`zseagate/hypnotix` 公开仓库 `playlists/`（`merge_live.py` 合并去重、
去 `tvg-*` 元数据、归一化分组 → `srv/live.m3u8` → deploy 推 NAS → 同步读本地文件）

> 完整来源清单见 `sources.md`。

## 架构

```
客户端(fnMovie/直连) ──┬─ BBC: https://vs-hls-push-ww-live.akamaized.net/.../main.m3u8 (直连)
                       └─ CNN: http://192.168.10.100:18080/cnn.m3u8  ← 本地网关
                                      │ 拉平 master→媒体播单，分片改本地
                                      ▼
                              /cnn/seg?u=... ──反代──> CloudFront 分片
```

- **`bin/fnmovie_iptv_web.py`** —— 本地 HTTP 网关（`0.0.0.0:18080`）：
  - 静态服务 `srv/` 播放列表（加 CORS）；
  - `/cnn.m3u8`：拉平 CloudFront master 为单一清晰度媒体播单，分片改写到本地
    `/cnn/seg?u=`（**播单缓存仅 1.5s**，直播滑动窗口必须紧跟上游，否则客户端
    拿到滚出窗口的分片会周期性卡顿）；
  - `/cnn/seg`：流式反向代理分片 + 60s 短缓存。
- **`bin/fnmovie_sync.py`** —— 唯一同步入口：探活（40 并发/8s 超时/Range 0-2047）→
  只保留可播 → 写 `srv/*.m3u8` → 停影视 → 按 fnMovie 导入格式写库
  （item/item_media/item_ancestor/item_tag/item_user）→ 启影视。幂等可重复执行。
  - 维护三个库：综合直播 / 春节联欢晚会 / 电视直播（Collect-IPTV）。
  - 电视直播按分组 `group-title` 映射到 fnMovie 分类，保留各分组；URL 去重。
  - 探活结果同时应用于 BBC/CNN：**fastly 主机整体 403（国内不可达）会被自动剔除**，
    不会留下“手动切换无法播放”的死线路。
  - CNN 主媒体固定改写为本地代理地址。
- **`bin/sync_run.sh`** —— `appcenter-cli stop trim.media` → `fnmovie_sync.py` →
  `restart_fnmovie.sh`；任何失败都保证影视最终被拉起。
- **`bin/restart_fnmovie.sh`** —— 用 `appcenter-cli stop/start trim.media` 走影视
  App Center 正规启停（会更新 pid 文件、状态置 `running`），同步后影视**无需手动
  点开启**；仅当 `appcenter-cli start` 失败才回退 `setsid nohup ./trim-media ...`
  并等待 8005。

## 关键实现点

- **SSRF 绕过**：fnMovie 会拦截内网 URL。用回环假公网 IP `1.1.1.246/32` 绑到
  NAS `lo`（`fnmovie-iptv-ip.service`），播放列表用
  `http://1.1.1.246:18080/xxx.m3u8` 写库，仅 NAS 本机可达、客户端不可达。
  客户端通过 `media_server.direct_link_enable=1, direct_link_allowed_level=1`
  直连 `http://192.168.10.100:18080/...`。
- **播放列表去掉 tvg-logo/tvg-id 等元数据**：否则 fnMovie 会逐台下载维基台标
  （403 重试风暴，导入卡几小时）。
- **`item_ancestor` 无主键**：同一频道多条媒体时必须“先删后插”，否则重复插入。
- **BBC 媒体顺序**：fastly 自适应与 akamaized 4K 两条线路；fastly 因 403 被探活
  剔除，当前实际只有 akamaized 一条可播。排序写入 `item_media.sort_num`，每日同步保留。
- **每日定时**：`fnmovie-iptv-sync.timer`（04:17:00 + 随机 600s，Persistent）。

## NAS 路径

- 脚本：`/opt/fnmovie-iptv/bin/`
- 播放列表：`/opt/fnmovie-iptv/srv/`
- 日志：`/opt/fnmovie-iptv/logs/sync.log`
- fnMovie 库：`/usr/local/apps/@appdata/trim.media/database/trimmedia.db`
- 备份：`/root/fnmovie-backup/`

## 部署

在 Mac 侧一键同步并部署（密码从 `/tmp/opencode/nas_pass` 读，不落仓库）：

```bash
bash deploy_from_mac.sh
```

或手动：`scp -r bin systemd srv deploy.sh zxj@NAS:/tmp/` 后，在 NAS 上
`sudo bash deploy.sh /tmp/...`。

## 手动运维

- 手动跑一次同步（会停影视再启）：`sudo bash /opt/fnmovie-iptv/bin/sync_run.sh`
- 看同步日志：`tail -f /opt/fnmovie-iptv/logs/sync.log`
- 重启网关：`sudo systemctl restart fnmovie-iptv-web.service`

## 关键操作要点（踩坑记录）

- **影视停/启必须走 App Center**：`appcenter-cli stop/start trim.media`。App Center
  以 pid 文件（`/usr/local/apps/@appdata/trim.media/trim.media.pid`）+ 状态为准。
  若用 `pkill` + `setsid nohup ./trim-media ...` 自己拉起，pid 文件不更新、没有
  Starting 记录 → 影视显示"未启动"，**必须手动点开启**才可用。这正是 `restart_fnmovie.sh`
  改用 `appcenter-cli` 的原因（见 git 记录 2026-11-24）。
  - `appcenter-cli start trim.media` 会阻塞数秒并打印 `starting...`，正常结束即
    `status=running`；`appcenter-cli list` 可看所有应用状态。
- **改库前先备份**：`cp /usr/local/apps/@appdata/trim.media/database/trimmedia.db
  /root/fnmovie-backup/trimmedia.db.$(date +%Y%m%d_%H%M%S)`。回滚 = 停影视 → 还原 db
  → `restart_fnmovie.sh`。
- **播放列表规范化**（写 `srv/*.m3u8` 时）：去 `tvg-logo/tvg-id/tvg-name/tvg-country`
  元数据（否则 fnMovie 逐台下台标触发 403 重试风暴，导入卡几小时）；按 URL 去重；
  `group-title` 归一化为已知中文分组（电影/体育/新闻/音乐/少儿/纪录/央视/卫视/综合），
  与 `fnmovie_sync.py` 的 `GROUP_GENRE` 对应。
- **探活策略**：40 并发 / 8s 超时 / `Range: bytes=0-2047`，只保留可播，剔除 404/死链/403。
  每日 04:17 全量重探，结果不缓存。源会波动（电影 568/547、电视直播 640→797 等）。
- **源更新流程**（电视直播源现已来自 hypnotix 公开仓库）：Mac 侧
  `bash fnmovie/fetch_live_source.sh`（克隆 hypnotix + `merge_live.py` 合并）
  → 提交 `srv/live.m3u8` → `deploy_from_mac.sh` 推 NAS。每日定时只读 NAS 本地
  `live.m3u8`，不自动拉上游。

## 维护记录

- 2026-11-24：电视直播源由 `zseagate/iptv-app-backup`（私有）改为
  `zseagate/hypnotix`（公开）`playlists/iptvorg{cn,zh,hk,tw,movies,sports}.m3u`
  合并（1487 条，探活保留 797）；`restart_fnmovie.sh`/`sync_run.sh` 改用
  `appcenter-cli stop/start`，同步后影视无需手动开启。改动前备份：
  `/root/fnmovie-backup/trimmedia.db.pre_hypnotix_20261124_105711`。
