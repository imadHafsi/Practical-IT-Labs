# Remote Desktop Protocol — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

Use SERVER1 and Aero on the existing host-only network. Keep VMware Console available while modifying remote access. The following steps reproduce the exercise; the results are from the supplied evidence, not assumed outcomes.

## Concepts and connection overview

RDP is a remote interactive access protocol. Applications execute on SERVER1; Aero sends keyboard and mouse input and receives graphical updates. Clipboard, drives and printers can also be redirected if permitted. This differs from VMware Console, which provides access through the hypervisor, and PowerShell Remoting, which provides remote command execution without a graphical desktop. Remote Desktop for administration is not the same as deploying the RD Session Host role for production multi-user application delivery.

The following is a simplified connection model, not an exact packet-by-packet sequence:

```mermaid
flowchart TD
 A[TCP connection] --> B[TPKT / X.224 and RDP negotiation]
 B --> C[TLS protected channel]
 C --> D[CredSSP / NLA authentication]
 D --> E[Remote logon rights]
 E --> F[Windows desktop session]
 F --> G[Interactive data over TCP and optional UDP]
```

Each layer can fail independently. A reachable port does not prove that credentials, certificate trust or remote logon permissions are valid.

## 1. Inspect the baseline

Open Server Manager > Local Server and inspect Remote Desktop. Open Services (`services.msc`) and inspect Remote Desktop Services (TermService), Remote Desktop Configuration (SessionEnv) and Remote Desktop Services UserMode Port Redirector (UmRdpService). All three were Stopped / Manual.

![services stopped](evidence/baseline/02-services-stopped.png)

![registry powershell disabled](evidence/baseline/03-registry-powershell-disabled.png)

Open `regedit` and inspect `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Terminal Server`. The DWORD `fDenyTSConnections` was 1. Do not edit the registry directly for this exercise. Open Resource Monitor (`resmon`) > Network > Listening Ports, and Windows Defender Firewall with Advanced Security (`wf.msc`) > Inbound Rules. Port 3389 was not observed and the five displayed RDP-related rules were disabled.

![registry gui disabled](evidence/baseline/04-registry-gui-disabled.webp)

![listening ports before](evidence/baseline/05-listening-ports-before.webp)

![firewall rules disabled](evidence/baseline/06-firewall-rules-disabled.webp)

### What the baseline tells me

| Component | Purpose |
| --- | --- |
| TermService | Accepts remote interactive connections and manages Remote Desktop Services sessions. |
| SessionEnv | Supports RDP session configuration and related maintenance. |
| UmRdpService | Supports user-mode redirection of devices and ports. |
| Manual startup | A service can start on demand; Manual does not mean Disabled. |
| Registry DWORD | A 32-bit configuration value; fDenyTSConnections controls whether remote connections are denied. |
| Listening port | A local transport endpoint ready to receive traffic; firewall rules separately control access. |

IPv4 unspecified and IPv6 unspecified in Resource Monitor indicate wildcard bindings, not an internet-facing address. A listener on all interfaces is not proof of network reachability. Port 5985 was visible before RDP activation; that is the usual WinRM HTTP port, which will be examined in the next lab. Remote Management in Server Manager is separate from Remote Desktop.

## 2. Enable Remote Desktop

In Server Manager > Local Server select Remote Desktop > Disabled. Choose Allow remote connections to this computer and keep NLA selected. Acknowledge the firewall exception warning and apply the change.

![enable rdp warning](evidence/activation/01-enable-rdp-warning.webp)

![firewall rules enabled](evidence/activation/02-firewall-rules-enabled.webp)

Refresh Server Manager and inspect the registry and services again. The DWORD became 0; all three services showed Running / Manual. Resource Monitor displayed TCP and UDP 3389 on IPv4 and IPv6, under `svchost.exe (termsvcs)`, PID 4356 at that time. The WebSocket rules remained disabled.

![registry enabled](evidence/activation/04-registry-enabled.webp)

![services running](evidence/activation/06-services-running.webp)

![port 3389 listening](evidence/activation/03-port-3389-listening.webp)

## 3. Connect and inspect packets

