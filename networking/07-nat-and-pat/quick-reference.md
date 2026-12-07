# NAT & PAT — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. NAT terminology

| Term | Meaning |
|---|---|
| Inside local | Internal host address as seen inside |
| Inside global | Address representing the internal host outside |
| Outside local | External host address as seen inside |
| Outside global | External host address as seen outside |

In this lab the outside local and global addresses are identical. Routing selects the next hop; NAT changes address and, for PAT, transport identifiers where needed. A return path is still required.

## 2. Translation methods

| Method | Mapping | Typical purpose |
|---|---|---|
| Static NAT | Fixed one-to-one address | Consistent external address |
| Dynamic NAT | On-demand address from pool | Temporary one-to-one mapping |
| PAT / overload | Many hosts share external IP | Outbound connectivity |
| Static PAT | Fixed address and port mapping | Inbound access to a service |

A NAT selection ACL identifies traffic eligible for translation; it is not itself a packet-filtering ACL. NAT is not a substitute for a firewall.

## 3. Cisco configuration

Common prerequisites: correct IP addresses, routes, `ip nat inside` on the LAN interface and `ip nat outside` on the WAN interface.

```text
! Static NAT
ip nat inside source static 192.168.10.10 198.51.100.10
! Dynamic NAT
access-list 1 permit 192.168.10.0 0.0.0.255
ip nat pool PUBLIC-POOL 198.51.100.100 198.51.100.103 netmask 255.255.255.0
ip nat inside source list 1 pool PUBLIC-POOL
! PAT (alternative to the pool rule)
ip nat inside source list 1 interface GigabitEthernet0/1 overload
! Static PAT alongside overload
ip nat inside source static tcp 192.168.10.80 80 198.51.100.2 8080 extendable
```

These are alternative stages of the lab, not a single configuration to paste together.

## 4. Verification commands

```text
show ip interface brief
show ip route
show access-lists
show ip nat translations
show ip nat translations verbose
show ip nat statistics
show running-config interface GigabitEthernet0/0
show running-config interface GigabitEthernet0/1
```

`clear ip nat translation *` clears dynamic translations; it can interrupt active connections. Use only in an isolated lab or an authorised maintenance context. Static mappings remain configured.

## 5. Identifiers and lifetimes

| Traffic | Observed timeout | Identifier |
|---|---:|---|
| Simple dynamic NAT | 86400 s | Address |
| ICMP | 60 s | ICMP identifier |
| UDP | 300 s | UDP port |
| TCP active timeout field | 86400 s | TCP port |
| Static PAT parent | No idle expiry | Fixed IP and port |

Values observed on the tested IOSv instance; TCP state and configuration can affect expiry. PAT preserves a source port when possible and can remap it to resolve collisions. In the lab, 50001 was remapped to 1024 in both TCP and UDP collision tests. ICMP identifiers are not transport ports.

## 6. Wireshark filters

```text
arp or icmp
icmp.type == 3
tcp.port == 8080
udp.port == 8080
tcp.port == 80 or tcp.port == 8080
http
```

Capture before and after the NAT router. Compare addresses, ports or identifiers, request/reply pairs and TCP flags.

## 7. Support workflow

Check client IP/mask/gateway → ping gateway → check routes in both directions → verify NAT interface roles → inspect selection ACL, pool utilisation and translations → compare inside/outside captures → test the service → verify recovery. Change one variable at a time.

Evidence: [pool exhaustion](evidence/cisco-cli/03-pool-exhaustion-statistics.png), [UDP collision](evidence/wireshark/07-udp-collision-outside.png), [failed inbound connection](evidence/wireshark/17-missing-outside-http-wan.png), [recovery](evidence/wireshark/20-outside-recovery-wan.png).
