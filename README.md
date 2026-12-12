# Codyssey 4-2 · 시스템 장애 분석

제공된 agent-leak-app을 일반 사용자로 실행하고, 환경변수 한 개씩을 바꿔 장애를 비교했다. 각 보고서에는 원본 로그와 해당 로그를 발췌해 표시한 화면 캡처가 있다.

| 이슈 | 바꾼 값 | 비교할 증거 |
|---|---|---|
| [MemoryGuard 종료](reports/oom.md) | MEMORY_LIMIT 50 → 150 MB | RSS, 힙, 종료 시간 |
| [CPU Watchdog](reports/cpu.md) | CPU_MAX_OCCUPY 100 → 40 | top, 앱 부하, 종료 여부 |
| [교착상태](reports/deadlock.md) | MULTI_THREAD_ENABLE true → false | PID, 스레드 대기, 로그 진행 |

## 실행 준비

실측 환경은 Windows의 WSL2 Ubuntu 24.04 x86_64다. 교육용 ZIP과 키는 Git에 올리지 않는다. 저장소 루트에 원본 ZIP에서 두 파일을 꺼내 둔다. 파일명은 ZIP 내부 이름을 그대로 쓴다.

```bash
git clone https://github.com/youngbin0315/codyssey4-2.git
cd codyssey4-2
unzip -n ~/Downloads/agent-app-leak.zip agent-leak-app-x86 agent-leak-app-arm64
```

### 기본 실행 · WSL2 또는 Linux

제출 증거는 모두 Docker 없이 WSL2에서 수집했다. Ubuntu의 bash, procps, util-linux, coreutils가 필요하다. 일반 사용자로 저장소 루트에서 다음 함수를 정의한다. 공유망에서는 15034 포트를 외부에 열지 않는다.

```bash
mission() { bash run.sh "$@"; }
```

아래 시연 순서로 바로 이동한다.

### 선택 실행 · 교육장 Mac 또는 Docker가 있는 Linux

두 파일 모두 Linux ELF다. Docker Desktop 등 Linux 컨테이너를 실행할 수 있는 환경이 필요하다. Docker가 호스트 기본 아키텍처를 사용하면 Apple Silicon은 arm64, Intel은 x86 파일이 선택된다. 이미지 빌드에는 인터넷이 필요하다. 실제 교육장 Mac에서는 아직 검증하지 않았다.

```bash
docker build -t codyssey42 .
mkdir -p evidence/docker
mission() {
  docker run --rm --init --network none \
    --cpus=1 --memory=1g --memory-swap=1g \
    -v "$PWD:/mission:ro" -v "$PWD/evidence/docker:/mission/evidence" \
    codyssey42 "$@"
}
```

컨테이너에서는 15034를 외부에 공개하지 않는다. CPU 1개 분량과 메모리 1 GiB는 컨테이너 전체의 한도다. 앱의 CPU_MAX_OCCUPY 설정과 별개다. 컨테이너 일반 사용자에게 evidence/docker 쓰기 권한이 필요하다. Docker 실행은 미검증이며 아래 명령의 결과는 호스트의 evidence/docker/실험명 폴더에 별도로 남는다.

## 시연 순서

위에서 환경에 맞는 함수 하나를 정의한 뒤 아래 명령을 한 줄씩 실행한다. 인자는 차례로 메모리 한도(50~512 MB), CPU 상한(10~100%), 멀티스레드 여부, 새 기록 폴더 이름이다. 같은 이름은 기존 증거 보호를 위해 재사용하지 않는다.

```bash
mission 50 40 false demo-mem50
mission 150 40 false demo-mem150
mission 512 100 false demo-cpu
mission 512 40 true demo-lock
mission 512 40 false demo-stable
```

교착상태는 BLOCKED 이후 약 25초 더 관찰하고 Ctrl+C로 중단한다. 마지막 정상 대조군은 55초 이상 관찰한 뒤 Ctrl+C로 중단한다. 이 대조군을 CPU와 교착상태 양쪽에서 사용한다. 다른 터미널에서 저장소 루트로 이동해 실행 중인 폴더를 지정한다.

```bash
tail -f evidence/demo-lock/console.log evidence/demo-lock/monitor.log
# Docker로 시연할 때는 위 명령 대신 다음 경로를 사용한다.
tail -f evidence/docker/demo-lock/console.log evidence/docker/demo-lock/monitor.log
```

run.sh는 임시 AGENT_HOME 아래 upload_files와 api_keys/secret.key를 준비하고 AGENT_LOG_DIR을 실험별 폴더로 지정한다. 앱의 부팅 검사 6개를 console.log에서 확인한다. settings.log에는 시작 설정과 자연 종료 시 종료 코드가 남는다. agent_app.log는 앱 자체 기록이다.

monitor.sh는 실행기와 자식 프로세스를 구분한다. ps의 RSS 단위는 KiB이며 %CPU는 시작 이후 평균이다. ps -L의 RSS는 동일 프로세스의 공유 수치이므로 더하지 않는다. top은 초기 누적 표본을 제외하고 0.1초 간격으로 측정한 구간 중 CPU 사용이 관측된 최고 행을 남긴다. 앱의 Current Load와 별도로 해석한다.
