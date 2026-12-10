# IPv4 Addressing, Subnetting & IP Routing

## Introduction

After exploring [VLANs and trunking](../03-vlan-and-trunking/README.md), I wanted to understand how routers move packets between different IP networks. I started with one router and two endpoints, then introduced a second router, redundant links, deliberate routing failures and OSPF.

Rather than treating a successful ping as the only result, I compared routing tables, ARP entries, forwarding decisions and packet captures. These experiments give me the routing foundation I need for LionraForge; more complex enterprise scenarios will be explored there.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential commands and concepts.

I also explored [IPv4 subnetting and address planning](ipv4-subnetting/README.md) in a separate topology using FLSM and VLSM calculations, four department subnets, overlapping interface configurations and a workstation subnet mask troubleshooting exercise. This complements the routing experiments below.

## Contents

- [IPv4 Subnetting & Address Planning](ipv4-subnetting/README.md) — companion exercise
- [Lab Environment](#1-lab-environment)
- [Directly Connected Routing](#2-directly-connected-routing)
- [Remote Networks and Static Routing](#3-remote-networks-and-static-routing)
- [Static Route Types and Proxy ARP](#4-static-route-types-and-proxy-arp)
- [Default Route and Longest Prefix Match](#5-default-route-and-longest-prefix-match)
- [Administrative Distance and Forwarding Tables](#6-administrative-distance-and-forwarding-tables)
- [Floating Static Routes and Failure Detection](#7-floating-static-routes-and-failure-detection)
- [Equal-Cost Multipath](#8-equal-cost-multipath)
- [Routing Loops and TTL](#9-routing-loops-and-ttl)
- [Dynamic Routing with OSPF](#10-dynamic-routing-with-ospf)
- [Routing Metric and OSPF Cost](#11-routing-metric-and-ospf-cost)
- [Troubleshooting](#12-troubleshooting)
- [Cisco CLI and Wireshark Reference](#13-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Virtual network topology |
| Cisco IOSv | IPv4 routing and OSPF |
| VPCS | Two endpoints |
| Wireshark | Ethernet, ARP and IP packet analysis |
| PuTTY | Cisco console access |

I began with a single router connected directly to two PCs. The second experiment introduced R2, and the redundancy experiment added a second router-to-router link. The final topology was:

```mermaid
flowchart LR
    PC1[PC1 - 192.168.10.10] ---|Gi0/0| R1[R1]
    R1 ---|Gi0/3 - 10.0.12.0/30| R2[R2]
    R1 ---|Gi0/2 - 10.0.13.0/30| R2
    R2 ---|Gi0/0| PC2[PC2 - 192.168.20.20]
```

| Device | Interface | IPv4 address | Gateway |
|---|---|---|---|
| PC1 | Ethernet | 192.168.10.10/24 | 192.168.10.1 |
| R1 | Gi0/0 | 192.168.10.1/24 | — |
| R1 | Gi0/3 | 10.0.12.1/30 | — |
| R2 | Gi0/3 | 10.0.12.2/30 | — |
| R1 | Gi0/2 | 10.0.13.1/30 | — |
| R2 | Gi0/2 | 10.0.13.2/30 | — |
| R2 | Gi0/0 | 192.168.20.1/24 | — |
| PC2 | Ethernet | 192.168.20.20/24 | 192.168.20.1 |

The first single-router experiment used R1 Gi0/1 for the second LAN and PC2 at 192.168.20.10/24. Later experiments used the addressing above. A /30 provides two conventional usable host addresses for each transit link.

## 2. Directly Connected Routing

### How does a router know its local networks?

Assigning an IPv4 address to an operational routed interface creates a connected network route (`C`) and a local host route (`L`) for the router's own address. The latter is a /32, not another connected subnet.

![Single-router interface and route entries](evidence/cisco-cli/01-connected-routes.png)

PC1 determines that PC2 is outside its subnet and sends the packet to its default gateway. It resolves the gateway's MAC address, not the remote PC's MAC address. The router selects the outgoing interface, resolves the next Layer 2 destination, and constructs a new Ethernet frame.

| Field | Forwarding behaviour (without NAT) |
|---|---|
| Ethernet source and destination | Replaced at each routed Ethernet hop |
| IPv4 source and destination | Remain unchanged |
| IPv4 TTL | Decreases by one at each router in this lab |
| IPv4 header checksum | Updated when the header changes |
| ICMP echo request payload | Remains unchanged during normal forwarding |

In my captures the single-router echo request crossed the router with TTL 64 to 63. I also observed ARP requests and replies for the gateway and the outgoing destination. A gratuitous ARP from VPCS did not create a new entry on the router in that test; a subsequent ordinary ARP exchange did. This behaviour should not be generalised to every ARP implementation.

## 3. Remote Networks and Static Routing

### Why is a working transit link not enough?

With R2 added, R1 initially knew only its own LAN and the transit network. A ping to PC2 produced an ICMP host-unreachable error from R1 (frame 53, type 3 code 1).

![Host unreachable from R1](evidence/wireshark/01-no-route-host-unreachable.png)

I added a route on R1:

```text
ip route 192.168.20.0 255.255.255.0 10.0.12.2
```

The request then reached PC2, but R2 had no route back to PC1's network. The reply failed on R2. Adding the return route resolved this:

```text
ip route 192.168.10.0 255.255.255.0 10.0.12.1
```

The forward and return routing decisions are independent. In the two-router capture, the request TTL decreased from 64 to 63 to 62; the reply followed the same number of routed hops in the other direction. A route on only one router is not sufficient for bidirectional communication.

## 4. Static Route Types and Proxy ARP

I tested three ways of defining the route to PC2's LAN on R1, one at a time:

| Method | Configuration suffix after `ip route 192.168.20.0 255.255.255.0` |
|---|---|
| Next hop only | `10.0.12.2` |
| Exit interface only | `GigabitEthernet0/3` |
| Fully specified | `GigabitEthernet0/3 10.0.12.2` |

A next-hop-only route requires resolution of the next hop through the routing information. A fully specified route explicitly identifies both interface and next hop. The exit-interface-only route treats destinations in the prefix as reachable through that interface; on Ethernet, it can trigger ARP for individual remote destination IPs. The route appears as `S ... is directly connected`, not as a `C` route.

### Why did an exit-interface-only route work on Ethernet?

With proxy ARP enabled, R2 answered an ARP request for 192.168.20.20 using its own transit-interface MAC address. R1 could therefore send the Ethernet frame to R2 despite not having specified a next hop in the route.

![Proxy ARP mapping in R1 ARP table](evidence/cisco-cli/02-proxy-arp-mapping.png)

I also investigated clearing ARP entries. On this IOSv image, `clear arp-cache`, `clear ip arp 192.168.20.20` and interface-scoped clearing produced refresh traffic for existing entries. They did not necessarily leave an empty table. Unicast requests showed that previous addressing information was still available to the refresh mechanism; the exact internal retention mechanism was not established. Shutting down and re-enabling R1 Gi0/3 removed the affected dynamic entries, but this was a disruptive lab test, not a recommended production cache-clearing technique.

![ARP refresh traffic after clearing cache](evidence/wireshark/12-arp-refresh.png)

I disabled proxy ARP on R2 Gi0/3 and retained the exit-interface-only route on R1.

![ARP request targeting the remote PC](evidence/wireshark/02-remote-destination-arp.png)

![Unresolved ARP despite a static route](evidence/cisco-cli/03-proxy-arp-disabled-incomplete.png)

R1 still had the static route, but the ARP entry for 192.168.20.20 was incomplete. A route in the routing table does not guarantee successful Layer 2 resolution.

I replaced the exit-interface-only route with a fully specified route. Proxy ARP remained disabled on R2. R1 now resolved 10.0.12.2 instead of the remote endpoint, and the ping succeeded with TTL 62.

![Fully specified route and next-hop ARP](evidence/cisco-cli/04-fully-specified-route.png)

![Successful ping after specifying the next hop](evidence/cisco-cli/05-fully-specified-ping.png)

![Forward and reverse packets with a fully specified route](evidence/wireshark/13-fully-specified-forwarding.png)

## 5. Default Route and Longest Prefix Match

I replaced R1's specific remote-LAN route with:

```text
ip route 0.0.0.0 0.0.0.0 10.0.12.2
```

A default route matches every IPv4 destination but is selected only when no more specific installed route matches. A default route is not proof of internet access.

| Destination tested | Observed result |
|---|---|
| 192.168.20.20 | Request and reply observed (frames 434–435) |
| 8.8.8.8 | R1 forwarded request; R2 returned host unreachable (frames 437–438) |

![Default route tests on the transit link](evidence/wireshark/11-default-route-test.png)

The second test failed because R2 did not have a route for that destination. The source of the ICMP error was 10.0.12.2, rather than R1's LAN interface.

Longest prefix match was also explored through theoretical examples: a matching /32 is more specific than /28, /24, /16 or /0. A less specific route with a lower administrative distance does not override a more specific installed prefix during packet forwarding.

## 6. Administrative Distance and Forwarding Tables

Administrative distance (AD) is Cisco's preference for a route source when eligible routes compete for the same prefix. A metric is a protocol-specific path preference value. The values in `[1/0]` are AD and metric, respectively.

| Source | Default Cisco AD |
|---|---:|
| Connected | 0 |
| Static | 1 |
| Internal EIGRP | 90 |
| OSPF | 110 |
| RIP | 120 |

Configured routes, installed routes and forwarding entries are different things:

| Information | Verification |
|---|---|
| Configured static routes | `show running-config \| include ^ip route` |
| Selected routes (RIB) | `show ip route` |
| Forwarding entries (FIB) | `show ip cef 192.168.20.20` |

A route may remain configured even when it is not installed. Dynamic protocols also keep their own routing or topology information. The forwarding table is derived from routing decisions and used for packet forwarding.

## 7. Floating Static Routes and Failure Detection

I added a second transit link on Gi0/2 at both ends (10.0.13.0/30). The direct ping from R1 to 10.0.13.2 succeeded 5/5. I removed the default route and configured two fully specified static routes per router, using AD 1 for Gi0/3 and AD 10 for Gi0/2.

![Configured routes and selected primary routes](evidence/cisco-cli/06-floating-static-routes.png)

![Backup link addressing and direct connectivity](evidence/cisco-cli/23-backup-link-connectivity.png)

Both routes were configured, but only the AD 1 path was installed for each remote LAN. Three ping requests and three replies crossed Gi0/3; none of those ICMP packets appeared on Gi0/2.

![Normal forwarding on the primary link](evidence/wireshark/03-primary-link-traffic.png)

### Why did the backup link not restore communication immediately?

I shut down only R1 Gi0/3. R1 switched to AD 10 through Gi0/2. R2 Gi0/3 remained up/up in this virtual environment, so R2 continued using its AD 1 route.

![One-sided route failover](evidence/cisco-cli/07-one-sided-failover.png)

![Requests on backup and replies on unavailable primary link](evidence/wireshark/04-asymmetric-failure.png)

![PC1 receives no replies](evidence/cisco-cli/21-failover-ping-timeout.png)

PC2 generated three replies, but PC1 timed out on all three requests. The issue was not asymmetric routing by itself: it was that the return path was unusable. Static route eligibility based on a local interface does not guarantee remote reachability. Link-state propagation in this emulator should not be assumed identical to physical hardware.

### How can the router detect a remote failure?

I configured an ICMP IP SLA operation on R2 to monitor 10.0.12.1 from Gi0/3. An object tracking entry monitored its reachability, and the primary static route was made dependent on that entry.

![Active IP SLA operation detecting timeouts](evidence/cisco-cli/08-ip-sla-timeout.png)

![Unanswered periodic probes](evidence/wireshark/05-ip-sla-probes.png)

![Tracking down, backup route and FIB selected](evidence/cisco-cli/09-tracked-failover.png)

The tracking state was Down, and R2 installed the route via 10.0.13.1 with AD 10. The next endpoint test succeeded 3/3, and monitoring probes continued on the primary link. 

![Endpoint connectivity restored through the backup](evidence/cisco-cli/22-tracked-backup-ping.png)

When I restored R1 Gi0/3, R2 detected a successful probe, tracking became Up and the AD 1 path returned automatically.

![Tracking up and primary route restored](evidence/cisco-cli/10-tracked-failback.png)

![Successful monitoring and endpoint exchanges on primary link](evidence/wireshark/06-failback-traffic.png)

| State | R1 selected path | R2 selected path | Endpoint result |
|---|---|---|---|
| Both links operational | Primary | Primary | 3 request/reply pairs |
| R1 primary down, no tracking | Backup | Primary | 0/3 replies |
| Tracking linked on R2 | Backup | Backup | 3/3 replies |
| Primary restored | Primary | Primary | 3 request/reply pairs captured |

Tracking was implemented on R2 only, to address the observed one-sided failure.

## 8. Equal-Cost Multipath

I changed the AD of the backup routes to 1, keeping tracking on the R2 primary route while it was healthy. Both next hops appeared in the routing and forwarding tables.

![R1 equal-cost routes and FIB](evidence/cisco-cli/11-ecmp-r1.png)

![R2 equal-cost routes and FIB](evidence/cisco-cli/12-ecmp-r2.png)

The captures showed requests on Gi0/3 and corresponding replies on Gi0/2. For example, sequence 8, identifier 0xca27, appeared as request frame 785 and reply frame 358 in the separate captures. Wireshark's `no response found` on a single link did not mean the endpoint had not replied.

![Requests on Gi0/3](evidence/wireshark/07-ecmp-requests.png)

![Replies on Gi0/2](evidence/wireshark/08-ecmp-replies.png)

`show ip cef exact-route` confirmed R1 selected Gi0/3 for 192.168.10.10 to 192.168.20.20, whereas R2 selected Gi0/2 for the reverse pair. Changing the hypothetical source to 192.168.10.11 still selected Gi0/3. Equal-cost paths do not guarantee alternating packets or an exact 50/50 split. The observations are consistent with flow/address-based selection.

![Exact-route lookup on R1](evidence/cisco-cli/13-cef-exact-route.png)

![Exact-route lookup on R2](evidence/cisco-cli/24-cef-exact-route-r2.png)

## 9. Routing Loops and TTL

I temporarily configured each router to forward traffic for the nonexistent 172.16.100.0/24 network to the other router, using the Gi0/3 transit link. A single ping to 172.16.100.10 resulted in repeated forwarding of the same echo request.

![Repeated request with decreasing TTL](evidence/wireshark/09-routing-loop-ttl.png)

Frames 1115–1131 showed TTL decreasing from 18 to 2 with unchanged source, destination and ICMP identifier 0x902a. R2 eventually discarded the packet and generated ICMP Time Exceeded (type 11 code 0). The embedded original IPv4 header in frame 1133 showed TTL 1, not a forwarded packet with TTL 0.

![ICMP Time Exceeded with quoted original header](evidence/wireshark/10-icmp-time-exceeded.png)

TTL limits the lifetime of a packet caught in a loop; it does not repair the routing configuration. I removed both temporary routes and confirmed their absence before continuing.

## 10. Dynamic Routing with OSPF

I removed all remaining static routes and issued commands to remove the previous monitoring configuration to isolate dynamic routing. The monitoring removal was not independently checked with a dedicated show command. The subsequent routing tables contained only connected and local entries.

![Static route cleanup verified](evidence/cisco-cli/14-static-route-cleanup.png)

I enabled OSPF process 1 in area 0 on both routers, assigned distinct router IDs and selected all three connected networks on each router. The LAN interface was configured as passive so that its network was advertised without neighbour discovery on the endpoint-facing link.

Initially, both neighbour entries showed `2WAY/DROTHER`. Later they reached FULL. R2 was DR and R1 BDR on both Ethernet transit networks. Those roles coordinate OSPF adjacency and information exchange on each shared segment; they do not dictate the user traffic path.

![Full adjacencies over both links](evidence/cisco-cli/15-ospf-full-neighbors.png)

The remote LAN prefixes appeared as `O` routes, each with two next hops and `[110/2]`. No remote static route was required.

![Dynamically learned routes with equal costs](evidence/cisco-cli/16-ospf-equal-cost-routes.png)

## 11. Routing Metric and OSPF Cost

OSPF uses cumulative outgoing interface cost to a destination. On Cisco IOS the default reference bandwidth is normally 100 Mbps; the automatically calculated cost is reference bandwidth divided by interface bandwidth, rounded down to an integer with a minimum of 1. This can make different high-speed links appear equally costly. A consistent reference bandwidth can be configured across routers, or a specific interface cost can be set manually.

![Initial interface costs](evidence/cisco-cli/17-ospf-interface-costs.png)

All participating interfaces had cost 1, so the path to the remote LAN cost 1 + 1 = 2. I increased only R1 Gi0/2 to 50 using `ip ospf cost 50`.

| Direction | Gi0/3 path | Gi0/2 path | Installed paths |
|---|---:|---:|---|
| R1 to PC2 LAN | 2 | 51 | Gi0/3 only |
| R2 to PC1 LAN | 2 | 2 | Both |

![R1 prefers lower-cost path](evidence/cisco-cli/18-ospf-r1-cost-selection.png)

![R2 retains both equal-cost paths](evidence/cisco-cli/19-ospf-r2-cost-selection.png)

The calculated cost 51 is derived from the verified interface costs; it is not an installed route displayed by the CLI. This experiment demonstrated that interface cost is directional. The final PC1 ping succeeded 3/3, with TTL 62 and round-trip times of 12.366, 5.351 and 16.020 ms.

![Final successful endpoint ping](evidence/cisco-cli/20-final-ospf-ping.png)

The basic routing objectives are verified. More advanced routing scenarios will be explored in LionraForge.

## 12. Troubleshooting

| Symptom | Checks |
|---|---|
| No route to remote network | Interface state, connected routes, destination prefix and next hop |
| Request arrives but no reply | Return routing table, endpoint gateway, captures in both directions |
| Static route installed but ARP incomplete | Check exit-only route, Ethernet next-hop resolution and proxy ARP |
| Default route exists but destination fails | Check upstream router's routing information |
| Backup route not installed | Check AD, route eligibility, local interface and next-hop resolution |
| One-sided failover | Check remote reachability and tracking; do not assume local up/up proves peer reachability |
| Capture shows no response | Inspect other links and the endpoint console before declaring failure |
| Repeated packets with declining TTL | Check for conflicting static routes or routing loops |
| OSPF neighbours not FULL | Check link, area, timers, network type and election state; allow initial convergence |
| Unexpected OSPF path | Check installed prefix, AD, interface cost and other eligible paths |

## 13. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show ip interface brief` | Interface addressing and state |
| `show ip route` | Installed IPv4 routes |
| `show ip arp` | IPv4-to-MAC mappings |
| `show ip cef` | Forwarding entries |
| `show ip cef exact-route SOURCE DESTINATION` | Selected path for a source/destination pair |
| `show ip sla statistics 1` | Probe results |
| `show track 1` | Tracked reachability |
| `show ip ospf neighbor` | Neighbour state |
| `show ip ospf interface brief` | Area, cost and interface state |
| `show ip route ospf` | Installed OSPF routes |

Useful Wireshark filters: `arp`, `icmp`, `icmp.type == 3`, `icmp.type == 11`, `icmp && ip.addr == 192.168.10.10`, `icmp && ip.addr == 10.0.12.1`. The `ospf` filter is an additional reference; OSPF packet-level analysis was not part of the verified experiments.
