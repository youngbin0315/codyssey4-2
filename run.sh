#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
if [[ $# != 4 || ! $4 =~ ^[a-zA-Z0-9_-]+$ ]]; then
  echo 'Usage: bash run.sh MB CPU true|false run-name' >&2
  exit 2
fi
command -v docker >/dev/null || { echo 'Docker CLI가 필요합니다. Docker Desktop 또는 Docker Engine을 준비하세요.' >&2; exit 1; }
engine=(docker)
if [[ $(uname) == Linux && -S /var/run/docker.sock && ! -w /var/run/docker.sock && -z ${DOCKER_HOST:-} && $(docker context show) == default ]]; then
  engine=(sudo docker)
fi
"${engine[@]}" info >/dev/null || { echo 'Docker 엔진 연결을 확인하세요.' >&2; exit 1; }
for arch in x86 arm64; do
  [[ -s agent-leak-app-$arch ]] || { echo "원본 ZIP에서 agent-leak-app-$arch 파일을 꺼내세요." >&2; exit 1; }
done
out="$PWD/evidence/docker"
mkdir -p "$out"
[[ ! -e "$out/$4" ]] || { echo "이미 존재하는 기록입니다. 새 이름을 지정하세요: $4" >&2; exit 1; }
"${engine[@]}" build -t codyssey42:local .
echo "기록 위치: $out/$4"
exec "${engine[@]}" run --rm --init --network none \
  --cpus=1 --memory=1g --memory-swap=1g \
  -v "$PWD/agent-leak-app-x86:/input/agent-leak-app-x86:ro" \
  -v "$PWD/agent-leak-app-arm64:/input/agent-leak-app-arm64:ro" \
  -v "$out:/mission/evidence" \
  codyssey42:local "$@"
