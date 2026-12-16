# PowerShell Remoting — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This exercise uses Aero and SERVER1 on the existing host-only VMware network. Keep VMware Console available as a local recovery path. Use Windows PowerShell 5.1; administrative elevation is required for local service and TrustedHosts changes. The results below distinguish what I observed from reference concepts and cleanup.

## Concepts and connection overview

PowerShell Remoting executes commands in a remote PowerShell environment and returns their output to the client. Unlike RDP, it does not require a graphical desktop session. It is useful for inventory, service checks, troubleshooting and repetitive administration, including Server Core. RDP is useful when an application or troubleshooting task needs a graphical interface. VMware Console provides hypervisor-level access even when remote network services are unavailable.

| Component | Purpose |
| --- | --- |
| PowerShell Remoting | Remote command and session management |
| PSRP (PowerShell Remoting Protocol) | Transports PowerShell commands, streams, objects and session information |
| WS-Management (WS-Man) | Standard remote management protocol |
| WinRM (Windows Remote Management) | Windows implementation of WS-Management |
| HTTP / HTTPS | Transport for WS-Management; TCP 5985 / 5986 by default |
| Session endpoint | Server-side configuration defining the PowerShell environment and who can use it |

```mermaid
flowchart TD
 A[Aero PowerShell client] --> B[PSRP over WS-Management]
 B --> C[HTTP over TCP 5985]
 C --> D[SERVER1 firewall and WinRM listener]
 D --> E[Authentication and endpoint authorization]
 E --> F[Remote PowerShell execution]
 F --> G[Serialized results returned to Aero]
```

This is a conceptual view, not a packet trace. PowerShell 7 also supports SSH-based remoting, but this exercise uses Windows PowerShell 5.1 and WinRM. SSH typically uses TCP 22, while RDP uses TCP 3389 and may also use UDP 3389. These services are independently configurable.

## 1. Inspect WinRM on the client and server

Open Services (`services.msc`) and inspect Windows Remote Management (WS-Management), internal name `WinRM`. The first screenshot was taken on Aero, not SERVER1; the different states were therefore not a contradiction.

![Aero WinRM stopped](evidence/baseline/01-aero-winrm-stopped.webp)

![SERVER1 WinRM running](evidence/baseline/02-server1-winrm-running.webp)

| Property | Aero | SERVER1 |
| --- | --- | --- |
| Service state | Stopped | Running |
| Startup type | Manual | Automatic |
| Executable | `svchost.exe -k NetworkService -p` | `svchost.exe -k NetworkService -p` |

Manual startup does not mean Disabled; it allows the service to be started when needed. `svchost.exe` hosts Windows services. The command line identifies the NetworkService service-host group; the actual Log On account was not separately inspected. The server must have a running WinRM service to accept WinRM requests. The client can initiate requests without its own WinRM service running, as verified later, although local WSMan configuration access may require starting it.

## 2. Inspect Server Manager and disable RDP

On SERVER1 open Server Manager > Local Server. Remote Management and Remote Desktop were initially Enabled, Remote SSH Access Disabled, and Microsoft Defender Firewall Public: On. The Ethernet0 address was `192.168.100.10` with IPv6 enabled.

![initial Server Manager](evidence/baseline/03-server-manager-initial.webp)

I disabled Remote Desktop through Server Manager before the remoting exercise. Remote Management remained Enabled. This establishes that RDP and WinRM configuration are independent. The screenshots have the Product ID obscured for publication.

![RDP disabled](evidence/baseline/04-rdp-disabled.webp)

Windows Server normally has remoting configured by default. Rather than running `Enable-PSRemoting` unnecessarily, inspect the existing service, listener and firewall configuration. That command can start WinRM, configure a listener, adjust firewall rules and register or enable session configurations; it is not just a connectivity test. It was not run in this exercise.

## 3. Inspect WinRM listeners

On SERVER1, open elevated Windows PowerShell and run the read-only command:

```powershell
winrm enumerate winrm/config/listener
```

![HTTP listener](evidence/configuration/01-http-listener.webp)

| Field | Observed value | Meaning |
| --- | --- | --- |
| Address | `*` | Configured to cover all eligible local addresses |
| Transport | HTTP | Listener transport |
| Port | 5985 | Default WinRM HTTP port |
| Hostname | Empty | No hostname specified in this listener configuration |
| Enabled | true | Listener enabled |
| URLPrefix | wsman | WS-Management URL path |
| CertificateThumbprint | Empty | No TLS certificate bound to this HTTP listener |
| ListeningOn | See below | Actual local addresses reported by WinRM |

