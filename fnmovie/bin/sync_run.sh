#!/bin/bash
# 停影视 -> 跑恢复/探活/导入 -> 启影视。任何失败都保证影视最终被拉起。
# 停/启均走 App Center（appcenter-cli），保证同步后影视状态为 running，
# 不需要手动在飞牛里点"开启"。
set -u
appcenter-cli stop trim.media >/dev/null 2>&1 || true
for _ in $(seq 1 20); do
    pgrep -x trim-media >/dev/null || break
    sleep 0.5
done
pkill -KILL -x trim-media 2>/dev/null || true
/usr/bin/python3 /opt/fnmovie-iptv/bin/fnmovie_sync.py
rc=$?
/opt/fnmovie-iptv/bin/restart_fnmovie.sh || true
exit $rc
