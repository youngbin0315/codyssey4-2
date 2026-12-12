# Codyssey 4-2 · 시스템 장애 분석

제공된 agent-leak-app을 일반 사용자로 실행하고, 환경변수 한 개씩을 바꿔 장애를 비교했다. 각 보고서에는 원본 로그와 해당 로그를 발췌해 표시한 화면 캡처가 있다.

| 이슈 | 바꾼 값 | 비교할 증거 |
|---|---|---|
| [MemoryGuard 종료](reports/oom.md) | MEMORY_LIMIT 50 → 150 MB | RSS, 힙, 종료 시간 |
| [CPU Watchdog](reports/cpu.md) | CPU_MAX_OCCUPY 100 → 40 | top, 앱 부하, 종료 여부 |
| [교착상태](reports/deadlock.md) | MULTI_THREAD_ENABLE true → false | PID, 스레드 대기, 로그 진행 |

## 실행 준비

개인용 `codyssey4-2-mac.zip`을 사용하는 경우 압축을 풀고 Docker Desktop을 실행한다. 터미널에서 `run.sh`가 들어 있는 폴더로 이동해 아래 **시연 순서**부터 진행한다. 두 바이너리가 포함된 개인용 ZIP은 재배포하지 않는다.

교육장 Mac에서는 Docker Desktop을 시작하고 제공받은 agent-app-leak.zip을 다운로드 폴더에 둔다. 비공개 저장소 접근 권한이 있는 계정으로 아래 명령을 실행한다. 교육용 ZIP과 키는 Git에 올리지 않는다.

```bash
git clone https://github.com/youngbin0315/codyssey4-2.git
cd codyssey4-2
unzip -n ~/Downloads/agent-app-leak.zip agent-leak-app-x86 agent-leak-app-arm64
docker info
```

## Docker 실행

Mac과 Windows 모두 아래의 같은 명령으로 시연한다. 최초 이미지 빌드에는 인터넷이 필요하다. 이 노트북은 WSL2 Ubuntu에 Docker Engine을 직접 설치했다. Ubuntu 터미널에서 아래 위치로 이동한다. 기존 작업 폴더에는 바이너리가 준비되어 있다. 기본 Docker 소켓에 권한이 없으면 스크립트가 sudo로 Docker를 호출하며 Ubuntu 암호를 물을 수 있다.

```bash
cd /mnt/c/Users/ybseo/Documents/ChatGPT/codyssey4-2
```

`run.sh`가 이미지를 빌드하고 실행마다 새 컨테이너를 생성한다. Docker에 연결할 수 없으면 중단한다. 컨테이너 내부의 일반 사용자 ubuntu가 Linux 아키텍처에 따라 Apple Silicon에서는 arm64, Intel과 AMD에서는 x86 파일을 선택한다. 두 바이너리는 읽기 전용으로 연결하며 이미지에 포함하지 않는다.

컨테이너 전체 한도는 CPU 1개 분량과 메모리 1 GiB다. CPU_MAX_OCCUPY는 앱 내부 설정이다. 실행 중에는 네트워크를 격리하고 15034 포트를 외부에 공개하지 않는다. 관제와 앱은 같은 컨테이너에서 실행된다. 컨테이너가 제거되어도 호스트의 `evidence/docker/실험명`에는 로그가 남는다. 이 폴더는 컨테이너 사용자(UID 1000)가 쓸 수 있어야 한다.

실측 호스트는 WSL2 Ubuntu 24.04 x86_64, Docker Engine 29.1.3이다. [컨테이너 실험 기록](evidence/docker)은 기존 WSL2 직접 실행 기록과 구분했다. 교육장 Mac과 ARM64에서의 실측은 아직 진행하지 않았다.

## 시연 순서

아래 명령을 한 줄씩 실행한다. 인자는 메모리 한도(MB), CPU 상한(%), 멀티스레드 여부, 새 기록 폴더 이름 순이다. 재실행 시 마지막 이름을 바꾼다.

```bash
bash run.sh 50 40 false demo-mem50
bash run.sh 150 40 false demo-mem150
bash run.sh 512 100 false demo-cpu
bash run.sh 512 40 true demo-lock
bash run.sh 512 40 false demo-stable
```

첫 세 실험은 앱의 자체 종료를 관찰한다. 종료 코드 137과 143은 각각 MemoryGuard와 Watchdog 메시지가 함께 있는지 확인한다. Docker 자체의 메모리 제한으로 종료된 경우와 혼동하지 않는다.

실행 중에는 다른 터미널에서 해당 폴더의 로그를 확인한다. 아래 예시는 교착상태 실험이다.

```bash
tail -f evidence/docker/demo-lock/console.log evidence/docker/demo-lock/monitor.log
```

BLOCKED 이후 약 25초 더 관찰한 뒤 실행 터미널에서 Ctrl+C로 중단한다. 마지막 정상 대조군은 CPU와 교착상태에 공통으로 사용한다. 40% 도달, cooldown 완료 및 부하 재상승을 확인한 뒤 Ctrl+C로 종료한다.

container-entrypoint.sh는 임시 AGENT_HOME 아래 upload_files와 api_keys/secret.key를 준비하고 AGENT_LOG_DIR을 실험별 폴더로 지정한다. 앱의 부팅 검사 6개를 console.log에서 확인한다. settings.log에는 시작 설정과 자연 종료 시 종료 코드가 남는다. agent_app.log는 앱 자체 기록이다.

monitor.sh는 실행기와 자식 프로세스를 구분한다. ps의 RSS 단위는 KiB이며 %CPU는 시작 이후 평균이다. ps -L의 RSS는 동일 프로세스의 공유 수치이므로 더하지 않는다. top은 초기 누적 표본을 제외하고 0.1초 간격으로 측정한 구간 중 CPU 사용이 관측된 최고 행을 남긴다. 앱의 Current Load와 별도로 해석한다.
