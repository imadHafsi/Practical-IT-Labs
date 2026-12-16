# Remote Desktop Protocol — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. GUI navigation

| Task | Tool / location |
| --- | --- |
| Enable RDP | Server Manager > Local Server > Remote Desktop |
| Client | `mstsc` |
| Services | `services.msc` |
| Registry | `regedit` |
| Listening ports | `resmon` > Network |
| Firewall rules | `wf.msc` > Inbound Rules > Scope |
| Local groups | `compmgmt.msc` > Local Users and Groups |
| Logon rights | `secpol.msc` > Local Policies > User Rights Assignment |
| Machine certificate | `certlm.msc` > Remote Desktop > Certificates |
| Sessions | Task Manager > Users |
| Logs | `eventvwr.msc` |

## 2. Configuration and protocols

| Item | Meaning |
| --- | --- |
| TCP 3389 | Default RDP connection port |
| UDP 3389 | Optional RDP transport used alongside TCP |
| NLA | Authenticate before establishing a full desktop session |
| TLS | Protects traffic in transit; certificate trust is a separate check |
| CredSSP | Credential Security Support Provider used for NLA |
| TermService | Remote Desktop Services |
| SessionEnv | Remote Desktop Configuration |
| UmRdpService | User-mode device/port redirection service |
| fDenyTSConnections | 1 = deny RDP connections; 0 = allow, subject to other settings |
| Remote IP scope | Source address allowed by this firewall rule |

Wireshark display filter:

```text
tcp.port == 3389 || udp.port == 3389
```

Read-only PowerShell commands used in baseline inspection:

```powershell
Get-Service -Name TermService, SessionEnv, UmRdpService |
    Select-Object Name, DisplayName, Status, StartType
Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server" `
    -Name fDenyTSConnections | Select-Object fDenyTSConnections
```

Additional diagnostic command (reference, not a recorded result):

```powershell
Test-NetConnection 192.168.100.10 -Port 3389
```

## 3. Logon rights

Authentication verifies identity; authorization determines whether access is permitted. Membership in Remote Desktop Users grants no administrative rights by itself. The effective Deny logon right overrides Allow. A fresh logon is needed to evaluate changed group membership.

| Logon Type | Meaning |
| --- | --- |
| 2 | Interactive |
| 3 | Network |
| 10 | RemoteInteractive |

| Event | Channel | Meaning |
| --- | --- | --- |
| 4624 | Security | Successful logon; inspect Type and account |
| 4625 | Security | Failed logon; inspect Status and Sub Status |
| 4634 | Security | Logon session ended |
| 4647 | Security | User initiated logoff |
| 4672 | Security | Special privileges assigned |
| 4732 | Security | Member added to security-enabled local group |
| 4733 | Security | Member removed from local group (reference, not captured here) |
| 4776 | Security | NTLM credential validation |
| 1149 | RemoteConnectionManager/Operational | RDP authentication succeeded |
| 21 | LocalSessionManager/Operational | Session logon succeeded |
| 22 | LocalSessionManager/Operational | Shell start notification |
| 23 | LocalSessionManager/Operational | Session logoff succeeded |
| 24 | LocalSessionManager/Operational | Session disconnected |
| 25 | LocalSessionManager/Operational | Session reconnected (including LOCAL) |

Event 4776 error 0x0 means successful credential validation. Status 0xC000015B in Event 4625 means the requested logon type was not granted; it does not by itself identify which policy caused the denial.

## 4. Event Viewer XML filters

Open Security > Filter Current Log > XML > Edit query manually. Successful Ahmed RDP logons:

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[EventID=4624]] and
      *[EventData[Data[@Name='TargetUserName']='Ahmed' and
      Data[@Name='TargetDomainName']='SERVER1' and Data[@Name='LogonType']='10']]
    </Select>
  </Query>
</QueryList>
```

Ahmed authentication and logon events:

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[(EventID=4624 or EventID=4625 or EventID=4776)]] and
      *[EventData[Data[@Name='TargetUserName']='Ahmed']]
    </Select>
  </Query>
