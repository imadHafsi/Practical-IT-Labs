# Ethernet Switching, STP and RSTP

## Introduction

After exploring [direct network communication](../01-direct-connection/README.md), I wanted to understand what changes when several devices communicate through switches.

I started with the built-in Ethernet switch in GNS3 and then moved to Cisco IOSvL2 to inspect MAC address tables, configure redundant paths and investigate how switches prevent loops. I used Wireshark alongside the Cisco CLI to compare expected behaviour with actual traffic.

## What I wanted to understand

How does a switch know where to send a frame? What happens when its information is missing or outdated? And how can several switches provide redundant paths without creating a loop?

The following sections explore these questions through practical experiments and packet analysis. The [quick reference](quick-reference.md) summarises the key concepts and commands, while the [practical walkthrough](practical-walkthrough.md) provides step-by-step instructions for reproducing the experiments.

## Contents

- [Lab Environment](#1-lab-environment)
- [Understanding Ethernet Switching](#2-understanding-ethernet-switching)
- [MAC Address Table](#3-mac-address-table)
- [Frame Forwarding](#4-frame-forwarding)
- [Communication Across Multiple Switches](#5-communication-across-multiple-switches)
- [Network Control Traffic](#6-network-control-traffic)
- [Layer 2 Loops](#7-layer-2-loops)
- [Understanding STP](#8-understanding-stp)
- [STP Operation](#9-stp-operation)
- [Topology Changes](#10-topology-changes)
- [Understanding RSTP](#11-understanding-rstp)
- [PortFast and BPDU Guard](#12-portfast-and-bpdu-guard)
- [Troubleshooting](#13-troubleshooting)
- [Cisco CLI and Wireshark Reference](#14-cisco-cli-and-wireshark-reference)

## 1. Lab Environment

| Tool | Purpose |
|---|---|
| GNS3 built-in Ethernet switch | Initial frame forwarding experiments |
| Cisco IOSvL2, IOS 15.2 | Managed switching, MAC tables and spanning tree |
| VPCS | Lightweight endpoints |
| Wireshark | Capturing and analysing Ethernet traffic |
| PuTTY | Cisco console access |

Each IOSvL2 node was configured with 768 MB RAM, one vCPU and 16 Gigabit Ethernet interfaces. The experiments used VLAN 1 and IPv4 addresses in `192.168.1.0/24`, without a router. The final connectivity test used PC1 (`192.168.1.10`) and PC2 (`192.168.1.20`).

I progressively used three topologies: a single switch with three PCs, two interconnected switches, and a triangle of three managed switches. The built-in switch was sufficient for observing basic forwarding but did not expose a Cisco-style MAC table or STP CLI. IOSvL2 allowed me to inspect these mechanisms directly.

## 2. Understanding Ethernet Switching

A Layer 2 switch connects devices within a local network and forwards Ethernet frames based on MAC addresses. It does not need to route an IP packet to make an ordinary Layer 2 forwarding decision.

```text
Incoming frame
    |
    +-- Learn source MAC on ingress port (if learning is permitted)
    |
    +-- Look up destination MAC within the VLAN
            |
            +-- Forward, flood or filter
```

The source address answers **where did this frame come from?** The destination address answers **where should it go?**

Ordinary switching preserves the source and destination MAC addresses of the frame, and does not decrement the IPv4 TTL. A switch can also originate its own control traffic, which is different from forwarding a host's frame.

## 3. MAC Address Table

### What does a switch learn?

A dynamic MAC table associates a source MAC address with the port on which a frame arrived and its VLAN. It does not map IP addresses to MAC addresses; that is the role of the host's ARP cache for IPv4.

| Mechanism | Meaning |
|---|---|
| Learning | Create an entry from an incoming source MAC |
| Refreshing | Refresh the lifetime of an existing source entry |
| Aging | Remove dynamic entries after inactivity |
| MAC Move | Update the port when the same source MAC arrives on another port in the same VLAN |
| MAC Flapping | Repeated movement of a MAC between ports; possible loop or duplicate address |

### Does simply connecting a device populate the table?

I cleared the dynamic table and observed that devices which sent no frames were not learned, even while connected. However, restarting VPCS devices produced new entries. Wireshark revealed an IPv6 Router Solicitation with source `00:50:79:66:68:02`, destination MAC `33:33:00:00:00:02` and destination IPv6 `ff02::2`. This explains why a switch can learn a host before a manual IPv4 ping, even when IPv4 has not been configured.

![IPv6 Router Solicitation](evidence/wireshark/01-ipv6-router-solicitation.png)

### How long does an entry remain?

The initial global aging time was 300 seconds. I temporarily reduced it to 60 seconds to observe entries disappearing without disconnecting the devices.

```text
configure terminal
mac address-table aging-time 60
end
show mac address-table aging-time
show mac address-table dynamic
```

![Dynamic MAC entries disappearing](evidence/cisco-cli/01-mac-aging.png)

Each entry ages independently. Receiving a frame addressed to a host does not refresh that host's entry; receiving an eligible frame **from** that host does. I also tested refreshing an entry using traffic from one endpoint while other entries expired. Restore the original value after this experiment with `mac address-table aging-time 300` in global configuration mode.

### What happens when a device moves?

I moved PC2 from `Gi0/1` to `Gi0/3`. Initially its old entry remained, and traffic sent towards it did not reach the new port. After traffic originated from the relocated endpoint, its address was learned on the new port.

![MAC address moved to Gi0/3](evidence/cisco-cli/02-mac-move.png)

I also observed that stopping VPCS did not necessarily change the virtual link state, and that a dynamic entry persisted immediately after deleting the link even when IOSvL2 reported `notconnect`. This is an observation of this lab environment, not a universal rule for physical switches. Many platforms remove entries associated with a down port promptly. MAC learning does not normally require waiting for an old entry to expire when a valid source frame arrives on a new port.

![Link down with a remaining MAC entry](evidence/cisco-cli/03-stale-entry-after-link-down.png)

## 4. Frame Forwarding

Consider three PCs connected to the same switch in one VLAN.

```text
PC1 -------- SW1 -------- PC2
              |
             PC3
```

| Destination | Switch action |
|---|---|
| Known unicast on another forwarding port | Forward only through the matching port |
| Unknown unicast | Flood through eligible ports in the VLAN except ingress |
| Broadcast (FF:FF:FF:FF:FF:FF) | Flood through eligible ports in the VLAN except ingress |
| Known unicast on the ingress port | Filter; do not send it back through that port |
| Multicast | Depends on group, control protocol and multicast forwarding configuration |

An unknown destination cannot be located by eliminating ports that already contain other MAC addresses. A single port may lead to many devices.

### A worked forwarding example

Suppose PC1, PC2 and PC3 are attached to ports Gi0/0, Gi0/1 and Gi0/2 respectively. The table initially contains only PC2's MAC address. The following is an illustrative example, not a captured CLI output.

| Incoming frame | Learning decision | Forwarding decision |
|---|---|---|
| PC1 → PC3 | Learn PC1 on Gi0/0 | Unknown unicast: flood Gi0/1 and Gi0/2 |
| PC3 → PC1 | Learn PC3 on Gi0/2 | Known unicast: forward Gi0/0 |
| PC1 → PC3 again | Refresh PC1 | Known unicast: forward Gi0/2 only |
| PC1 → broadcast | Refresh PC1 | Flood Gi0/1 and Gi0/2 |

The destination of the first frame remains PC3's unicast MAC, even when the switch floods it. Flooding is a forwarding decision, not a change to the destination address. PC2 normally discards that frame.

### What happens during the first ping?

With an empty ARP cache, PC1 broadcasts an ARP request. The switch learns PC1 from its source address and floods the request. PC2 answers with a unicast ARP reply, allowing the switch to learn PC2. The ICMP exchange then normally uses known unicast forwarding.

In the single-switch experiment I observed the ARP request on the third PC's link but not the ordinary unicast exchange once the MAC addresses were learned.

### What if the host knows the destination MAC but the switch does not?

I replaced the built-in switch while the host's ARP entry was still valid. The next ICMP echo request was flooded even though its destination MAC was unicast. The reply enabled the switch to learn the destination host. PC3 could see the flooded frame on its link but was not the intended recipient.

![Unknown unicast observed on a link](evidence/wireshark/02-unknown-unicast.png)

This demonstrates that ARP resolution and switch forwarding are independent. The switch does not send an ARP request to discover an unknown destination MAC, nor does it know whether a host actually received a flooded frame. Ethernet forwarding has no end-to-end delivery acknowledgement.

A broadcast domain includes the devices reachable by Layer 2 broadcast forwarding within the same VLAN. Multicast is different from broadcast: some group addresses, such as the STP reserved address, are processed locally rather than flooded as ordinary user traffic.

## 5. Communication Across Multiple Switches

```text
PC1 -- SW1 -------- SW2 -- PC2
                        |
                       PC3
```

In the managed-switch experiment, both switches learned addresses located behind the other switch on their inter-switch port `Gi0/3`.

| MAC address | SW1 port | SW2 port |
|---|---|---|
| 0050.7966.6802 | Gi0/0 | Gi0/3 |
| 0050.7966.6803 | Gi0/3 | Gi0/0 |
| 0050.7966.6800 | Gi0/3 | Gi0/1 |

![MAC tables of two interconnected switches](evidence/cisco-cli/04-two-switch-mac-tables.png)

Both switches also showed an additional address belonging to the neighbouring switch interface. I investigated the control traffic rather than assuming that every entry belonged to a PC.

In earlier packet captures with four PCs and two built-in switches, the ARP request crossed all eligible links while the reply and learned ICMP exchange followed the path between the communicating endpoints. The MAC tables of those built-in switches were inferred from forwarding behaviour, not inspected directly.

## 6. Network Control Traffic

Network traffic does not only consist of application data or ping requests. Even an idle network can contain control frames.

| Protocol | Purpose | Observed destination MAC |
|---|---|---|
| STP | Exchange spanning-tree information | 01:80:C2:00:00:00 |
| CDP | Discover directly connected Cisco neighbours | 01:00:0C:CC:CC:CC |
| DTP | Negotiate trunking on compatible Cisco ports | 01:00:0C:CC:CC:CC |
| ICMPv6 Router Solicitation | Discover IPv6 routers | 33:33:00:00:00:02 |

![CDP advertisement on an inter-switch link](evidence/wireshark/03-cdp.png)

CDP exposes information such as the device ID, software version, port ID and native VLAN. I observed CDP and DTP from both switches, while the periodic classic STP configuration BPDU on a stable root-to-non-root link came from the designated side.

Unlike the Ethernet II frames used for ARP and ICMP in the previous lab, the standard STP frames captured here used IEEE 802.3 with a Length field and an LLC header. LLC identifies STP through DSAP and SSAP `0x42`. The destination is a reserved multicast address, not an Ethernet broadcast.

## 7. Layer 2 Loops

Redundant links improve availability, but an uncontrolled Layer 2 loop can cause a broadcast storm, duplicate frames and MAC flapping. Ethernet frames have no Layer 2 hop limit that would automatically stop such circulation. The IPv4 TTL is not decremented by ordinary switches.

A switch learns from each eligible received frame and does not normally maintain a history of all frames to detect duplicates. This means a circulating frame can repeatedly change the learned source port.

STP allows redundant physical links to remain connected while selecting a loop-free logical topology. It can activate an alternative path when the active path fails. I did not deliberately create an uncontrolled loop with STP disabled; these consequences were studied theoretically.

## 8. Understanding STP

### How is the Root Bridge selected?

The switch with the lowest Bridge ID (BID) becomes the root for that spanning-tree instance. The BID contains the bridge priority, extended system ID (VLAN ID in this Cisco lab), and bridge MAC address. The lower priority wins; if equal, the lower MAC wins.

| Switch | Configured priority | Effective priority (VLAN 1) | Bridge MAC |
|---|---:|---:|---|
| SW1 | 32768 | 32769 | 0c6f.2b13.0000 |
| SW2 | 4096 | 4097 | 0c94.8080.0000 |
| SW3 | 32768 | 32769 | 0c68.e6fc.0000 |

Initially SW1 won against SW2 with equal priority. I then changed SW2's priority to 4096, making it the root despite its higher MAC address.

```text
configure terminal
spanning-tree vlan 1 priority 4096
end
show spanning-tree vlan 1
```

### How are port roles selected?

| Role | Purpose |
|---|---|
| Root Port (RP) | Best path towards the root; one on each non-root bridge per tree |
| Designated Port (DP) | Best advertised path on a network segment |
| Alternate (Altn) | Alternative path towards the root; normally blocked/discarding |
| Backup (RSTP) | Backup to a designated port on the same shared segment |

The root has no root port. Port roles do not determine the direction of user data: both root and designated ports can forward frames in both directions when forwarding.

For root port selection, compare the root ID, total root path cost, sender bridge ID, sender port ID and finally local port ID, in that order. For designated port election on a segment, compare the advertised root ID, advertised root path cost, sender bridge ID and sender port ID. The lowest superior information wins. The local receiving port cost is added when evaluating a candidate root path.

### Separating the three elections

The same priority information is used for different decisions, but the decisions are not interchangeable.

| Decision | Main comparison | Result |
|---|---|---|
| Root bridge | Lowest BID | One reference bridge per tree |
| Root port | Lowest cumulative cost towards the elected root, then tie-breakers | One RP per non-root bridge |
| Designated port | Best advertised priority information on each segment | One DP per segment |

For example, on two parallel links between SW1 and root SW2, an equal receiving cost and equal sender BID make SW2's sending port ID decisive. A lower local port priority on SW1 does not override a better sending port ID on SW2. A local port ID is the final tie-breaker when the preceding comparisons are equal.

### How does path cost affect the topology?

I used a triangle topology with the following links:

```text
               SW2 (Root)
        Gi0/3 /          \ Gi0/2
             /            \
      Gi0/3 SW1          SW3 Gi0/2
        Gi0/2 ------------- Gi0/3
```

All default port costs were 4 (the short cost method in this lab). The direct path from either non-root switch to SW2 initially cost 4. SW3 won the designated port election on the SW1–SW3 link because its BID was lower.

![Three-switch spanning-tree election](evidence/cisco-cli/05-three-switch-election.png)

I changed the cost of SW3 `Gi0/2` while leaving the other costs unchanged:

| SW3 local port cost | SW3 root path cost | SW3 root port | SW3 Gi0/3 role |
|---:|---:|---|---|
| 4 | 4 | Gi0/2 | Designated |
| 6 | 6 | Gi0/2 | Alternate |
| 10 | 8 | Gi0/3 | Root |

```text
configure terminal
interface GigabitEthernet0/2
spanning-tree vlan 1 cost 10
end
```

![SW3 selects an indirect root path](evidence/cisco-cli/06-indirect-root-path.png)

At cost 6, SW1 won the designated election because its advertised root cost of 4 was better. At cost 10, SW3 preferred the indirect path through SW1, costing 4 + 4 = 8. This demonstrates that STP selects the lowest accumulated cost, not the fewest switches. I also tested port priority by setting SW2 `Gi0/3` to 64 instead of 128 on parallel links; with equal costs and sender BID, the lower sender port ID won.

## 9. STP Operation

### What information is carried in a BPDU?

A Bridge Protocol Data Unit allows switches to exchange information about the spanning tree. In the classic configuration BPDU captured in this lab:

| Field | Meaning / observed example |
|---|---|
| Protocol ID / Version / Type | 0x0000 / 0 / 0x00 (configuration) |
| Root ID | Identity of the elected root |
| Root Path Cost | Sender's advertised cost to the root |
| Bridge ID | Designated bridge information |
| Port ID | Designated port information, e.g. 0x8004 = priority 128, port number 4 |
| Message Age | Age of the root information; 0 at root, 1 in the observed next bridge's announcement |
| Max Age | 20 seconds, maximum age of stored spanning-tree information |
| Hello Time | 2 seconds, default announcement interval |
| Forward Delay | 15 seconds, timer for each classic listening/learning transition |
| Flags | TC and TCA in classic STP |

![Classic configuration BPDU comparison](evidence/wireshark/04-classic-bpdu-comparison.png)

### Port role is not the same as port state

| Classic state | Process BPDU | Learn source MAC | Forward user data |
|---|---|---|---|
| Disabled | No | No | No |
| Blocking | Yes | No | No |
| Listening | Yes | No | No |
| Learning | Yes | Yes | No |
| Forwarding | Yes | Yes | Yes |

Listening allows spanning-tree information to settle; learning prepares the MAC table before forwarding. Unknown unicast flooding alone does not create a loop in an otherwise loop-free topology. During learning, user data is not queued for forwarding later.

I lowered SW3's previously increased cost back to 4 and repeatedly inspected its interface:

```text
show spanning-tree interface GigabitEthernet0/2
```

![Root port transitions through LIS, LRN and FWD](evidence/cisco-cli/07-port-state-transitions.png)

The port was already assigned the root role while still listening and learning. The exact duration of each state was not measured. Classic STP commonly requires two forward-delay intervals to bring a blocked path into forwarding; loss of information without a direct link-down event can also involve Max Age.

## 10. Topology Changes

A change in the forwarding topology can make previously learned MAC entries incorrect. Classic STP distributes a topology change notification towards the root, acknowledges it hop by hop, and distributes the TC flag through configuration BPDUs.

```text
Non-root bridge -- TCN (type 0x80) --> upstream designated bridge
Non-root bridge <-- TCA ---------------- upstream designated bridge
Root bridge ---- TC in configuration BPDU --> spanning tree
```

TCN is retransmitted until acknowledged. TCA acknowledges receipt of the notification on that segment; TC informs switches of the change. The root can originate the TC announcement directly when it detects a change itself.

During link failover, I captured a TCN (frame 69), a configuration BPDU with TCA and TC (frame 70, flags `0x81`), and subsequent TC announcements. The first ICMP request shown on the alternate path was frame 72, with Wireshark indicating a reply in frame 73.

![Topology change notification](evidence/wireshark/05-topology-change-notification.png)

![Topology change acknowledgement and flag](evidence/wireshark/06-topology-change-acknowledgement.png)

I also observed the effective MAC aging time fall from 300 to 15 seconds during topology changes and later return to 300 seconds. The goal is to remove outdated forwarding entries more quickly. The time between the last successful reply on the original link and the first request on the alternate link is not necessarily the exact outage duration; no precise convergence benchmark was established.

## 11. Understanding RSTP

RSTP retains the spanning-tree election principles but improves how switches detect changes and safely transition ports. On the Cisco switches I enabled Rapid PVST+ (an RSTP instance per VLAN):

```text
configure terminal
spanning-tree mode rapid-pvst
end
show spanning-tree vlan 1
```

| Feature | Classic STP | RSTP |
|---|---|---|
| Port states | Disabled, Blocking, Listening, Learning, Forwarding | Discarding, Learning, Forwarding |
| BPDU version / type | 0 / 0x00 (configuration) | 2 / 0x02 |
| Periodic BPDU generation | Root-driven configuration announcements | Independent generation by bridges on designated ports |
| Rapid transition | Timer-driven | Proposal/agreement on suitable point-to-point links; rapid alternate path transition |
| Topology change | TCN/TCA and TC | TC flag propagated directly in RSTP BPDUs |
| MAC table response | Accelerated aging | Flush affected dynamic entries |

RSTP can expire neighbour information after three missed hello intervals (normally around six seconds), while direct link failure can be detected sooner. I did not measure this indirect failure detection scenario. Root ports can transmit BPDUs for agreement and topology change; they do not necessarily transmit periodic BPDUs in a stable topology.

### Reading RSTP flags

```text
Bit:    7    6    5    4    3  2    1    0
Flag:  TCA   A    F    L    Role    P    TC
```

| Flag | Meaning |
|---|---|
| A | Agreement |
| F / L | Forwarding / Learning |
| Role | 00 unknown, 01 alternate/backup, 10 root, 11 designated |
| P | Proposal |
| TC | Topology Change |
| TCA | Legacy acknowledgement bit; not used for normal RSTP change notification |

Learning and forwarding bits together indicate the sender's advertised state: 00 discarding, learning only means learning, both set means forwarding.

![RSTP configuration BPDU with flags 0x3c](evidence/wireshark/07-rstp-bpdu.png)

### Proposal and Agreement

On a suitable point-to-point link, a designated port can propose rapid transition. If the receiving switch selects the proposed path as its root path, it synchronizes its other relevant ports to avoid loops before sending an agreement. The designated port can then transition rapidly. A proposal with inferior spanning-tree information need not be accepted.

My first attempt produced only an inferior proposal from SW1, followed by better information from SW2. I then shut down both ends of the SW1–SW2 link and re-enabled them while capturing traffic. This produced the following exchange:

| Frame | Source | Flags | Role | Advertised cost |
|---:|---|---|---|---:|
| 261 | SW1 | 0x0E Proposal | Designated | 8 |
| 266 | SW2 | 0x0E Proposal | Designated | 0 |
| 267 | SW1 | 0x79 Agreement + TC | Root | 0 |
| 269 | SW1 | 0x79 Agreement + TC | Root | 4 |
| 270 | SW2 | 0x0E Proposal | Designated | 0 |
| 271 | SW1 | 0x79 Agreement + TC | Root | 0 |

![Superior proposal from SW2](evidence/wireshark/08-rstp-proposal.png)

![Agreement from SW1, frame 267](evidence/wireshark/09-rstp-agreement.png)

![Agreement from SW1 with its own advertised cost, frame 269](evidence/wireshark/10-rstp-agreement-local-cost.png)

A useful detail is that frames 267 and 271 carry SW2's bridge and port information even though their Ethernet source is SW1. Frame 269 instead carries SW1's bridge information and cost 4. Therefore, the Ethernet source and the BPDU priority information should be examined separately during negotiation. The exact IOSvL2 internal reason for the different agreement contents was not independently established.

The observed interval from frame 266 to 267 was 11.711 ms; from frame 270 to 271 it was 9.339 ms. These are packet timestamp differences for the negotiation, **not** end-to-end convergence times. The internal synchronization state was not captured directly.

### How does RSTP handle topology changes?

A non-edge port entering forwarding triggers a topology change in RSTP. Bridges propagate the TC flag without relying on a separate classic TCN exchange. Affected dynamic MAC entries are flushed according to the protocol's rules, generally preserving entries on the port where a TC was received and on edge ports. I observed the TC flag accompanying agreement messages; MAC flushing itself was studied theoretically, not directly verified.

## 12. PortFast and BPDU Guard

PortFast allows an endpoint-facing port to enter forwarding without waiting through the normal transition timers. In RSTP it makes the interface an edge port. It does not disable STP. BPDU Guard protects such a port by placing it into an error-disabled state if a BPDU is received.

I configured PC1's port on SW1:

```text
configure terminal
interface GigabitEthernet0/0
switchport mode access
spanning-tree portfast
spanning-tree bpduguard enable
end
show spanning-tree interface GigabitEthernet0/0 detail
```

![PortFast edge mode and BPDU Guard enabled](evidence/cisco-cli/08-edge-and-bpdu-guard.png)

To test the protection, I disconnected PC1 and temporarily connected another switch to the protected port. IOSvL2 logged `%SPANTREE-2-BLOCK_BPDUGUARD` and `%PM-4-ERR_DISABLE`. The interface status became `err-disabled`.

![BPDU Guard protection triggered](evidence/cisco-cli/09-bpdu-guard-err-disabled.png)

After removing the test link and reconnecting PC1, I reset the interface without disabling the protection:

```text
configure terminal
interface GigabitEthernet0/0
shutdown
no shutdown
end
show interfaces status
```

![Interface recovered to connected](evidence/cisco-cli/10-interface-recovery.png)

A final ping from PC1 to PC2 succeeded, with TTL 64 and response time 11.685 ms.

![Successful connectivity test after recovery](evidence/cisco-cli/11-connectivity-restored.png)

This is a practical example of diagnosing a disabled switch port, removing the cause and restoring connectivity. Automatic err-disable recovery is configurable but was not used here. Root Guard is a different protection: it blocks superior BPDUs on a protected designated port to prevent an unexpected root path, and normally recovers when those BPDUs cease. Root Guard was not tested in this lab.

## 13. Troubleshooting

| Symptom | What to investigate |
|---|---|
| Link up but no MAC entry | Check whether the endpoint has sent a frame and whether the port permits learning |
| Host moved but traffic still follows old port | Inspect MAC table, link state and traffic originating from the new port |
| ARP works but ping fails | Check IP configuration, return path and filtering; ARP success is not proof of IP connectivity |
| Unexpected flooded frames | Check destination MAC, VLAN, aging and whether the destination is learned |
| Redundant link does not carry data | Inspect STP role and state; blocking may be intentional |
| Unexpected root or path | Compare root ID, priorities, path costs and port IDs |
| Endpoint port is err-disabled | Inspect logs, remove the cause, reset and verify connectivity |

I start with physical or virtual link status, then inspect MAC learning, spanning-tree roles and states, and finally test endpoint connectivity. Wireshark is useful when the CLI alone cannot explain what happened on a link.

## 14. Cisco CLI and Wireshark Reference

| Command | Purpose |
|---|---|
| `show interfaces status` | Interface link state and VLAN |
| `show vlan brief` | VLAN membership |
| `show mac address-table dynamic` | Learned MAC entries |
| `show mac address-table aging-time` | Configured aging time |
| `clear mac address-table dynamic` | Clear learned entries for a controlled experiment |
| `show spanning-tree vlan 1` | Root, costs, roles and states |
| `show spanning-tree vlan 1 detail` | Topology changes, timers and BPDU counters |
| `show spanning-tree interface GigabitEthernet0/0 detail` | Detailed interface STP information |
| `show logging` | Investigate switch events |
| `show errdisable recovery` | Inspect automatic recovery settings |

The last two commands are useful troubleshooting references; their output was not collected in this lab. Clearing MAC entries or changing STP settings can disrupt traffic and should be done only in an appropriate lab or approved maintenance window.

| Wireshark display filter | Purpose |
|---|---|
| `arp` | IPv4 address resolution |
| `icmp` | IPv4 ping traffic |
| `icmpv6.type == 133` | IPv6 Router Solicitation |
| `cdp` / `dtp` | Cisco discovery / trunk negotiation |
| `stp` | Spanning-tree traffic |
| `stp.type == 0x80` | Classic topology change notifications |
| `stp.flags.tc == 1` | Topology change flag |
| `stp.flags.tcack == 1` | Classic acknowledgement flag |
| `stp.flags.proposal == 1 \|\| stp.flags.agreement == 1` | RSTP negotiation |
| `eth.src == 0c:6f:2b:13:00:03` | Frames from the selected SW1 interface |
