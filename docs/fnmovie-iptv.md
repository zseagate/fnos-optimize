# fnMovie IPTV 优化 —— 技术细节与决策记录

记录 2026-11 首版 fnMovie IPTV 优化的技术背景、坑与结论，供后续维护参考。

## 背景

fnOS 的影视应用 fnMovie（`trim.media` / `trim-media`）支持 IPTV 直播源，但直接用它
自带的“导入/自动刷新”不可靠，且对某些 HLS 源播放失败。本模块目标是维护稳定的
电视直播库：最终只保留「综合直播(BBC/CNN) + 春节联欢晚会」两个库，每日自动探活、
剔除失效频道。

## 关键坑与结论

### 1. fnMovie 的 IPTV 自动刷新不可靠
- `iptv-active-refresh-check` 只在客户端请求时触发，命令行无法可靠触发。
- **方案**：所有频道**直接按 fnMovie 导入格式写库**
  （`item` / `item_media` / `item_ancestor` / `item_tag` / `item_user`），
  库级 `iptv_refresh_enabled=0` 防止被上游覆盖。

### 2. fnMovie 拦截内网 URL（SSRF）
- 对 `http://192.168.x.x` 这类内网地址，fnMovie 会拦截。
- **方案**：回环假公网 IP `1.1.1.246/32` 绑到 NAS `lo`（`fnmovie-iptv-ip.service`），
  播放列表以 `http://1.1.1.246:18080/xxx.m3u8` 写库（仅 NAS 本机可达）。
- 客户端访问走 `media_server.direct_link_enable=1, direct_link_allowed_level=1`
  直连 `http://192.168.10.100:18080/...`（LAN 地址，绕过 fnMovie 代理）。

### 3. 台标元数据导致 403 重试风暴
- 播放列表里保留 `tvg-logo/tvg-id/tvg-name/tvg-country` 时，fnMovie 会逐台下载
  维基台标 → 403 重试 → 导入卡几小时。
- **方案**：重建 EXTINF 只保留时长、`group-title`、频道名，去掉台标相关属性。

### 4. master 播单相对路径解析失败（CNN）
- CNN 上游 CloudFront 是 **master 播单**，变体用 `../../../manifest/...` 相对路径，
  客户端 / fnMovie 解析失败 → 播不了。
- **方案**：本地 HLS 网关 `fnmovie_iptv_web.py` 把 master **拉平成单一清晰度媒体播单**，
  分片统一改写到本地 `/cnn/seg?u=`，由 NAS 反代分片（带 CORS）。

### 5. 直播播单必须高频刷新
- 直播 HLS 播单是滑动窗口（约 18s）。网关最初缓存 300s，客户端拿到旧播单，
  引用的分片已滚出上游窗口 → **每 6s 卡一次**。
- **方案**：播单缓存降到 **1.5s**；分片改为**流式转发** + 60s 短缓存。
  实测 MEDIA-SEQUENCE 正常推进，卡顿消失。

### 6. `item_ancestor` 无主键
- `item_ancestor` 表**没有主键 / 唯一索引**，`insert or replace` 不会去重。
- 同一频道多条媒体（如 BBC 两条线路）重复导入会**重复插入**祖先行 → 频道数虚高。
- **方案**：导入频道时对 `item_ancestor` **先删后插**；`item_media.sort_num`
  按线路位置写入，保证默认线路（第一条）稳定。

### 7. 国内网络对部分 CDN 的连通性
- **Turner**（本地 hypnotix 用的 `turnerlive.warnermediacdn.com`）：NAS 直连
  **SSL 握手失败**（国内网络重置），不可用。
- **fastly**（BBC `vs-hls-push-uk.live.fastly.md.bbci.co.uk`）：NAS 直连**整机 403**
  （无 UA / Referer / Origin 均 403）→ 不可用。
- **akamaized**（BBC `vs-hls-push-ww-live.akamaized.net`）：200，媒体播单，可用。
- **结论**：BBC 当前只有 akamaized 4K 一条可播线路；fastly 被探活自动剔除，
  避免“手动切换无法播放”。CNN 用 CloudFront master + 本地拉平代理。

### 8. 探活
- 40 并发、8s 超时、`Range: bytes=0-2047`；保留可播，剔除 404 / 死链 / 403。
- 探活结果应用于春晚 + BBC/CNN 媒体，**只保留探活通过**的。
- 源会波动（电影两次 568/547），每次同步全量探活，不缓存。

## 数据库要点

- fnMovie 库：`/usr/local/apps/@appdata/trim.media/database/trimmedia.db`（WAL）。
- `item_media` 绑定数：`insert` 语句 16 列对应 7 个占位符（guid/item_guid/dir/path/
  file_hash/create_time/update_time），多传参数会 `Incorrect number of bindings`。
- 进程：停/启走 `appcenter-cli stop/start trim.media`（会更新 pid 文件、状态置
  `running`，同步后影视无需手动点开启）；仅 `appcenter-cli start` 失败才回退
  `setsid nohup ./trim-media ...`，重启用 `restart_fnmovie.sh`。
- `media_server.direct_link_enable=1, direct_link_allowed_level=1`（所有用户直连）。

## 定时任务

- `fnmovie-iptv-sync.timer`：`OnCalendar=*-*-* 04:17:00` + `RandomizedDelaySec=600`
  + `Persistent=true`。触发 `fnmovie-iptv-sync.service` → `sync_run.sh`
  （停影视 → 探活/写列表/写库 → 启影视）。