On Aero, start Wireshark on VMware Network Adapter VMnet1. Use the display filter `tcp.port == 3389 || udp.port == 3389`. Open `mstsc`, enter `192.168.100.10` and use the local Administrator account. Do not save credentials in a shared environment.

![credential prompt](evidence/network/01-credential-prompt.webp)

![initial negotiation](evidence/network/02-initial-negotiation.webp)

In the initial capture, packets 3–5 show SYN, SYN/ACK and ACK between 192.168.100.1:62496 and 192.168.100.10:3389. Packet 6 contains the RDP Negotiation Request over TPKT and X.224; the client advertises TLS, CredSSP and CredSSP with Early User Authorization Result. Packet 8 contains the RDP Negotiation Response. Packet 77 shows a server RST/ACK; the exact reason for the reset was not determined.

![negotiation request](evidence/network/03-negotiation-request.png)

![negotiation response](evidence/network/04-negotiation-response.webp)

In the subsequent screenshot, a connection from source port 57602 negotiated RDP and exchanged TLS 1.3 traffic before a client RST/ACK. Another connection from source port 57605 negotiated RDP and proceeded with TLS. The active-session screenshot shows both TLS application data and RDPUDP2 traffic. Encrypted application data cannot be interpreted as plaintext credentials from these screenshots.

![tls handshake](evidence/network/05-tls-handshake.webp)

![active tcp udp traffic](evidence/network/07-active-tcp-udp-traffic.webp)

The original [capture](captures/rdp-session.pcapng) is included. The separate [capture inventory](captures/capture-inventory.md) records a basic packet count; it is not a full protocol decode.

### Understanding the network layers

| Component | Function in this exercise |
| --- | --- |
| TCP SYN, SYN/ACK, ACK | Establish a reliable bidirectional transport connection. The client uses an ephemeral source port, the server uses 3389. |
| TPKT | Frames protocol data over TCP; its length field identifies the size of the framed message. |
| X.224 / COTP | Connection Request (CR) and Connection Confirm (CC) establish the initial protocol connection. |
| RDP Negotiation Request / Response | Advertise supported security protocols and select one for the connection. |
| TLS 1.3 | Negotiates cryptographic parameters and protects traffic in transit. |
| CredSSP | Uses a protected channel and authentication mechanisms to support credential delegation and NLA. |
| NLA | Requires authentication before a full desktop session is established; it does not itself grant logon rights. |
| RDPUDP2 | Wireshark's identification of RDP UDP transport traffic during the session. |

TCP provides ordered, reliable delivery through acknowledgments and retransmission. UDP does not provide these guarantees at the transport layer; RDP's own UDP mechanisms can provide suitable reliability where needed and reduce latency for interactive workloads. TCP remains important for connection establishment and control; the presence of UDP does not mean TCP was replaced. The session name RDP-Tcp#0 does not identify every transport used.

In packet 6 the requestedProtocols bitmask was 0x0000000b: TLS, CredSSP and CredSSP with Early User Authorization Result were advertised. These are capabilities, not proof that all were selected. Packet 8 is the response; the selected-protocol line is partly cropped, so I do not claim a complete decode from that image. TLS Client Hello and Server Hello identify negotiation; later Application Data is protected. In TLS 1.3 much of the handshake is encrypted after Server Hello. A compatibility Change Cipher Spec record is not proof that TLS 1.2 was used. A TCP RST ends a connection abruptly; it does not by itself establish the cause. The credential prompt alone does not demonstrate a successful authentication.

The saved capture contains 2,878 enhanced packet records, of which 2,874 involve TCP/UDP port 3389: 134 TCP and 2,740 UDP (95.3% of the port-3389 records). This describes the saved sample, not the normal ratio for every RDP session. See the capture inventory for directional counts.

## 4. Inspect the certificate warning

On the client select View certificate. The certificate was issued to and by SERVER1, valid from 14 December 2026 to 15 June 2027, RSA 2048, signature algorithm sha256RSA, with Server Authentication enhanced key usage. Its issuer was not trusted by the client.

![certificate warning](evidence/certificates/01-certificate-warning.webp)

![certificate general](evidence/certificates/02-certificate-general.webp)

![certificate details](evidence/certificates/03-certificate-details.webp)

![certificate key usage](evidence/certificates/04-certificate-key-usage.webp)

