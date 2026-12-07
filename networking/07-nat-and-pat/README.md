# NAT & PAT

## Introduction

After exploring [IP routing](../04-ip-routing/README.md) and [DHCP and DNS](../06-dhcp-and-dns/README.md), I wanted to understand how devices using private IPv4 addresses communicate with external networks. I started by testing routing without translation, then compared static NAT, dynamic NAT and PAT. Finally, I used Linux clients and a web server to explore port translation and inbound access.

I compared the NAT table, router statistics and packet captures before and after each change. These experiments give me the foundation I need for Internet-facing connectivity and network troubleshooting in LionraForge; more complex enterprise scenarios will be explored there.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential commands and concepts.

## Contents

- [Lab Environment](#1-lab-environment)
- [Network Communication Without NAT](#2-network-communication-without-nat)
- [Routing vs NAT](#3-routing-vs-nat)
- [Static NAT](#4-static-nat)
- [Dynamic NAT and Address Allocation](#5-dynamic-nat-and-address-allocation)
- [Dynamic NAT Pool Exhaustion and Recovery](#6-dynamic-nat-pool-exhaustion-and-recovery)
- [PAT — Sharing a Single External IP](#7-pat--sharing-a-single-external-ip)
- [ICMP Identifiers and Translation Lifetime](#8-icmp-identifiers-and-translation-lifetime)
- [TCP Port Translation and Collision Resolution](#9-tcp-port-translation-and-collision-resolution)
- [UDP Port Translation and Inactivity Timeout](#10-udp-port-translation-and-inactivity-timeout)
- [Static PAT — Port Forwarding](#11-static-pat--port-forwarding)
- [Static and Dynamic PAT Coexistence](#12-static-and-dynamic-pat-coexistence)
- [Troubleshooting](#13-troubleshooting)
- [Cisco CLI and Wireshark Reference](#14-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Isolated network topology |
| Cisco IOSv | Routing and NAT |
| Cisco IOSvL2 | Ethernet switching |
| VPCS | Basic IPv4 and ICMP tests |
| Python Docker containers | Linux clients, TCP/UDP echo and HTTP |
| Wireshark | Packet analysis at three network boundaries |

I started with two internal PCs, an edge router (R1), an ISP router (R2) and an external PC. I later added three internal PCs to exhaust the dynamic pool, then two Linux clients and two servers to test transport-layer translation and port forwarding.

```mermaid
flowchart TD
    PC1[PC1] --- SW1[SW1]
    PC2[PC2] --- SW1
    PC4[PC4] --- SW1
    PC5[PC5] --- SW1
    PC6[PC6] --- SW1
    C1[CLIENT1] --- SW1
    C2[CLIENT2] --- SW1
    S2[SERVER2] --- SW1
    SW1 ---|Gi1/0 to Gi0/0| R1[R1 - NAT]
    R1 ---|Gi0/1 to Gi0/0| R2[R2 - ISP]
    R2 ---|Gi0/1 to Gi1/0| SW2[SW2]
    SW2 --- PC3[PC3]
    SW2 --- S1[SERVER1]
```

| Device | Interface | IPv4 address | Default gateway |
|---|---|---|---|
| R1 | Gi0/0 | 192.168.10.1/24 | — |
| R1 | Gi0/1 | 198.51.100.2/24 | — |
| R2 | Gi0/0 | 198.51.100.1/24 | — |
| R2 | Gi0/1 | 203.0.113.1/24 | — |
| PC1 | Ethernet0 | 192.168.10.10/24 | 192.168.10.1 |
| PC2 | Ethernet0 | 192.168.10.20/24 | 192.168.10.1 |
| PC4 | Ethernet0 | 192.168.10.30/24 | 192.168.10.1 |
| PC5 | Ethernet0 | 192.168.10.40/24 | 192.168.10.1 |
| PC6 | Ethernet0 | 192.168.10.50/24 | 192.168.10.1 |
| CLIENT1 | eth0 | 192.168.10.60/24 | 192.168.10.1 |
| CLIENT2 | eth0 | 192.168.10.70/24 | 192.168.10.1 |
| SERVER2 | eth0 | 192.168.10.80/24 | 192.168.10.1 |
| PC3 | Ethernet0 | 203.0.113.10/24 | 203.0.113.1 |
| SERVER1 | eth0 | 203.0.113.20/24 | 203.0.113.1 |

The external networks use documentation prefixes from RFC 5737, not real public Internet addresses. R1 has a default route through 198.51.100.1. R2 normally has only its connected networks. The Docker template uses `python:3.12-alpine`, one adapter and a shell console. The final topology is shown above; the additional devices were introduced progressively.

## 2. Network Communication Without NAT

I verified local connectivity first: PC1 and PC2 could reach each other and their gateway. R1 could reach R2 and R2 could reach PC3. These tests established that the individual links were working before I introduced translation.

With R1's default route configured, a packet from PC1 can be forwarded towards PC3 without NAT. However, R2 has no route back to 192.168.10.0/24. The return path therefore fails. A successful gateway ping alone does not establish end-to-end connectivity.

This distinction is also visible in the deliberate NAT interface failures later in the lab, where the original private source address reaches PC3 but the reply fails at R2.

## 3. Routing vs NAT

I compared the missing return path with a routing-only configuration in which R2 has a route to the internal subnet via R1. Routing can provide connectivity between private networks when routes exist in both directions. It does not change the source or destination address.

NAT solves a different problem. Private IPv4 addresses can be reused by independent networks and are not globally routed on the public Internet. Translation allows internal devices to communicate using an address that is reachable from the outside network. It does not replace routing: the translated traffic still needs a working route in each direction.

I removed the temporary return route before testing NAT so that successful replies would depend on the translation rather than a route to the private subnet.

## 4. Static NAT

I marked R1 Gi0/0 as `ip nat inside` and Gi0/1 as `ip nat outside`, then configured a one-to-one mapping for PC1:

```text
ip nat inside source static 192.168.10.10 198.51.100.10
```

![01 static nat before traffic](evidence/cisco-cli/01-static-nat-before-traffic.png)

The mapping was present before any traffic: one static entry, no dynamic entries and zero NAT hits. PC1 then successfully pinged PC3.

![02 static nat ping](evidence/cisco-cli/02-static-nat-ping.png)

| NAT term | Address in this example |
|---|---|
| Inside local | 192.168.10.10 |
| Inside global | 198.51.100.10 |
| Outside local | 203.0.113.10 |
| Outside global | 203.0.113.10 |

The inside global address represents PC1 on the outside network. A static mapping reserves that association even when no session is active. Unlike overload, it translates the address rather than selecting a different transport port for each client.

## 5. Dynamic NAT and Address Allocation

I removed the static mapping and configured ACL 1 to match 192.168.10.0/24. I created `PUBLIC-POOL` with four addresses, 198.51.100.100–103, and associated the ACL with the pool without overload.

PC1 and PC2 initially received .100 and .101 respectively. Unlike static NAT, these mappings were created on demand. I compared the simple address mapping and the extended ICMP entry: the former had a 24-hour default timeout and the latter a 60-second timeout.

I temporarily changed the general dynamic translation timeout to 120 seconds. The extended ICMP entry expired first; the simple mapping remained until its own inactivity timer expired. New traffic reused the mapping while it was valid. After expiry, the same global address could be allocated to another host. I restored the default timeout before moving on.

Dynamic NAT does not guarantee that a host will receive the same global address next time.

## 6. Dynamic NAT Pool Exhaustion and Recovery

I added PC4, PC5 and PC6 to the internal network and tested five clients against the four-address pool.

| Client | Inside local | Inside global during exhaustion test |
|---|---|---|
| PC1 | 192.168.10.10 | 198.51.100.101 |
| PC2 | 192.168.10.20 | 198.51.100.100 |
| PC4 | 192.168.10.30 | 198.51.100.102 |
| PC5 | 192.168.10.40 | 198.51.100.103 |
| PC6 | 192.168.10.50 | No address available |

![03 pool exhaustion statistics](evidence/cisco-cli/03-pool-exhaustion-statistics.png)

![04 pc6 host unreachable](evidence/cisco-cli/04-pc6-host-unreachable.png)

Four hosts communicated successfully; the table contained four simple and four extended entries. PC6 received ICMP Type 3 Code 1 (Host Unreachable) from R1, while PC1 could still reach PC3. Pool utilisation was 100% and pool misses increased.

### What happens if an address is released?

I selectively cleared PC4's mapping:

```text
clear ip nat translation inside 198.51.100.102 192.168.10.30
```

Pool utilisation dropped to 75%. PC6 then received .102 and its ping succeeded (16.931 ms). The pool returned to 100%, and PC4 subsequently failed when trying to obtain a new mapping.

![05 pc6 after release](evidence/cisco-cli/05-pc6-after-release.png)

![06 pc4 after reallocation](evidence/cisco-cli/06-pc4-after-reallocation.png)

This solved the immediate allocation problem for PC6 but did not increase the pool capacity. I moved to PAT to allow more internal clients to share a smaller number of external addresses.

## 7. PAT — Sharing a Single External IP

I cleared the dynamic translations, removed the pool association and pool, and retained ACL 1 and both NAT interface roles. I configured overload using R1's external interface address:

```text
ip nat inside source list 1 interface GigabitEthernet0/1 overload
```

All five internal VPCS clients could now reach PC3 using 198.51.100.2. Their ICMP identifiers distinguished the translations.

![01 pat five clients wan](evidence/wireshark/01-pat-five-clients-wan.png)

PAT is not simply a larger dynamic NAT pool. Multiple simultaneous connections share the same inside global address, with transport ports or ICMP identifiers helping distinguish their traffic.

## 8. ICMP Identifiers and Translation Lifetime

I sent five pings from PC1 and compared the translation table with the captures. The VPCS implementation used a different identifier for each echo request: 36677, 36933, 37189, 37445 and 37701 (hexadecimal 0x8f45 through 0x9345 in steps of 0x100). Each request and reply was visible across the three capture points.

![07 vpcs icmp translations](evidence/cisco-cli/07-vpcs-icmp-translations.png)

I then added CLIENT1 and CLIENT2 using Linux containers, and SERVER1 on the external network. Unlike VPCS, Linux used one identifier for successive requests in the same ping process. Concurrent Linux pings produced separate mappings with identifiers 56 and 318 while sharing the same external IP.

![02 linux icmp capture](evidence/wireshark/02-linux-icmp-capture.png)

![08 linux icmp timeout](evidence/cisco-cli/08-linux-icmp-timeout.png)

I observed the difference between the creation time and the inactivity countdown. Continuing to send requests refreshed the mapping; after stopping, the countdown reached zero and the entry disappeared. The ICMP timeout observed was 60 seconds. ICMP has no TCP or UDP port: the value after the address in the ICMP translation row is the identifier.

## 9. TCP Port Translation and Collision Resolution

I ran a Python TCP echo service on SERVER1 (203.0.113.20:8080). CLIENT1 and CLIENT2 first connected with different source ports, 50001 and 50002. Both source ports were preserved, while the source IP changed to 198.51.100.2. The server received and echoed 27-byte messages.

![09 tcp server distinct ports](evidence/cisco-cli/09-tcp-server-distinct-ports.png)

### Does PAT always change the source port?

I repeated the experiment with both clients using source port 50001 and the same destination. CLIENT1 retained 50001 and CLIENT2 was translated to 1024.

| Client | Inside local | Inside global | Destination |
|---|---|---|---|
| CLIENT1 | 192.168.10.60:50001 | 198.51.100.2:50001 | 203.0.113.20:8080 |
| CLIENT2 | 192.168.10.70:50001 | 198.51.100.2:1024 | 203.0.113.20:8080 |

![03 tcp collision capture a](evidence/wireshark/03-tcp-collision-capture-a.png)

![04 tcp collision capture b](evidence/wireshark/04-tcp-collision-capture-b.png)

![05 tcp collision capture c](evidence/wireshark/05-tcp-collision-capture-c.png)

The SYN, SYN/ACK and ACK established the connections before the echo data was exchanged. Return traffic addressed to 198.51.100.2:1024 was translated back to CLIENT2:50001. Port 1024 was the allocation in this experiment, not a guaranteed port for every collision. The active TCP translation displayed a timeout of 86400000 ms (24 hours); I did not wait 24 hours to verify expiry, and TCP state can change the effective lifetime.

## 10. UDP Port Translation and Inactivity Timeout

I used a UDP echo service on SERVER1 at the same port, 8080. Different client ports were preserved. When both clients used 50001, CLIENT2 was again remapped to 1024. The earlier CLIENT2:50002 mapping remained in the table until its timer expired.

![06 udp collision inside](evidence/wireshark/06-udp-collision-inside.png)

![07 udp collision outside](evidence/wireshark/07-udp-collision-outside.png)

![08 udp collision remote](evidence/wireshark/08-udp-collision-remote.png)

The collision experiment exchanged 40-byte UDP payloads. There was no TCP handshake; the mapping was created by the datagram and used for the reply. I stopped sending traffic and watched the five-minute inactivity timer decrease until all dynamic entries disappeared.

| Translation | Timeout observed |
|---|---|
| Dynamic simple address mapping | 86400 s (temporarily changed to 120 s) |
| ICMP | 60 s |
| UDP | 300 s |
| TCP active timeout field | 86400 s |
| Static PAT parent mapping | No inactivity expiry |

These are the values observed on the tested IOSv instance, not universal timeouts for every device or TCP state.

## 11. Static PAT — Port Forwarding

I added SERVER2 at 192.168.10.80 and ran a Python HTTP server on port 80. CLIENT1 successfully retrieved the page locally without crossing R1.

![10 local http success](evidence/cisco-cli/10-local-http-success.png)

From SERVER1, a connection to the private address failed with Host Unreachable. A connection to R1 at 198.51.100.2:8080 failed with Connection Refused. The WAN capture showed a TCP reset, and no corresponding TCP traffic appeared on the internal link.

![09 before port forwarding wan](evidence/wireshark/09-before-port-forwarding-wan.png)

I retained dynamic overload and added:

```text
ip nat inside source static tcp 192.168.10.80 80 198.51.100.2 8080 extendable
```

The static mapping appeared immediately. SERVER1 could now retrieve the internal HTML page through R1.

![11 external http success](evidence/cisco-cli/11-external-http-success.png)

![10 translated http inside](evidence/wireshark/10-translated-http-inside.png)

```mermaid
sequenceDiagram
    participant E as SERVER1
    participant R as R1
    participant S as SERVER2
    E->>R: SYN to 198.51.100.2:8080
    R->>S: SYN to 192.168.10.80:80
    S->>R: SYN ACK from port 80
    R->>E: SYN ACK from port 8080
    E->>S: HTTP GET through R1
    S->>E: HTTP 200 OK through R1
```

The external source remained 203.0.113.20; the destination IP and port changed on the inside link. On the reply, R1 translated the server's source address and port back to the public endpoint. A session-specific TCP entry appeared alongside the persistent static entry. After the session entry expired, the static mapping remained.

This is port forwarding, not a firewall policy or a recommendation to expose an unrestricted production service.

## 12. Static and Dynamic PAT Coexistence

I kept PC1 pinging PC3 while SERVER1 accessed SERVER2 through the forwarded port. The captures showed interleaved outgoing ICMP and incoming HTTP traffic; both were successful using 198.51.100.2.

![11 concurrent pat wan](evidence/wireshark/11-concurrent-pat-wan.png)

![12 concurrent http success](evidence/cisco-cli/12-concurrent-http-success.png)

The dynamic and static rules serve different purposes and can coexist. Dynamic PAT supports inside-initiated connections; static PAT provides a fixed destination for an outside-initiated connection. After inactivity, the table returned to one static entry and no dynamic entries.

## 13. Troubleshooting

I introduced one fault at a time, keeping the translation rules and IP addressing intact.

### Missing NAT inside interface

I removed `ip nat inside` from R1 Gi0/0. PC1 could still reach PC2 and its gateway, but its external ping timed out.

![13 missing inside connectivity](evidence/cisco-cli/13-missing-inside-connectivity.png)

![12 missing inside wan](evidence/wireshark/12-missing-inside-wan.png)

![13 missing inside remote](evidence/wireshark/13-missing-inside-remote.png)

The source remained 192.168.10.10 on all three links. The request arrived at PC3, which sent an Echo Reply. R2 returned Host Unreachable because it had no route to the private network. The NAT hits did not increase. I restored `ip nat inside`; PC1 then received a reply with TTL 62 and a round-trip time of 25.097 ms.

![14 inside recovery ping](evidence/cisco-cli/14-inside-recovery-ping.png)

### Missing NAT outside interface

After clearing the dynamic entries, I removed `ip nat outside` from Gi0/1. The static forwarding mapping and the dynamic overload rule remained configured.

![15 missing outside configuration](evidence/cisco-cli/15-missing-outside-configuration.png)

![16 missing outside connectivity](evidence/cisco-cli/16-missing-outside-connectivity.png)

![14 missing outside inside](evidence/wireshark/14-missing-outside-inside.png)

![15 missing outside wan](evidence/wireshark/15-missing-outside-wan.png)

![16 missing outside remote](evidence/wireshark/16-missing-outside-remote.png)

| Capture | Request frame | Source | TTL |
|---|---:|---|---:|
| SW1–R1 | 22 | 192.168.10.10 | 64 |
| R1–R2 | 5 | 192.168.10.10 | 63 |
| R2–SW2 | 11 | 192.168.10.10 | 62 |

All requests used identifier 0xff66. On the remote link, frame 14 was PC3's reply to the private address; frame 15 was R2's Host Unreachable message to PC3. The gateway ping succeeded, but no new translation was created.

I also tested the inbound HTTP service. SERVER1 received Connection Refused, despite the static mapping remaining visible.

![17 missing outside http error](evidence/cisco-cli/17-missing-outside-http-error.png)

![17 missing outside http wan](evidence/wireshark/17-missing-outside-http-wan.png)

![18 missing outside http inside](evidence/wireshark/18-missing-outside-http-inside.png)

On the WAN link, frame 40 was a SYN from 203.0.113.20:59146 to 198.51.100.2:8080, followed by R1's RST/ACK in frame 41. No corresponding SYN appeared on the internal link. The static mapping alone was not sufficient for forwarding.

### Recovery and verification

I restored `ip nat outside` and repeated both tests. PC1 received an Echo Reply (67.955 ms, TTL 62) and SERVER1 retrieved the HTML page.

![18 outside recovery translations](evidence/cisco-cli/18-outside-recovery-translations.png)

![19 outside recovery ping](evidence/cisco-cli/19-outside-recovery-ping.png)

![20 outside recovery http](evidence/cisco-cli/20-outside-recovery-http.png)

![19 outside recovery inside](evidence/wireshark/19-outside-recovery-inside.png)

![20 outside recovery wan](evidence/wireshark/20-outside-recovery-wan.png)

![21 outside recovery remote](evidence/wireshark/21-outside-recovery-remote.png)

| Test | Before restoration | After restoration |
|---|---|---|
| Outside interface | None | Gi0/1 |
| PC1 external ping | Timeout | Successful |
| HTTP access | Connection Refused | HTTP 200 OK |
| Dynamic translations | 0 | 2 |
| NAT hits | 1158 | 1170 |

The recovered ICMP exchange used identifier 0xfe68 (65128), matching the translation table. WAN frames 96–97 showed the translated request and reply; internal frames 280–281 showed the original private address. For HTTP, WAN frames 99–101 and inside frames 289–291 showed the complete TCP handshake. The HTTP 200 response appeared in WAN frame 105 and inside frame 295. The external source port 35188 remained unchanged, while the destination changed from 198.51.100.2:8080 to 192.168.10.80:80.

The fault was resolved and both services were verified. I did not need to modify the routes, ACL or translation rules.

| Symptom | Check |
|---|---|
| Gateway works but remote ping fails | Routing in both directions and NAT interface roles |
| Some clients work, others fail | Pool allocation and eligibility ACL |
| Static entry exists but connection refused | Inside/outside roles, server listener and packet path |
| NAT hits do not increase | Whether traffic crosses the correct translation boundary |

The main lesson is to verify the packet path and return traffic, not just the presence of configuration or a translation entry.

## 14. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show ip interface brief` | Interface addressing and state |
| `show ip route` | Routing and return path |
| `show access-lists` | NAT traffic selection |
| `show ip nat translations` | Current mappings |
| `show ip nat translations verbose` | Translation lifetimes and details |
| `show ip nat statistics` | Interface roles, pool allocation and counters |
| `show running-config interface GigabitEthernet0/1` | External interface configuration |
| `clear ip nat translation *` | Clear dynamic translations in an isolated lab |

Useful Wireshark filters: `arp or icmp`, `icmp.type == 3`, `tcp.port == 8080`, `udp.port == 8080`, `tcp.port == 80 or tcp.port == 8080`, `http`.

See the [walkthrough](practical-walkthrough.md) for reproduction commands and the [quick reference](quick-reference.md) for a concise review. Protocol references: [RFC 1918](https://datatracker.ietf.org/doc/html/rfc1918), [RFC 3022](https://datatracker.ietf.org/doc/html/rfc3022), [RFC 5737](https://datatracker.ietf.org/doc/html/rfc5737).
