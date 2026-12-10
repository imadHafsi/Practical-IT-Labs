# IPv4 Subnetting & Address Planning

[Back to IP Routing](../README.md) · [Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Introduction

After working with static and dynamic routing, I wanted to spend some time on the addressing decisions that come before configuring a router. I had already tested subnet masks in [Direct Network Communication](../../01-direct-connection/README.md) and router-on-a-stick in [Inter-VLAN Routing](../../05-inter-vlan-routing/README.md). Here I focus on dividing an address block according to host requirements, checking the resulting routes and understanding how an incorrect mask affects communication.

## Contents

- [Lab environment](#1-lab-environment)
- [Subnetting and VLANs](#2-subnetting-and-vlans)
- [CIDR and FLSM](#3-cidr-and-flsm)
- [VLSM address planning](#4-vlsm-address-planning)
- [Subnet boundaries and summarisation](#5-subnet-boundaries-and-summarisation)
- [Practical implementation](#6-practical-implementation)
- [Routing and forwarding](#7-routing-and-forwarding)
- [Incorrect subnet mask and Proxy ARP](#8-incorrect-subnet-mask-and-proxy-arp)
- [Troubleshooting and conclusions](#9-troubleshooting-and-conclusions)

## 1. Lab environment

| Tool | Purpose |
|---|---|
| GNS3 | Isolated topology |
| Cisco IOSv | Router and forwarding table |
| Cisco IOSvL2 | VLANs and trunking |
| VPCS | Four endpoints |
| Wireshark | ARP and ICMP analysis |

![GNS3 topology](evidence/topology/01-topology.webp)

```mermaid
flowchart TD
 R1[R1 Gi0/0] ---|802.1Q - Gi1/0| SW1[SW1]
 SW1 ---|Gi0/0 - VLAN 10| PC1[PC1 Development]
 SW1 ---|Gi0/1 - VLAN 20| PC2[PC2 Finance]
 SW1 ---|Gi0/2 - VLAN 30| PC3[PC3 IT Support]
 SW1 ---|Gi0/3 - VLAN 40| PC4[PC4 HR]
```

This is a small addressing exercise, not the actual LionraForge addressing plan. Each VPCS represents a department, rather than all of its devices.

## 2. Subnetting and VLANs

Subnetting divides IP address space at Layer 3. VLANs divide Ethernet broadcast domains at Layer 2. Using different IP subnets on the same VLAN does not stop Ethernet broadcasts from reaching other ports in that VLAN. Separating departments into VLANs makes it easier to contain broadcasts and apply routing and security policies. It does not automatically prevent routed communication; ACLs or firewall rules are needed for that.

## 3. CIDR and FLSM

An IPv4 address has 32 bits. A /24 mask has 24 network bits and eight host bits. To divide it into four equal subnets I borrow two bits, leaving six host bits.

```text
/24  11111111.11111111.11111111.00000000
/26  11111111.11111111.11111111.11000000
```

There are 2^2 = 4 subnets, each with 2^6 = 64 addresses and 62 usable host addresses (excluding network and broadcast). The block size is 256 - 192 = 64.

| Network | First usable | Last usable | Broadcast |
|---|---|---|---|
| 192.168.10.0/26 | .1 | .62 | .63 |
| 192.168.10.64/26 | .65 | .126 | .127 |
| 192.168.10.128/26 | .129 | .190 | .191 |
| 192.168.10.192/26 | .193 | .254 | .255 |

Fixed Length Subnet Masking (FLSM) allocates all four equal blocks. For the 105 devices and four gateways in this exercise, 109 of 248 usable addresses would be required. The remaining 139 usable addresses are already assigned to those subnets.

## 4. VLSM address planning

Variable Length Subnet Masking lets me allocate blocks according to each department's requirements. I include one gateway per department and start with the largest block to reduce fragmentation.

| Department | Devices + gateway | Prefix | Mask | Total / usable |
|---|---:|---|---|---|
| Development | 51 | /26 | 255.255.255.192 | 64 / 62 |
| Finance | 26 | /27 | 255.255.255.224 | 32 / 30 |
| IT Support | 21 | /27 | 255.255.255.224 | 32 / 30 |
| HR | 11 | /28 | 255.255.255.240 | 16 / 14 |

| Department | Network | First usable | Last usable | Broadcast |
|---|---|---|---|---|
| Development | 192.168.10.0/26 | .1 | .62 | .63 |
| Finance | 192.168.10.64/27 | .65 | .94 | .95 |
| IT Support | 192.168.10.96/27 | .97 | .126 | .127 |
| HR | 192.168.10.128/28 | .129 | .142 | .143 |

All abbreviated addresses in these tables share the prefix 192.168.10. The plan allocates 144 of 256 addresses and leaves 112 unallocated (.144–.255), which can be divided into aligned blocks later. The allocated subnets contain 136 usable addresses, of which 109 are required and 27 remain available within those subnets.

| Endpoint | VLAN | IP / prefix | Gateway |
|---|---:|---|---|
| PC1 | 10 | 192.168.10.2/26 | 192.168.10.1 |
| PC2 | 20 | 192.168.10.66/27 | 192.168.10.65 |
| PC3 | 30 | 192.168.10.98/27 | 192.168.10.97 |
| PC4 | 40 | 192.168.10.130/28 | 192.168.10.129 |

## 5. Subnet boundaries and summarisation

If I allocate HR at .0/28 first, .16 is the next free address, but it is not a valid /26 network boundary. A /26 containing .16 starts at .0 and overlaps HR. The next valid /26 starts at .64, leaving .16–.63 available for smaller blocks.

Finance (.64/27) and IT Support (.96/27) can be summarised exactly as 192.168.10.64/26. Their first 26 bits match. If both are reachable through the same next hop, a summary may simplify routing tables and advertisements. A more specific /27 route still wins over a matching /26 during forwarding. This was an address-planning exercise, not a separately implemented summary route.

## 6. Practical implementation

### Different subnets on the same VLAN

Before configuring VLANs or the router, I pinged PC2 from PC1. PC1 considered .66 remote and attempted to resolve .1, its gateway. Both PC1 and PC2 links showed three ARP broadcasts about one second apart. No ARP reply was shown, and VPCS reported the gateway unreachable.

[PC1 capture](evidence/wireshark/02-shared-vlan-pc1.webp) · [PC2 capture](evidence/wireshark/01-shared-vlan-pc2.webp) · [Ping failure](evidence/vpcs/01-gateway-unreachable.webp)

### VLAN separation

I assigned the four access ports to VLANs 10, 20, 30 and 40. The switch output confirms their membership. The subsequent ARP capture shows requests for .1 again. PC2 should no longer receive these broadcasts; a separate post-segmentation PC2 capture and ping output were not supplied.

[VLAN membership](evidence/cisco-cli/01-vlan-membership.webp) · [ARP after segmentation](evidence/wireshark/03-arp-after-segmentation.webp)

### Overlapping connected networks

I deliberately assigned 192.168.10.1/24 to Gi0/0.10, then attempted 192.168.10.65/27 on Gi0/0.20. IOS rejected the second address:

```text
% 192.168.10.64 overlaps with GigabitEthernet0/0.10
```

The second subinterface remained up/up with dot1Q 20 configured but no IP address. Only the incorrect connected /24 and its local /32 appeared in the routing table. An error in one command does not undo previously accepted commands. I corrected the /24 to /26 and configured the remaining gateways.

[Overlap rejection](evidence/cisco-cli/02-overlap-rejected.png) · [Partial configuration and routes](evidence/cisco-cli/03-partial-configuration.png)

The subinterface number is a naming convention; `encapsulation dot1Q 10` is what associates a subinterface with VLAN 10. For more detail see [Inter-VLAN Routing](../../05-inter-vlan-routing/README.md).

## 7. Routing and forwarding

After correcting the addressing, IOS installed four connected routes and four local /32 routes, with four distinct prefix lengths (/26, /27, /28, /32). The heading `192.168.10.0/24 is variably subnetted, 8 subnets, 4 masks` is not itself a /24 forwarding route.

![Connected and local routes](evidence/cisco-cli/04-vlsm-routes.png)

| CEF lookup | Actual result |
|---|---|
| 192.168.10.80 | Attached to Gi0/0.20 via .64/27 |
| 192.168.10.65 | Receive for Gi0/0.20 via local /32 |
| 192.168.10.200 | 0.0.0.0/0, no route |

[CEF output](evidence/cisco-cli/05-cef-decisions.webp)

The CEF no-route entry does not indicate a configured default route. A packet to the router's own IP is processed locally, while one to a connected host is forwarded after next-hop resolution.

I configured the switch uplink Gi1/0 as an 802.1Q trunk allowing VLANs 10,20,30,40. The initial trunk output showed no VLANs in the STP forwarding/not-pruned list. Later successful packet exchanges establish forwarding for the tested traffic; a final trunk output was not supplied.

| PC1 destination | Observed result |
|---|---|
| 192.168.10.1 | Echo reply |
| 192.168.10.66 | Echo reply |
| 192.168.10.98 | Echo reply |
| 192.168.10.130 | Echo reply |
| 192.168.10.200 | ICMP Destination Unreachable (Host Unreachable) from .1 |

[Initial trunk status](evidence/cisco-cli/06-trunk-initial.webp) · [PC1 capture](evidence/wireshark/04-pc1-connectivity.webp) · [Trunk capture](evidence/wireshark/05-trunk-forwarding.webp)

In frames 547–552 of the trunk capture, R1 receives the request for .130, resolves PC4 by ARP and forwards the request with TTL reduced from 64 to 63. Frame 550 carries VLAN ID 40, source MAC 0c:bb:0d:49:00:00 and destination MAC 00:50:79:66:68:03. The source and destination IP addresses remain .2 and .130. Frames 518–519 show the request to unallocated .200 and the router's ICMP Host Unreachable response (Type 3, Code 1).

## 8. Incorrect subnet mask and Proxy ARP

I changed PC1 to /24 while leaving R1 at /26. PC1 then treated .66 as on-link and sent ARP for .66 instead of its gateway. Surprisingly, the ping still worked: R1 replied with its own MAC address on behalf of PC2. The trunk capture shows both request and reply TTL decreasing from 64 to 63, so routing still occurred.

[Proxy ARP capture](evidence/wireshark/06-proxy-arp-enabled.webp) · [Proxy ARP enabled on R1](evidence/cisco-cli/07-proxy-arp-enabled.png)

I disabled Proxy ARP on Gi0/0.10 and cleared PC1's ARP cache to remove any previous proxy mapping. The repeated test produced three unanswered ARP requests on both the access link and trunk. VPCS reported .66 unreachable rather than .1. These captures were filtered to ARP, so they do not independently establish absence of ICMP traffic.

[Proxy ARP disabled](evidence/cisco-cli/08-proxy-arp-disabled.png) · [Trunk capture](evidence/wireshark/07-proxy-arp-disabled-trunk.webp) · [PC1 capture](evidence/wireshark/08-proxy-arp-disabled-pc1.webp) · [VPCS failure](evidence/vpcs/02-destination-unreachable.webp)

Finally I restored PC1 to /26 and cleared ARP again, without needing to re-enable Proxy ARP for normal routing. PC1 resolved .1 and PC2 resolved .65; the router answered for its own addresses. The ping succeeded with TTL 63 and a measured round-trip time of 25.799 ms.

[PC1 recovery capture](evidence/wireshark/09-recovery-pc1.webp) · [Trunk recovery capture](evidence/wireshark/10-recovery-trunk.webp) · [Correct configuration and successful ping](evidence/vpcs/03-recovery.webp)

| PC1 mask | Proxy ARP on VLAN 10 | ARP target | Result |
|---|---|---|---|
| /24 | Enabled | .66 | Successful |
| /24 | Disabled | .66 | Failed |
| /26 | Left disabled for recovery | .1 | Successful |

## 9. Troubleshooting and conclusions

A successful ping alone does not establish that the addressing is correct. I need to check the endpoint's mask, gateway and ARP target as well as router interfaces and installed routes. Proxy ARP can hide an addressing mistake. An up/up interface or an existing VLAN does not by itself prove end-to-end communication.

The core VLSM implementation and recovery were verified. Final restoration of the original Proxy ARP setting, saving configurations and the final trunk check were requested but not confirmed. I did not perform the proposed narrower-mask/asymmetric-path experiment; I will leave more complex scenarios for LionraForge.
