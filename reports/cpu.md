# [Bug] CPU Latency – CpuWorker 부하 증가 후 Watchdog이 SIGTERM 요청

## 1. Description (현상 설명)

2026-12-12 KST, WSL2 Ubuntu에서 MEMORY_LIMIT=512, MULTI_THREAD_ENABLE=false로 고정했다. [재현 절차](../README.md) 중 CPU 상한 100에서 PID 2270이 실행 약 28초 후 종료됐다.

## 2. Evidence & Logs (증거 자료)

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

상한을 100에서 40으로 낮췄다. [대조군 로그](../evidence/stable/agent_app.log)에서 20:18:09.888에 40%로 냉각을 시작했고 20:18:44.214에는 5%로 복귀했다. [PID 2467](../evidence/stable/monitor.log)은 53초 시점에도 살아 있었다. 55초에 실험자가 timeout으로 종료할 때까지 Watchdog 종료는 없었다.