The reported ListeningOn values were `127.0.0.1`, `192.168.100.10`, `::1` and `fe80::642c:ddbe:a350:3936%2`. The first and third are IPv4 and IPv6 loopback; the last is IPv6 link-local with interface zone index 2. Address is the configured selector; ListeningOn reports actual addresses. Only one HTTP listener was returned, not an HTTPS listener.

The endpoint URL for the lab is `http://192.168.100.10:5985/wsman`. This is a management protocol endpoint, not an ordinary website. A listener does not prove that the firewall permits inbound traffic, or that a user has permission to create a PowerShell session.

## 4. Inspect firewall rules

Open Windows Defender Firewall with Advanced Security (`wf.msc`) > Inbound Rules. Locate the Windows Remote Management entries.

![WinRM firewall rules](evidence/configuration/02-winrm-firewall-rules.webp)

| Rule | Profile | Enabled | Action | Local address | Remote address |
| --- | --- | --- | --- | --- | --- |
| Windows Remote Management (HTTP-In) | Public | Yes | Allow | Any | Local subnet |
| Windows Remote Management (HTTP-In) | Domain, Private | Yes | Allow | Any | Any |
| Windows Remote Management — Compatibility Mode | All | No | Allow | Any | Any |

The Public profile was active, so its Local subnet scope was relevant to Aero. Any means the rule itself does not restrict source IP. The legacy HTTP compatibility listener can use port 80; it is not required for modern TCP 5985 connections. The screenshot does not display the protocol/port columns, so the port of the individual rules was not separately verified in their properties. Actual TCP 5985 accessibility was tested next. I left all firewall rules unchanged.

## 5. Test connectivity from Aero

Before modifying local WinRM settings, run on Aero:

```powershell
Test-NetConnection 192.168.100.10 -Port 5985
Test-WSMan -ComputerName 192.168.100.10
```

![TCP and WSMan results](evidence/connectivity/01-tcp-and-wsman.webp)

| TCP field | Actual result |
| --- | --- |
| ComputerName / RemoteAddress | 192.168.100.10 |
| RemotePort | 5985 |
| InterfaceAlias | VMware Network Adapter VMnet1 |
| SourceAddress | 192.168.100.1 |
| TcpTestSucceeded | True |

`Test-NetConnection` establishes whether a TCP connection can be made. `Test-WSMan` sends a WS-Management identification request; it checks protocol response rather than just a listening port.

| WSMan field | Actual result |
| --- | --- |
| wsmid | `http://schemas.dmtf.org/wbem/wsman/identity/1/wsmanidentity.xsd` |
| ProtocolVersion | `http://schemas.dmtf.org/wbem/wsman/1/wsman.xsd` |
| ProductVendor | Microsoft Corporation |
| ProductVersion | OS: 0.0.0 SP: 0.0 Stack: 3.0 |

The OS and service-pack zeros are expected for an unauthenticated identification request; they are not the installed OS version. Stack 3.0 is the WS-Management stack version, not the PowerShell version. Neither command establishes that credentials are valid or that the remote PowerShell endpoint authorizes the user.

## 6. Workgroup authentication and the initial failure

Kerberos normally provides mutual authentication in an Active Directory environment with appropriate service identities. NTLM provides challenge-response authentication and can be used with local workgroup accounts. Negotiate chooses an available authentication mechanism, normally preferring Kerberos and falling back to NTLM when necessary. In this lab the machines are in WORKGROUP and the target is specified by IP, so ordinary domain Kerberos is unavailable. NTLM through Negotiate is the expected mechanism, but the negotiated mechanism was not independently verified with logs or packet analysis.

WinRM over HTTP is not automatically equivalent to plaintext PowerShell traffic: supported authentication mechanisms such as NTLM and Kerberos can provide message-level encryption. HTTPS adds TLS transport protection and, when the certificate is trusted and matches the destination, server identity verification. Do not enable Basic Authentication over HTTP or AllowUnencrypted to solve trust problems. The values of those settings were not independently inspected in this exercise.

On Aero, I first tried the connection without modifying TrustedHosts:

```powershell
Enter-PSSession -ComputerName 192.168.100.10 -Credential SERVER1\Administrator
```

The credential prompt requests the server account password; do not put the password into command history or screenshots.

![initial trust failure](evidence/authentication/01-initial-trust-error.webp)

The WinRM client reported that HTTPS or a TrustedHosts entry was needed when Kerberos was not used or the client was not domain joined. The exception was `PSRemotingTransportException`, category `InvalidArgument`, and fully qualified error ID `CreateRemoteRunspaceFailed`. This generic error ID alone is not a diagnosis; the message supplied the relevant detail. Earlier TCP and WSMan tests had passed. The failure did not establish whether the supplied password was valid.

