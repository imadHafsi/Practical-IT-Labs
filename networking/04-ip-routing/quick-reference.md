# IP Routing — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

For CIDR calculations, FLSM/VLSM and address planning, see the [IPv4 subnetting quick reference](ipv4-subnetting/quick-reference.md).

## 1. Routing fundamentals

| Concept | Meaning |
|---|---|
| Connected (C) | Network attached to an operational routed interface |
| Local (L) | Router's own IPv4 address, installed as /32 |
| Static (S) | Manually configured route |
| Default (S*) | 0.0.0.0/0; matches when no more specific installed route matches |
| OSPF (O) | Intra-area route learned through OSPF |
| Next hop | Router address used for the next forwarding step |
| RIB | Installed routing information |
| FIB | Forwarding information derived from routing decisions |
| ARP | Local Ethernet next-hop IPv4-to-MAC resolution |

At each routed Ethernet hop, the Layer 2 source and destination change. Without NAT, source and destination IP remain unchanged; TTL decreases and the IPv4 header checksum is updated. Forward and return paths are independent.

## 2. Route selection

| Concept | Rule |
|---|---|
| Longest prefix match | Forward using the most specific matching installed prefix |
| Administrative distance | Prefer the eligible route source with lower AD for the same prefix |
| Metric | Compare path preference within the relevant protocol and route type |
| ECMP | Multiple eligible equal-cost next hops can be installed |

`[110/2]` means AD 110, metric 2. Default Cisco AD: connected 0, static 1, internal EIGRP 90, OSPF 110, RIP 120. RIP uses hop count; OSPF uses cumulative cost; EIGRP normally uses bandwidth and delay. Metrics from different protocols are not directly comparable.

## 3. Static route commands

Use global configuration mode:

| Command | Purpose |
|---|---|
| `ip route 192.168.20.0 255.255.255.0 10.0.12.2` | Next-hop-only route |
| `ip route 192.168.20.0 255.255.255.0 Gi0/3` | Exit-interface-only route |
| `ip route 192.168.20.0 255.255.255.0 Gi0/3 10.0.12.2` | Fully specified route |
| `ip route 0.0.0.0 0.0.0.0 10.0.12.2` | Default route |
| `ip route 192.168.20.0 255.255.255.0 Gi0/2 10.0.13.2 10` | Floating route with AD 10 |

Exit-interface-only routes on Ethernet may trigger ARP for remote destinations and depend on proxy ARP. Prefer a specified next hop where appropriate. `ip proxy-arp` and `no ip proxy-arp` are interface commands. An incomplete ARP entry can prevent forwarding even when the route is installed.

## 4. Reachability tracking and redundancy

| Component | Purpose |
|---|---|
| `ip sla 1` | Define active monitoring operation |
| `icmp-echo 10.0.12.1 source-interface GigabitEthernet0/3` | Monitor peer from chosen source |
| `frequency 5` | Configure probe interval in seconds |
| `ip sla schedule 1 life forever start-time now` | Schedule the operation |
| `track 1 ip sla 1 reachability` | Track reachability result |
| `ip route ... track 1` | Make static route conditional on track state |

An AD 10 backup is eligible when the AD 1 route becomes invalid. A local interface staying up can hide a remote failure; IP SLA and tracking address this in the tested case. Probe reachability to a next hop is not a guarantee of reachability to every downstream destination.

ECMP does not imply per-packet alternation. In the lab both paths were installed but the forward and reverse address pairs selected different interfaces.

## 5. Loops and ICMP

| ICMP type/code | Meaning |
|---|---|
| 8/0 | Echo request |
| 0/0 | Echo reply |
| 3/1 | Host unreachable (observed missing-route error) |
| 11/0 | TTL exceeded in transit |

TTL prevents indefinite forwarding; fix the conflicting routing decisions to remove a loop. The original packet header quoted in the error may show TTL 1 when the router discarded it.

## 6. OSPF basics

| Command | Purpose |
|---|---|
| `router ospf 1` | Create/select local OSPF process |
| `router-id 1.1.1.1` | Set unique router identifier |
| `network 10.0.12.0 0.0.0.3 area 0` | Enable OSPF on matching local interfaces in area 0 |
| `passive-interface Gi0/0` | Advertise local LAN without forming neighbours there |
| `ip ospf cost 50` | Override outgoing interface cost in interface mode |
| `no ip ospf cost` | Restore calculated interface cost (reference command) |
| `auto-cost reference-bandwidth 10000` | Set reference bandwidth in Mbps in router mode (reference command) |

Wildcard mask: /24 → 0.0.0.255, /30 → 0.0.0.3. Zero bits must match; one bits are ignored. FULL indicates synchronised adjacency; DR/BDR roles apply per broadcast network, not to user packet preference.

Default Cisco reference bandwidth is normally 100 Mbps. Interface cost is the integer quotient of reference bandwidth / interface bandwidth, with minimum 1. Use consistent reference bandwidth across OSPF routers. The lab verified cost 1 on all interfaces, then cost 50 on R1 Gi0/2. R1 preferred metric 2 over calculated 51, while R2 retained two metric-2 routes.

## 7. Verification and troubleshooting

| Command | What to check |
|---|---|
| `show ip interface brief` | Address, status and line protocol |
| `show ip route` | Installed routes and default route |
| `show running-config \| include ^ip route` | Configured static routes, including standby routes |
| `show ip arp` | Next-hop resolution or incomplete entries |
| `show ip interface Gi0/3` | Proxy ARP setting |
| `show ip cef DESTINATION` | Available next hops |
| `show ip cef exact-route SOURCE DESTINATION` | Selected next hop for address pair |
| `show ip sla configuration 1` | Actual frequency and timeout |
| `show ip sla statistics 1` | Probe success or failure |
| `show track 1` | Reachability and routing dependency |
| `show ip ospf neighbor` | Neighbour adjacency |
| `show ip ospf interface brief` | Cost and area |
| `show ip route ospf` | Installed OSPF routes |

Wireshark filters: `arp`, `icmp`, `icmp.type == 3`, `icmp.type == 11`, `icmp && ip.addr == 192.168.10.10`, `icmp && ip.addr == 10.0.12.1`. A missing reply in one capture may be present on another link. Confirm endpoint output and both routing directions before declaring connectivity failure.

Evidence: [ARP failure](evidence/cisco-cli/03-proxy-arp-disabled-incomplete.png), [tracked failover](evidence/cisco-cli/09-tracked-failover.png), [routing loop](evidence/wireshark/09-routing-loop-ttl.png), [OSPF routes](evidence/cisco-cli/16-ospf-equal-cost-routes.png), [final ping](evidence/cisco-cli/20-final-ospf-ping.png).
