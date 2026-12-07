# Access Control Lists (ACLs)

## Introduction

After exploring [NAT & PAT](../07-nat-and-pat/README.md), I wanted to understand how a router can control traffic between networks even when routing is working correctly. I started by restricting access based on a single source address, then expanded the restriction to a subnet and finally used an extended ACL to allow a web application while blocking other traffic to the same server.

I compared connectivity tests, ACL counters and Wireshark captures, then deliberately changed the rule order and removed a permit rule to see how configuration mistakes affect users. These are useful foundations for troubleshooting and implementing network security policies in LionraForge.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential commands and concepts.

## Contents

- [Lab Environment](#1-lab-environment)
- [Baseline Connectivity](#2-baseline-connectivity)
- [Standard ACL](#3-standard-acl)
- [Wildcard Mask and Subnet Filtering](#4-wildcard-mask-and-subnet-filtering)
- [Extended ACL](#5-extended-acl)
- [ACL Placement and Direction](#6-acl-placement-and-direction)
- [Rule Order and First Match](#7-rule-order-and-first-match)
- [Implicit Deny](#8-implicit-deny)
- [Troubleshooting and Recovery](#9-troubleshooting-and-recovery)
- [Cisco CLI and Wireshark Reference](#10-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Isolated network topology |
| Cisco IOSv | Routing and IPv4 ACLs |
| Cisco IOSvL2 | Ethernet switching |
| VPCS | ICMP connectivity tests |
| Python Docker containers | HTTP server and clients |
| Wireshark | Traffic analysis before and after filtering |

I built three routed subnets representing Employees, IT Support and Servers. I used separate switches rather than VLAN trunks to keep the focus on ACL behaviour.

![Initial topology](evidence/cisco-cli/01-initial-topology.png)

I added PC4 during the standard ACL experiment and CLIENT1 and CLIENT2 for the extended ACL tests. The final topology was:

```mermaid
flowchart TD
    R1[R1] ---|Gi0/0| SW1[SW1 - Employees]
    R1 ---|Gi0/1| SW2[SW2 - IT Support]
    R1 ---|Gi0/2| SW3[SW3 - Servers]
    SW1 --- PC1[PC1]
    SW1 --- PC4[PC4]
    SW1 --- C1[CLIENT1]
    SW2 --- PC2[PC2]
    SW2 --- C2[CLIENT2]
    SW3 --- S1[SERVER1]
    SW3 --- PC3[PC3]
```

![Expanded topology](evidence/cisco-cli/15-expanded-topology.png)

| Device | Interface | IPv4 address | Default gateway |
|---|---|---|---|
| R1 | Gi0/0 | 192.168.10.1/24 | — |
| R1 | Gi0/1 | 192.168.20.1/24 | — |
| R1 | Gi0/2 | 192.168.30.1/24 | — |
| PC1 | Ethernet0 | 192.168.10.10/24 | 192.168.10.1 |
| PC4 | Ethernet0 | 192.168.10.20/24 | 192.168.10.1 |
| CLIENT1 | eth0 | 192.168.10.30/24 | 192.168.10.1 |
| PC2 | Ethernet0 | 192.168.20.10/24 | 192.168.20.1 |
| CLIENT2 | eth0 | 192.168.20.30/24 | 192.168.20.1 |
| SERVER1 | eth0 | 192.168.30.10/24 | 192.168.30.1 |
| PC3 | Ethernet0 | 192.168.30.20/24 | 192.168.30.1 |

The Docker template uses `python:3.12-alpine`. The router connects to Gi0/0 on each switch, as shown in the capture titles. No NAT or additional routing protocol is required.

## 2. Baseline Connectivity

Before applying an ACL, I checked the router interfaces and routing table. Gi0/0, Gi0/1 and Gi0/2 were up/up, and all three /24 networks appeared as directly connected routes. Gi0/3 was unused and administratively down. No default route was necessary within this topology.

![Router baseline](evidence/cisco-cli/02-baseline-router.png)

| Source | Destination | Reply TTL | RTT |
|---|---|---:|---:|
| PC1 | Gateway | 255 | 22.311 ms |
| PC1 | PC2 | 63 | 26.636 ms |
| PC1 | SERVER1 | 63 | 47.046 ms |
| PC1 | PC3 | 63 | 35.937 ms |

![Baseline connectivity](evidence/cisco-cli/03-baseline-pc1.png)

Routing determines where a packet should go. An ACL determines whether it is allowed to pass at the point where the list is applied. Establishing connectivity first helps distinguish filtering from addressing or routing faults.

## 3. Standard ACL

I wanted to prevent PC1 from reaching the Servers network while keeping access to IT Support and allowing other hosts to reach the servers.

```text
access-list 10 deny host 192.168.10.10
access-list 10 permit any
interface GigabitEthernet0/2
 ip access-group 10 out
```

A standard IPv4 ACL matches the source address. I applied it outbound on Gi0/2, close to the destination network, rather than blocking PC1 at the entrance to R1.

| Test | Result | RTT (if successful) |
|---|---|---:|
| PC1 → gateway | Success | 9.032 ms |
| PC1 → PC2 | Success | 28.137 ms |
| PC1 → SERVER1 | Denied | — |
| PC1 → PC3 | Denied | — |
| PC2 → SERVER1 | Success | 37.584 ms |
| PC3 → PC1 | Timeout | — |

![PC1 tests](evidence/cisco-cli/04-standard-pc1.png)

![PC2 test](evidence/cisco-cli/05-standard-pc2.png)

![PC3 reverse ping](evidence/cisco-cli/06-standard-pc3.png)

### Why does PC1 receive an error instead of just a timeout?

On SW1–R1, frame 47 was the Echo Request to SERVER1 and frame 48 was R1's ICMP Destination Unreachable message to PC1. Frames 51 and 52 showed the equivalent exchange towards PC3. The requests did not appear on the Servers link.

The error was ICMP Type 3, Code 13 (Communication administratively prohibited). This indicates administrative filtering in this experiment, rather than the missing return route observed in the NAT lab.

![Employees capture](evidence/wireshark/02-standard-employees.png)

![Servers capture](evidence/wireshark/03-standard-servers.png)

### Why does PC3 fail to ping PC1?

The request enters Gi0/2, where no inbound ACL is applied. PC1 receives it, but the reply has source 192.168.10.10 and is denied as it attempts to leave Gi0/2.

| Capture | Frame | Observation |
|---|---:|---|
| SW3–R1 | 63 | Echo Request from PC3 |
| SW1–R1 | 75 | Echo Request reaches PC1 |
| SW1–R1 | 76 | Echo Reply from PC1 |
| SW1–R1 | 77 | R1 sends ICMP filtering error to PC1 |
| SW3–R1 | — | No Echo Reply reaches PC3 |

```mermaid
sequenceDiagram
    participant P3 as PC3
    participant R as R1
    participant P1 as PC1
    P3->>R: Echo Request
    R->>P1: Echo Request
    P1->>R: Echo Reply
    Note over R: ACL 10 denies source PC1 on Gi0/2 out
    R->>P1: ICMP Type 3 Code 13
    Note over P3: Timeout
```

The ACL is stateless: it does not remember which host initiated the exchange. The IT Support capture shows the successful PC1–PC2 and PC2–SERVER1 exchanges (frames 34/37 and 54/55).

![IT Support capture](evidence/wireshark/01-standard-it-support.png)

### Does the rule block every employee?

I added PC4 at 192.168.10.20/24. It could ping SERVER1 (14.607 ms) and PC3 (29.883 ms), because the deny rule matched PC1 only. The captures show PC4's requests and replies on SW1–R1 (166/167 and 170/171) and SW3–R1 (145/146 and 151/154).

![PC4 connectivity](evidence/cisco-cli/07-standard-pc4.png)

![Standard ACL verification](evidence/cisco-cli/08-standard-verification.png)

The ACL displayed 6 deny matches and 3 permit matches. I could identify three denied packets in the shown ICMP exchanges, but the counters were not reset beforehand, so I cannot account for the additional matches from the available evidence. The interface output confirmed ACL 10 outbound and no inbound list; the three connected routes remained unchanged.

## 4. Wildcard Mask and Subnet Filtering

To restrict the whole Employees subnet, I replaced sequence 10 without removing the permit rule:

```text
ip access-list standard 10
 no 10
 10 deny 192.168.10.0 0.0.0.255
```

A wildcard bit of 0 must match; a bit of 1 is ignored. The wildcard 0.0.0.255 matches addresses 192.168.10.0–192.168.10.255. For a contiguous subnet mask, subtract each octet from 255 to obtain the wildcard.

![Subnet ACL](evidence/cisco-cli/09-subnet-acl.png)

| Test | Observed result |
|---|---|
| PC1 → SERVER1 | Denied, Type 3 Code 13 |
| PC4 → PC3 | Denied, Type 3 Code 13 |
| PC4 → PC1 | Success, TTL 64 |
| PC4 → PC2 | Success, TTL 63 |
| PC1 → PC2 | Success, TTL 63 |
| PC2 → SERVER1 | Success, TTL 63 |

![PC1 subnet tests](evidence/cisco-cli/12-subnet-pc1.png)

![PC4 subnet tests](evidence/cisco-cli/11-subnet-pc4.png)

![PC2 subnet test](evidence/cisco-cli/10-subnet-pc2.png)

PC4 could no longer reach PC3, although it was previously allowed. The local PC4–PC1 ping still worked because the packets travel directly through SW1. The reply TTL of 64, compared with 63 for PC4–PC2, is consistent with the local path not crossing a router. I did not capture a separate PC4-to-SERVER1 test in this stage.

## 5. Extended ACL

I wanted to allow Employees to use an internal web application without permitting other IPv4 traffic from them to SERVER1, while leaving access to other destinations and IT Support unchanged. A standard ACL cannot express that distinction.

I detached ACL 10 from Gi0/2, added two Python containers as clients and started a Python HTTP server on SERVER1, listening on TCP 80. Both clients successfully pinged the server and retrieved its HTML page before filtering. The baseline RTTs were 25.280 ms for CLIENT1 and 31.054 ms for CLIENT2.

![CLIENT1 baseline](evidence/cisco-cli/14-baseline-client1.png)

![CLIENT2 baseline](evidence/cisco-cli/13-baseline-client2.png)

```text
access-list 100 permit tcp 192.168.10.0 0.0.0.255 host 192.168.30.10 eq 80
access-list 100 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
access-list 100 permit ip any any
interface GigabitEthernet0/0
 ip access-group 100 in
```

IOS displays port 80 as `www`. The first rule permits TCP packets with destination port 80; the second denies remaining IPv4 traffic from Employees to SERVER1; the third permits other IPv4 traffic passing through the ACL.

![Extended ACL configuration](evidence/cisco-cli/16-extended-configuration.png)

| Source | Destination | Protocol | Result |
|---|---|---|---|
| CLIENT1 | SERVER1 | ICMP | 100% loss (one request) |
| CLIENT1 | SERVER1 | HTTP | Success |
| CLIENT2 | SERVER1 | ICMP | Success, 15.716 ms |
| CLIENT2 | SERVER1 | HTTP | Success |
| PC1 | PC3 | ICMP | Success, 20.790 ms |
| PC1 | PC2 | ICMP | Success, 48.977 ms |
| PC1 | CLIENT1 | ICMP | Success, 3.066 ms |
| PC1 | SERVER1 | ICMP | Denied, Type 3 Code 13 |

![CLIENT1 filtered traffic](evidence/cisco-cli/17-extended-client1.png)

![CLIENT2 unaffected](evidence/cisco-cli/18-extended-client2.png)

![PC1 destination tests](evidence/cisco-cli/19-extended-pc1.png)

### Same source and destination, different protocols

On SW1–R1, CLIENT1's ICMP Echo Request (identifier 0x013a) was followed by an administrative filtering error from R1. The request did not appear on SW3–R1. Yet the HTTP exchange with the same destination completed successfully, using source port 52418 and destination port 80. I observed the TCP handshake, HTTP GET, HTTP 200 OK and FIN/ACK. The HTTP response appears in frame 1490 on the Employees link (as identified by TCP reassembly) and frame 1464 on the Servers link.

![Employees extended capture](evidence/wireshark/04-extended-employees.png)

![Servers extended capture](evidence/wireshark/06-extended-servers.png)

CLIENT2 used source port 39662 and received HTTP 200 OK as well as an ICMP reply. Its traffic entered Gi0/1, not the interface with ACL 100.

![IT Support extended capture](evidence/wireshark/05-extended-it-support.png)

### ACL match counters

![Extended ACL counters](evidence/cisco-cli/20-extended-counters.png)

| Sequence | Matches | Explanation consistent with captures |
|---|---:|---|
| 10 | 5 | CLIENT1 SYN, ACK, GET, ACK and FIN/ACK |
| 20 | 2 | ICMP requests from CLIENT1 and PC1 to SERVER1 |
| 30 | 2 | PC1 requests to PC2 and PC3 |

Return packets towards Employees leave Gi0/0 rather than entering it. Local PC1-to-CLIENT1 traffic does not traverse the router. Neither contributes to these inbound counters.

The ACL matches transport ports rather than validating application contents. SSH on TCP 22 would be denied by the second rule for employee-originated traffic to SERVER1, but I did not run an SSH service or test that connection. HTTP already demonstrates the required TCP filtering concept.

## 6. ACL Placement and Direction

| Characteristic | Standard ACL 10 | Extended ACL 100 |
|---|---|---|
| Match criteria | Source IPv4 address | Source, destination, protocol and applicable ports |
| Placement tested | Gi0/2 outbound | Gi0/0 inbound |
| Purpose | Restrict sources towards Servers | Restrict specific traffic near Employees |

Inbound means traffic entering a router interface; outbound means traffic leaving it. A useful general guideline is to place standard ACLs near the destination and extended ACLs near the source, depending on the intended policy. The tests show why an interface and direction matter as much as the list itself. An ACL defined but not attached to an interface does not filter forwarded traffic through that interface.

## 7. Rule Order and First Match

I deliberately moved the general deny rule above the HTTP exception:

```text
ip access-list extended 100
 no 20
 5 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
```

CLIENT1 could no longer retrieve the page, while CLIENT2 still could. The CLIENT1 screenshot shows a Python traceback during connection setup; the final exception line is not visible, so I have not assigned a specific error type.

![CLIENT1 connection failure](evidence/cisco-cli/21-wrong-order-client1.png)

![CLIENT2 still successful](evidence/cisco-cli/22-wrong-order-client2.png)

![Incorrect rule order counters](evidence/cisco-cli/23-wrong-order-counters.png)

The new sequence 5 recorded one match, sequence 10 remained at five and sequence 30 remained at two. The broad deny was evaluated first and the HTTP permit was not reached. I restored sequence 20 after sequence 10 before proceeding to the next experiment.

## 8. Implicit Deny

I removed sequence 30 (`permit ip any any`) after restoring the correct order. The list still permitted HTTP to SERVER1 and explicitly denied other employee traffic to that host.

![ACL without explicit catch-all permit](evidence/cisco-cli/24-implicit-configuration.png)

| Test | Result with sequence 30 removed | Reason |
|---|---|---|
| CLIENT1 → SERVER1 HTTP | Success | Explicit permit |
| PC1 → SERVER1 ICMP | Denied | Explicit deny |
| PC1 → PC3 ICMP | Denied | Implicit deny |
| PC1 → PC2 ICMP | Denied | Implicit deny |
| PC1 → PC4 ICMP | Success | Local switching |
| CLIENT2 → SERVER1 HTTP | Success | Different ingress interface |

![CLIENT1 HTTP remains allowed](evidence/cisco-cli/25-implicit-client1.png)

![PC1 implicit deny tests](evidence/cisco-cli/26-implicit-pc1.png)

![CLIENT2 HTTP remains allowed](evidence/cisco-cli/27-implicit-client2.png)

Every IPv4 ACL has an implicit deny at the end. Packets that match neither explicit rule are denied even though no corresponding deny entry is displayed. The three blocked PC1 pings all returned Type 3 Code 13, so the error alone does not distinguish an explicit deny from an implicit one.

## 9. Troubleshooting and Recovery

The two deliberate configuration faults demonstrated different causes of a similar symptom: a permit hidden behind a broader deny, and missing permission for otherwise unrelated traffic. I restored sequence 30 and confirmed connectivity returned, retaining the specific restriction to SERVER1.

```text
ip access-list extended 100
 30 permit ip any any
```

![Final ACL](evidence/cisco-cli/28-final-acl.png)

The final CLI screenshot confirms the original rule order, with 20 matches on sequence 10, one on sequence 20 and no displayed matches on the restored sequence 30. Connectivity recovery was confirmed during the lab, but no separate final ping or HTTP output was supplied, so the final screenshot alone does not establish those individual results.

| Symptom | Check |
|---|---|
| Ping fails but HTTP works | Test the actual service and inspect protocol-specific rules |
| One host fails but another in the same subnet works | Source address and wildcard |
| Return traffic fails | Interface direction and stateless filtering |
| Permit exists but traffic fails | Earlier matching rules |
| Unrelated destinations fail | Missing permit and implicit deny |
| No matches appear | Actual packet path and ACL attachment |

I kept this lab focused on basic ACL behaviour. More complex policies, named ACL management, logging and stateful filtering will be explored in later labs or LionraForge. No SSH service test or configuration-saving procedure is claimed here.

## 10. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show ip interface brief` | Interface state and addresses |
| `show ip route` | Verify routing |
| `show access-lists` | Rules and counters |
| `show access-lists 100` | Inspect a specific ACL |
| `show ip interface GigabitEthernet0/0` | Inbound/outbound ACL attachment |
| `show ip interface GigabitEthernet0/2` | Verify destination-side attachment |

Wireshark filters: `icmp`, `icmp.type == 3 && icmp.code == 13`, `tcp.port == 80`, `icmp or tcp.port == 80`, `http`.

See the [practical walkthrough](practical-walkthrough.md) for reproduction steps and the [quick reference](quick-reference.md) for a concise review.
