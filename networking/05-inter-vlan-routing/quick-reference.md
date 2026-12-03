# Inter-VLAN Routing — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Core concepts

| Concept | Meaning |
|---|---|
| VLAN | Logical Layer 2 broadcast domain |
| Access port | Classifies untagged endpoint traffic into its configured VLAN |
| Trunk | Carries multiple VLANs, normally using 802.1Q tags except native VLAN behaviour |
| Default gateway | Layer 3 next hop for destinations outside an endpoint's subnet |
| Subinterface | Logical router interface; VLAN association defined by encapsulation |
| SVI | Logical Layer 3 interface associated with a switch VLAN |
| Inter-VLAN routing | Layer 3 forwarding between IP networks associated with VLANs |

A Layer 2 switch uses the destination MAC and VLAN to select a forwarding port. It does not decrement IP TTL or replace source/destination MAC addresses during ordinary bridging. Unknown unicast is normally flooded through eligible ports in the same VLAN. ARP resolves IP-to-MAC mappings, not MAC-to-port mappings.

## 2. Three methods

| Method | Gateway | Link requirement |
|---|---|---|
| Legacy | Physical router interface | One access link per VLAN |
| Router-on-a-Stick | Router subinterface | One shared trunk |
| Layer 3 switch | SVI | Internal routing; no external router for local VLANs |

All three methods in the lab used connected routes, without static or dynamic routing protocols.

## 3. Essential configurations

**Legacy (example VLAN 10):**

```text
! SW1
interface GigabitEthernet1/0
 switchport mode access
 switchport access vlan 10
! R1
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
```

**Router-on-a-Stick:**

```text
! SW1
interface GigabitEthernet1/0
 switchport trunk encapsulation dot1q
 switchport mode trunk
 switchport trunk allowed vlan 10,20
! R1
interface GigabitEthernet0/0
 no ip address
 no shutdown
interface GigabitEthernet0/0.10
 encapsulation dot1Q 10
 ip address 192.168.10.1 255.255.255.0
interface GigabitEthernet0/0.20
 encapsulation dot1Q 20
 ip address 192.168.20.1 255.255.255.0
```

**Layer 3 switch:**

```text
ip routing
interface vlan 10
 ip address 192.168.10.1 255.255.255.0
 no shutdown
interface vlan 20
 ip address 192.168.20.1 255.255.255.0
 no shutdown
```

Use global/interface configuration mode as appropriate. These are alternatives, not simultaneous gateway configurations. Disable the old gateways before moving the addresses.

## 4. Frame analysis

| Field | Layer 2 forwarding | Layer 3 forwarding (without NAT) |
|---|---|---|
| Source / destination MAC | Preserved | New link-layer encapsulation |
| Source / destination IP | Preserved | Preserved |
| TTL | Unchanged | Decremented |
| IPv4 header checksum | Unchanged | Updated |
| VLAN tag | Added/removed as required by port mode | Outgoing encapsulation according to interface |

802.1Q adds 4 bytes: TPID 16 bits (`0x8100`), PCP 3 bits, DEI 1 bit and VLAN ID 12 bits. In the lab, the captured Ethernet frame length was 98 bytes without a tag and 102 bytes with a tag. IP packet length remained 84 bytes. The subinterface suffix does not determine the VLAN; `encapsulation dot1Q` does.

## 5. Local IP processing versus routing

`no ip routing` disables transit IP forwarding, not ordinary Layer 2 switching or necessarily the switch's own IP communication. In this lab the SVIs stayed up/up, both gateway IPs answered PC1, but PC3 was unreachable. `ip routing` restored connected/local routes and endpoint connectivity. A successful ping to a gateway is not sufficient to verify inter-VLAN forwarding.

## 6. Verification commands

| Command | Purpose |
|---|---|
| `show vlan brief` | Access VLAN membership |
| `show interfaces trunk` | Trunk status and permitted VLANs |
| `show interfaces Gi1/0 switchport` | Port mode and VLAN settings |
| `show ip interface brief` | Gateway interface state |
| `show ip route` | Installed routes or host-mode display |
| `show ip arp` | Gateway/endpoint MAC resolution |
| `show mac address-table` | Learned MAC locations |
| `show running-config all` | Inspect defaults when supported |
| `ping 192.168.20.10 -c 3` | VPCS endpoint test |
| `clear arp` | Clear VPCS ARP entries after gateway migration |

Wireshark filters: `arp or icmp`, `icmp.type == 8`, `icmp.type == 0`, `vlan.id == 10`, `vlan.id == 20`, `icmp.type == 8 and vlan.id == 10`.

Evidence: [legacy routing](evidence/cisco-cli/03-legacy-routes.png), [trunk](evidence/cisco-cli/04-router-on-a-stick-trunk.png), [tagged frame](evidence/wireshark/07-roas-vlan20-trunk.png), [disabled routing tests](evidence/cisco-cli/09-routing-disabled-pings.png), [restored routing](evidence/cisco-cli/10-routing-restored.png).
