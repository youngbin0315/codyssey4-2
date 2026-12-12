# [Bug] CPU Latency – CpuWorker 부하 증가 후 Watchdog이 SIGTERM 요청

## 1. Description (현상 설명)

2026-12-12 KST, Docker에서 MEMORY_LIMIT=512, MULTI_THREAD_ENABLE=false로 고정했다. CPU_MAX_OCCUPY=100에서는 시작 약 25초 뒤 Watchdog이 종료를 요청했다. 40에서는 부하가 낮아졌다가 다시 증가했다.

## 2. Evidence & Logs (증거 자료)

### Docker 재실행

![Docker 컨테이너 두 실행의 콘솔 발췌](../evidence/DockerCPU.jpg)

[실행 준비](../README.md) 후 아래 명령을 각각 실행한다. 40 실험은 두 번째 정점까지 기다렸다가 Ctrl+C로 중단한다.

```bash
bash run.sh 512 100 false demo-cpu
bash run.sh 512 40 false demo-stable
```

[100 설정](../evidence/docker/cpu100/settings.log)과 [40 설정](../evidence/docker/cpu40/settings.log) 모두 UID 1000, CPU 1개 분량, 메모리 1 GiB, 스왑 0이었다. 두 실행은 별도 컨테이너다. 40 실험 일부 구간에 다른 장애 실험도 별도 컨테이너에서 진행했으므로 호스트 성능 비교에는 사용하지 않았다.

| 설정 | 시각(KST) | 관측 결과 |
|---|---|---|
| [100](../evidence/docker/cpu100/console.log) | 22:28:05 → 22:28:27 | 내부 부하 5 → … → 39.04 → 47.30 → 54.22%, CPU Threshold Violated 및 WATCHDOG SIGTERM, 종료 코드 143 |
| [40](../evidence/docker/cpu40/console.log) | 22:26:43 | 40%에 도달해 cooldown 시작 |
| 40 | 22:27:11 → 22:27:15 | 5%로 복귀한 뒤 7.37%로 재상승 |
| 40 | 22:27:36 → 22:27:40 | 두 번째 40% 도달 후 34.54%로 감소 |

[100의 top 기록](../evidence/docker/cpu100/monitor.log)에는 PID 34의 30%와 40% 표본이 있다. [40의 관제 기록](../evidence/docker/cpu40/monitor.log)과 [작업 로그](../evidence/docker/cpu40/agent_app.log)에서 작업 지속을 확인했다. 마지막 Session terminated는 실행에 설정한 105초 관찰 제한에 따른 중단이다.

### 비교 자료 · 기존 WSL2 직접 실행

![CPU 상한 변경 전후의 top 및 실행 로그 발췌](../evidence/CPU.jpg)

[monitor.sh 원본](../evidence/cpu100/monitor.log)에서 PID 2270의 top 구간별 양수 최고 표본은 10 → 20 → 40 → 40 → 30%였다. 26초 시점 ps 평균은 0.9%였다. 짧은 부하 구간은 실행 전체 평균에 희석된다.

[콘솔](../evidence/cpu100/console.log)에는 20:17:26.005에 5.00%로 시작한 앱 내부 부하가 다음과 같이 기록됐다.

```text
20:17:47,885 [INFO] [CpuWorker] Current Load: 44.47%
20:17:51,005 [INFO] [CpuWorker] Current Load: 51.80%
20:17:51,114 [CRITICAL] [CpuWorker] CPU Threshold Violated! (51.8%).
>>> [SYSTEM] WATCHDOG: INITIATING EMERGENCY ABORT (SIGTERM) <<<
```

## 3. Root Cause Analysis (원인 분석)

CPU를 오래 점유하는 작업은 같은 코어에서 실행을 기다리는 다른 작업의 응답을 늦출 수 있다. 이 실험에서는 프로세스 단위의 짧은 상승을 확인했다. 시스템 전체 포화나 요청 지연 시간은 측정하지 않았다.

CPU_MAX_OCCUPY가 100이어도 내부 부하 51.8%에서 보호 정책이 작동했다. 설정값은 워커가 도달할 수 있는 부하 상한이며 Watchdog의 실제 판정 기준과 구분해야 한다. 앱의 내부 부하값을 Linux CPU 실측치로 해석할 수 없다. 경고 직후 SIGTERM 문구와 [종료 코드 143](../evidence/cpu100/settings.log)이 이어져 보호 정책에 의한 종료로 판단했다.

## 4. Workaround & Verification (조치 및 검증)

**Docker 검증 결과**　CPU_MAX_OCCUPY를 100에서 40으로 낮추자 CpuWorker가 40%에서 부하를 줄이고 5%에서 다시 올렸다. 두 번째 40% 도달까지 확인했고 관찰 기간에 Watchdog 종료를 회피했다. Docker의 54.22%와 WSL2 직접 실행의 51.8%는 각 실행의 마지막 내부 부하 표본이다. 두 값으로 정확한 임계치를 단정할 수 없다.

### 기존 WSL2 직접 실행

상한을 100에서 40으로 낮췄다. [대조군 로그](../evidence/stable/agent_app.log)에서 20:18:09.888에 40%로 냉각을 시작했고 20:18:44.214에는 5%로 복귀했다. [PID 2467](../evidence/stable/monitor.log)은 53초 시점에도 살아 있었다. 55초에 실험자가 timeout으로 종료할 때까지 Watchdog 종료는 없었다.

### 40%에 도달한 뒤의 동작

두 실행의 첫 Current Load 표본은 모두 5.00%였다. 100 설정에서는 44.47% 다음 표본인 51.80%에서 경고가 발생했다. 이 기록만으로 Watchdog의 정확한 경계값이나 50.00%에서의 동작은 판별할 수 없다.

40 설정에서는 36.88 → 40.00 → 35.51 → 33.17 → … → 5.00%로 변했다. 같은 [설정](../evidence/cpu-after/settings.log)의 [별도 반복 실험](../evidence/cpu-after/agent_app.log)에서도 부하가 다시 증가하는 과정을 확인했다.

| KST | CpuWorker 기록 |
|---|---|
| 20:14:22.292 | 40% 도달, cooldown 시작 |
| 20:14:47.284 | 5%에서 cooldown 완료, 부하 증가 재개 |
| 20:14:51.416 | 7.62% |
| 20:15:18.513 | 40% 재도달, cooldown 시작 |
| 20:15:22.648 | 35.79% |

40%는 앱이 기록한 부하의 상한이다. CpuWorker가 상한에서 부하를 낮추고 다시 올리는 동작이 관측됐다. OS가 CPU 클럭을 낮췄거나 앱의 실제 CPU 점유율을 40%로 고정했다는 근거는 없다.
