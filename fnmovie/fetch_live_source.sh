#!/bin/bash
# Mac 侧：从 zseagate/iptv-app-backup 私有仓库拉取电视直播源，写入 srv/live.m3u8。
# 需要本机已 gh 登录（zseagate）。
# 用法: bash fetch_live_source.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="zseagate/iptv-app-backup"
PATH_IN_REPO="playlist/merged.m3u"

echo ">> 从 $REPO 拉取 $PATH_IN_REPO"
gh api "repos/$REPO/contents/$PATH_IN_REPO" --jq .content \
  | base64 -d > "$HERE/srv/live.m3u8"

N=$(grep -c '^#EXTINF' "$HERE/srv/live.m3u8")
echo ">> 已写入 srv/live.m3u8，频道 $N 条"
echo ">> 若确认无误，提交并运行 bash deploy_from_mac.sh 部署到 NAS"
