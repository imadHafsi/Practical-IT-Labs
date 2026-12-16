# PowerShell Remoting — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Tools and navigation

| Task | Tool / location |
| --- | --- |
| Inspect WinRM service | `services.msc` > Windows Remote Management (WS-Management) |
| Remote Management setting | Server Manager > Local Server |
| Inspect firewall | `wf.msc` > Inbound Rules |
| Inspect listeners | `winrm enumerate winrm/config/listener` |
| Local WSMan configuration | `WSMan:\localhost\Client` |
| Recovery access | VMware Console |

## 2. Architecture and ports

| Term | Definition |
| --- | --- |
| PowerShell Remoting | Remote PowerShell commands and sessions |
| PSRP | PowerShell Remoting Protocol; commands, streams and serialized objects |
| WS-Management | Standard management protocol |
| WinRM | Windows implementation of WS-Management; service name WinRM |
| Listener | Transport, address and port configuration for incoming WSMan requests |
| Endpoint | Remote session configuration and access policy |
| Serialization | Converts objects to a transportable representation; returned objects may lack original methods |

| Technology | Default port | Purpose |
| --- | --- | --- |
| WinRM HTTP | TCP 5985 | WSMan transport used in this lab |
| WinRM HTTPS | TCP 5986 | WSMan over TLS |
| RDP | TCP/UDP 3389 | Graphical desktop access |
| SSH | TCP 22 | Remote shell; supported by PowerShell 7 remoting |

## 3. Commands used

On SERVER1 (read-only):

```powershell
winrm enumerate winrm/config/listener
```

On Aero (connectivity and local configuration):

```powershell
Test-NetConnection 192.168.100.10 -Port 5985
Test-WSMan -ComputerName 192.168.100.10
Get-Item WSMan:\localhost\Client\TrustedHosts
Set-Item WSMan:\localhost\Client\TrustedHosts -Value "192.168.100.10"
Get-Item WSMan:\localhost\Client\TrustedHosts
```

Use elevated PowerShell for TrustedHosts changes; start the local WinRM service if necessary. Set-Item replaces the value. Preserve existing entries on systems where the list is not empty. Confirm only a known, intended destination.

Interactive session:

```powershell
Enter-PSSession -ComputerName 192.168.100.10 -Credential SERVER1\Administrator
hostname
whoami
$env:COMPUTERNAME
Get-Location
$PSVersionTable
Get-Service -Name WinRM, TermService
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, LastBootUpTime
Exit-PSSession
hostname
```

Non-interactive execution from Aero:

```powershell
Invoke-Command -ComputerName 192.168.100.10 -Credential SERVER1\Administrator -ScriptBlock { hostname; whoami; Get-Service -Name WinRM }
hostname
```

## 4. Additional command reference (not executed)

| Command | Purpose |
| --- | --- |
| `Enable-PSRemoting` | Configure a computer to receive PowerShell remote commands; may change services, listeners, firewall and endpoints |
| `New-PSSession` | Create reusable remote session |
| `Get-PSSession` | List sessions in the current PowerShell environment |
| `Remove-PSSession` | Close and remove a session |
| `Invoke-Command -Session` | Execute a script block using an existing session |
| `Clear-Item WSMan:\localhost\Client\TrustedHosts` | Clear the list; cleanup here because it was originally empty |

Multiple-server execution with `Invoke-Command -ComputerName SERVER1, SERVER2, SERVER3` is a later scenario; suitable DNS, authentication, network access and endpoint authorization must exist on each target.

## 5. Authentication and trust

| Concept | Meaning |
| --- | --- |
| Kerberos | Normally mutual authentication in a domain with valid service identities |
| NTLM | Challenge-response authentication usable with local accounts |
| Negotiate | Selects an available mechanism, commonly Kerberos or NTLM |
| TrustedHosts | Client-side exception list; not proof of server identity or permission |
| HTTPS | TLS transport; trusted matching certificate provides server identity assurance |
| Authentication | Establish account identity |
| Authorization | Determine allowed endpoint access and actions |
| Credential | Account supplied to the remote connection; use a secure prompt for the password |

WinRM HTTP can use message-level encryption with NTLM/Kerberos; HTTPS adds TLS. Do not enable Basic over HTTP or AllowUnencrypted to work around trust errors. The negotiated mechanism and encryption settings were not independently inspected here.

| TrustedHosts value | Scope |
| --- | --- |
| Empty | Original lab value |
| `192.168.100.10` | Single destination used in the exercise |
| `192.168.100.*` | Wildcard range; broader than required |
| `*` | All destinations; avoid |

## 6. Observed results

| Item | Value |
| --- | --- |
| SERVER1 WinRM | Running / Automatic |
| Aero WinRM before changes | Stopped / Manual |
| Aero WinRM after start | Running / Manual |
| Listener | HTTP, 5985, Address `*`, URLPrefix `wsman` |
| Public HTTP-In rule | Enabled, Allow, Local subnet |
| Domain/Private HTTP-In rule | Enabled, Allow, Any |
| Compatibility rule | Disabled |
| TCP test | True via VMnet1 |
| WSMan identity | Microsoft Corporation; OS: 0.0.0 SP: 0.0 Stack: 3.0 |
| Initial remoting | PSRemotingTransportException / CreateRemoteRunspaceFailed |
| TrustedHosts after change | 192.168.100.10 |
| Interactive remote identity | SERVER1 / server1\administrator |
| Non-interactive remote identity | SERVER1 / server1\administrator |
| PSComputerName | 192.168.100.10 |
| Local hostname after invocation | Aero |
| Remote Desktop | Disabled |
| Remote TermService | Running |

## 7. PowerShell version fields

| Field | Meaning | Observed |
| --- | --- | --- |
| PSVersion | Shell engine | 5.1.26100.7462 |
| PSEdition | Shell edition | Desktop |
| BuildVersion | Build | 10.0.26100.7462 |
| CLRVersion | .NET runtime | 4.0.30319.42000 |
| WSManStackVersion | WSMan stack | 3.0 |
| PSRemotingProtocolVersion | PSRP version | 2.3 |
| SerializationVersion | Serialization format version | 1.1.0.1 |

`PSComputerName` identifies the source of a remoted result. `Get-Location` inside an interactive session reports the remote path. `Test-WSMan` without authentication can report OS version zeros; this is not an OS failure.

## 8. Troubleshooting checklist

| Symptom | First checks |
| --- | --- |
| TCP 5985 fails | IP, VMnet1, listener, firewall, network profile |
| TCP succeeds; WSMan fails | WinRM service, listener, protocol response |
| HTTPS or TrustedHosts required | Workgroup/IP connection, server identity and client trust |
| Access denied | Credentials, endpoint permissions, local account restrictions |
| Wrong computer results | Prompt, hostname, whoami, PSComputerName |
| Methods unavailable on returned object | Serialization; execute operation remotely |
| RDP disabled but TermService running | Distinguish service state, remote-access settings and firewall |

Successful TCP and WSMan tests do not prove authenticated PowerShell access. A generic CreateRemoteRunspaceFailed error must be interpreted with the full message. TrustedHosts does not grant privileges.