Authentication establishes the identity of the account; authorization determines whether that identity can use the endpoint and perform a command. Server identity assurance is a separate concern: the client must know which machine it is sending credentials to.

## 7. Configure TrustedHosts on Aero

TrustedHosts is a client-side, machine-wide list of destinations for which the normal server identity verification requirement can be relaxed. It does not configure inbound firewall access, grant privileges or verify that the IP actually belongs to the intended server. A trusted HTTPS certificate is preferable when server identity needs to be established without Kerberos. A narrowly scoped entry is acceptable for this isolated lab; never use `*` casually.

On Aero, open `services.msc`, start Windows Remote Management and retain Manual startup. This was needed for local WSMan configuration access, not for enabling inbound remoting on Aero. No client listener or inbound firewall rule was deliberately created.

![Aero service started](evidence/authentication/02-aero-winrm-started.webp)

Open elevated Windows PowerShell and inspect the existing value before modifying it:

```powershell
Get-Item WSMan:\localhost\Client\TrustedHosts
```

![empty TrustedHosts](evidence/authentication/03-trustedhosts-empty.png)

`WSMan:` is a PowerShell provider exposing management settings as a hierarchical path. `localhost` means the computer where the shell is running, `Client` means outgoing client configuration and `TrustedHosts` is the specific setting. `Get-Item` reads the value. The Value column was empty. Since there were no pre-existing entries, I could safely replace it with a single target:

```powershell
Set-Item WSMan:\localhost\Client\TrustedHosts -Value "192.168.100.10"
Get-Item WSMan:\localhost\Client\TrustedHosts
Enter-PSSession -ComputerName 192.168.100.10 -Credential SERVER1\Administrator
```

I confirmed the security warning with `Y`. It explicitly warns that hosts on the list might not be authenticated and that credential information might be sent to them. I verified the exact IP entry and entered the remote session successfully.

![configured TrustedHosts and session](evidence/authentication/04-trustedhosts-and-session.webp)

`Set-Item -Value` replaces the list; on a system with existing entries, preserve the original configuration before changing it. The successful retry after the targeted change supports the original diagnosis. No firewall or server listener change was needed.

## 8. Verify the interactive session

The prompt changed from `PS C:\WINDOWS\system32>` to `[192.168.100.10]: PS C:\Users\Administrator\Documents>`. Commands typed in that interactive session run on the server, not on Aero. The account is the server's local Administrator, not an Aero account or domain account.

```powershell
hostname
whoami
$env:COMPUTERNAME
Get-Location
$PSVersionTable
```

![remote context](evidence/remote-execution/01-interactive-context.webp)

| Command / property | Observed value |
| --- | --- |
| hostname | SERVER1 |
| whoami | server1\administrator |
| COMPUTERNAME | SERVER1 |
| Location | `C:\Users\Administrator\Documents` |
| PSVersion | 5.1.26100.7462 |
| PSEdition | Desktop |
| BuildVersion | 10.0.26100.7462 |
| CLRVersion | 4.0.30319.42000 |
| WSManStackVersion | 3.0 |
| PSRemotingProtocolVersion | 2.3 |
| SerializationVersion | 1.1.0.1 |

`hostname` is a native command, `whoami` reports the executing identity, `$env:COMPUTERNAME` reads an environment variable and `Get-Location` shows the remote working directory. PSVersion is the engine version; Desktop indicates Windows PowerShell here. CLRVersion identifies the .NET Framework runtime. PSRemotingProtocolVersion is not the WinRM stack version. SerializationVersion identifies the remoting serialization format version. PSCompatibleVersions lists compatible PowerShell versions; the screenshot truncates that list.

PowerShell usually works with objects rather than plain text. Remoting serializes output for transmission and deserializes it on the client. Many returned objects represent a snapshot of remote properties rather than live objects with all original methods. To perform an operation on a remote object, execute the relevant method or cmdlet on the remote side instead of assuming the returned object can control the server.

## 9. Read server information remotely

Inside the same session, run:

```powershell
Get-Service -Name WinRM, TermService
Get-CimInstance Win32_OperatingSystem |
    Select-Object Caption, Version, LastBootUpTime
```

![remote services and OS](evidence/remote-execution/02-remote-system-information.webp)

| Property | Observed result |
| --- | --- |
| TermService | Running |
| WinRM | Running |
| Caption | Microsoft Windows Server 2025 Standard Evaluation |
| Version | 10.0.26100 |
| LastBootUpTime | 15/12/2026 17:20:41 |

