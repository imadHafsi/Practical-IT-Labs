# Access Control Lists (ACLs) — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. ACL fundamentals

| Feature | Standard IPv4 ACL | Extended IPv4 ACL |
|---|---|---|
| Source address | Yes | Yes |
| Destination address | No | Yes |
| IP protocol | No | Yes |
| TCP/UDP ports | No | Yes |
| Common numbered ranges | 1–99 | 100–199 |
| Additional numbered ranges | 1300–1999 | 2000–2699 |
| General placement guideline | Near destination | Near source |

Routing selects a path; an interface ACL filters traffic on that path. Rules are evaluated in sequence order and the first matching rule decides the action. Unmatched packets are implicitly denied. Ordinary ACLs are stateless; they do not track connections.

## 2. Wildcard masks

0 = must match; 1 = ignore. For a contiguous subnet mask, subtract each octet from 255.

| Prefix | Subnet mask | Wildcard |
|---|---|---|
| /16 | 255.255.0.0 | 0.0.255.255 |
| /24 | 255.255.255.0 | 0.0.0.255 |
| /25 | 255.255.255.128 | 0.0.0.127 |
| /26 | 255.255.255.192 | 0.0.0.63 |
| /30 | 255.255.255.252 | 0.0.0.3 |
| /32 | 255.255.255.255 | 0.0.0.0 |

`host 192.168.10.10` is equivalent to `192.168.10.10 0.0.0.0`. `any` matches all IPv4 addresses.

## 3. Cisco configuration

Standard ACL example:

```text
access-list 10 deny host 192.168.10.10
access-list 10 permit any
interface GigabitEthernet0/2
 ip access-group 10 out
```

Extended ACL example (a different stage of the lab; detach ACL 10 first):

```text
access-list 100 permit tcp 192.168.10.0 0.0.0.255 host 192.168.30.10 eq 80
access-list 100 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
access-list 100 permit ip any any
interface GigabitEthernet0/0
 ip access-group 100 in
```

`eq www` and `eq 80` are equivalent. `in` and `out` refer to the direction relative to the router interface, not the user. TCP/80 is a transport-port match, not application inspection.

Edit a numbered ACL by sequence using `ip access-list extended 100` (or `ip access-list standard 10`). For example, `no 30` removes sequence 30. Detach an ACL using `no ip access-group 10 out` within the relevant interface. Detaching does not delete the ACL definition. Avoid changing live policies without authorised change control.

## 4. Verification commands

```text
show ip interface brief
show ip route
show access-lists
show access-lists 100
show ip interface GigabitEthernet0/0
show ip interface GigabitEthernet0/2
```

Check interface state, routes, ACL contents, attachment and direction. Compare counters before and after a controlled test; they count matches rather than sessions.

## 5. Wireshark filters

```text
icmp
icmp.type == 3 && icmp.code == 13
tcp.port == 80
icmp or tcp.port == 80
http
```

Capture at ingress and egress. Compare request and reply, addresses, ports and TCP flags. ICMP Type 3 Code 13 indicates administrative prohibition; both explicit and implicit deny produced this error in the lab. Other devices may silently drop traffic.

## 6. Support workflow

Check IP/mask/gateway → verify local connectivity and routes → test the actual service → identify the packet path and ACL direction → inspect source/destination, protocol, port, wildcard and rule order → check implicit deny → compare counters and captures → correct one fault → retest allowed and denied traffic.

Same-subnet traffic can bypass a router ACL entirely. A failed ping does not prove a web server is down. A permitted request does not guarantee its response will be permitted.

Evidence: [standard ACL verification](evidence/cisco-cli/08-standard-verification.png), [extended counters](evidence/cisco-cli/20-extended-counters.png), [rule order](evidence/cisco-cli/23-wrong-order-counters.png), [implicit deny](evidence/cisco-cli/26-implicit-pc1.png), [final configuration](evidence/cisco-cli/28-final-acl.png).