On SERVER1 open `certlm.msc` > Remote Desktop > Certificates. Open the certificate and compare Details > Thumbprint with the client. Both screenshots show `0aaa3e0d900d48f299bbaa249a7e7ab25174ee40`. Verify the certificate through a trusted local console before accepting a warning in the isolated lab. Do not blindly trust or install arbitrary certificates in the root store.

![client thumbprint](evidence/certificates/05-client-thumbprint.webp)

![server thumbprint](evidence/certificates/06-server-thumbprint.webp)

### Certificate and cryptography concepts

A certificate binds a public key to an asserted identity. The private key remains on the server and must be protected. TLS uses cryptographic authentication and negotiated symmetric session keys to protect application data; RSA 2048 in the certificate does not mean all RDP traffic is encrypted directly with RSA.

| Concept | Meaning |
| --- | --- |
| Encryption | Protects confidentiality by making data unreadable without the appropriate key. |
| Hash | Fixed-length digest used for integrity-related operations; hashing is not encryption. |
| Digital signature | Uses a private key to sign and the corresponding public key to verify authenticity and integrity. |
| RSA 2048 | Asymmetric public-key algorithm with a 2048-bit modulus in the observed certificate. |
| SHA-256 / sha256RSA | SHA-256 digest used with an RSA signature; distinct from the negotiated TLS cipher. |
| CA | Certificate authority that signs certificates; a client validates a chain to a trusted root. |
| Self-signed certificate | Signed with its own key; not automatically trusted by other computers. |
| Thumbprint | Hash of the encoded certificate, used to identify it; not its private key or a password. |
| Enhanced Key Usage | Identifies intended certificate purposes, here Server Authentication. |

The certificate warning concerns identity trust, not necessarily absence of encryption. Issuer and subject were both SERVER1; the warning and matching local certificate are consistent with a self-signed RDP certificate. The 40-character thumbprint is consistent with SHA-1 certificate identification, distinct from the SHA-256 signature algorithm. Matching a fingerprint through a trusted console verifies that the observed certificate matches the local one; it does not establish a trusted CA chain or prove all certificate validation checks passed. In production, use a certificate trusted by clients and connect using a name that matches its identity. Do not suppress warnings or import unverified certificates.

## 5. Correlate a successful administrator logon and sign-out

In Event Viewer > Windows Logs > Security inspect events 4776, 4624, 4672 and 4647. Under Applications and Services Logs > Microsoft > Windows inspect TerminalServices-RemoteConnectionManager/Operational and TerminalServices-LocalSessionManager/Operational.

| Time (15 Dec 2026) | Event | Observation |
| --- | --- | --- |
| 20:52:04 | 1149 | Authentication succeeded; Administrator; 192.168.100.1 |
| 20:52:06 | 4776 | NTLM credential validation, error 0x0 |
| 20:52:06 | 4624 | Type 10, elevated token Yes, Logon ID 0x1298E4D |
| 20:52:06 | 4672 | Special privileges, same Logon ID |
| 20:52:08 | 21 | Session logon succeeded, Session ID 2 |
| 20:52:08 | 22 | Shell start notification, Session ID 2 |
| 20:54:48 | 4647 | User-initiated logoff, Logon ID 0x1298E4D |
| 20:54:50 | 23 | Session logoff succeeded, Session ID 2 |

![event 4624 admin](evidence/session-logs/01-event-4624-admin.webp)

![event 4776 admin](evidence/session-logs/02-event-4776-admin.webp)

![event 4672 admin](evidence/session-logs/03-event-4672-admin.webp)

![event 1149](evidence/session-logs/04-event-1149.webp)

![event 21](evidence/session-logs/05-event-21.webp)

![event 22](evidence/session-logs/06-event-22.webp)

![event 4647](evidence/session-logs/08-event-4647.webp)

![event 23](evidence/session-logs/07-event-23.webp)

A matching Event 4634 was not found for this administrator Logon ID. Do not invent a missing event or infer an audit configuration failure from absence alone. Logon ID identifies a security logon context; Session ID identifies a desktop session. Events in different channels may be related without sharing the same identifier.

### Authentication, authorization and security contexts

