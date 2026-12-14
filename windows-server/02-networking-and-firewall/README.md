# Networking and Windows Firewall

## Introduction

After preparing SERVER1, I connected the virtual machine to a host-only network and configured its IP address. During connectivity testing, I investigated an ARP resolution issue and then used Windows Firewall rules to allow ping between SERVER1 and my physical laptop, Aero.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the exercises. The [quick reference](quick-reference.md) summarises the commands and concepts.

## Lab Objectives

- Understand VMware host-only networking and static IPv4 configuration.
- Diagnose connectivity failures using IP settings, adapter status and ARP.
- Configure restricted inbound ICMP rules without disabling Windows Firewall.
- Verify connectivity independently in both directions.

## Contents

- [Lab Environment](#1-lab-environment)
- [Network Configuration](#2-network-configuration)
- [Connectivity Troubleshooting and Windows Firewall](#3-connectivity-troubleshooting-and-windows-firewall)
- [Firewall behaviour and lessons learned](#4-firewall-behaviour-and-lessons-learned)

## 1. Lab Environment

| Component | Configuration |
|---|---|
| Physical host | Aero, Windows 11, VMware Workstation |
| Guest | SERVER1, Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Virtual CPU / RAM | 2 vCPUs / 4 GB |
| System disk | 80 GiB virtual NVMe |
| Virtual network | VMnet1, host-only, VMware DHCP disabled |
| Workgroup | WORKGROUP |

```mermaid
flowchart LR
 A[Aero: 192.168.100.1] --- V[VMnet1: 192.168.100.0/24]
 V --- S[SERVER1: 192.168.100.10]
```

This network provides direct communication between the host and guest without requiring a router. The host adapter is not configured as the server's default gateway. There is no configured IPv4 gateway on SERVER1 in the observed host-only configuration. This is a standalone learning environment, not yet a domain or a production network.

## 2. Network Configuration

I inspected the existing VMnet1 configuration. It already used subnet 192.168.100.0/24 with the host virtual adapter connected and VMware DHCP disabled, so I reused it without changing the virtual network. SERVER1 was connected through Custom (VMnet1).

| Device | Address | Mask | Default gateway |
|---|---|---|---|
| Aero (VMnet1 adapter) | 192.168.100.1 | /24 | Not used for this link |
| SERVER1 (Ethernet0) | 192.168.100.10 | /24 | None |

`ipconfig /all` confirmed DHCP was disabled on SERVER1. `Get-NetIPConfiguration` showed no default gateway and no manually configured IPv4 DNS server. The network profile was Public / Unidentified network. IPv6 remained enabled. The displayed legacy IPv6 DNS placeholder addresses did not establish that a DNS service was available.

### Practical evidence

**VMnet1 host-only subnet and disabled VMware DHCP.**

![VMnet1 host-only subnet and disabled VMware DHCP.](evidence/01-vmnet1.webp)

**Connected virtual NIC assigned to VMnet1.**

![Connected virtual NIC assigned to VMnet1.](evidence/02-vm-adapter.webp)

**SERVER1 static IPv4 configuration and Public network profile.**

![SERVER1 static IPv4 configuration and Public network profile.](evidence/03-server-static-ip.webp)

**Aero host adapter IPv4 address and prefix.**

![Aero host adapter IPv4 address and prefix.](evidence/04-host-adapter.webp)

## 3. Connectivity Troubleshooting and Windows Firewall

The initial host-to-server ping reported Destination host unreachable from 192.168.100.1, then timeouts. `Get-NetNeighbor` initially showed an Incomplete entry with an all-zero MAC address. Although ping reported 75% loss, the one received response was an error from Aero itself, not an Echo Reply from SERVER1. This indicated unresolved ARP at that moment; an ICMP firewall rule alone does not explain an incomplete ARP entry.

I checked VMware adapter connectivity, the selected VMnet, IP addressing and the host adapter status. Subsequent neighbour tables showed the correct MAC addresses in both directions (Stale). Stale indicates a cached neighbour mapping awaiting reachability confirmation, not necessarily a failure. At that stage both ping directions still timed out.

I first allowed inbound ICMPv4 Echo Requests on SERVER1 from 192.168.100.1, scoped to the server address and Public profile. The host could then ping SERVER1, but the reverse direction still timed out. I added a corresponding restricted inbound rule on Aero for traffic from SERVER1 through VMnet1. Both firewalls remained enabled.

| Stage | Aero → SERVER1 | SERVER1 → Aero |
|---|---|---|
| Before rules, after ARP recovery | 100% loss | 100% loss |
| After SERVER1 rule | 0% loss | 100% loss |
| After host rule (final peer tests) | 0% loss | 0% loss |

The final tests showed:

| Test | Replies | Loss | Average RTT |
|---|---:|---:|---:|
| Aero → SERVER1 | 4/4 | 0% | 4 ms |
| SERVER1 → Aero | 4/4 | 0% | 0 ms (rounded) |

I verified the source machine with `hostname` to avoid mistaking a self-ping for a network test. The firewall rule parameters are recorded in the original lab notes; the available screenshots show the connectivity results rather than the rule properties. The original cause of the transient ARP failure was not established. The later successful ping tests verify recovery, not the precise root cause of the earlier ARP issue.

### Practical evidence

**Initial unreachable response and incomplete neighbour entry.**

![Initial unreachable response and incomplete neighbour entry.](evidence/05-arp-incomplete.webp)

**Aero: resolved SERVER1 MAC address, adapter status and ping timeout.**

![Host neighbour and timeout](evidence/06-host-neighbour-and-timeout.webp)

**SERVER1: resolved Aero MAC address and reverse ping timeout.**

![Server neighbour and timeout](evidence/07-server-neighbour-and-timeout.webp)

**Successful ping to SERVER1 during recovery.**

![Successful ping to SERVER1 during recovery.](evidence/08-host-to-server-success.png)

**Reverse direction still timed out at this stage.**

![Reverse direction still timed out at this stage.](evidence/09-server-to-host-timeout.webp)

**Intermediate successful pings from one console; not sufficient to establish bidirectional peer connectivity.**

![Subsequent successful ping output; source not identified in this capture.](evidence/10-ping-recovery.png)

**Hostname Aero confirms the source of the successful server ping.**

![Hostname Aero confirms the source of the successful server ping.](evidence/11-aero-to-server.png)

**Hostname SERVER1 confirms the reverse peer ping.**

![Hostname SERVER1 confirms the reverse peer ping.](evidence/12-server-to-aero.webp)

## 4. Firewall behaviour and lessons learned

Windows Firewall tracks permitted traffic and matching replies. An inbound echo request is a new inbound operation, not a reply to a request initiated locally. Allowing one machine to initiate a ping does not automatically permit new pings in the reverse direction. I kept the firewall enabled and used restricted inbound ICMP permissions. The final peer-to-peer tests succeeded in both directions. No router was required because both interfaces were on the same subnet. The walkthrough records the original rule design and provides the GUI procedure and PowerShell alternatives.