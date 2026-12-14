# Windows Services — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Service state and startup type

| Item | Meaning |
|---|---|
| Running | Service currently operating |
| Stopped | Service not running |
| Paused | Service temporarily paused, if supported |
| Automatic | Starts at system startup |
| Automatic (Delayed Start) | Starts automatically later in the startup sequence |
| Manual | Starts on demand or through triggers/dependencies |
| Disabled | Cannot start until reconfigured |

Changing startup type does not itself necessarily stop or start a running service.

## 2. Service accounts

| Account | Characteristics |
|---|---|
| Local System | Extensive local privileges; uses computer identity for network authentication where applicable |
| Local Service | Limited local privileges; anonymous network credentials |
| Network Service | Limited local privileges; uses computer identity on the network where applicable |
| Dedicated account | Permissions depend on its configuration; use only the access required |

## 3. GUI navigation

| Task | Location |
|---|---|
| Manage services | Win + R → `services.msc` |
| State, executable, startup | Properties → General |
| Service identity | Properties → Log On |
| Failure actions | Properties → Recovery |
| Dependency hierarchy | Properties → Dependencies |
| Service logs | Event Viewer → Windows Logs → System → Service Control Manager |

## 4. Troubleshooting reference

| Symptom | Check |
|---|---|
| Service stopped | Current state and recent events |
| Start unavailable | Startup type and administrator access |
| Service fails to start | Dependencies, account, executable and error details |
| Service repeatedly stops | Failure events and recovery configuration |
| Service running but feature unavailable | Test the actual feature; service state alone is insufficient |

Print Spooler baseline in this lab: `Spooler`, Automatic, Running, Local System. Recovery actions were inspected, not tested through a crash.