#!/bin/bash
# 从 Mac 侧把 fnMovie 优化模块同步到 NAS 并部署。
# 密码不写入仓库：从 /tmp/opencode/nas_pass 读取（可用 NAS_PASS_FILE 覆盖）。
#
# 用法: bash deploy_from_mac.sh
# 依赖: 本机 sshpass 风格的 SSH_ASKPASS（见 /tmp/opencode/askpass.sh）——
#       与项目里 rrun.sh 相同的免交互密码方式。
set -euo pipefail
HOST="${NAS_HOST:-192.168.10.100}"
USER="${NAS_USER:-zxj}"
PASS_FILE="${NAS_PASS_FILE:-/tmp/opencode/nas_pass}"
HERE="$(cd "$(dirname "$0")" && pwd)"

export DISPLAY=:0 SSH_ASKPASS=/tmp/opencode/askpass.sh SSH_ASKPASS_REQUIRE=force
SSH_OPTS=(-o PubkeyAuthentication=no -o PreferredAuthentications=password \
  -o NumberOfPasswordPrompts=1 -o StrictHostKeyChecking=accept-new)

echo ">> 上传 fnmovie/ 到 $HOST:/tmp/fnmovie-deploy"
scp -q "${SSH_OPTS[@]}" -r "$HERE/bin" "$HERE/systemd" "$HERE/srv" \
  "$USER@$HOST:/tmp/fnmovie-deploy/"
scp -q "${SSH_OPTS[@]}" "$HERE/deploy.sh" "$USER@$HOST:/tmp/fnmovie-deploy/"

echo ">> 在 NAS 上以 root 执行 deploy.sh"
setsid -w ssh "${SSH_OPTS[@]}" "$USER@$HOST" \
  "sudo -S -p '' bash /tmp/fnmovie-deploy/deploy.sh /tmp/fnmovie-deploy" \
  < "$PASS_FILE"
