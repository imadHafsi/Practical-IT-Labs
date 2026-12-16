# Remote Desktop Protocol (RDP)

## Introduction

I used Remote Desktop to administer SERVER1 from my Aero laptop without working directly in the VMware console. I wanted to understand not only how to enable RDP, but also how to distinguish a connection problem from an authentication or permissions problem. I examined the traffic, correlated Windows security events and tested access restrictions using an existing local user.

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Lab objectives

- Enable and verify Remote Desktop using the GUI, services, registry and listening ports.
- Identify TCP, UDP, RDP negotiation and TLS traffic using Wireshark.
- Inspect the server certificate and understand the trust warning.
- Distinguish authentication, authorization, disconnection and sign-out.
- Grant limited RDP access to a standard user and test explicit denial.
- Restrict inbound RDP access by source IP and review troubleshooting.

## Lab environment

| Property | Configuration |
| --- | --- |
| Server | SERVER1 |
| Operating system | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Environment | Standalone VMware VM, WORKGROUP |
| Network | VMnet1, host-only |
| Server IP | 192.168.100.10 |
| Client | AERO, 192.168.100.1 |
| Accounts | Administrator, Ahmed (local test account) |

## Connection model

RDP provides remote graphical access: applications run on the server while the client exchanges display and input data. A connection involves transport establishment, security negotiation, TLS, early authentication through NLA/CredSSP, authorization and Windows session creation. TCP and optional UDP can coexist. Each layer has a distinct troubleshooting purpose. The walkthrough explains these concepts alongside the actual packet and event evidence.

## 1. Baseline and RDP activation

RDP was initially disabled. The three related services were stopped and configured for manual startup. The registry value `fDenyTSConnections` was 1, the RDP inbound rules were disabled and port 3389 was not observed in Resource Monitor.

![server manager disabled](evidence/baseline/01-server-manager-disabled.webp)

I enabled Remote Desktop through Server Manager, keeping Network Level Authentication (NLA) enabled. Windows enabled the User Mode TCP/UDP and Shadow TCP firewall rules. The registry value became 0, the three services were running and TCP/UDP 3389 appeared for IPv4 and IPv6.

![server manager enabled](evidence/activation/05-server-manager-enabled.webp)

![port 3389 listening](evidence/activation/03-port-3389-listening.webp)

## 2. Network traffic and certificate

I connected from Aero and captured traffic on VMnet1. The capture screenshots show the TCP three-way handshake, RDP negotiation, TLS 1.3 and subsequent RDP UDP traffic (decoded as RDPUDP2). I verified that the remote desktop opened successfully.

![tls handshake](evidence/network/05-tls-handshake.webp)

![remote desktop connected](evidence/network/06-remote-desktop-connected.webp)

The client warned that SERVER1's certificate was not issued by a trusted authority. The certificate was self-issued, with RSA 2048 and a SHA-256 RSA signature. I compared the thumbprint on the client with the certificate in SERVER1's local Remote Desktop certificate store; they matched. This was a manual verification in an isolated lab, not a deployment of a trusted enterprise PKI.

![client thumbprint](evidence/certificates/05-client-thumbprint.webp)

![server thumbprint](evidence/certificates/06-server-thumbprint.webp)

## 3. Authentication and session management

I correlated successful administrator authentication and remote interactive logon with the Security and TerminalServices logs. I also compared Sign Out with Disconnect and Reconnect. Session 3 persisted while moving between RDP and the VMware console; an unsaved Notepad document remained open.

![event 4624 admin](evidence/session-logs/01-event-4624-admin.webp)

![rdp reconnected notepad](evidence/session-persistence/05-rdp-reconnected-notepad.webp)

## 4. User permissions and authorization

Ahmed was initially a member of Users and IT-Support, not Remote Desktop Users. A connection with valid credentials was denied. I added Ahmed to Remote Desktop Users without granting administrator membership, then verified a successful Type 10 logon with Elevated Token set to No. An explicit Deny policy then prevented remote logon despite group membership. Event 4625 recorded status `0xC000015B`.

| Test | Remote Desktop Users | Explicit Deny | Result |
| --- | --- | --- | --- |
| Initial | No | No | Denied |
| Group membership granted | Yes | No | Connected |
| Explicit denial | Yes | Yes | Denied |

![multiple user sessions](evidence/authorization/12-multiple-user-sessions.webp)

![event 4625](evidence/authorization/18-event-4625.webp)

I removed Ahmed from the Deny policy and Remote Desktop Users. Both lists were empty afterwards. I did not repeat the intermediate allow-only test during rollback.

## 5. Firewall scope

I restricted the RDP inbound rules to the Aero source address, `192.168.100.1`. The TCP rule screenshot confirms the setting; the UDP and Shadow changes and continued connectivity were reported during the exercise. I then changed the TCP scope to `192.168.200.1` and observed a connection failure from Aero. This was a source-scope mismatch test, not a connection from another device.

![scope restricted](evidence/firewall/02-scope-restricted.webp)

![connection failure](evidence/firewall/04-connection-failure.webp)

The intended final scope is `192.168.100.1`; restoring it after the negative test was instructed but not subsequently confirmed in the supplied evidence.

## Results and limitations

The practical exercise covered activation, network inspection, certificate verification, authentication, user rights, session persistence and basic firewall troubleshooting. No RD Session Host role, enterprise PKI, management VLAN, centralized policy or production remote access infrastructure was deployed. These are deferred to LionraForge.

[Packet capture](captures/rdp-session.pcapng)