Authentication verifies identity; authorization checks what that identity may do. In this workgroup lab, the local accounts are validated on SERVER1. Event 4776 with error 0x0 confirms NTLM credential validation. Negotiate is a security package that can select Kerberos or NTLM depending on the environment; the label alone does not prove which was selected. CredSSP is not a synonym for NTLM, and TLS is not a substitute for user authorization.

A Windows access token represents the security identity, group SIDs and privileges of a logon context. Elevated Token Yes indicates an elevated context; No does not alone prove that the account has no administrative group memberships. I used the observed membership and token fields together. Event 4672 records special privileges assigned to a logon, not proof that each privilege was exercised. Examples observed include SeDebugPrivilege, SeBackupPrivilege, SeRestorePrivilege and SeTakeOwnershipPrivilege. SYSTEM and NETWORK SERVICE are built-in service identities; the event's recording context is not necessarily the account logging in. NULL SID in a failed or unavailable subject field is not proof that the target account does not exist.

Logon Type 3 is network access; Type 10 is remote interactive access; Type 2 is local interactive access. A successful 4624 Type 3 is not proof that a desktop was opened. Logon IDs correlate security events on the same host within a boot; Session IDs identify Windows user sessions and can be reused. Correlate across channels using account, source and timestamps as well. A zero Logon GUID or source port in an event does not imply the connection used port zero. The administrator's observed Session 2 lasted 162 seconds between Events 21 and 23, not necessarily 162 seconds of active use. Events recorded in the same second do not establish exact internal processing order.

I searched for the missing matching 4634 manually and with the XML filter in the quick reference; the query returned zero results. Event 4647 records initiation of sign-out, 4634 the end of a security logon context, and 23 the successful end of the desktop session. The absence of one matching record does not invalidate the other evidence. I did not change auditing to force an event.

## 6. Disconnect and reconnect

In the Administrator RDP session open Notepad, type a test string without saving and inspect Task Manager > Users. Disconnect rather than sign out, access the VM console, then reconnect over RDP. Session ID 3 and the unsaved text persisted. The session name changed from RDP-Tcp#0 to Console and back. Process counts and memory usage changed slightly.

![initial rdp session](evidence/session-persistence/01-initial-rdp-session.webp)

![console session](evidence/session-persistence/02-console-session.webp)

![unsaved notepad](evidence/session-persistence/03-unsaved-notepad.webp)

![rdp reconnected notepad](evidence/session-persistence/05-rdp-reconnected-notepad.webp)

| Time (15 Dec 2026) | Event | Source | Session ID |
| --- | --- | --- | --- |
| 21:07:01 | 25 | LOCAL | 3 |
| 21:47:00 | 25 | 192.168.100.1 | 3 |
| 21:50:12 | 24 | 192.168.100.1 | 3 |
| 21:51:22 | 25 | LOCAL | 3 |
| 21:55:07 | 25 | 192.168.100.1 | 3 |

![event 25 local earlier](evidence/session-persistence/09-event-25-local-earlier.webp)

![event 25 rdp earlier](evidence/session-persistence/08-event-25-rdp-earlier.webp)

![event 24 disconnect](evidence/session-persistence/04-event-24-disconnect.webp)

![event 25 local final](evidence/session-persistence/07-event-25-local-final.webp)

![event 25 rdp final](evidence/session-persistence/06-event-25-rdp-final.webp)

The events are selected observations, not a complete session history. Event 25 can represent a local console reconnection, not just network access.

### Disconnect, reconnect and sign out

| Operation | Connection | User session | Applications / unsaved data | Event |
| --- | --- | --- | --- | --- |
| Disconnect | Closed | Normally retained | Normally remain available | 24 |
| Reconnect | Re-established | Existing session resumed | Available again if retained | 25 |
| Sign Out | Closed | Ended | Applications close; unsaved work may be lost | 23, 4647; 4634 where observed |

Session timeout policies can terminate disconnected sessions. I did not capture Task Manager in the disconnected state before console login, because the console login resumed Session 3. The matching Event 24 and subsequent Event 25, unchanged Session ID and unsaved Notepad text together support session persistence. Process counts alone would not prove it. The interval from 21:50:12 to 21:51:22 was 70 seconds; the interval between the first and last observed Event 25 was 48 minutes and 6 seconds, not continuous connected time. Event 22 indicates shell start notification, not proof that every desktop component is responsive; the actual RDP desktop screenshot provides separate evidence.

