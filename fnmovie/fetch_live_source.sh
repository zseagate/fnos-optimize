#!/bin/bash
# Mac 侧：从 zseagate/hypnotix（公开仓库）拉取电视直播源 playlists/，合并为 srv/live.m3u8。
# 用法:
#   bash fetch_live_source.sh                 # 克隆 hypnotix 后合并
#   bash fetch_live_source.sh /path/to/hypnotix   # 用已有检出
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
HYP="${1:-}"

if [ -z "$HYP" ]; then
    HYP="$(mktemp -d)/hypnotix"
    echo ">> 克隆 zseagate/hypnotix -> $HYP"
    git clone --depth 1 https://github.com/zseagate/hypnotix "$HYP" >/dev/null 2>&1
fi

echo ">> 合并 hypnotix playlists/ -> srv/live.m3u8"
python3 "$HERE/merge_live.py" --src "$HYP/playlists" --out "$HERE/srv/live.m3u8"

N=$(grep -c '^#EXTINF' "$HERE/srv/live.m3u8")
echo ">> 已写入 srv/live.m3u8，频道 $N 条"
echo ">> 若确认无误，提交并运行 bash deploy_from_mac.sh 部署到 NAS"