</QueryList>
```

The previous filter was used in the exercise. Event schemas differ: inspect Details > XML to confirm the account field for each provider/version. An alternative is to filter event IDs alone and inspect the account manually if a record is missed.

Search for the original administrator logoff (executed, zero matching results):

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[EventID=4634]] and
      *[EventData[Data[@Name='TargetLogonId']='0x1298e4d']]
    </Select>
  </Query>
</QueryList>
```

`System` contains event metadata; `EventData` contains provider-specific values. `Data[@Name='...']` selects the field by its Name attribute. `and` requires both conditions; `or` accepts either. String comparisons are case-sensitive; use the value as represented in the event XML. A query returning zero results is not proof that the underlying action never happened.

Correlate events by account, source, timestamp and Logon ID where available. Do not confuse Logon ID with desktop Session ID.

## 5. Troubleshooting

| Symptom | Check |
| --- | --- |
| Generic cannot connect | IP, TCP reachability, listener, firewall scope |
| RDP disabled | Server Manager, registry and services |
| Certificate warning | Issuer, name, validity, thumbprint via trusted console |
| Invalid credentials | Account name, local domain, Event 4776 |
| User not authorized | Group membership and user rights |
| Type 10 failure / 0xC000015B | Allow and Deny policies |
| Lost connection | Events 24/25 and Task Manager |
| User signed out | Events 4647/23 and matching logon/session identifiers |

## 6. Final configuration reference

| Item | State |
| --- | --- |
| Remote Desktop | Enabled, observed |
| NLA | Enabled during activation |
| Firewall | Enabled, no disabling performed |
| Remote Desktop Users | Empty, verified after rollback |
| Deny RDP logon policy | Empty, verified after rollback |
| Intended remote IP scope | 192.168.100.1; final restoration not confirmed |

Never expose TCP 3389 directly to the internet as a convenience. Use controlled management access and appropriate authentication and certificate trust in enterprise environments.

## 7. Connection and security concepts

| Term | Revision note |
| --- | --- |
| RDP | Remote graphical access; applications run on the server. |
| TPKT / X.224 | Initial framing and connection request/confirmation over TCP. |
| RDP Negotiation | Client advertises capabilities; server selects security protocol. |
| TCP | Reliable ordered transport; SYN, SYN/ACK, ACK. |
| UDP | Optional transport for interactive traffic; no built-in reliable delivery guarantee. |
| TLS | Protected channel; trust and identity validation remain essential. |
| CredSSP / NLA | Protected early user authentication before full desktop access. |
| NTLM / Negotiate | NTLM validates credentials; Negotiate selects an available authentication mechanism. |
| RSA / SHA-256 | Public-key algorithm and hash used in the certificate signature, respectively. |
| Certificate thumbprint | Digest identifying a certificate; compare via a trusted channel. |
| Self-signed certificate | Not automatically trusted; do not blindly accept warnings. |
| Access token | Security identity, group SIDs and privileges. |
| Elevated Token | Indicates elevation of the logon context, not a complete membership inventory. |
| Logon ID / Session ID | Security context identifier / Windows user session identifier. |

| Operation | Session state | Applications | Event |
| --- | --- | --- | --- |
| Disconnect | Normally retained | Continue running | 24 |
| Reconnect | Existing session resumed | Available if retained | 25 |
| Sign Out | Terminated | Closed | 23, 4647; 4634 where observed |

## 8. Failure codes and diagnostic reasoning

| NTSTATUS | Meaning |
| --- | --- |
| 0xC000006D | Generic logon failure |
| 0xC000006A | Incorrect password |
| 0xC0000064 | Account does not exist |
| 0xC0000072 | Account disabled |
| 0xC0000234 | Account locked out |
| 0xC000015B | Requested logon type not granted (observed) |

Read Status and Sub Status together; the specific cause may appear in Sub Status. Only 0xC000015B was observed in the explicit denial test. The other failure codes are reference material, not additional tests.

Start with reachability and service/listener, then firewall, certificate, authentication, authorization and session. Verify by a new connection when necessary, not just by an existing session. Keep console access for rollback. Event 4624 Type 3 alone does not establish desktop access; Type 10 and session events provide stronger evidence. Event 25 may have source LOCAL. A successful credential validation can coexist with a failed interactive logon.
