#!/bin/bash
# Restart fnMovie (trim.media) via the App Center so it registers as "running".
#
# 背景：以前用 pkill + `setsid nohup ./trim-media ...` 自己拉进程，App Center
# 不认（pid 文件没更新、没有 Starting 记录），导致每次同步后影视显示"未启动"、
# 必须手动点开启。改用 `appcenter-cli stop/start` 走 App Center 正规流程，
# 影视同步后即为 running，无需手动开启。
set -u
LOG=/usr/local/apps/@appdata/trim.media/trim.media.stdout.log

# 停：先走 App Center，再补一刀清残留
appcenter-cli stop trim.media >/dev/null 2>&1 || true
for _ in $(seq 1 20); do
    pgrep -x trim-media >/dev/null || break
    sleep 0.5
done
pkill -KILL -x trim-media 2>/dev/null || true

# 启：走 App Center（会写正确 pid 文件 + 状态 running）；失败才回退手动拉起
appcenter-cli start trim.media >/dev/null 2>&1 || {
    echo "appcenter-cli start failed; falling back to manual launch" >&2
    cd /usr/local/apps/@appcenter/trim.media || exit 1
    setsid nohup ./trim-media --port=8005 \
        --root=/usr/local/apps/@appdata/trim.media \
        --meta=/vol1/@appmeta/trim.media \
        --static=/usr/local/apps/@appcenter/trim.media \
        --trim-appname=trim.media --trim-username=trim-media \
        --log-dir=/usr/local/apps/@appdata/trim.media/logs \
        >>"$LOG" 2>&1 &
}

for _ in $(seq 1 60); do
    if ss -ltn 2>/dev/null | grep -q ':8005 '; then
        echo "trim-media listening on 8005 (pid $(pgrep -x trim-media | tr '\n' ' '))"
        exit 0
    fi
    sleep 0.5
done
echo "trim-media did not start" >&2
exit 1
