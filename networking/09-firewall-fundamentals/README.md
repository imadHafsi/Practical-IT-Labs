# Firewall Fundamentals

## Introduction

After exploring [NAT & PAT](../07-nat-and-pat/README.md) and [Access Control Lists (ACLs)](../08-access-control-lists/README.md), I wanted to understand how a dedicated stateful firewall controls communication between different network segments.

I built a small network using pfSense with three security zones: WAN, LAN and DMZ. I started by examining the default firewall behaviour, then explored connection tracking, custom rules, logging, and the difference between blocking and rejecting connections. I also configured port forwarding for a DMZ web service and tested which connections were allowed from the simulated external network.

I compared connectivity tests, firewall rules, state table entries, logs and Wireshark captures before and after each change. These experiments provide a foundation for implementing network security and troubleshooting connectivity issues in LionraForge.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the experiments, and the [quick reference](quick-reference.md) summarises the essential concepts and troubleshooting techniques.

## Contents

- [Lab Environment](#1-lab-environment)
- [pfSense Installation and Initial Configuration](#2-pfsense-installation-and-initial-configuration)
- [Default Firewall Behaviour](#3-default-firewall-behaviour)
- [Routing and Gateway Monitoring](#4-routing-and-gateway-monitoring)
- [Stateful Firewall and Connection Tracking](#5-stateful-firewall-and-connection-tracking)
- [Firewall Logging and Default Deny](#6-firewall-logging-and-default-deny)
- [Creating Custom Firewall Rules](#7-creating-custom-firewall-rules)
- [Block vs Reject](#8-block-vs-reject)
- [WAN Interface Protection](#9-wan-interface-protection)
- [NAT and Port Forwarding](#10-nat-and-port-forwarding)
- [NAT vs Firewall Permission](#11-nat-vs-firewall-permission)
- [Service Exposure and Network Isolation](#12-service-exposure-and-network-isolation)
- [Final Configuration](#13-final-configuration)
- [Troubleshooting](#14-troubleshooting)
- [pfSense and Wireshark Reference](#15-pfsense-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 / QEMU | Isolated topology and firewall virtualisation |
| pfSense CE 2.9.2 | Stateful filtering, routing and NAT |
| Cisco virtual switches | Ethernet switching |
| VPCS | ICMP tests |
| Webterm | Browser-based administration and HTTP tests |
| Python Linux containers | Web server and external client |
| Wireshark | Packet analysis |

I used three separate switches instead of VLAN trunks to focus on firewall behaviour. I added the external client after testing LAN and DMZ communication.

```mermaid
flowchart TD
 NAT[NAT1 - 192.168.42.1] --- SW3[SW3 - WAN]
 CW[CLIENT-WAN - 192.168.42.187] --- SW3
 SW3 ---|em0| FW[FW1 - pfSense]
 FW ---|em1| SW1[SW1 - LAN]
 FW ---|em2| SW2[SW2 - DMZ]
 SW1 --- PC[PC1 - 192.168.10.10]
 SW1 --- ADM[ADMIN1 - 192.168.10.20]
 SW2 --- SRV[SERVER1 - 192.168.30.10]
```

| Device | Interface | IPv4 address | Default gateway |
|---|---|---|---|
| FW1 | WAN em0 | 192.168.42.164/24 | 192.168.42.1 |
| FW1 | LAN em1 | 192.168.10.1/24 | — |
| FW1 | DMZ em2 | 192.168.30.1/24 | — |
| PC1 | Ethernet | 192.168.10.10/24 | 192.168.10.1 |
| ADMIN1 | eth0 | 192.168.10.20/24 | 192.168.10.1 |
| SERVER1 | eth0 | 192.168.30.10/24 | 192.168.30.1 |
| CLIENT-WAN | eth0 | 192.168.42.187/24 | 192.168.42.1 |
| NAT1 | Gateway | 192.168.42.1/24 | — |

WAN and CLIENT-WAN use DHCP; these are the observed addresses, not fixed requirements. WAN is a private simulated external segment behind GNS3 NAT, not a publicly reachable Internet address. I captured packets on FW1 Ethernet0–SW3, Ethernet1–SW1 and Ethernet2–SW2.

![01 final topology](evidence/cli/01-final-topology.png)

## 2. pfSense Installation and Initial Configuration

I downloaded the AMD64 ISO for virtual machines (Netgate Installer v1.2), attached it as a CD/DVD image and installed Community Edition onto a virtual disk. The installer used DHCP on WAN, and I selected Install CE when offered the subscription choice. The installation details showed pfSense CE 2.9.2, ZFS and GPT. After installation I changed the boot priority to HDD and verified the console loaded 2.9.2-RELEASE.

![02 installation details](evidence/cli/02-installation-details.png)


![03 installed console](evidence/cli/03-installed-console.png)
I configured three Intel emulated network adapters and assigned em0 to WAN, em1 to LAN and em2 to OPT1. No VLANs were created. I configured the LAN and OPT1 addresses from console option 2, then used ADMIN1 to access the webConfigurator at 192.168.10.1. I named the firewall FW1.lab.lionraforge.test and renamed OPT1 to DMZ. The interface widget initially showed DMZ down before connecting the server network; later successful traffic confirmed the path worked.

![04 three adapters](evidence/cli/04-three-adapters.png)


![01 dmz interface](evidence/pfsense/01-dmz-interface.png)
For a real deployment I would use HTTPS for administration, change the default password and restrict management access. The lab screenshots show browser security warnings; I do not treat this configuration as production hardening.

## 3. Default Firewall Behaviour

PC1 successfully pinged its LAN gateway and SERVER1. SERVER1 could not initiate a ping to PC1 or even its own DMZ gateway.

![05 lan gateway ping](evidence/cli/05-lan-gateway-ping.png)


![06 server addressing](evidence/cli/06-server-addressing.png)


![07 lan to dmz ping](evidence/cli/07-lan-to-dmz-ping.png)


![08 dmz to lan denied](evidence/cli/08-dmz-to-lan-denied.png)


![09 dmz gateway denied](evidence/cli/09-dmz-gateway-denied.png)
| Test | Result |
|---|---|
| PC1 → LAN gateway | 3 replies |
| PC1 → SERVER1 | 3 replies, TTL 63 |
| SERVER1 → PC1 | 100% loss |
| SERVER1 → DMZ gateway | 100% loss |

The LAN had default IPv4 and IPv6 allow rules and an anti-lockout rule for management. DMZ had no user pass rules. WAN had a bogon block and no user pass rules at this stage.

![02 default lan rules](evidence/pfsense/02-default-lan-rules.png)


![03 default dmz rules](evidence/pfsense/03-default-dmz-rules.png)


![04 default wan rules](evidence/pfsense/04-default-wan-rules.png)
A firewall can route between networks while also enforcing policy. A connected subnet does not imply permission to initiate traffic. The successful LAN ping and failed reverse ping are consistent with stateful filtering, not missing routes.

## 4. Routing and Gateway Monitoring

I inspected Diagnostics > Routes. The IPv4 table contained connected routes to 192.168.10.0/24 via em1, 192.168.30.0/24 via em2 and 192.168.42.0/24 via em0. The default route was via 192.168.42.1. Local interface addresses also had host routes via lo0.


![05 ipv4 routes](evidence/pfsense/05-ipv4-routes.png)
On the WAN capture I noticed repeated ICMP Echo Requests from 192.168.42.164 to 192.168.42.1 even without a manual ping. Frame 4094 used TTL 64 and a one-byte payload; Wireshark referenced reply frame 4095. The gateway status showed the same monitor address, Online, RTT 3.152 ms and 0.0% loss. This is consistent with pfSense gateway monitoring (dpinger), rather than client traffic or a routing loop.

![01 gateway monitor icmp](evidence/wireshark/01-gateway-monitor-icmp.png)


![06 gateway status](evidence/pfsense/06-gateway-status.png)
Gateway monitoring measures reachability, latency and loss to a monitor target. An online local gateway does not prove that every Internet destination is reachable. The IPv6 gateway was pending; IPv6 connectivity was not tested.

## 5. Stateful Firewall and Connection Tracking

I filtered Diagnostics > States for 192.168.30.10 after PC1 pinged SERVER1. The table showed ICMP entries on LAN and DMZ with packet counters 1/1 and 84 B/84 B. The value 8 represents ICMP Echo Request type, not a TCP or UDP port. The entries disappeared when I refreshed approximately 30 seconds later; that observation is not a measurement of the exact configured timeout.

![07 icmp states](evidence/pfsense/07-icmp-states.png)


![08 icmp states expired](evidence/pfsense/08-icmp-states-expired.png)
I then ran a web service on SERVER1 and accessed it from ADMIN1. The HTTP page loaded. Captures on both LAN and DMZ showed the TCP handshake, GET /, HTTP 200 OK, and a subsequent request for /favicon.ico returning 404. The missing favicon did not indicate a firewall failure.

![10 dmz http page](evidence/cli/10-dmz-http-page.png)


![02 http lan](evidence/wireshark/02-http-lan.png)


![03 http dmz](evidence/wireshark/03-http-dmz.png)
For the first connection, ADMIN1 used source port 40664 and SERVER1 destination port 80. The second connection used 40680. Both captures preserved the same addresses and ports: no NAT was needed between these routed internal segments. The state table displayed each flow on both interfaces, not four separate TCP connections.

![09 http closing states](evidence/pfsense/09-http-closing-states.png)
In a later test, source port 35034 appeared as ESTABLISHED:ESTABLISHED with 3/2 packets, then FIN_WAIT_2:FIN_WAIT_2 with 11/11 packets. An earlier flow on port 56766 appeared as TIME_WAIT:TIME_WAIT.

![10 tcp established](evidence/pfsense/10-tcp-established.png)


![11 tcp closing](evidence/pfsense/11-tcp-closing.png)
| State | Interpretation |
|---|---|
| ESTABLISHED | Firewall tracks an established TCP flow |
| FIN_WAIT_2 | Firewall observes connection teardown progress |
| TIME_WAIT | Closing flow retained temporarily |

These are firewall-observed states, not necessarily the exact socket state on each endpoint. Unlike the ordinary stateless ACLs in Lab 08, pfSense tracks permitted flows and allows matching return packets without a separate reverse-direction pass rule. A new connection initiated from DMZ still needs its own permission.

## 6. Firewall Logging and Default Deny

I repeated the two failed SERVER1 pings and inspected Status > System Logs > Firewall. Six entries showed Default deny rule IPv4 (1000000103) on DMZ: three to 192.168.30.1 and three to 192.168.10.10. This confirmed that the requests reached the firewall and were denied by its policy, rather than disappearing because of incorrect IP settings.

![12 dmz default deny](evidence/pfsense/12-dmz-default-deny.png)


![11 dmz deny tests](evidence/cli/11-dmz-deny-tests.png)
Normal interface rules filter traffic entering that interface. A request from SERVER1 to the firewall itself is also subject to DMZ filtering. The default deny rule handles traffic that has no matching permission (subject to applicable automatic rules and existing states).

## 7. Creating Custom Firewall Rules

I created a logged pass rule on DMZ permitting IPv4 ICMP from SERVER1 to DMZ address. Initially I selected any ICMP subtype. After applying it, SERVER1 received three replies from its gateway (0% loss, average 14.965 ms), while the ping to PC1 remained blocked. The logs showed the named pass rule and the separate default denies.

![12 dmz selective ping](evidence/cli/12-dmz-selective-ping.png)


![13 dmz icmp any rule](evidence/pfsense/13-dmz-icmp-any-rule.png)


![14 dmz selective logs](evidence/pfsense/14-dmz-selective-logs.png)
I narrowed the permitted subtype to Echo Request. The gateway ping still worked (3/3 replies, average 23.317 ms) and the logged pass rule confirmed the match.

![15 dmz echo request rule](evidence/pfsense/15-dmz-echo-request-rule.png)


![13 dmz echo request test](evidence/cli/13-dmz-echo-request-test.png)


![16 dmz echo request log](evidence/pfsense/16-dmz-echo-request-log.png)
| Field | Final value |
|---|---|
| Action / interface | Pass / DMZ |
| Address family | IPv4 |
| Protocol / subtype | ICMP / Echo Request |
| Source | 192.168.30.10 |
| Destination | DMZ address |
| Logging | Enabled |

The destination is the firewall interface itself, not the whole DMZ subnet. I did not need to allow all traffic from DMZ or create a separate Echo Reply rule.

## 8. Block vs Reject

I established an HTTP baseline from ADMIN1 before changing the LAN policy. A browser error 404 occurred during testing, but the subsequent baseline request returned HTTP 304 Not Modified and displayed the web page. The 304 response confirmed a successful HTTP exchange using cached content, not a network failure.

![14 http 404](evidence/cli/14-http-404.png)


![15 http baseline](evidence/cli/15-http-baseline.png)


![04 http baseline lan](evidence/wireshark/04-http-baseline-lan.png)


![05 http baseline dmz](evidence/wireshark/05-http-baseline-dmz.png)


![17 http baseline state](evidence/pfsense/17-http-baseline-state.png)
I added a logged Block rule on LAN above the default IPv4 allow rule: TCP from 192.168.10.20 to 192.168.30.10 destination port 80. The capture showed repeated SYN retransmissions from source ports 59148 and 59152. Firewall logs identified the exact rule that denied them.

![18 lan block rule](evidence/pfsense/18-lan-block-rule.png)


![06 block syn retransmissions](evidence/wireshark/06-block-syn-retransmissions.png)


![19 lan block logs](evidence/pfsense/19-lan-block-logs.png)
I changed the action to Reject, leaving the match criteria unchanged. The new SYN from source port 56508 received a RST/ACK about 2.037 ms later. The browser displayed Unable to connect. The rejection log and packet capture show that the firewall rejected the attempt; the reset uses the apparent destination address, so the source IP alone is not proof the server generated it.

![20 lan reject rule](evidence/pfsense/20-lan-reject-rule.png)


![21 lan reject log](evidence/pfsense/21-lan-reject-log.png)


![07 reject tcp reset](evidence/wireshark/07-reject-tcp-reset.png)


![16 browser reject](evidence/cli/16-browser-reject.png)
| Action | Observed behaviour |
|---|---|
| Pass | TCP handshake and HTTP response |
| Block | Silent drop; repeated SYN attempts |
| Reject | TCP reset; immediate connection failure |

I disabled the temporary reject rule and verified recovery: a new connection from port 54524 completed the handshake and returned HTTP 200 OK. I retained the disabled rule as a record of the experiment.

![22 lan rule disabled](evidence/pfsense/22-lan-rule-disabled.png)


![17 http restored](evidence/cli/17-http-restored.png)


![08 http restored](evidence/wireshark/08-http-restored.png)
Existing states may survive a policy change. For reliable tests, use a fresh connection and remove only relevant states if necessary. A block or reject rule below a matching broad allow rule will not normally be reached by new flows.

## 9. WAN Interface Protection

I added CLIENT-WAN to SW3 alongside NAT1 and the WAN interface. It received 192.168.42.187/24 with default gateway 192.168.42.1. The client could ping NAT1, but not pfSense WAN at 192.168.42.164. HTTP to WAN also failed.

![18 wan client address](evidence/cli/18-wan-client-address.png)


![19 wan baseline tests](evidence/cli/19-wan-baseline-tests.png)
Wireshark showed successful ARP resolution for the firewall MAC, followed by three ICMP Echo Requests with no response. The client's neighbour table contained the WAN MAC address. The firewall logs showed the three requests denied on WAN by Default deny rule IPv4.

![09 wan arp and denied icmp](evidence/wireshark/09-wan-arp-and-denied-icmp.png)


![20 wan neighbour table](evidence/cli/20-wan-neighbour-table.png)


![23 wan icmp deny](evidence/pfsense/23-wan-icmp-deny.png)
Being in the same subnet allows direct Ethernet delivery after ARP resolution; it does not bypass the destination firewall. No intermediate router was required for these packets.

I added a logged WAN rule permitting IPv4 ICMP Echo Request from 192.168.42.187 to WAN address. The client then received 3/3 replies (average 6.454 ms). HTTP to WAN TCP/80 remained denied: the capture showed SYN retransmissions and the logs showed the default deny.

![10 wan icmp allowed](evidence/wireshark/10-wan-icmp-allowed.png)


![21 wan ping allowed http failed](evidence/cli/21-wan-ping-allowed-http-failed.png)


![11 wan http denied](evidence/wireshark/11-wan-http-denied.png)


![24 wan selective logs](evidence/pfsense/24-wan-selective-logs.png)
The WAN uses RFC 1918 addressing in this isolated lab. The observed WAN rules do not include the automatic private-network block. On a real public WAN I would not disable private-network protection simply to copy this lab.

## 10. NAT and Port Forwarding

Before adding forwarding, I tested TCP/8080 on the WAN address. The socket timed out, SYN packets were retransmitted and the WAN logs showed the default deny targeting 192.168.42.164:8080.

![22 before forwarding timeout](evidence/cli/22-before-forwarding-timeout.png)


![12 before forwarding wan](evidence/wireshark/12-before-forwarding-wan.png)


![25 before forwarding logs](evidence/pfsense/25-before-forwarding-logs.png)
I configured a port forward from WAN TCP/8080 to SERVER1 TCP/80 with an associated filter rule. The TCP test printed Connected and the capture showed SYN, SYN/ACK, ACK and connection closure. This verified TCP connectivity, not yet HTTP content.

![23 forwarding tcp success](evidence/cli/23-forwarding-tcp-success.png)


![13 forwarding tcp handshake](evidence/wireshark/13-forwarding-tcp-handshake.png)


![26 associated filter rule](evidence/pfsense/26-associated-filter-rule.png)
The final NAT rule was restricted to CLIENT-WAN as the source. It translates the destination address and port so the client does not need a direct route to the DMZ for this service.

## 11. NAT vs Firewall Permission

I tested what happens when the translation remains configured but the associated pass rule is removed. With Filter rule association set to None and no matching WAN pass rule, TCP/8080 timed out again.

![27 no filter association](evidence/pfsense/27-no-filter-association.png)


![24 nat without permission](evidence/cli/24-nat-without-permission.png)


![14 nat without permission wan](evidence/wireshark/14-nat-without-permission-wan.png)


![28 translated destination denied](evidence/pfsense/28-translated-destination-denied.png)
The key evidence was the log destination: 192.168.30.10:80, even though the WAN capture showed 192.168.42.164:8080. Destination NAT had already taken place before the incoming WAN filter denied the packet. NAT alone did not grant access.

I created a manual logged WAN pass rule for TCP from CLIENT-WAN to 192.168.30.10 port 80 (the translated destination). A full HTTP request to the WAN address on port 8080 then returned HTTP 200 and the DMZ web page.

![25 forwarded http 200](evidence/cli/25-forwarded-http-200.png)


![15 forwarded http wan](evidence/wireshark/15-forwarded-http-wan.png)


![16 forwarded http dmz](evidence/wireshark/16-forwarded-http-dmz.png)


![29 manual wan pass log](evidence/pfsense/29-manual-wan-pass-log.png)
| Direction | WAN capture | DMZ capture |
|---|---|---|
| Request | 192.168.42.187:33858 → 192.168.42.164:8080 | 192.168.42.187:33858 → 192.168.30.10:80 |
| Reply | 192.168.42.164:8080 → 192.168.42.187:33858 | 192.168.30.10:80 → 192.168.42.187:33858 |

Both captures show the handshake and HTTP 200 OK. The client source address and port remained unchanged; the firewall reversed the destination translation for the replies. No broad DMZ outbound pass rule was needed for matching return traffic.

## 12. Service Exposure and Network Isolation

I tested TCP ports 22, 80, 443, 8080 and 8081 against the WAN address from CLIENT-WAN. The terminal screenshot shows timeouts for 22, 80 and 443 and Connected for 8080. The 8081 terminal result is cropped, but its SYN retransmissions and default deny logs are visible.

![26 selective port test](evidence/cli/26-selective-port-test.png)


![17 selective port capture](evidence/wireshark/17-selective-port-capture.png)


![30 selective port logs](evidence/pfsense/30-selective-port-logs.png)
| WAN port | Observed result |
|---|---|
| 22 | Timeout; default deny |
| 80 | Timeout; default deny |
| 443 | Timeout; default deny |
| 8080 | Connected; translated to SERVER1:80 and permitted |
| 8081 | SYN retransmissions; default deny |

This confirms the tested connections were selectively filtered. It does not establish that all other possible ports are blocked or that SSH is running on the firewall.

To test WAN-to-LAN isolation without confusing filtering with missing routing, I temporarily added a route on CLIENT-WAN to 192.168.10.0/24 via 192.168.42.164. The route lookup selected pfSense, and WAN capture showed three requests to PC1. All three timed out; the firewall logs identified the default deny on WAN. I removed the temporary route afterwards.

![27 wan to lan route test](evidence/cli/27-wan-to-lan-route-test.png)


![18 wan to lan denied](evidence/wireshark/18-wan-to-lan-denied.png)


![31 wan to lan deny logs](evidence/pfsense/31-wan-to-lan-deny-logs.png)


![28 wan route restored](evidence/cli/28-wan-route-restored.png)
A route tells the client where to send packets; it does not override the firewall's permission policy.

## 13. Final Configuration

The final screenshots show the following rules and mapping. The temporary LAN reject rule is disabled. The original LAN default allow rules remain in place for this fundamentals lab.

![32 final wan rules](evidence/pfsense/32-final-wan-rules.png)


![33 final lan rules](evidence/pfsense/33-final-lan-rules.png)


![34 final dmz rules](evidence/pfsense/34-final-dmz-rules.png)


![35 final nat rule](evidence/pfsense/35-final-nat-rule.png)
| Interface | Active permission / policy |
|---|---|
| WAN | Bogon block; CLIENT-WAN TCP to SERVER1:80; CLIENT-WAN Echo Request to WAN address |
| LAN | Anti-lockout; default IPv4 and IPv6 allow rules |
| DMZ | SERVER1 Echo Request to DMZ address |
| NAT | CLIENT-WAN → WAN TCP/8080 → SERVER1 TCP/80 |

Unmatched new IPv4 traffic is denied by default. Return traffic for permitted states is handled statefully. This is a lab configuration, not a fully hardened enterprise firewall: LAN permissions are broad, WAN is simulated, HTTP is unencrypted, and the source-specific WAN rule depends on the client address staying consistent. I did not test a different WAN source, IPv6 isolation, outbound NAT or public Internet exposure in these experiments.

The individual tests above are verified by the supplied evidence; the final screenshots confirm configuration, not a separate full regression run.

## 14. Troubleshooting

| Symptom | Evidence or check |
|---|---|
| Same-subnet ping fails | ARP, interface status, ingress firewall logs |
| LAN can reach DMZ but reverse ping fails | State table and policy on DMZ |
| Gateway ping fails | Check firewall permission to the interface itself |
| Browser returns 404 | HTTP service reached; inspect resource path |
| SYN retries without response | Packet captures and block logs |
| Immediate TCP reset | Reject rule or endpoint refusal; correlate logs |
| Port forward exists but connection times out | Check translated destination in WAN logs and matching pass rule |
| Rule changed but flow continues | Existing states, rule order and fresh connection |
| WAN-to-LAN test fails | Verify route selection before interpreting filter result |

My approach was to compare addressing, routes, packet captures, firewall states and logs instead of assuming that every failed ping was a network fault. The NAT-without-permission experiment was particularly useful because the firewall log showed the translated address even though forwarding was denied.

## 15. pfSense and Wireshark Reference

| Location | Purpose |
|---|---|
| Interfaces > Assignments | Interface mapping and zone names |
| Diagnostics > Routes | Routing table |
| Status > Gateways | Gateway monitor status |
| Firewall > Rules | Ingress filtering policy |
| Firewall > NAT > Port Forward | Destination NAT |
| Diagnostics > States | Active and closing flows |
| Status > System Logs > Firewall | Rule matches and denied traffic |

Useful filters: `arp or icmp`, `tcp.port == 80`, `tcp.port == 8080`, `tcp.flags.reset == 1`, `tcp.analysis.retransmission`, `http`.

See the [practical walkthrough](practical-walkthrough.md) and [quick reference](quick-reference.md) for reproduction and review.
