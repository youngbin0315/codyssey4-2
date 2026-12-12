#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
[[ $(uname) == Linux && $EUID != 0 ]] || { echo 'Use Linux as non-root'; exit 1; }
case $(uname -m) in
  x86_64) arch=x86 ;;
  aarch64|arm64) arch=arm64 ;;
  *) exit 1 ;;
esac
[[ $# == 4 && $4 =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1
AGENT_HOME=$(mktemp -d)
export AGENT_HOME
cleanup() {
  if [[ -n ${pid:-} ]]; then
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -f "$AGENT_HOME"/{agent-leak-app,launcher.pid,api_keys/secret.key}
  rmdir "$AGENT_KEY_PATH" "$AGENT_UPLOAD_DIR" "$AGENT_HOME" 2>/dev/null || true
}
export AGENT_PORT=15034 AGENT_UPLOAD_DIR=$AGENT_HOME/upload_files AGENT_KEY_PATH=$AGENT_HOME/api_keys
export MEMORY_LIMIT=$1 CPU_MAX_OCCUPY=$2 MULTI_THREAD_ENABLE=$3
export AGENT_LOG_DIR=$PWD/evidence/$4
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$AGENT_KEY_PATH" "$AGENT_UPLOAD_DIR" "$PWD/evidence"
mkdir "$AGENT_LOG_DIR"
printf agent_api_key_test > "$AGENT_KEY_PATH/secret.key"
install -m 700 "/input/agent-leak-app-$arch" "$AGENT_HOME/agent-leak-app"
cd "$AGENT_HOME"
echo "$(date -Is) $arch MEMORY_LIMIT=$1 CPU_MAX_OCCUPY=$2 MULTI_THREAD_ENABLE=$3" > "$AGENT_LOG_DIR/settings.log"
{
  echo "Linux $(uname -m) uid=$(id -u)"
  for limit in cpu.max memory.max memory.swap.max; do
    if [[ -r /sys/fs/cgroup/$limit ]]; then
      echo "$limit=$(cat "/sys/fs/cgroup/$limit")"
    fi
  done
} >> "$AGENT_LOG_DIR/settings.log"
script -qec 'echo $$ > launcher.pid; exec ./agent-leak-app' /dev/null > "$AGENT_LOG_DIR/console.log" 2>&1 &
pid=$!
while [[ ! -s launcher.pid ]]; do kill -0 "$pid" || exit 1; sleep .05; done
bash "$OLDPWD/monitor.sh" "$(cat launcher.pid)" > "$AGENT_LOG_DIR/monitor.log" &
mon=$!
status=0
wait "$pid" || status=$?
unset pid
wait "$mon" || true
echo "$(date -Is) exit=$status" >> "$AGENT_LOG_DIR/settings.log"
sed -i 's/\r$//' "$AGENT_LOG_DIR/console.log"
tail -8 "$AGENT_LOG_DIR/console.log"
exit "$status"
