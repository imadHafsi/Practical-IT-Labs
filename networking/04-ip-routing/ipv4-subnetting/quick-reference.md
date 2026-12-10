# IPv4 Subnetting — Quick Reference

[Main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Address calculations

For conventional broadcast subnets (/30 or shorter):

- Host bits = 32 − prefix length.
- Total addresses = 2^(host bits).
- Usable host addresses = total − 2 (network and broadcast).
- Borrowed bits = new prefix − original prefix.
- Equal-sized subnets = 2^(borrowed bits).
- First usable = network + 1; last usable = broadcast − 1.
- For a /24 divided into smaller blocks, block size = 256 − last mask octet; network boundaries are multiples of block size.

/31 point-to-point links and /32 host routes are special cases; the conventional usable-host formula does not apply to them.

| Prefix | Mask | Total | Usable |
|---|---|---:|---:|
| /24 | 255.255.255.0 | 256 | 254 |
| /25 | 255.255.255.128 | 128 | 126 |
| /26 | 255.255.255.192 | 64 | 62 |
| /27 | 255.255.255.224 | 32 | 30 |
| /28 | 255.255.255.240 | 16 | 14 |
| /29 | 255.255.255.248 | 8 | 6 |
| /30 | 255.255.255.252 | 4 | 2 |

## 2. Planning rules

FLSM uses one prefix for all subnets. VLSM uses different prefixes according to requirements. Count gateways and other infrastructure, allow room for growth, allocate larger blocks first and check alignment and overlap. Subnetting does not by itself separate Ethernet broadcasts; VLANs do. Summarise contiguous aligned prefixes where the forwarding policy permits it; for example .64/27 and .96/27 combine as .64/26 within 192.168.10.0/24.

## 3. Verification commands

| Platform / command | Purpose |
|---|---|
| VPCS `show ip` | Address, mask and gateway |
| VPCS `show arp` / `clear arp` | Inspect / remove cached mappings |
| VPCS `ping 192.168.10.66 -c 1` | Test connectivity |
| IOS `show vlan brief` | Access VLAN assignment |
| IOS `show interfaces trunk` | Allowed, active and forwarding VLANs |
| IOS `show ip interface brief` | Address and interface status |
| IOS `show ip interface Gi0/0.10` | Prefix and Proxy ARP status |
| IOS `show running-config interface Gi0/0.20` | Accepted interface configuration |
| IOS `show ip route connected` | Connected and local routes |
| IOS `show ip cef 192.168.10.80` | Forwarding lookup |
| IOS `ip proxy-arp` / `no ip proxy-arp` | Interface-level Proxy ARP control |
| Wireshark `arp || icmp` | Address resolution and connectivity |
| Wireshark `vlan.id == 40` | VLAN 40 frames on trunk |

## 4. Troubleshooting

| Symptom | Check |
|---|---|
| IOS rejects IP address due to overlap | Compare connected prefixes and interface masks; inspect partial configuration |
| Gateway unreachable | Check local mask, VLAN, link, gateway IP and ARP |
| ARP for remote host instead of gateway | Check endpoint mask and routing decision |
| Ping succeeds with incorrect mask | Check for Proxy ARP and inspect ARP mappings |
| Up/up but no connectivity | Check addressing, trunk forwarding and ARP |
| Router returns destination unreachable | Check matching route and next-hop reachability |

A connected route describes a reachable prefix; a local /32 represents the router's own address. Longest prefix match selects the most specific installed matching route. Verify actual connectivity separately from configuration and forwarding-table state.