## 7. Inspect local rights and test implicit denial

Open Computer Management (`compmgmt.msc`) > Local Users and Groups. Remote Desktop Users was empty. Ahmed belonged to IT-Support and Users. In `secpol.msc` > Local Policies > User Rights Assignment, Allow log on through Remote Desktop Services contained Administrators and Remote Desktop Users; Deny log on through Remote Desktop Services was empty.

![rdp group empty](evidence/authorization/01-rdp-group-empty.webp)

![ahmed initial membership](evidence/authorization/04-ahmed-initial-membership.webp)

![allow policy](evidence/authorization/02-allow-policy.webp)

![deny policy empty](evidence/authorization/03-deny-policy-empty.webp)

Attempt RDP from Aero with `SERVER1\Ahmed` and the correct password. The client refused remote log-in because the account was not authorized.

![implicit denial](evidence/authorization/05-implicit-denial.webp)

At 10:49:44 on 16 December, Event 4776 showed successful credential validation (0x0), Event 4624 showed Type 3 with Logon ID `0x198AC1B`, and Event 4634 showed termination of that same network logon. No 4625 or 0xC000015B was observed in the supplied evidence for this attempt.

![security event list](evidence/authorization/06-security-event-list.webp)

![event 4776 ahmed](evidence/authorization/09-event-4776-ahmed.webp)

![event 4624 network](evidence/authorization/08-event-4624-network.webp)

![event 4634 network](evidence/authorization/07-event-4634-network.webp)

### Effective permissions

Group membership and User Rights Assignment are distinct. A group name such as IT-Support has no inherent administrative meaning. On SERVER1 the Allow policy includes Administrators and Remote Desktop Users; absence of a matching Allow right causes implicit denial even when Deny is empty. Explicit Deny overrides a matching Allow right. These checks are independent of valid credentials, network reachability and firewall rules. A fresh logon evaluates changed membership; an existing session should not be used to prove a new logon right.

## 8. Grant the minimum required access

In Computer Management > Groups > Remote Desktop Users, add Ahmed using Check Names. Do not add him to Administrators. Event 4732 at 10:56:39 identifies Administrator as the subject and Ahmed as the added member. The group section is cropped in the event screenshot; the group properties independently confirm membership.

![ahmed rdp membership](evidence/authorization/10-ahmed-rdp-membership.webp)

![event 4732](evidence/authorization/11-event-4732.webp)

Connect again from Aero using Ahmed. Task Manager showed Administrator in console session 5 and Ahmed in RDP session 6. The Security log showed Type 3 logons at 10:59:37 and 10:59:38, followed by Type 10 at 10:59:40, with Logon ID `0x19CE91A` and Elevated Token No. This establishes that remote access did not require a privileged token in this test.

![multiple user sessions](evidence/authorization/12-multiple-user-sessions.webp)

![event 4624 type3 first](evidence/authorization/14-event-4624-type3-first.webp)

![event 4624 type3 second](evidence/authorization/15-event-4624-type3-second.webp)

![event 4624 type10](evidence/authorization/13-event-4624-type10.webp)

## 9. Test explicit denial and restore user configuration

Sign out of Ahmed. From the Administrator console add only `SERVER1\Ahmed` to Deny log on through Remote Desktop Services; leave the group membership intact. Attempt a new RDP connection. The server sign-in screen refused the requested logon right.

![deny policy ahmed](evidence/authorization/16-deny-policy-ahmed.webp)

![explicit denial](evidence/authorization/17-explicit-denial.webp)

![event 4625](evidence/authorization/18-event-4625.webp)

Event 4625 at 11:15:10 recorded Ahmed, Type 10, status `0xC000015B`, substatus `0x0` and source 192.168.100.1. Nearby 4776 Audit Success and 4624 events were also visible; the displayed 4624 excerpt did not show Logon Type. The status identifies a missing effective logon right, not necessarily an explicit Deny rule by itself; the controlled configuration change establishes the cause here.

