# [Bug] Deadlock – 두 워커가 상대방의 락을 기다리며 작업 정지

## 1. Description (현상 설명)

2026-12-12 KST, WSL2 Ubuntu에서 메모리 512 MB, CPU 40%로 고정하고 [멀티스레드를 활성화](../README.md)했다. 20:18:55.941 이후 작업 로그가 멈췄고 PID 2842는 20:19:21까지 존재했다.

## 2. Evidence & Logs (증거 자료)

### Docker 재현

[컨테이너 앱 로그](../evidence/docker/blocked/agent_app.log)는 22:27:10.789에 두 번째 BLOCKED를 기록한 뒤 멈췄다. [관제 로그](../evidence/docker/blocked/monitor.log)에서 22:27:33에도 PID 34가 존재했고 LWP 75와 76은 각각 CPU 0.0%, futex_do_wait 상태였다. 36초 제한으로 실험을 끝냈다. [false 대조군](../evidence/docker/cpu40/agent_app.log)은 이후에도 CPU 부하가 40%까지 두 번 오르며 작업을 계속했다.

### WSL2 직접 실행

![락 획득과 대기 및 대조군의 진행 기록](../evidence/Deadlock.jpg)

[마지막 앱 로그](../evidence/blocked/agent_app.log) 발췌

```text
[Worker-Thread-1] LOCK ACQUIRED: [Shared_Memory_A]. (Holding...)
[Worker-Thread-2] LOCK ACQUIRED: [Socket_Pool_B]. (Holding...)
[Worker-Thread-1] WAITING for [Socket_Pool_B]... (Status: BLOCKED)
[Worker-Thread-2] WAITING for [Shared_Memory_A]... (Status: BLOCKED)
```

[ps -L 및 ps -p](../evidence/blocked/monitor.log)에서 17초와 34초의 RSS는 모두 17,968 KiB였다. 마지막 표본에서 LWP 2883과 2884는 CPU 0.0%, 대기 위치 futex_do_wait였다. 별도 90초 반복 실험에서도 [ps -ef | grep '[a]gent-leak-app'](../evidence/lock-before/ps.log)으로 PID 1365를 확인했고 [88초 표본](../evidence/lock-before/monitor.log)까지 대기가 지속됐다.

## 3. Root Cause Analysis (원인 분석)

교착상태는 작업들이 서로 보유한 자원이 풀리기를 기다려 누구도 진행할 수 없는 상태다. 각 락은 한 워커만 소유한다(상호 배제). 두 워커는 자신의 락을 잡은 채 다른 락을 요청했다(점유 대기). 상대가 강제로 회수할 수 없고(비선점), 1 → B → 2 → A → 1의 순환 대기가 형성됐다. futex 대기 자체는 정상 동기화에서도 나타나므로 락 순서와 로그 정체를 함께 근거로 삼았다.

## 4. Workaround & Verification (조치 및 검증)

true에서는 약 9초 뒤 진행이 멈춰 35초에 실험을 중단했다. false로 바꾼 [대조군](../evidence/stable/console.log)은 All tasks completed 이후에도 힙과 CPU 로그가 갱신됐고 55초 관찰 동안 BLOCKED가 없었다. 두 실행의 Session terminated는 실험용 timeout으로 남은 메시지다. 근본적인 개선책은 모든 워커가 A, B 순서로 락을 얻도록 통일하는 것이다.
