# Inter-VLAN Routing

## Introduction

After exploring [VLANs and trunking](../03-vlan-and-trunking/README.md) and [IP routing](../04-ip-routing/README.md), I wanted to bring the two concepts together. I used the same four endpoints throughout this lab and changed how their default gateways were implemented, starting with separate physical router interfaces, then a single trunk, and finally routing inside the switch itself.

I compared the configuration, routing tables and packet captures at each stage. The aim is to build the foundation I need for LionraForge, where different departments will use segmented networks and controlled communication between them.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential commands and concepts.

## Contents

- [Lab Environment](#1-lab-environment)
- [VLAN Segmentation Before Routing](#2-vlan-segmentation-before-routing)
- [Legacy Inter-VLAN Routing](#3-legacy-inter-vlan-routing)
- [Router-on-a-Stick](#4-router-on-a-stick)
- [Layer 3 Switching with SVI](#5-layer-3-switching-with-svi)
- [Disabling and Restoring IP Routing](#6-disabling-and-restoring-ip-routing)
- [Comparison of the Three Methods](#7-comparison-of-the-three-methods)
- [Troubleshooting](#8-troubleshooting)
- [Cisco CLI and Wireshark Reference](#9-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Virtual network topology |
| Cisco IOSvL2 | VLAN switching and SVI routing |
| Cisco IOSv | Legacy routing and router subinterfaces |
| VPCS | Four endpoints |
| Wireshark | ARP, Ethernet, 802.1Q and ICMP analysis |
| PuTTY | Cisco console access |

| Device | SW1 port | VLAN | IPv4 address | Default gateway |
|---|---|---:|---|---|
| PC1 | Gi0/0 | 10 | 192.168.10.10/24 | 192.168.10.1 |
| PC2 | Gi0/1 | 10 | 192.168.10.20/24 | 192.168.10.1 |
| PC3 | Gi0/2 | 20 | 192.168.20.10/24 | 192.168.20.1 |
| PC4 | Gi0/3 | 20 | 192.168.20.20/24 | 192.168.20.1 |

VLAN 10 is named `IT-Management`, and VLAN 20 is named `Employees`. The endpoint addressing remains the same throughout all three routing methods.

## 2. VLAN Segmentation Before Routing

I started with one switch and four PCs, without a router or gateway interfaces.

```mermaid
flowchart TD
    SW1[SW1 - Layer 2] --- PC1[PC1 - VLAN 10]
    SW1 --- PC2[PC2 - VLAN 10]
    SW1 --- PC3[PC3 - VLAN 20]
    SW1 --- PC4[PC4 - VLAN 20]
```

![Initial VLAN membership](evidence/cisco-cli/01-initial-vlans.png)

PC1 successfully communicated with PC2. The capture showed an ARP reply followed by an ICMP request and reply, both with TTL 64. When PC1 attempted to reach PC3, it instead sent three ARP requests for 192.168.10.1. No gateway answered, so PC1 could not send the remote ICMP request in an Ethernet frame.

![Same-VLAN communication and unanswered gateway ARP](evidence/wireshark/01-before-routing.png)

The subnet mask tells the endpoint whether to resolve the destination directly or use a gateway. The switch keeps Layer 2 forwarding within the relevant VLAN. To communicate between these two IP networks, I need a Layer 3 forwarding device.

## 3. Legacy Inter-VLAN Routing

I added R1 with one physical interface per VLAN.

```mermaid
flowchart TD
    R1[R1] ---|Gi0/0 to Gi1/0 - VLAN 10| SW1[SW1]
    R1 ---|Gi0/1 to Gi1/1 - VLAN 20| SW1
    SW1 --- PC1[PC1 - VLAN 10]
    SW1 --- PC2[PC2 - VLAN 10]
    SW1 --- PC3[PC3 - VLAN 20]
    SW1 --- PC4[PC4 - VLAN 20]
```

| R1 interface | IPv4 address | SW1 interface | Mode |
|---|---|---|---|
| Gi0/0 | 192.168.10.1/24 | Gi1/0 | Access VLAN 10 |
| Gi0/1 | 192.168.20.1/24 | Gi1/1 | Access VLAN 20 |

![VLAN membership with router access ports](evidence/cisco-cli/02-legacy-vlans.png)

![Connected and local routes on R1](evidence/cisco-cli/03-legacy-routes.png)

Both networks appeared as connected routes (`C`), with local `/32` routes (`L`) for the gateway addresses. No static or dynamic routes were needed.

### What happens to an Ethernet frame during routing?

I captured the same ICMP echo request on the four links along the PC1-to-PC3 path. All four captures showed IPv4 identification `0x66b6`.

![PC1 sends the request to its gateway](evidence/wireshark/02-legacy-pc1-request.png)

![Request entering R1](evidence/wireshark/03-legacy-router-ingress.png)

![Request leaving R1](evidence/wireshark/04-legacy-router-egress.png)

![Request reaching PC3](evidence/wireshark/05-legacy-pc3-request.png)

| Field | Before R1 (frames 439, 8) | After R1 (frames 9, 424) |
|---|---|---|
| Source MAC | 00:50:79:66:68:00 (PC1) | 0c:d8:fe:cb:00:01 (R1 Gi0/1) |
| Destination MAC | 0c:d8:fe:cb:00:00 (R1 Gi0/0) | 00:50:79:66:68:02 (PC3) |
| Source IP | 192.168.10.10 | 192.168.10.10 |
| Destination IP | 192.168.20.10 | 192.168.20.10 |
| EtherType | 0x0800 | 0x0800 |
| VLAN tag | None | None |
| TTL | 64 | 63 |
| IPv4 header checksum | 0x748e | 0x758e |
| Captured frame length | 98 bytes | 98 bytes |

Wireshark identified matching replies in frames 440 and 10 of the respective captures. The switch preserved the MAC addresses and TTL while bridging, whereas the router constructed a new Ethernet frame and decremented the IPv4 TTL. The IP addresses remained unchanged.

### How does the switch identify an untagged frame's VLAN?

An access port classifies incoming untagged traffic using its configured VLAN. For example, an untagged frame received on Gi1/1 belongs to VLAN 20. The switch looks up the destination MAC within that VLAN. If the destination is unknown, ordinary unknown-unicast flooding sends the frame through eligible forwarding ports in that VLAN, excluding the ingress port. It does not need ARP to locate a MAC address already present in the frame.

ARP resolves an IP address to a MAC address; the MAC address table maps a MAC address and VLAN to a forwarding port. These are different functions.

The main limitation of this design is that every additional VLAN requires another physical router interface and switch port. Twelve VLANs would require twelve such links.

## 4. Router-on-a-Stick

I replaced the two access links with one 802.1Q trunk between R1 Gi0/0 and SW1 Gi1/0. I removed the physical gateway addresses and moved them to two logical router subinterfaces.

```mermaid
flowchart TD
    R1["R1: Gi0/0.10 and Gi0/0.20"] ---|Gi0/0 to Gi1/0 - 802.1Q trunk| SW1[SW1]
    SW1 --- PC1[PC1 - VLAN 10]
    SW1 --- PC2[PC2 - VLAN 10]
    SW1 --- PC3[PC3 - VLAN 20]
    SW1 --- PC4[PC4 - VLAN 20]
```

| Subinterface | VLAN binding | Gateway |
|---|---|---|
| Gi0/0.10 | `encapsulation dot1Q 10` | 192.168.10.1/24 |
| Gi0/0.20 | `encapsulation dot1Q 20` | 192.168.20.1/24 |

The subinterface suffix is a local identifier. It is the encapsulation command that binds it to a VLAN. Matching the suffix to the VLAN ID makes configuration easier to read.

![Operational trunk allowing VLANs 10 and 20](evidence/cisco-cli/04-router-on-a-stick-trunk.png)

![Router subinterfaces and connected routes](evidence/cisco-cli/05-router-subinterfaces.png)

The trunk was forwarding VLANs 10 and 20, with native VLAN 1. The physical router interface was up/up without an IP address, both subinterfaces were up/up, and the connected routes pointed to the subinterfaces.

### Where are VLAN tags added and removed?

I examined a request from PC1 to PC3 with IPv4 identification `0x79ae`.

![Untagged request from PC1](evidence/wireshark/06-roas-pc1-request.png)

![Tagged VLAN 20 request leaving R1 on the trunk](evidence/wireshark/07-roas-vlan20-trunk.png)

![Untagged request delivered to PC3](evidence/wireshark/08-roas-pc3-request.png)

| Link / direction | VLAN tag | Source MAC | Destination MAC | TTL | Captured length |
|---|---|---|---|---:|---:|
| PC1 → SW1 (frame 56) | None | PC1 | R1 | 64 | 98 B |
| SW1 → R1 | 10 | PC1 | R1 | 64* | 102 B* |
| R1 → SW1 (frame 118) | 20 | R1 | PC3 | 63 | 102 B |
| SW1 → PC3 (frame 50) | None | R1 | PC3 | 63 | 98 B |

*Expected from the forwarding path; the VLAN 10 tag was confirmed separately in the Wireshark fields transcribed during the lab. Its complete frame details were not supplied as a screenshot.

The original and routed IP packets were both 84 bytes. The 4-byte difference in captured Ethernet length came from 802.1Q tagging, not a change in IP packet size. Frame 118 also identified a matching ICMP reply in frame 121.

The 802.1Q tag contains a 16-bit TPID (`0x8100`) and a 16-bit tag control information field: 3-bit PCP, 1-bit DEI and 12-bit VLAN ID. The captured VLAN 20 tag had PCP 0, DEI 0 and ID 20. The VLAN 10 fields also showed TPID `0x8100`, PCP 0, DEI 0 and ID 10. The encapsulated EtherType in frame 118 was IPv4 (`0x0800`).

Unlike the previous experiment, both gateway directions used the physical router MAC `0c:d8:fe:cb:00:00`. R1 distinguishes the logical ingress interfaces using the VLAN ID, then makes a routing decision using the destination IP. It sends a new frame through the outgoing subinterface with the appropriate VLAN tag. The switch removes the tag when delivering the frame through the destination access port.

## 5. Layer 3 Switching with SVI

For the third experiment I disabled R1 Gi0/0 to avoid duplicate gateway IP addresses and moved the gateways to SW1 itself. The switch accepted `ip routing ?`, and I created two Switched Virtual Interfaces (SVIs).

```mermaid
flowchart TD
    subgraph SW1[SW1 - Layer 3 Switching]
        V10[SVI 10 - 192.168.10.1] <-->|Internal IP routing| V20[SVI 20 - 192.168.20.1]
    end
    V10 --- PC1[PC1]
    V10 --- PC2[PC2]
    V20 --- PC3[PC3]
    V20 --- PC4[PC4]
```

![SVIs up/up and connected routes before explicit routing enablement](evidence/cisco-cli/06-svi-initial-routes.png)

Both SVIs were up/up, and the routing table already contained connected and local routes. `show running-config | include ^ip routing` returned no matching line. Rather than assuming routing was disabled, I tested connectivity. The test confirmed that IP forwarding was already enabled in this switch's current configuration.

![PC1-side gateway ARP and ICMP](evidence/wireshark/09-svi-pc1-traffic.png)

![PC3-side gateway ARP and ICMP](evidence/wireshark/10-svi-pc3-traffic.png)

![Successful SVI-based ping](evidence/cisco-cli/07-svi-ping.png)

| Gateway | MAC address observed in ARP reply |
|---|---|
| 192.168.10.1 (Vlan10) | 0c:36:41:2f:80:0a |
| 192.168.20.1 (Vlan20) | 0c:36:41:2f:80:14 |

The echo request had TTL 64 on the PC1 link (frame 634) and TTL 63 on the PC3 link (frame 622). The reply had TTL 64 on the PC3 link (frame 625) and TTL 63 on the PC1 link (frame 635). All had ICMP identifier `0x4580`. The endpoint ping succeeded with TTL 63 and RTT 20.113 ms.

This confirmed that the switch itself performed Layer 3 forwarding. Its role determines whether TTL is decremented: Layer 2 bridging does not decrement TTL, while IP routing does.

## 6. Disabling and Restoring IP Routing

I executed `no ip routing` to separate local IP processing from forwarding traffic between networks. The normal IP routing table was replaced by the host/default-gateway display, but both SVIs remained up/up.

![Routing disabled while SVIs remain operational](evidence/cisco-cli/08-routing-disabled.png)

![Connectivity tests with routing disabled](evidence/cisco-cli/09-routing-disabled-pings.png)

![ARP and ICMP with routing disabled](evidence/wireshark/11-routing-disabled-traffic.png)

| PC1 destination | Result | Reply TTL |
|---|---|---:|
| PC2 (192.168.10.20) | Success | 64 |
| SVI 10 (192.168.10.1) | Success | 255 |
| PC3 (192.168.20.10) | Timeout | — |
| SVI 20 (192.168.20.1) | Success | 255 |

The last result is especially useful for troubleshooting. PC1 sent the request for SVI 20 through its own gateway, SVI 10. Since the destination IP belonged to the switch itself, the switch could process the request locally and generate a reply without forwarding the packet to a device in VLAN 20. Frames 881 and 882 show the request and reply. Frame 854 shows the unanswered request to PC3.

A successful ping to a remote VLAN's gateway does not necessarily prove that endpoint-to-endpoint routing works. In this IOS image, local IP processing continued even with forwarding disabled.

I restored routing with `ip routing`. The connected and local routes reappeared, and the next three-request ping had one initial timeout followed by two successful replies, both with TTL 63 (17.790 ms and 16.166 ms).

![Connected routes restored](evidence/cisco-cli/10-routing-restored.png)

![Endpoint connectivity restored](evidence/cisco-cli/11-routing-restored-ping.png)

## 7. Comparison of the Three Methods

| Feature | Legacy | Router-on-a-Stick | Layer 3 Switching |
|---|---|---|---|
| Gateway | Physical interface | Router subinterface | SVI |
| Routing device | External router | External router | Switch |
| External links for inter-VLAN routing | One per VLAN | One shared trunk | None |
| VLAN identification | Access-port membership | 802.1Q tag | Internal VLAN membership |
| Scalability | Limited by physical ports | Multiple VLANs share link capacity | Internal switching/routing, platform dependent |
| Practical result | Verified | Verified | Verified |

Router-on-a-Stick reduces physical interface requirements but shares one physical link between VLANs. A Layer 3 switch can route locally without sending traffic to an external router. These methods provide connectivity; access policies between departments will be addressed separately in LionraForge.

## 8. Troubleshooting

| Symptom | Checks |
|---|---|
| Same-VLAN communication fails | Endpoint address/mask, VLAN membership, port state, MAC learning |
| Gateway ARP unanswered | Gateway address, access VLAN or trunk, interface state |
| Legacy routing fails | Both connected routes and correct VLAN assignment of router-facing access ports |
| Router-on-a-Stick fails | Physical interface, trunk allowed VLANs, subinterface encapsulation, gateway IP |
| SVI down | VLAN exists and is active, SVI not shut down, eligible active forwarding ports (platform dependent) |
| SVI reachable but remote endpoint fails | IP routing state, routing table, endpoint gateway, ARP and forwarding |
| Connectivity fails after moving gateways | Disable previous gateway to avoid duplicate IP; check endpoint ARP cache |
| Capture lacks VLAN tag | Check whether capture is on an access link or trunk; check native VLAN |

## 9. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show vlan brief` | VLAN membership |
| `show interfaces trunk` | Operational trunk and allowed/forwarding VLANs |
| `show ip interface brief` | Physical interfaces, subinterfaces and SVIs |
| `show ip route` | Connected/local routes or host-mode display |
| `show ip arp` | IP-to-MAC mapping |
| `show mac address-table` | VLAN-specific MAC learning |
| `show running-config all` | Configuration including defaults where supported |

Useful Wireshark filters: `arp or icmp`, `icmp.type == 8`, `icmp.type == 0`, `vlan.id == 10`, `vlan.id == 20`, `icmp.type == 8 and vlan.id == 10`. See the [walkthrough](practical-walkthrough.md) for reproduction commands and the [quick reference](quick-reference.md) for a concise review.
