# [Bug] OOM Crash – 힙 한도 도달 직후 MemoryGuard가 프로세스 종료

## 1. Description (현상 설명)

2026-12-12 KST, WSL2 Ubuntu에서 CPU 40%, 멀티스레드 false로 고정했다. 50 MB에서 시작 후 약 6초 만에 서비스가 종료됐다. [실행 절차](../README.md)대로 두 한도를 각각 새 프로세스에서 시험했다.

## 2. Evidence & Logs (증거 자료)

### Docker 재현

각각 독립된 컨테이너에서 실행했다. [50 MB](../evidence/docker/mem50/monitor.log)에서는 작업 PID 34의 RSS가 17,776 → 43,380 KiB로 늘고 약 6초 뒤 [자체 종료](../evidence/docker/mem50/console.log)됐다. [150 MB](../evidence/docker/mem150/monitor.log)에서는 17,788 → 145,808 KiB로 늘고 약 19초 뒤 [같은 정책으로 종료](../evidence/docker/mem150/console.log)됐다. 두 컨테이너 모두 앱의 MemoryGuard 메시지와 종료 코드 137이 남았다.

### WSL2 직접 실행

![두 실험의 관제 및 콘솔 발췌](../evidence/Memory.jpg)

| MEMORY_LIMIT | PID | monitor.sh에서 관측한 RSS (KiB) | 시작 → 종료(KST) |
|---|---|---|---|
| [50 MB](../evidence/mem50/monitor.log) | 2079 | 17,876 → 43,480 | [20:16:59 → 20:17:05](../evidence/mem50/settings.log) |
| [150 MB](../evidence/mem150/monitor.log) | 2140 | 17,940 → 43,544 → 69,148 → 94,752 → 120,356 → 145,960 | [20:17:05 → 20:17:23](../evidence/mem150/settings.log) |

[50 MB 콘솔](../evidence/mem50/console.log)에서 20:17:04.382에 다음 문구가 나왔다. [150 MB 콘솔](../evidence/mem150/console.log)에서도 한도 도달 직후 같은 종료 경로를 확인했다.

```text
[MemoryGuard] Memory limit exceeded (50MB >= 50MB) / (Recommend Over 256MB)
>>> [SYSTEM] SELF-TERMINATED (Memory Limit Exceeded) <<<
```

## 3. Root Cause Analysis (원인 분석)

힙은 동적으로 할당한 데이터를 보관한다. [MemoryWorker 기록](../evidence/mem150/agent_app.log)에서 약 3초마다 힙이 25 MB씩 늘었고 실제 물리 메모리에 상주하는 페이지 크기(RSS)도 함께 증가했다. 관측 구간에서 할당분이 회수되지 않는 누수 패턴이다. 다른 프로세스에 쓸 메모리가 줄면 페이지 회수와 스왑 부담이 커질 수 있다.

RSS에는 코드와 라이브러리도 포함되며 마지막 표본 이후에도 할당이 일어난다. 앱의 힙 수치와 RSS는 일치할 필요가 없다. 두 실행 모두 종료 코드 137이었고 MemoryGuard가 직접 종료를 예고했다. 커널의 시스템 전체 OOM 발생이나 특정 소스 코드 결함은 이 증거만으로 확정할 수 없다.

## 4. Workaround & Verification (조치 및 검증)

MEMORY_LIMIT를 50에서 150으로 높이자 실행 시간이 약 6초에서 18초로 늘었다. 두 경우 모두 한도에 도달해 종료됐으므로 효과는 종료 지연까지다. 근본 조치로는 작업 완료 후 힙에 남아 있는 참조와 버퍼 보관 범위를 점검해야 한다.
