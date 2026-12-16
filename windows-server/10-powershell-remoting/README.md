# PowerShell Remoting

## Introduction

After working with Remote Desktop, I wanted to manage SERVER1 without opening its graphical desktop. I used Windows PowerShell from my Aero laptop to inspect the existing WinRM configuration, establish a remote session and execute administrative commands. The first session attempt failed even though the network and WinRM tests succeeded. I resolved the client-side trust requirement and verified both interactive and non-interactive remote execution.

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Lab objectives

- Understand PowerShell Remoting, PSRP, WS-Management and WinRM.
- Inspect services, listeners and firewall rules before changing configuration.
- Distinguish TCP connectivity, protocol availability, authentication, trust and authorization.
- Configure a narrowly scoped TrustedHosts entry in a workgroup.
- Execute commands interactively and non-interactively and identify the remote execution context.
- Review security considerations and restore temporary client configuration when finished.

## Lab environment

| Property | Configuration |
| --- | --- |
| Server | SERVER1 |
| Operating system | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Environment | Standalone VMware VM, WORKGROUP |
| Network | VMnet1, host-only |
| Server IP | 192.168.100.10 |
| Client | Aero, Windows 11 Home, 192.168.100.1 |
| Shell | Windows PowerShell 5.1 |
| Account | SERVER1\Administrator |
| Transport | WinRM HTTP, TCP 5985 |

## 1. Baseline and remote management

WinRM was initially Stopped / Manual on Aero and Running / Automatic on SERVER1. Server Manager showed Remote Management enabled. I disabled Remote Desktop before testing remoting, leaving Remote Management enabled and the Public firewall on. No WinRM server activation command was required.

![server WinRM service](evidence/baseline/02-server1-winrm-running.webp)

![RDP disabled while remote management remains enabled](evidence/baseline/04-rdp-disabled.webp)

## 2. Listener and firewall inspection

The server had one enabled HTTP listener on port 5985, with Address set to `*`, URLPrefix `wsman` and both IPv4 and IPv6 listening addresses. No HTTPS listener was returned. The Public HTTP-In firewall rule was enabled with Local subnet scope; the Domain/Private rule was enabled with Any remote address. The compatibility rule was disabled.

![WinRM HTTP listener](evidence/configuration/01-http-listener.webp)

![WinRM inbound firewall rules](evidence/configuration/02-winrm-firewall-rules.webp)

## 3. Connectivity and trust troubleshooting

From Aero, `Test-NetConnection` succeeded on TCP 5985 and `Test-WSMan` returned a WS-Management identity response. However, the initial `Enter-PSSession` failed with a client error requiring HTTPS or TrustedHosts when Kerberos was unavailable.

![TCP and WS-Management connectivity](evidence/connectivity/01-tcp-and-wsman.webp)

![initial session failure](evidence/authentication/01-initial-trust-error.webp)

I started the local WinRM service on Aero without changing its Manual startup type. The original TrustedHosts list was empty. I added only `192.168.100.10`, verified the new value and successfully opened a remote session with SERVER1's local Administrator account. No server firewall changes were needed.

![TrustedHosts and successful remote session](evidence/authentication/04-trustedhosts-and-session.webp)

## 4. Interactive administration

Inside the session, `hostname` and `$env:COMPUTERNAME` returned SERVER1 and `whoami` returned `server1\administrator`. The remote shell reported Windows PowerShell 5.1.26100.7462. I queried services and operating system information without changing server settings. Both WinRM and TermService were running even though RDP access had been disabled; service state is not the same as remote access permission.

![remote execution context](evidence/remote-execution/01-interactive-context.webp)

![remote service and operating system information](evidence/remote-execution/02-remote-system-information.webp)

## 5. Non-interactive administration

After returning to Aero's local shell, I used `Invoke-Command` to run `hostname`, `whoami` and `Get-Service -Name WinRM` remotely. SERVER1 returned its name, account and service state. The service result included `PSComputerName` with the server IP. A final local `hostname` returned Aero, demonstrating that the local prompt was not replaced by an interactive remote session.

![non-interactive remote execution](evidence/remote-execution/03-invoke-command.webp)

## Results and security review

I verified remote command execution over WinRM while RDP was disabled, and diagnosed a real client-side trust error without weakening the firewall. TrustedHosts permits a connection without the usual server identity assurance; it is not equivalent to a trusted TLS certificate and does not grant account permissions. I limited the entry to the server's IP on the isolated lab network.

I restored Aero’s original client settings after the exercise: an empty TrustedHosts list and WinRM stopped with Manual startup. SERVER1's existing WinRM configuration was left unchanged. HTTPS, domain Kerberos, persistent sessions, multi-server automation and delegated administration are reserved for later LionraForge work.
