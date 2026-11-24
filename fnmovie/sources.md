# fnMovie 节目源清单

本模块维护的电视直播来源。新增/替换源时更新此表，并在 `bin/fnmovie_sync.py`
里对应增加读取与导入逻辑。

| 用途 | 源地址 | 说明 |
|---|---|---|
| 电视直播 | `zseagate/hypnotix` 公开仓库 `playlists/iptvorg{cn,zh,hk,tw,movies,sports}.m3u`（2026-11-24，**合并 1487 频道**） | 由 `merge_live.py` 合并去重、去掉 `tvg-*` 元数据、group-title 归一化为电影/体育/新闻/音乐/少儿/纪录/央视/卫视/综合。**公开仓库，NAS 可直连**：Mac 侧 `fetch_live_source.sh` 合并 → 存为 `srv/live.m3u8` → `deploy_from_mac.sh` 推送到 NAS `/opt/fnmovie-iptv/srv/live.m3u8` → 同步脚本读本地文件。探活后一般保留 700~800 条可播 |
| 综合直播 · BBC | `https://vs-hls-push-ww-live.akamaized.net/x=4/i=urn:bbc:pips:service:bbc_news_channel_hd/t=3840/v=pv14/b=5070016/main.m3u8` | akamaized 固定 4K 媒体播单（直连）；fastly 自适应整机 403 已剔除 |
| 综合直播 · CNN | CloudFront master → 本地拉平 `http://192.168.10.100:18080/cnn.m3u8` | NAS 网关把 master 拉平成单一清晰度播单并代理分片；master 相对路径 fnMovie 播不动 |
| 春节联欢晚会 | 备份库 `/root/fnmovie-backup/trimmedia.db.20261101_220930` | 1987—2025 各年春晚 22 条（kwimgs/百度/24playback 等），探活保留可播 |

## 说明

- **电视直播源更新流程**（hypnotix 公开仓库）：Mac 侧
  `bash fnmovie/fetch_live_source.sh`（克隆 hypnotix + `merge_live.py` 合并）
  → 提交 `srv/live.m3u8` → `deploy_from_mac.sh`（推到 NAS 并跑同步）。每日定时只读
  NAS 本地 `live.m3u8`，不会自动拉上游。
- **探活策略**：40 并发 / 8s 超时 / `Range: bytes=0-2047`，只保留可播，剔除
  404 / 死链 / 403。每日 04:17 全量重探。
- **去掉台标元数据**（`tvg-logo/tvg-id/...`）：避免 fnMovie 逐台下载维基台标
  403 重试风暴。
- **CNN / master 播单**：上游 master 用相对路径，fnMovie 解析失败，必须经本地
  网关拉平（`fnmovie_iptv_web.py`）。
- **时效 token**：部分国内源（如 CCTV 的 `auth_key=`）带时效 token，探活可能通过
  但稍后失效；每日同步会按当日探活刷新。
- **综合直播 BBC/CNN**：同步回仓库 `srv/chinese.m3u8`（与 NAS 一致），
  上表为准确源地址。
