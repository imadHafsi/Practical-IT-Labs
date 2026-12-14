# Networking and Windows Firewall — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Lab configuration

| Setting | Value |
|---|---|
| VMnet1 | Host-only, 192.168.100.0/24 |
| Aero | 192.168.100.1/24 |
| SERVER1 | 192.168.100.10/24 |
| VMware DHCP | Disabled |
| SERVER1 gateway / IPv4 DNS | None configured |
| SERVER1 firewall profile | Public |

## Key concepts

| Concept | Meaning |
|---|---|
| ARP | Resolves local IPv4 addresses to MAC addresses |
| Incomplete | Neighbour address resolution is not complete |
| Stale | Cached mapping awaiting reachability confirmation |
| ICMPv4 Echo Request | Type 8; ping request |
| ICMPv4 Echo Reply | Type 0; ping response |
| Stateful firewall | Tracks allowed traffic and matching responses |
| Rule scope | Limits local/remote IPs, protocol, interface or profile |

## Tools and commands

| Tool or command | Purpose |
|---|---|
| Virtual Network Editor | Inspect VMnet and DHCP |
| `ncpa.cpl` | Network adapter configuration |
| `ipconfig /all` | Address, mask, DNS and DHCP |
| `Get-NetIPConfiguration` | Interface configuration |
| `Get-NetConnectionProfile` | Active network profile |
| `Get-NetAdapter` | Link state and MAC |
| `Get-NetNeighbor` | ARP cache |
| `wf.msc` | Firewall configuration |
| `Get-NetFirewallRule` | Inspect firewall policy |
| `hostname` | Identify source of test |
| `ping` | ICMP reachability |

## Troubleshooting

Incomplete ARP: check virtual NIC connection, VMnet, IP and mask. Resolved MAC with timeout: inspect inbound ICMP policy and active profile. Stale is a cached mapping, not proof of failure. Verify both directions from distinct machines. Do not disable the entire firewall to solve a ping issue. A host-unreachable response from the local IP is not a successful peer reply.

## GUI navigation

| Task | Path |
|---|---|
| Inspect VMware networks | VMware → Edit → Virtual Network Editor |
| Attach VM to VMnet | VM → Settings → Network Adapter |
| Configure static IP | `ncpa.cpl` → Ethernet0 → Properties → IPv4 |
| Configure inbound ICMP | `wf.msc` → Inbound Rules → New Rule → Custom |

## Read-only checks

```powershell
ipconfig /all
Get-NetIPConfiguration
Get-NetConnectionProfile
Get-NetAdapter
Get-NetNeighbor -IPAddress 192.168.100.10
Get-NetFirewallProfile
Get-NetFirewallRule -DisplayName 'LionraForge - Allow ICMP from Host'
```

The final command is for SERVER1 and assumes the original rule name. Configuration commands that create rules are in the walkthrough; run them elevated only when needed.
