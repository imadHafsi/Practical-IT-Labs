# VLAN & Trunking — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. VLAN fundamentals

| Concept | Meaning |
|---|---|
| VLAN database | Logical VLANs that exist on the switch |
| Access VLAN | Single ordinary data VLAN assigned to an access port |
| Trunk | Link that carries multiple VLANs |
| Native VLAN | Classification for ordinary untagged trunk traffic; normally transmitted untagged |
| Allowed VLANs | VLANs permitted to carry data on a trunk |
| Default VLAN | VLAN 1 on Cisco IOSvL2; not necessarily the native VLAN |

A VLAN is a Layer 2 broadcast domain, not an IP subnet. Same-subnet endpoints in different VLANs cannot resolve each other through normal ARP forwarding. The same VLAN ID on two switches needs a Layer 2 forwarding path to connect them.

## 2. 802.1Q frame structure

```text
[Dst MAC][Src MAC][TPID][TCI][Original EtherType][Payload]
                   16b  16b
TCI: [PCP: 3 bits][DEI: 1 bit][VID: 12 bits]
```

TPID `0x8100` identifies the customer VLAN tag; PCP marks priority, DEI marks drop eligibility, and VID identifies the VLAN. VID 0 is priority-tagged, 4095 reserved; ordinary IDs 1–4094. The tag adds four bytes at Layer 2. Observed: 98 bytes untagged versus 102 tagged, IPv4 length 84 and TTL 64 unchanged. Native VLAN 10 produced frame lengths consistent with untagged VLAN 10 and tagged VLAN 20.

## 3. Configuration commands

Use global configuration mode for VLAN creation, and interface configuration mode for switchport commands.

| Command | Purpose |
|---|---|
| `vlan 10` | Create/select VLAN 10 |
| `name IT-MANAGEMENT` | Name the VLAN in VLAN configuration mode |
| `switchport mode access` | Force access |
| `switchport access vlan 20` | Set/replace access VLAN |
| `switchport trunk encapsulation dot1q` | Select 802.1Q where required/supported |
| `switchport mode trunk` | Force trunk |
| `switchport trunk native vlan 10` | Set local native VLAN |
| `switchport trunk allowed vlan 10,20` | Replace allowed list |
| `switchport trunk allowed vlan add 20` | Add to current list |
| `switchport trunk allowed vlan remove 20` | Remove from current list |
| `switchport nonegotiate` | Disable DTP on static access/trunk |

## 4. DTP mode combinations

| Local / Remote | Access | Trunk | Auto | Desirable |
|---|---|---|---|---|
| Access | Access | Mismatch | Access | Access |
| Trunk | Mismatch | Trunk | Trunk | Trunk |
| Auto | Access | Trunk | Access | Trunk |
| Desirable | Access | Trunk | Trunk | Trunk |

Assumes enabled negotiation and compatible peers. Auto + auto and desirable + auto were verified through CLI. DTP negotiates the link; 802.1Q carries tagged data. Static trunk + nonegotiate does not require negotiation to keep forwarding.

## 5. Verification and troubleshooting

| Command | What to check |
|---|---|
| `show vlan brief` | VLAN exists and access port assignment |
| `show interfaces trunk` | Actual trunk, native VLAN, allowed/active/forwarding lists |
| `show interfaces Gi0/3 switchport` | Administrative vs operational mode; stored settings |
| `show spanning-tree inconsistentports` | PVID inconsistency |
| `show spanning-tree vlan 10` | STP role and state |
| `show mac address-table vlan 10` | MAC learning in VLAN 10 |
| `show logging` | CDP/STP warnings |

A native VLAN mismatch can cause misclassification of untagged traffic. CDP warns; per-VLAN STP can block affected VLANs. In the lab VLANs 10 and 20 were blocked while the trunk remained up and VLAN 1 forwarded. Correcting the mismatch restored forwarding automatically. Unlike BPDU Guard, no manual interface reset was needed.

Wireshark filters: `arp`, `icmp`, `vlan`, `vlan.id == 10 && icmp`, `icmp && !vlan`, `cdp`, `stp`, `dtp`. Check capture location before interpreting missing tags.

Evidence: [trunk](evidence/cisco-cli/03-trunk-operational.png), [tagged frame](evidence/wireshark/03-trunk-tagged-vlan20.png), [native mismatch](evidence/cisco-cli/04-native-vlan-mismatch.png), [automatic recovery](evidence/cisco-cli/05-native-vlan-recovery.png), [DTP negotiation](evidence/cisco-cli/09-dtp-desirable-auto.png), [final isolation](evidence/cisco-cli/10-final-isolation.png).
