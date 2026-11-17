#!/bin/bash
# 在 NAS 上以 root 运行：部署 boxadb（盒子助手网页版）Docker 容器。
# 用法: bash deploy.sh
set -euo pipefail
IMAGE="${BOXADB_IMAGE:-wukongdaily/boxadb:latest}"
HOST="${BOXADB_TLS_HOST:-192.168.10.100}"

echo ">> 拉取镜像 $IMAGE"
docker pull "$IMAGE"

echo ">> 清理旧容器"
docker rm -f boxadb 2>/dev/null || true

echo ">> 启动（host 网络）"
docker run -d --name boxadb --restart unless-stopped \
  --network host \
  -e BRIDGE_HOST=0.0.0.0 \
  -e BRIDGE_PORT=8765 \
  -e BRIDGE_HTTPS_PORT=8766 \
  -e BRIDGE_PRIVATE_ONLY=1 \
  -e BRIDGE_STATE_DIR=/data \
  -e BRIDGE_TLS_HOSTS="$HOST" \
  -v boxadb-data:/data \
  "$IMAGE"

echo ">> 状态"
docker ps --filter name=boxadb --format '{{.Names}} {{.Status}}'
ss -ltn 2>/dev/null | grep -E ':8765|:8766' || true
echo ">> 打开 https://$HOST:8766/"