CIM (Common Information Model) provides structured management information; `Win32_OperatingSystem` is a Windows management class. Here the CIM query runs locally on SERVER1 within the remote session; it is not a separate remote CIM connection from Aero. `Select-Object` limits the returned properties. The commands are read-only.

TermService was running although Server Manager showed RDP disabled. Running service, remote-access policy and firewall access are separate conditions. A running service does not prove that RDP is available to remote clients. No new RDP connection was attempted during this lesson.

## 10. Return to the local shell and run a script block

Exit the interactive session and check the local hostname:

```powershell
Exit-PSSession
hostname
```

The supplied screenshot starts with the local prompt and `hostname` returning Aero; it does not show the actual Exit-PSSession command. The return to the local execution context is verified.

From the local shell run:

```powershell
Invoke-Command -ComputerName 192.168.100.10 -Credential SERVER1\Administrator -ScriptBlock { hostname; whoami; Get-Service -Name WinRM }
hostname
```

![Invoke-Command result](evidence/remote-execution/03-invoke-command.webp)

`-ComputerName` identifies the remote target, `-Credential` supplies the account and `-ScriptBlock` contains commands to execute remotely. Semicolons separate statements; a multiline script block is also valid. A backtick at the end of a line can continue a command, but is unnecessary inside the script block.

The returned hostname was SERVER1, the identity was `server1\administrator`, and WinRM was Running. `PSComputerName` on the service result identified `192.168.100.10`. This metadata helps associate structured results with their origin, especially in multi-server administration. The final `hostname` returned Aero.

| Feature | Enter-PSSession | Invoke-Command with ComputerName |
| --- | --- | --- |
| Mode | Interactive | Non-interactive |
| Prompt | Remote until exit | Local prompt returns after execution |
| Execution | Commands entered one at a time | Script block on one or more targets |
| Session | Temporary when created by ComputerName | Temporary for this invocation |
| Typical use | Exploration and troubleshooting | Repetitive checks and automation |

For later reference, `New-PSSession` creates a reusable session, `Get-PSSession` lists sessions in the current PowerShell environment, and `Remove-PSSession` closes/removes them. `Invoke-Command -Session` can reuse a session instead of creating a temporary one. These commands and multiple-target execution were discussed but not tested.

## 11. Troubleshooting and security review

Start with the lowest relevant layer rather than changing multiple settings at once.

| Layer | Check | Lab result |
| --- | --- | --- |
| Network / TCP | Test-NetConnection, target IP, interface, port | Passed |
| Management protocol | Test-WSMan, service, listener | Passed |
| Authentication / trust | Workgroup, account, HTTPS or TrustedHosts | Initial failure; resolved |
| Authorization | Account and endpoint permissions | Administrator session succeeded |
| Execution | Remote context, command syntax, output | Interactive and non-interactive passed |

If TCP fails, check addressing, network reachability, listener and firewall. If TCP succeeds but WSMan fails, inspect the protocol endpoint and service. If the trust error appears, do not disable the firewall or weaken encryption; inspect the target identity and client trust settings. Access denied may involve credentials, endpoint ACLs, user rights or remote UAC restrictions for local accounts; do not change token-filter policies blindly. If a command fails inside a working session, check its syntax, permissions and remote environment.

Keep the firewall enabled and restrict management sources to necessary hosts or networks. Prefer Kerberos in a properly configured domain or HTTPS with a validated certificate when appropriate. Use least privilege and delegated endpoints rather than unrestricted administrator access for routine production operations. This lab used Administrator to learn the mechanism, not to demonstrate a production authorization model. No authentication auditing, HTTPS listener setup, delegated endpoint configuration or multi-server experiment was performed.

## 12. Configuration restoration

The temporary Aero configuration is no longer needed for this exercise. Because the original TrustedHosts list was empty, the cleanup command on Aero in elevated Windows PowerShell is:

```powershell
Clear-Item WSMan:\localhost\Client\TrustedHosts
```

I then restored the WinRM service to Stopped on Aero, retaining Manual startup. Leave SERVER1 WinRM Running / Automatic and Remote Management Enabled, as observed before the exercise. RDP was intentionally disabled for this lesson. No requirement was given to re-enable it.

| Setting | Before restoration | Final state (reported) |
| --- | --- | --- |
| Aero TrustedHosts | 192.168.100.10 | Empty |
| Aero WinRM | Running / Manual | Stopped / Manual |
| SERVER1 WinRM | Running / Automatic | Unchanged |
| SERVER1 Remote Management | Enabled | Unchanged |
| SERVER1 Remote Desktop | Disabled | Unchanged |

Restoration completed.