![explicit denial event list](evidence/authorization/19-explicit-denial-event-list.webp)

Remove Ahmed from the Deny policy and Remote Desktop Users. Both were confirmed empty. The intermediate allow-only retest and a final connection attempt were deliberately omitted to avoid repeating known behavior.

![deny policy restored](evidence/authorization/20-deny-policy-restored.webp)

![rdp group restored](evidence/authorization/21-rdp-group-restored.webp)

### Comparing the three authorization tests

| Test | Network authentication | Remote interactive access | Evidence |
| --- | --- | --- | --- |
| No RDP group membership | 4776 success, Type 3 logon | Denied | 4624 and 4634 share 0x198AC1B; client error |
| RDP group membership | Successful logon | Granted | Type 3 IDs 0x19C41C7 and 0x19C42F4; Type 10 ID 0x19CE91A; Elevated Token No |
| Group membership plus direct Deny | Nearby successful authentication events | Denied | 4625 Type 10, 0xC000015B |

The first refusal appeared in the client dialog and the explicit refusal appeared on the server sign-in screen. This suggests different stages of handling but does not establish the exact internal code path. Event 4625 identifies the failed logon type and reason, not the exact policy by itself. The controlled change provides the policy context. Event 4732 identifies the actor (Subject), the added account (Member) and the target group (Group); I verified group membership independently. Event 4733 is the corresponding removal audit event, but was not collected in this exercise. Administrator and Ahmed were observed in separate sessions (5 and 6); this is not evidence of a deployed production RD Session Host environment.

## 10. Restrict firewall scope and test a mismatch

From VMware Console open `wf.msc` > Inbound Rules > Remote Desktop - User Mode (TCP-In) > Scope. Local IP is the destination on SERVER1; Remote IP is the source. Initially both were Any IP address.

![scope baseline](evidence/firewall/01-scope-baseline.webp)

Under Remote IP address choose These IP addresses and add `192.168.100.1`. Leave Local IP unchanged. Apply equivalent scope to UDP-In and Shadow TCP-In as reported in the exercise. Keep the firewall and NLA enabled. Aero continued to connect.

![scope restricted](evidence/firewall/02-scope-restricted.webp)

Temporarily replace the TCP remote address with `192.168.200.1`. Aero still uses 192.168.100.1; the new connection failed with the generic Remote Desktop can't connect message.

![scope mismatch](evidence/firewall/05-scope-mismatch.webp)

![connection attempt](evidence/firewall/03-connection-attempt.webp)

![connection failure](evidence/firewall/04-connection-failure.webp)

Restore the source to `192.168.100.1` in every rule changed for the mismatch test. **This final restoration was instructed but is not confirmed by the evidence.** The negative test supports the scope diagnosis under the tested conditions; no firewall packet-drop log or separate client test was collected.

### Firewall scope versus logon rights

An inbound rule matches destination (Local IP), source (Remote IP), protocol, port, profile and other configured criteria. A nonmatching source does not qualify for that allow rule; default inbound policy and other applicable rules determine the final result. A rule scoped to an IP is not authentication of a device or user. The positive test and the mismatch test show different connection outcomes without changing credentials. The generic connection error is not sufficient by itself to diagnose firewall blocking; the deliberate scope change supplies the context. There was no packet-drop capture to prove exactly where the packets were discarded. NLA remains enabled; do not disable the firewall to solve a permissions problem. Shadowing is a separate capability for viewing or controlling an existing session; it was not exercised here.

## 11. Review

Use the [quick reference](quick-reference.md) to troubleshoot by layer. First establish the symptom, affected account, client, server and recent changes. Check whether RDP is enabled, whether TermService and the listener are available, whether the client can reach the correct IP and TCP port, and whether the active firewall profile and source scope allow it. If transport works, inspect certificate identity and trust, then credential validation and effective logon rights. If authentication and authorization succeed but the desktop is unavailable, inspect session events and shell startup. Change one relevant setting at a time, retain console access, and record the actual result and rollback state. A TCP connectivity test is not a successful RDP logon; a certificate warning is not a password failure; a disconnect is not a sign-out. No additional scenarios are required for this foundation lab. Advanced enterprise remote access will be addressed in LionraForge.
