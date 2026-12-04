# DHCP & DNS

## Introduction

After exploring [IP routing](../04-ip-routing/README.md) and [inter-VLAN routing](../05-inter-vlan-routing/README.md), I wanted to understand how endpoints obtain network settings and resolve names without configuring every device manually. I started with a single local network, then moved one client behind a second router and used a central DHCP server for both networks. Finally, I configured DNS and distributed its address through DHCP.

I compared the client settings, server bindings and packet captures at each stage. These experiments give me the foundation I need for centralised network services and IT support troubleshooting in LionraForge.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential commands and concepts.

## Contents

- [Lab Environment](#1-lab-environment)
- [DHCP Discover Before Server Configuration](#2-dhcp-discover-before-server-configuration)
- [DHCP Server Configuration and DORA](#3-dhcp-server-configuration-and-dora)
- [Lease Management and Address Reallocation](#4-lease-management-and-address-reallocation)
- [Centralised DHCP and Relay](#5-centralised-dhcp-and-relay)
- [Connectivity and ICMP Redirect](#6-connectivity-and-icmp-redirect)
- [DNS Name Resolution](#7-dns-name-resolution)
- [DHCP and DNS Integration](#8-dhcp-and-dns-integration)
- [Troubleshooting](#9-troubleshooting)
- [Cisco CLI and Wireshark Reference](#10-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Virtual network topology |
| Cisco IOSv | DHCP, DNS, routing and relay |
| Cisco IOSvL2 | Local Ethernet switching |
| VPCS | Two DHCP and DNS clients |
| Wireshark | DHCP, ARP, DNS and ICMP analysis |
| PuTTY | Console access |

I started with both PCs and R1 in the same broadcast domain.

```mermaid
flowchart TD
    R1[R1 - 192.168.10.1/24] ---|Gi0/0 to Gi1/0| SW1[SW1]
    SW1 ---|Gi0/0| PC1[PC1]
    SW1 ---|Gi0/1| PC2[PC2]
```

The endpoints initially had no manually assigned IP addresses. Later I moved PC1 to a separate network behind R2. The addresses below describe the final topology.

| Device | Interface | IPv4 address | Default gateway |
|---|---|---|---|
| R1 | Gi0/0 | 192.168.10.1/24 | — |
| R2 | Gi0/0 | 192.168.10.2/24 | — |
| R2 | Gi0/1 | 192.168.20.1/24 | — |
| PC1 | Ethernet0 | 192.168.20.100/24 | 192.168.20.1 |
| PC2 | Ethernet0 | 192.168.10.101/24 | 192.168.10.1 |

## 2. DHCP Discover Before Server Configuration

I first requested an address on PC1 without a configured DHCP pool. Before that test I noticed a 345-byte Discover (frame 20) with source MAC `0c:f5:1a:83:00:00`. I checked R1's interface and confirmed that the MAC belonged to Gi0/0, which was then administratively down with no IP address. The cause of the earlier transmission was not established.

After configuring R1's interface with 192.168.10.1/24, I repeated the request without creating a pool.

![PC1 cannot find a DHCP server](evidence/cisco-cli/01-discover-no-server.png)



![Discover retries on the PC1 link](evidence/wireshark/01a-discover-pc1.png)



![Discover retries on the R1 link](evidence/wireshark/01b-discover-r1.png)



![Discover retries on the PC2 link](evidence/wireshark/01c-discover-pc2.png)

| Field | Observed value |
|---|---|
| Source MAC | 00:50:79:66:68:00 |
| Destination MAC | ff:ff:ff:ff:ff:ff |
| Source IP | 0.0.0.0 |
| Destination IP | 255.255.255.255 |
| UDP ports | 68 → 67 |
| Transaction ID | 0x68deae0d |
| Captured length | 406 bytes |

PC1 sent three Discover messages (frames 16, 17 and 20), with approximately one and three seconds between attempts. All three links showed the same transaction. PC2 received the broadcast because it was in the same Layer 2 domain, but no server offered an address. No ARP was needed for the initial broadcast.

## 3. DHCP Server Configuration and DORA

I configured the `EMPLOYEES` pool on R1 for 192.168.10.0/24, excluding addresses .1–.99 and advertising 192.168.10.1 as the gateway. This leaves 155 candidate addresses from .100 to .254. The pool display reports the full 254-host subnet; exclusions are configured separately.

![Initial DHCP pool and empty bindings](evidence/cisco-cli/02-initial-pool-statistics.png)

The first successful request assigned PC1 192.168.10.100/24.

![PC1 receives its address and gateway](evidence/cisco-cli/03-pc1-initial-address.png)



![Successful DORA exchange](evidence/wireshark/02-dora-overview.png)

| Message | PC1 frame | R1-link frame | IPv4 source → destination | UDP |
|---|---:|---:|---|---|
| Discover | 521 | 625 | 0.0.0.0 → 255.255.255.255 | 68 → 67 |
| Offer | 522 | 626 | 192.168.10.1 → 192.168.10.100 | 67 → 68 |
| Request | 524 | 629 | 0.0.0.0 → 255.255.255.255 | 68 → 67 |
| ACK | 525 | 630 | 192.168.10.1 → 192.168.10.100 | 67 → 68 |

All four messages use transaction ID `0x517def3e`.

```mermaid
sequenceDiagram
    participant C as PC1
    participant S as R1
    C->>S: Discover (UDP 68 to 67)
    S->>C: Offer (UDP 67 to 68)
    C->>S: Request (UDP 68 to 67)
    S->>C: ACK (UDP 67 to 68)
```

### Why did PC2 only capture Discover?


![Original DHCP Discover](evidence/wireshark/03-discover.png)



![Unicast DHCP Offer](evidence/wireshark/04-offer.png)



![DHCP Request with Ethernet unicast and IP broadcast](evidence/wireshark/05-request.png)



![DHCP ACK](evidence/wireshark/06-ack.png)

The Discover was an Ethernet broadcast, while Offer and ACK were unicast to PC1. The Request had an IPv4 broadcast destination but an Ethernet unicast destination (R1's MAC), which explains why PC2 did not see it. The BOOTP broadcast flag was zero. In this VPCS capture the initial Request also set `ciaddr` to 192.168.10.100; RFC 2131 specifies zero in the SELECTING state. The observed client behaviour should not be treated as a general DHCP rule.

### What information did the client receive?

| DHCP option | Value |
|---|---|
| 1 — Subnet mask | 255.255.255.0 |
| 3 — Router | 192.168.10.1 |
| 51 — Lease | 86400 seconds |
| 54 — Server identifier | 192.168.10.1 |
| 58 — Renewal (T1) | 43200 seconds |
| 59 — Rebinding (T2) | 75600 seconds |
| 6 — DNS server | Not present |

Discover and Request were 406 bytes; Offer and ACK were 342 bytes. The DHCP payloads were 364 and 300 bytes respectively.


![Automatic binding, pool and server statistics](evidence/cisco-cli/04-binding-and-conflicts.png)

R1 recorded one automatic binding with client identifier `0100.5079.6668.00` (Ethernet hardware type 01 followed by the client MAC), and Current Index advanced to .101. No conflicts were recorded. PC1 successfully pinged its gateway three times with reply TTL 255, confirming that the allocated address was usable.

## 4. Lease Management and Address Reallocation

I used `ip dhcp -r` on PC1 and compared its settings with the server binding before and after the operation.

![Client lease before and after manual reacquisition](evidence/cisco-cli/05-manual-renewal.png)



![Updated server binding expiration](evidence/cisco-cli/06-renewed-binding.png)



![Discover during manual reacquisition](evidence/wireshark/07a-renew-discover.png)



![Offer during manual reacquisition](evidence/wireshark/07b-renew-offer.png)



![Request during manual reacquisition](evidence/wireshark/07c-renew-request.png)



![ACK during manual reacquisition](evidence/wireshark/07d-renew-ack.png)

PC1 retained 192.168.10.100 and its remaining lease increased from 84466 to 86396 seconds. The capture showed a complete DORA exchange rather than the standard automatic T1 renewal. Normally a client tries to renew with its original server at T1, then rebinds at T2 if renewal fails.

### What happens when a client releases its address?

I released the lease with `ip dhcp -x`. Frame 1925 showed a DHCPRELEASE from 192.168.10.100 to 192.168.10.1, UDP 68 → 67. No ACK is required for Release.

![DHCP Release](evidence/wireshark/08-release.png)



![PC1 address and gateway cleared](evidence/cisco-cli/07a-release-client.png)



![Binding removed and leased count zero](evidence/cisco-cli/07b-release-server.png)

The server removed the binding, and PC1 displayed 0.0.0.0/0 with no gateway even though old lease metadata remained visible. I then requested an address on PC2.

![PC2 binding and allocation index](evidence/cisco-cli/08-pc2-reallocation.png)

PC2 received 192.168.10.101 instead of the released .100, and Current Index advanced to .102. This is the allocation behaviour of the tested IOS instance; a released address does not have to be the very next address allocated.

## 5. Centralised DHCP and Relay

I moved PC1 to R2 Gi0/1 and connected R2 Gi0/0 to SW1 Gi1/1. R1 remained the DHCP server, with a second pool named `REMOTE-EMPLOYEES` for 192.168.20.0/24 and a return route through 192.168.10.2.

```mermaid
flowchart TD
    R1[R1 - DHCP and DNS - 192.168.10.1] ---|Gi0/0 to Gi1/0| SW1[SW1]
    SW1 ---|Gi0/1| PC2[PC2 - 192.168.10.101]
    SW1 ---|Gi1/1 to Gi0/0| R2[R2 - 192.168.10.2]
    R2 ---|Gi0/1 - 192.168.20.1| PC1[PC1 - 192.168.20.100]
```

Before enabling relay, PC1's Discover messages appeared on the client link (frames 6–8, transaction `0x17fb1a30`) but not on the server-side link.

![Discover on the remote client link](evidence/wireshark/09a-before-relay-client.png)



![No DHCP traffic on the server-side link](evidence/wireshark/09b-before-relay-server.png)

A router does not normally forward the limited broadcast 255.255.255.255. I enabled `ip helper-address 192.168.10.1` on R2 Gi0/1, the interface receiving the client broadcasts. PC1 then obtained 192.168.20.100/24.

![Remote DHCP allocation](evidence/cisco-cli/09-remote-client.png)



![Bindings from both networks](evidence/cisco-cli/10-two-pool-bindings.png)

### How does the server know which pool to use?



![Discover before relay](evidence/wireshark/11-original-discover.png)



![Discover after relay](evidence/wireshark/12-relayed-discover.png)

| Field | Original Discover (35) | Relayed Discover (154) |
|---|---|---|
| Ethernet source | 00:50:79:66:68:00 | 0c:1c:c3:ba:00:00 |
| Ethernet destination | ff:ff:ff:ff:ff:ff | 0c:f5:1a:83:00:00 |
| Source IP | 0.0.0.0 | 192.168.20.1 |
| Destination IP | 255.255.255.255 | 192.168.10.1 |
| UDP | 68 → 67 | 67 → 67 |
| giaddr | 0.0.0.0 | 192.168.20.1 |
| hops | 0 | 1 |
| chaddr | PC1 MAC | PC1 MAC |
| Transaction ID | 0x1d88ea05 | 0x1d88ea05 |

R2 placed the client-facing interface address in `giaddr`. R1 used that value to select the remote subnet and send its reply to the relay. The original client MAC, hostname, client identifier and transaction ID remained unchanged. The packet was still 406 bytes because `giaddr` and `hops` are existing fields.

### How does the response reach the client?


![Offer from R1 to R2](evidence/wireshark/13-server-offer.png)



![Offer from R2 to PC1](evidence/wireshark/14-relayed-offer.png)

| Field | Server Offer (157) | Relayed Offer (36) |
|---|---|---|
| Source MAC | R1 Gi0/0 | R2 Gi0/1 |
| Destination MAC | R2 Gi0/0 | PC1 |
| Source IP | 192.168.10.1 | 192.168.20.1 |
| Destination IP | 192.168.20.1 | 192.168.20.100 |
| UDP | 67 → 67 | 67 → 68 |
| giaddr | 192.168.20.1 | 192.168.20.1 |
| yiaddr | 192.168.20.100 | 192.168.20.100 |
| hops | 0 | 0 |
| Option 54 | 192.168.10.1 | 192.168.10.1 |

Option 54 identifies R1 as the DHCP server even when the response arriving at PC1 has R2's source IP. The relay is not the server. The successful exchange used transaction `0x1d88ea05`, with two Discover messages followed by Offer, Request and ACK.

## 6. Connectivity and ICMP Redirect

After verifying the remote binding, I tested connectivity in both directions.

![Connectivity from PC1](evidence/cisco-cli/11a-connectivity-pc1.png)



![Connectivity from PC2 and ICMP Redirect](evidence/cisco-cli/11b-connectivity-pc2.png)

| Test | Result | Reply TTL |
|---|---|---:|
| PC1 → R2 | 3/3 replies | 255 |
| PC1 → R1 | 3/3 replies | 254 |
| PC1 → PC2 | 3/3 replies | 62 |
| PC2 → PC1 | 3/3 replies | 63 |

PC1 reaches PC2 through R2, but PC2 initially uses R1 as its gateway. The return traffic can therefore pass through R1 and R2, explaining TTL 62 instead of 63. PC2 also displayed a redirect from 192.168.10.1 to 192.168.10.2.


![ICMP Redirect, frame 919](evidence/wireshark/15-icmp-redirect.png)

The redirect was ICMP Type 5, Code 0, from R1 to PC2, advertising R2 as a better next hop. The message included the original IPv4 header (192.168.10.101 → 192.168.20.100). This does not necessarily change the DHCP default gateway. I kept the original topology to observe the asymmetric paths.

## 7. DNS Name Resolution

Before configuring DNS, I tried reaching PC2 by name and by address.

![Hostname fails while IP ping succeeds](evidence/cisco-cli/12-dns-baseline.png)



![ARP and ICMP without DNS](evidence/wireshark/16-dns-baseline.png)

The hostname failed with `Cannot resolve pc2.lab.test`, while the IP ping succeeded. This is an important distinction in IT support: basic network connectivity can work even when name resolution fails.

I enabled `ip dns server` on R1 and created four static mappings using `ip host`. I manually configured the DNS server on PC1 first, keeping DHCP distribution separate from DNS service verification.

![Static mappings on R1](evidence/cisco-cli/13-dns-host-table.png)



![PC1 resolves and pings PC2](evidence/cisco-cli/14-dns-resolution.png)

| Hostname | IPv4 address |
|---|---|
| r1.lab.test | 192.168.10.1 |
| r2.lab.test | 192.168.20.1 |
| pc1.lab.test | 192.168.20.100 |
| pc2.lab.test | 192.168.10.101 |

### How does DNS resolution lead to an ICMP request?


![DNS query, frame 38](evidence/wireshark/17-dns-query.png)



![DNS response, frame 39](evidence/wireshark/18a-dns-response.png)



![A record and DNS TTL](evidence/wireshark/18b-dns-answer.png)

| Field | Query 38 | Response 39 |
|---|---|---|
| IPv4 | 192.168.20.100 → 192.168.10.1 | 192.168.10.1 → 192.168.20.100 |
| UDP | 55342 → 53 | 53 → 55342 |
| Transaction ID | 0x537b | 0x537b |
| Flags | 0x0100 | 0x8180 |
| Questions / answers | 1 / 0 | 1 / 1 |
| Length | 72 bytes | 88 bytes |

The query was type A, class IN. The answer contained 192.168.10.101, a 10-second DNS TTL and four bytes of address data. RD was set in the query and RA in the response; AA and TC were zero. The response reported no error. These flags do not establish that upstream recursion took place.

The client used UDP source port 55342 and server port 53. On the PC1 link the destination MAC was R2 Gi0/1 because the DNS server was on a different network. DNS returns an address; it does not replace ARP or routing.


![DNS query and response followed by ICMP](evidence/wireshark/19-dns-icmp-sequence.png)

Frames 38–41 showed the DNS exchange followed by the ICMP exchange. The DNS response took 23.462 ms; the ICMP request followed 0.478 ms later. DNS TTL measures cache lifetime, IPv4 TTL limits forwarding and the DHCP lease limits address allocation lifetime. These three values serve different purposes.

## 8. DHCP and DNS Integration

I added `dns-server 192.168.10.1` to both DHCP pools. I tested PC2 first because it had no manually configured DNS server.

![PC2 before and after DHCP reacquisition](evidence/cisco-cli/15-local-dns-integration.png)



![Option 6 in the local DHCP ACK](evidence/wireshark/21-local-ack-option6.png)

PC2 retained 192.168.10.101 and received DNS 192.168.10.1. Frame 8 on the R1 link confirmed Option 6, length 4, with value 192.168.10.1. The hostname ping to PC1 succeeded.


![Local DHCP, ARP, DNS and ICMP sequence](evidence/wireshark/20-local-integration.png)

PC2 frames 27–30 showed DORA, frames 32–34 Gratuitous ARP, frames 41–42 ARP for R1, frames 43–44 DNS, and frames 45–47 ICMP request, redirect and reply. Frames 48–49 resolved R2's MAC.


![Same ICMP request entering and leaving R1](evidence/wireshark/22-asymmetric-routing.png)

On the R1 link, frames 25 and 27 showed the same ICMP request with TTL 64 and 63. The reply bypassed R1. Wireshark's “no response found” on that link did not mean the ping failed.

### Does the DNS option also reach the remote network?

I repeated the DHCP acquisition and hostname test on PC1.

![Remote client settings and successful hostname ping](evidence/cisco-cli/16-remote-dns-integration.png)



![Remote DORA, ARP, DNS and ICMP sequence](evidence/wireshark/23-remote-integration.png)



![Remote DHCP ACK with Option 6, frame 181](evidence/wireshark/24-remote-ack-option6.png)

Frame 181 confirmed `giaddr` 192.168.20.1, Option 54 192.168.10.1 and Option 6 192.168.10.1. This establishes that the DNS configuration was delivered through the relay. PC1 resolved PC2 and received a ping reply with TTL 62.


![Final DHCP configuration and both bindings](evidence/cisco-cli/17-final-pools-bindings.png)

| Setting | PC1 | PC2 |
|---|---|---|
| IP address | 192.168.20.100/24 | 192.168.10.101/24 |
| Gateway | 192.168.20.1 | 192.168.10.1 |
| DHCP server | 192.168.10.1 | 192.168.10.1 |
| DNS server | 192.168.10.1 | 192.168.10.1 |
| Name resolution and ping | Success | Success |

Both clients now use the same central services. The DNS mappings are static and will not automatically follow changes in DHCP addresses. More complete DNS services and integration with Active Directory will be explored in LionraForge.

## 9. Troubleshooting

| Symptom | First checks |
|---|---|
| No DHCP Offer | Interface state, VLAN, Discover capture, pool configuration, exclusions |
| Local DHCP works, remote fails | Client-facing helper, giaddr, server pool and return route |
| Address acquired, DNS empty | DHCP Option 6, correct pool, reacquire lease |
| IP ping works, hostname fails | Client DNS address, query/response, server record |
| No reply in router capture | Compare endpoint captures and routing paths before assuming loss |

## 10. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show ip interface brief` | Interface state |
| `show ip route` | Routing and return path |
| `show ip dhcp pool` | Pool utilisation and allocation index |
| `show ip dhcp binding` | Client leases |
| `show ip dhcp server statistics` | DHCP message counters |
| `show ip dhcp conflict` | Recorded conflicts |
| `show running-config \| section ip dhcp` | Pool and exclusion configuration |
| `show hosts` | DNS mappings |

Useful Wireshark filters: `dhcp`, `dns`, `udp.port == 67 or udp.port == 68`, `udp.port == 53`, `arp or icmp`, `icmp.type == 5`. See the [walkthrough](practical-walkthrough.md) for reproduction commands and the [quick reference](quick-reference.md) for a concise review.

Protocol references: [RFC 2131](https://datatracker.ietf.org/doc/html/rfc2131), [RFC 2132](https://datatracker.ietf.org/doc/html/rfc2132), [RFC 1035](https://datatracker.ietf.org/doc/html/rfc1035).
