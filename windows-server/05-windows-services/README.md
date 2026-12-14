# Windows Services

## Introduction

After working with local users, groups and permissions, I moved on to Windows services. I used Print Spooler to understand how services run, how their startup configuration differs from their current status, and how to restore a stopped or disabled service.

The [practical walkthrough](practical-walkthrough.md) explains the GUI procedure. The [quick reference](quick-reference.md) summarises the concepts and useful commands.

## Lab objectives

- Inspect service properties, accounts, recovery settings and dependencies.
- Understand service status and startup types.
- Stop and start a service and observe the effect of disabling it.
- Restore the original configuration and verify the result.

## Lab environment

| Property | Configuration |
|---|---|
| Server | SERVER1 |
| Operating system | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Environment | Standalone VMware VM, WORKGROUP |
| Administration | Administrator, Services console (`services.msc`) |
| Test service | Print Spooler (`Spooler`) |

## 1. Service fundamentals

A Windows service is a background component managed by the Service Control Manager (SCM). Services can operate without an interactive user signing in. The service name is used by management tools; the display name is the descriptive name shown in the console.

| Service | Internal name | Purpose |
|---|---|---|
| Print Spooler | Spooler | Queues print jobs and manages printer interaction |
| Windows Update | wuauserv | Windows updates |
| DNS Client | Dnscache | DNS client resolution and caching |
| Windows Time | W32Time | Time synchronisation |
| Windows Event Log | EventLog | Event logging |
| Windows Remote Management | WinRM | Remote management |
| Server | LanmanServer | SMB resource sharing |
| Workstation | LanmanWorkstation | SMB client connections |

These are examples for reference; the practical changes were limited to Print Spooler.

### Status and startup type

Running, Stopped and Paused describe the current state. Startup type describes how a service may start, not whether it is running now.

| Startup type | Meaning |
|---|---|
| Automatic | Starts automatically as part of system startup |
| Automatic (Delayed Start) | Starts automatically after the initial startup phase |
| Manual | Can be started on demand, including by triggers or dependencies |
| Disabled | Cannot be started until the startup type is changed |

## 2. Initial inspection

I opened Print Spooler properties in the Services console and recorded the baseline before making changes.

| Property | Observed value |
|---|---|
| Service name | Spooler |
| Display name | Print Spooler |
| Executable | `C:\Windows\System32\spoolsv.exe` |
| Startup type | Automatic |
| Status | Running |

![Initial Automatic and Running state](evidence/01-initial-general.webp)

*Initial Automatic and Running state.*

### Log On

The service uses Local System, a highly privileged built-in service identity distinct from my Administrator account. The legacy desktop-interaction option was checked. This does not imply normal access to a signed-in user's desktop on modern Windows. I did not change the service identity.

![Local System service account](evidence/02-log-on.webp)

*Local System service account.*

### Recovery

| Setting | Observed value |
|---|---|
| First failure | Restart the Service |
| Second failure | Restart the Service |
| Subsequent failures | Take No Action |
| Reset fail count after | 0 days |
| Restart service after | 0 minutes |
| Enable actions for stops with errors | Unchecked |

Recovery settings apply to qualifying service failures. A normal administrative stop is not generally treated as a crash. I inspected these settings without deliberately crashing the service.

![Failure recovery configuration](evidence/03-recovery.webp)

*Failure recovery configuration.*

### Dependencies

The Dependencies tab showed HTTP Service and Remote Procedure Call (RPC) as direct dependencies. DCOM Server Process Launcher and RPC Endpoint Mapper appeared beneath RPC. No registered dependent services were shown for Print Spooler. This does not mean that applications or users cannot depend on printing.

![Direct and indirect dependencies](evidence/04-dependencies.webp)

*Direct and indirect dependencies.*

## 3. Controlled service changes and restoration

I stopped and started the service through the GUI, then explored Disabled and Manual startup modes before restoring Automatic. This was a controlled administration exercise, not a real printer outage.

| Stage | Startup type | Status |
|---|---|---|
| Initial | Automatic | Running |
| Manual stop | Automatic | Stopped |
| Manual start | Automatic | Running |
| Disabled test | Disabled | Stopped |
| Manual mode | Manual | Stopped |
| Restored | Automatic | Running |

![Automatic startup with Stopped state](evidence/05-stopped.webp)

*Automatic startup with Stopped state.*

![Service running again after manual start](evidence/06-restarted.webp)

*Service running again after manual start.*

![Disabled startup and unavailable Start button](evidence/07-disabled.webp)

*Disabled startup and unavailable Start button.*

![Manual startup with service stopped](evidence/08-manual.webp)

*Manual startup with service stopped.*

![Original Automatic and Running baseline restored](evidence/09-restored.webp)

*Original Automatic and Running baseline restored.*

## 4. Verification and lessons learned

I confirmed that the original Automatic and Running configuration was restored. The Start button was unavailable while the stopped service was disabled, but available in Manual mode. Changing startup type is different from starting or stopping a service.

For support troubleshooting, I would check the service state, startup configuration, dependencies, service identity and relevant event logs before changing settings. I would also confirm the affected functionality after restoration. In this lab I verified the service state, not actual printing or automatic crash recovery. The original configuration was restored for the exercise; production servers that do not require printing may appropriately keep the spooler disabled according to security policy.