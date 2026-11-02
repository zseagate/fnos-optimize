#!/bin/bash
# 在 NAS 上以 root 运行：安装/更新 fnMovie IPTV 优化模块。
# 用法: bash deploy.sh /path/to/source_dir   # source 含 bin/ systemd/ srv/
set -euo pipefail
SRC="${1:?用法: deploy.sh <源目录（含 bin/ systemd/ srv/）>}"
DEST=/opt/fnmovie-iptv

mkdir -p "$DEST/bin" "$DEST/srv" "$DEST/logs"

# 脚本
cp -f "$SRC/bin/"*.py "$SRC/bin/"*.sh "$DEST/bin/"
chmod 755 "$DEST/bin/"*.py "$DEST/bin/"*.sh

# 播放列表（可能有 .m3u8 / .m3u，允许空）
for f in "$SRC"/srv/*; do
  [ -e "$f" ] || continue
  cp -f "$f" "$DEST/srv/"
done

# systemd 单元
cp -f "$SRC"/systemd/*.service "$SRC"/systemd/*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now fnmovie-iptv-ip.service
systemctl enable --now fnmovie-iptv-web.service
systemctl enable fnmovie-iptv-sync.timer
systemctl restart fnmovie-iptv-web.service

echo "== 部署完成 =="
systemctl is-active fnmovie-iptv-ip.service fnmovie-iptv-web.service
systemctl is-enabled fnmovie-iptv-sync.timer
systemctl list-timers fnmovie-iptv-sync.timer --no-pager || true
