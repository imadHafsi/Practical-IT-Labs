# VLAN & Trunking — Network Segmentation

## Introduction

After exploring [Ethernet switching, STP and RSTP](../02-ethernet-switching/README.md), I wanted to understand how switches can separate devices into independent networks without requiring separate physical infrastructure for each network.

I started with four PCs in the same subnet and gradually changed the switch configuration. Keeping the IP addresses unchanged made it easier to isolate the effects of Layer 2 segmentation. I used Cisco CLI and Wireshark to compare forwarding behaviour, inspect Ethernet tags and investigate configuration mismatches.

The [quick reference](quick-reference.md) summarises the key concepts and commands, while the [practical walkthrough](practical-walkthrough.md) provides step-by-step instructions for reproducing the experiments.

## Contents

- [Lab Environment](#1-lab-environment)
- [Understanding VLANs](#2-understanding-vlans)
- [Access Ports](#3-access-ports)
- [Communication Across Switches](#4-communication-across-switches)
- [Trunk Ports](#5-trunk-ports)
- [IEEE 802.1Q Tagging](#6-ieee-8021q-tagging)
- [Native VLAN](#7-native-vlan)
- [Native VLAN Mismatch](#8-native-vlan-mismatch)
- [Allowed VLANs](#9-allowed-vlans)
- [Administrative and Operational Configuration](#10-administrative-and-operational-configuration)
- [Dynamic Trunking Protocol](#11-dynamic-trunking-protocol)
- [Troubleshooting](#12-troubleshooting)
- [Cisco CLI and Wireshark Reference](#13-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 | Virtual network topology |
| Cisco IOSvL2 | VLAN configuration and managed switching |
| VPCS | Four endpoint devices |
| Wireshark | Ethernet frame and protocol analysis |
| PuTTY | Cisco console access |

```mermaid
flowchart TD
    PC1[PC1 - 192.168.1.10] ---|Gi0/0| SW1[SW1]
    PC2[PC2 - 192.168.1.20] ---|Gi0/1| SW1
    SW1 ---|Gi0/3 to Gi0/3| SW2[SW2]
    SW2 ---|Gi0/0| PC3[PC3 - 192.168.1.30]
    SW2 ---|Gi0/1| PC4[PC4 - 192.168.1.40]
```

| Device | Switch / Port | IPv4 address | Assigned VLAN during experiments |
|---|---|---|---|
| PC1 | SW1 Gi0/0 | 192.168.1.10/24 | 10 — IT-MANAGEMENT |
| PC2 | SW1 Gi0/1 | 192.168.1.20/24 | 20 — EMPLOYEES |
| PC3 | SW2 Gi0/0 | 192.168.1.30/24 | 10 — IT-MANAGEMENT |
| PC4 | SW2 Gi0/1 | 192.168.1.40/24 | 20 — EMPLOYEES |

There was no router or default gateway involved in the tests. Using one IP subnet across separate VLANs was a deliberate teaching choice, not a recommended routed network design. A normal inter-VLAN routing design uses distinct IP subnets for the VLANs.

## 2. Understanding VLANs

### What does a VLAN actually separate?

A Virtual Local Area Network (VLAN) creates a separate Layer 2 broadcast domain. A switch learns MAC addresses and forwards frames in the context of a VLAN. Broadcasts, unknown unicasts and ordinary Layer 2 forwarding remain within the relevant VLAN and its eligible ports.

At the beginning, all switch ports were in VLAN 1 and no operational trunks were present. The reserved legacy VLANs 1002–1005 also appeared in the VLAN database but were not used.

![Default VLAN membership and no operational trunks](evidence/cisco-cli/01-default-vlan-and-no-trunk.png)

PC1 successfully pinged all three other endpoints: PC2, PC3 and PC4.

![Baseline connectivity](evidence/cisco-cli/02-baseline-connectivity.png)

### Does creating a VLAN change existing connectivity?

No. Creating a VLAN adds an entry to the switch's VLAN database; it does not automatically assign existing access ports to it.

```text
configure terminal
vlan 10
 name IT-MANAGEMENT
exit
vlan 20
 name EMPLOYEES
exit
end
```

VLAN names are local descriptive labels. The VLAN ID identifies the VLAN in the switching configuration and in tagged frames. Giving two VLANs the same name does not connect them.

## 3. Access Ports

An access port normally carries one data VLAN. An ordinary untagged frame arriving from an endpoint is classified into the access VLAN. When forwarded out of another ordinary access port, the frame is sent without an 802.1Q tag.

On both switches I assigned `Gi0/0` to VLAN 10 and `Gi0/1` to VLAN 20:

```text
configure terminal
interface GigabitEthernet0/0
 switchport mode access
 switchport access vlan 10
exit
interface GigabitEthernet0/1
 switchport mode access
 switchport access vlan 20
exit
end
```

### Why does communication fail even with addresses in the same subnet?

PC1 considers PC2 local because both addresses are in `192.168.1.0/24`. With an empty ARP cache, PC1 sends an ARP broadcast to resolve PC2's MAC address. The switch classifies the request into VLAN 10 and does not forward it into VLAN 20. IP addressing alone cannot create a Layer 2 path between separated VLANs.

Even with a cached destination MAC address, ordinary switching does not forward a VLAN 10 frame into VLAN 20.

A voice VLAN is a special access-port configuration that can carry voice traffic separately from the data VLAN. It was not used here.

## 4. Communication Across Switches

### Is the same VLAN ID sufficient on two switches?

No. After assigning the endpoint ports, the inter-switch link was still in VLAN 1. PC1 and PC3 were both in VLAN 10, but there was no VLAN 10 forwarding path between the switches. During the test I observed that PC1's ARP request did not appear on the inter-switch link.

An inter-switch link does not have to be a trunk if it only carries one VLAN. I tested an access link with both inter-switch ports assigned to VLAN 20:

```text
interface GigabitEthernet0/3
 switchport mode access
 switchport access vlan 20
```

![PC2 and PC4 exchanging untagged ICMP frames across an access link](evidence/wireshark/01-access-link-untagged-vlan20.png)

Frames 372 and 373 show ICMP traffic in opposite directions between PC2 and PC4. Each captured frame is 98 bytes, with EtherType `0x0800` (IPv4) and no VLAN tag. The receiving switch uses its own ingress access VLAN to classify that traffic.

I also observed that changing `switchport access vlan 20` to `switchport access vlan 10` replaces the existing access VLAN rather than adding another one. The later configuration output shows VLAN 20 retained as the access setting when the trunk is operational.

For two VLANs, separate access links could carry each VLAN independently. For ten data VLANs, that would require ten links under this simple design. A trunk allows multiple VLANs to share one physical link.

## 5. Trunk Ports

A trunk carries traffic belonging to multiple VLANs while preserving their logical separation. IEEE 802.1Q identifies tagged frames using a VLAN ID. Untagged traffic is handled according to the native VLAN configuration.

On both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk encapsulation dot1q
 switchport mode trunk
end
show interfaces trunk
```

The encapsulation command is needed on platforms that offer multiple trunk encapsulations; on 802.1Q-only platforms it may not be available.

![Operational 802.1Q trunks on both switches](evidence/cisco-cli/03-trunk-operational.png)

| Field | Observed value | Meaning |
|---|---|---|
| Port | Gi0/3 | Inter-switch interface |
| Mode | on | Manually configured trunk mode |
| Encapsulation | 802.1q | Tagging standard |
| Status | trunking | Operational trunk |
| Native VLAN | 1 | Default native VLAN at this stage |
| VLANs allowed | 1–4094 | Configured allowed list |
| VLANs allowed and active | 1,10,20 | Allowed VLANs present and active locally |
| VLANs forwarding and not pruned | 1,10,20 | VLANs eligible for data forwarding on the trunk |

These three VLAN lists answer different questions: is the VLAN permitted, does it exist locally, and is it currently able to forward through this trunk? The allowed list alone is not proof of connectivity.

## 6. IEEE 802.1Q Tagging

### What changes in an Ethernet frame?

An 802.1Q tag inserts four bytes between the source MAC address and the original EtherType/Length field.

```text
Untagged: [Destination MAC][Source MAC][EtherType][Payload]
Tagged:   [Destination MAC][Source MAC][TPID][TCI][EtherType][Payload]
                                           2 B   2 B
```

The diagram omits the FCS, which is not present in the lab captures. A transmitting switch recalculates FCS as appropriate for the outgoing frame.

![VLAN 10 tagged ICMP frames, 1355 and 1356](evidence/wireshark/02-trunk-tagged-vlan10.png)

![VLAN 20 tagged ICMP frames, 1679 and 1680](evidence/wireshark/03-trunk-tagged-vlan20.png)

| Field | Access link (VLAN 20) | Trunk (VLAN 10) | Trunk (VLAN 20) |
|---|---|---|---|
| Captured frame length | 98 bytes | 102 bytes | 102 bytes |
| Outer EtherType | 0x0800 | 0x8100 | 0x8100 |
| VLAN ID encoded | None | 10 | 20 |
| IPv4 Total Length | 84 bytes | 84 bytes | 84 bytes |
| IPv4 TTL | 64 | 64 | 64 |

The same PC2–PC4 traffic observed on the access link was later observed as tagged VLAN 20 traffic on the trunk. The four-byte increase matches the tag overhead; the IPv4 packet length did not change. The TTL remained 64, consistent with Layer 2 forwarding rather than routing.

### What is inside the tag?

```text
|         TPID (16 bits)         |             TCI (16 bits)             |
|            0x8100              | PCP (3) | DEI (1) |    VID (12)       |
```

| Field | Size | Observed | Purpose |
|---|---:|---|---|
| TPID — Tag Protocol Identifier | 16 bits | 0x8100 | Indicates the 802.1Q customer VLAN tag |
| PCP — Priority Code Point | 3 bits | 0 | Layer 2 priority marking (0–7) |
| DEI — Drop Eligible Indicator | 1 bit | 0 | Indicates drop eligibility during congestion |
| VID — VLAN Identifier | 12 bits | 10 or 20 | Identifies the VLAN |

The VID field supports 4096 bit patterns. VID 0 is used for priority-tagged frames without a VLAN ID, and VID 4095 is reserved. The ordinary VLAN ID range is 1–4094, subject to platform restrictions.

### How does the frame travel between endpoints?

```text
PC1 -- untagged --> SW1 -- VID 10 tagged --> SW2 -- untagged --> PC3
```

With native VLAN 1, SW1 classifies PC1's frame as VLAN 10, adds the tag when transmitting it on the trunk, and SW2 uses the tag to select VLAN 10. SW2 sends it untagged through PC3's access port. Endpoints do not need to configure VLAN tagging for this access-port scenario.

## 7. Native VLAN

The native VLAN identifies how ordinary untagged data is handled on an 802.1Q trunk. On Cisco switches with conventional native VLAN tagging behaviour, the native VLAN's data is sent untagged, and incoming untagged data is classified into the receiving trunk's native VLAN. Other permitted VLANs are normally tagged.

The sender decides whether to add a tag using its local egress configuration. The receiver classifies the arriving frame using its local ingress configuration. The sender does not inspect the receiver's native VLAN before transmitting a frame.

| Frame belongs to | Native VLAN 10 | Expected egress behaviour |
|---|---|---|
| VLAN 10 | Matches | Untagged |
| VLAN 20 | Does not match | Tagged with VID 20 |

I set the native VLAN to 10 on both switches:

```text
interface GigabitEthernet0/3
 switchport trunk native vlan 10
```

After correcting the deliberate mismatch described in the next section, I captured successful ICMP exchanges for both VLANs:

![VLAN 10 and VLAN 20 frame lengths with native VLAN 10](evidence/wireshark/04-native-vlan-frame-lengths.png)

| Traffic | Frame numbers | Captured length |
|---|---|---:|
| PC1 ↔ PC3 (VLAN 10) | 4588, 4589 | 98 bytes |
| PC2 ↔ PC4 (VLAN 20) | 4718, 4719 | 102 bytes |

The lengths are consistent with untagged VLAN 10 and tagged VLAN 20 traffic.

The CLI also displayed `Administrative Native VLAN tagging: enabled`. I did not establish the exact interpretation of this field on the IOSvL2 image or collect the global native-tagging setting. A platform may support tagging the native VLAN; inspect actual packet headers and relevant global settings rather than assuming every trunk sends native traffic untagged.

Using the management VLAN as native was a temporary lab choice to demonstrate the behaviour. A production design should deliberately select a consistent native VLAN, commonly a dedicated unused VLAN, and restrict the allowed list to the traffic required by that link.

## 8. Native VLAN Mismatch

### What happens if the native VLAN is different at each end?

I deliberately configured SW1 with native VLAN 10 and SW2 with native VLAN 20. Without protective mechanisms, an untagged frame transmitted from VLAN 10 by SW1 could be classified as VLAN 20 by SW2. This creates a risk of unintended Layer 2 connectivity.

The first indication in the lab was a CDP warning:

```text
%CDP-4-NATIVE_VLAN_MISMATCH: Native VLAN mismatch discovered on GigabitEthernet0/3 (20), with Switch GigabitEthernet0/3 (10).
```

CDP advertises native VLAN information to neighbours and reports a mismatch. CDP itself does not block user traffic.

### How did STP respond?

Cisco per-VLAN spanning tree can detect inconsistent VLAN information in BPDUs. In this experiment, both switches reported `Port VLAN ID Mismatch` on VLANs 10 and 20, a PVID inconsistency.

![PVID inconsistency and affected forwarding VLANs](evidence/cisco-cli/04-native-vlan-mismatch.png)

| Parameter | SW1 | SW2 |
|---|---|---|
| Native VLAN | 10 | 20 |
| Trunk status | trunking | trunking |
| Allowed and active VLANs | 1,10,20 | 1,10,20 |
| Forwarding and not pruned | 1 | 1 |
| Inconsistent segments | 2 | 2 |

The physical interface and operational trunk remained up, but STP blocked the affected VLANs. I did not observe actual cross-VLAN leakage; the leakage scenario explains the risk in the absence of protection, not the result of this test.

### How was the problem resolved?

I restored native VLAN 10 on SW2 without resetting the interface:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk native vlan 10
end
show spanning-tree inconsistentports
show interfaces trunk
```

![Automatic recovery after correcting native VLAN](evidence/cisco-cli/05-native-vlan-recovery.png)

Both switches reported zero inconsistent segments and VLANs 1, 10 and 20 again appeared in the forwarding list. The successful ICMP exchanges in the preceding section confirm restored communication. No precise convergence time was measured.

| Mechanism | Action | Recovery |
|---|---|---|
| CDP native mismatch detection | Reports a warning | Correct configuration |
| STP PVID inconsistency | Blocks affected VLAN forwarding | Automatic after consistency returns and STP converges |
| BPDU Guard (previous lab) | Error-disables protected interface | Manual reset by default after removing cause |

## 9. Allowed VLANs

Creating a VLAN, assigning ports to it and allowing it on a trunk are separate operations.

I restricted the inter-switch trunk to VLAN 10:

```text
interface GigabitEthernet0/3
 switchport trunk allowed vlan 10
```

![Only VLAN 10 allowed; VLAN 20 still exists with Gi0/1 assigned](evidence/cisco-cli/06-allowed-vlan-10.png)

Both switches displayed VLAN 10 in all three trunk forwarding lists. VLAN 20 remained active in `show vlan brief`, and `Gi0/1` remained assigned to it. The trunk remained operational.

The expected consequence is that PC1 can reach PC3 while PC2 cannot reach PC4 across this link. The CLI confirms the restriction; a separate ping result during this restricted state was not retained or explicitly reported. I then restored the allowed list to `10,20` and reported that both VLANs were present in it.

| Command suffix (after `switchport trunk allowed vlan`) | Effect |
|---|---|
| `10` | Replace existing list with VLAN 10 |
| `10,20` | Replace list with VLANs 10 and 20 |
| `add 20` | Add VLAN 20 without removing existing entries |
| `remove 20` | Remove VLAN 20 from existing list |
| `all` | Allow all supported VLAN IDs |
| `none` | Allow no ordinary VLAN data traffic |

The distinction between replacing and adding is important: running `switchport trunk allowed vlan 20` on a trunk carrying VLAN 10 removes VLAN 10 from its allowed list. Always inspect the current list before changing a live trunk.

## 10. Administrative and Operational Configuration

### Why does an operational trunk still show an access VLAN?

The switch keeps separate access and trunk settings. The operational mode determines which settings apply to ordinary data forwarding.

![Detailed switchport settings while the trunk permits only VLAN 10](evidence/cisco-cli/07-switchport-details.png)

| Field | Observed value | Interpretation |
|---|---|---|
| Administrative Mode | trunk | Configured mode |
| Operational Mode | trunk | Current working mode |
| Administrative / Operational Encapsulation | dot1q / dot1q | Configured and operational encapsulation |
| Access Mode VLAN | 20 (EMPLOYEES) | Stored access VLAN, not used as the trunk's data VLAN |
| Trunking Native Mode VLAN | 10 (IT-MANAGEMENT) | Native VLAN for trunk operation |
| Trunking VLANs Enabled | 10 | Allowed VLAN list at this stage |
| Negotiation of Trunking | On | DTP negotiation enabled |
| Pruning VLANs Enabled | 2–1001 | VLANs eligible for VTP pruning, not currently blocked VLANs |

An operational trunk does not appear as an ordinary access member in `show vlan brief`. VLAN 1 remains the default VLAN even after changing the native VLAN to 10. The access VLAN setting can be retained when switching modes and reused if the interface operates as access again.

## 11. Dynamic Trunking Protocol

DTP is a Cisco protocol that negotiates trunk operation between compatible interfaces. It is separate from 802.1Q, which defines how VLAN information is carried in tagged frames.

| Mode | Behaviour |
|---|---|
| access | Forces access operation |
| trunk | Forces trunk operation |
| dynamic auto | Can become a trunk when the peer actively negotiates one |
| dynamic desirable | Actively attempts to negotiate a trunk |

With DTP enabled and otherwise compatible settings, the expected combinations are:

| Local / Remote | Access | Trunk | Auto | Desirable |
|---|---|---|---|---|
| Access | Access | Mismatch | Access | Access |
| Trunk | Mismatch | Trunk | Trunk | Trunk |
| Auto | Access | Trunk | Access | Trunk |
| Desirable | Access | Trunk | Trunk | Trunk |

A forced access/trunk mismatch is not a successful negotiated link; do not assume normal connectivity. This table describes typical Cisco behaviour rather than an exhaustive test of every combination.

### Experiment 1: Auto + Auto

I configured `switchport mode dynamic auto` on Gi0/3 at both ends.

![Auto plus auto produces operational static access](evidence/cisco-cli/08-dtp-auto-auto.png)

Both interfaces had administrative mode `dynamic auto`, operational mode `static access` and operational encapsulation `native`. The trunk list was empty. The stored access VLAN 20 applied to the link. The saved native VLAN 10 and allowed list 10,20 remained visible but were not active trunk forwarding settings.

### Experiment 2: Desirable + Auto

I changed only SW1 to `switchport mode dynamic desirable`, leaving SW2 in dynamic auto.

![Desirable plus auto produces operational trunk on both switches](evidence/cisco-cli/09-dtp-desirable-auto.png)

Both ports became operational trunks using `dot1q`. Only SW1's administrative mode changed, demonstrating the difference between configured and negotiated operation. These screenshots verify the negotiated modes; individual pings for each dynamic-mode experiment were not recorded.

### Does a trunk require DTP to continue working?

No. On both switches I configured a static trunk and disabled negotiation:

```text
configure terminal
interface GigabitEthernet0/3
 switchport mode trunk
 switchport nonegotiate
end
```

`nonegotiate` is not a separate switchport mode. It suppresses DTP negotiation on a manually configured access or trunk port where supported. I reported that DTP messages stopped appearing and connectivity within VLAN 10 and within VLAN 20 remained available. A dedicated post-change DTP capture or CLI screenshot was not retained, so those results are recorded as reported observations.

Manually configuring intended port roles and disabling unnecessary negotiation reduces the risk of unintended trunk formation. In a production network, endpoint-facing ports should also be explicitly configured as access ports with appropriate protections.

### Final isolation test

![PC1 cannot reach PC2 or PC4 after trunk configuration](evidence/cisco-cli/10-final-isolation.png)

| Communication | Expected | Actual evidence |
|---|---|---|
| PC1 → PC3 | Success | Reported success after DTP disabled; earlier ICMP capture |
| PC2 → PC4 | Success | Reported success after DTP disabled; earlier ICMP capture |
| PC1 → PC2 | Failure | Final VPCS screenshot: host not reachable |
| PC1 → PC4 | Failure | Final VPCS screenshot: host not reachable |

The final negative tests support continued VLAN isolation for the tested endpoints. They do not prove that every possible traffic path or security policy has been tested.

## 12. Troubleshooting

| Symptom | Checks |
|---|---|
| Same-subnet endpoints cannot communicate on one switch | Check access VLAN membership, link state and ARP |
| Same VLAN works locally but not across switches | Check operational trunk/access mode, allowed list and active VLANs |
| Trunk up but specific VLAN fails | Compare allowed, active and forwarding lists on both ends |
| Native VLAN mismatch warning | Compare native VLANs and inspect STP inconsistent ports |
| VLAN exists but does not cross trunk | Verify allowed list and STP state; creating VLAN alone is insufficient |
| Trunk configured but operational mode is access | Compare administrative/operational modes and DTP settings |
| Unexpected access VLAN in trunk output | Check operational mode; stored access configuration may not apply |
| Missing tag in capture | Check capture location, native VLAN and native tagging configuration |

I use link status and switchport mode first, then VLAN membership and trunk forwarding lists, followed by STP consistency and endpoint ARP/ping tests. Packet captures help distinguish a missing Layer 2 path from a problem with endpoint configuration.

## 13. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show vlan brief` | VLAN database and access port membership |
| `show interfaces trunk` | Operational trunks, native VLAN and forwarding lists |
| `show interfaces GigabitEthernet0/3 switchport` | Detailed administrative and operational settings |
| `show spanning-tree inconsistentports` | Identify STP consistency failures |
| `show spanning-tree vlan 10` | Inspect STP roles and states for VLAN 10 |
| `show interfaces status` | Check link and interface mode summary |
| `show mac address-table vlan 10` | Inspect learned MAC entries in VLAN 10 |
| `show logging` | Inspect recorded warnings and errors |
| `show running-config interface GigabitEthernet0/3` | Inspect configured interface commands |
| `show vlan dot1q tag native` | Inspect native VLAN tagging on platforms supporting the command |

The final six commands are additional troubleshooting references; their output was not collected for this lab.

| Wireshark filter | Purpose |
|---|---|
| `arp` | Address resolution broadcasts and replies |
| `icmp` | IPv4 ping traffic |
| `vlan` | Frames containing a decoded VLAN tag |
| `vlan.id == 10 && icmp` | Tagged VLAN 10 ping traffic |
| `vlan.id == 20 && icmp` | Tagged VLAN 20 ping traffic |
| `icmp && !vlan` | ICMP without a decoded VLAN tag |
| `cdp` | Cisco neighbour discovery |
| `stp` | Spanning-tree control traffic |
| `dtp` | Dynamic trunk negotiation |
