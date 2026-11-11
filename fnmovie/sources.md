# fnMovie 节目源清单

本模块维护的电视直播来源。新增/替换源时更新此表，并在 `bin/fnmovie_sync.py`
里对应增加读取与导入逻辑。

| 用途 | 源地址 | 说明 |
|---|---|---|
| 电视直播 | `https://cdn.jsdelivr.net/gh/zilong7728/Collect-IPTV@main/best_sorted.m3u` | 587 条（按 URL 去重 557），央视/卫视/各省/电影/体育/港澳台/纪录/少儿/音乐/新闻/其他 分组齐全；探活后保留约 525 |
| 综合直播 · BBC | `https://vs-hls-push-ww-live.akamaized.net/x=4/i=urn:bbc:pips:service:bbc_news_channel_hd/t=3840/v=pv14/b=5070016/main.m3u8` | akamaized 固定 4K 媒体播单（直连）；fastly 自适应整机 403 已剔除 |
| 综合直播 · CNN | CloudFront master → 本地拉平 `http://192.168.10.100:18080/cnn.m3u8` | NAS 网关把 master 拉平成单一清晰度播单并代理分片；master 相对路径 fnMovie 播不动 |
| 春节联欢晚会 | 备份库 `/root/fnmovie-backup/trimmedia.db.20261101_220930` | 1987—2025 各年春晚 22 条（kwimgs/百度/24playback 等），探活保留可播 |

## 说明

- **探活策略**：40 并发 / 8s 超时 / `Range: bytes=0-2047`，只保留可播，剔除
  404 / 死链 / 403。每日 04:20 全量重探。
- **去掉台标元数据**（`tvg-logo/tvg-id/...`）：避免 fnMovie 逐台下载维基台标
  403 重试风暴。
- **CNN / master 播单**：上游 master 用相对路径，fnMovie 解析失败，必须经本地
  网关拉平（`fnmovie_iptv_web.py`）。
- **时效 token**：部分国内源（如 CCTV 的 `auth_key=`）带时效 token，探活可能通过
  但稍后失效；每日同步会按当日探活刷新。
