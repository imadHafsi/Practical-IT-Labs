# Ethernet Switching — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide groups the experiments I performed into a reproducible sequence. The commands below include suggested repeatable setup and verification steps; not every command sequence is a verbatim session transcript. Results described as observed refer to the original lab evidence. Use an isolated GNS3 topology, not a live network.

## 1. Learning, forwarding and aging

Use one IOSvL2 switch and three VPCS endpoints in VLAN 1. Connect PC1, PC2 and PC3 to Gi0/0, Gi0/1 and Gi0/2 respectively. Configure their addresses as `192.168.1.10/24`, `192.168.1.20/24`, and `192.168.1.30/24` using the VPCS `ip` command. No default gateway is required. Wait until ports are forwarding.

Start captures on each link. Inspect `show ip` and `show arp` on the endpoints and `show mac address-table dynamic` on the switch. Clear the switch's dynamic table using `clear mac address-table dynamic` and note any background traffic. A table may repopulate before a ping due to IPv6 or other traffic.

From PC1, run `ping 192.168.1.20 -c 1`. If its ARP cache is empty, expect broadcast ARP followed by a unicast reply and ICMP. Run another ping while both caches are valid. Check that PC3's link does not carry the learned unicast. To isolate unknown unicast, clear only the switch table while PC1 still has a valid ARP entry; repeat the ping promptly. The original unknown-unicast test used a replacement built-in switch rather than this CLI technique.

Set `mac address-table aging-time 60` in global configuration mode, generate source traffic, and inspect the table at intervals. Repeat traffic from one endpoint while others remain silent to observe refreshing. Restore aging to 300 afterwards. Background traffic can refresh entries, so use captures to interpret unexpected results.

For a MAC move, relocate PC2 to Gi0/3 and generate traffic **from PC2** after the new port is forwarding. Inspect the table before and after. The original test retained a stale mapping temporarily; physical platforms may flush it on link-down.

Evidence: [aging](evidence/cisco-cli/01-mac-aging.png), [move](evidence/cisco-cli/02-mac-move.png), [unknown unicast](evidence/wireshark/02-unknown-unicast.png).

## 2. Two switches and a redundant path

Connect SW1 Gi0/3 to SW2 Gi0/3. Move PC2 and PC3 to SW2 Gi0/0 and Gi0/1. Ping between endpoints and inspect both MAC tables. Each switch can learn multiple remote addresses on its inter-switch port.

Configure classic PVST on both managed switches (`spanning-tree mode pvst`), verify STP is enabled, and set SW2's VLAN 1 priority to 4096. Add a second link Gi0/2 ↔ Gi0/2. Do not add redundant links to the unmanaged built-in GNS3 switch.

```text
show spanning-tree vlan 1
show spanning-tree vlan 1 detail
```

With equal costs and default port priorities, SW1 normally chooses Gi0/2 as root port. On SW2 Gi0/3, set `spanning-tree vlan 1 port-priority 64` in interface configuration mode. With equal costs, expect SW1 Gi0/3 to become root port. Observe roles after convergence. Capture `stp` on both links. A blocked port can still receive BPDUs.

To study failover, run repeated pings between PC1 and PC2, start captures on both links, then shut down the active link on SW1. Observe the alternate path and look for `stp.type == 0x80` and `stp.flags.tc == 1`. Restore the link and verify connectivity. The original captures showed TCN, TCA and TC; an exact outage time was not established.

## 3. Three switches and path selection

Remove the second parallel link before adding SW3. Build the triangle:

```text
SW1 Gi0/3 --- SW2 Gi0/3
SW2 Gi0/2 --- SW3 Gi0/2
SW3 Gi0/3 --- SW1 Gi0/2
```

Keep SW2 priority 4096 and all interface costs at 4 initially. Compare bridge IDs of SW1 and SW3; the lower BID wins the designated election between them when root path costs match. MAC addresses may differ from mine, so initial roles can differ.

On SW3, use interface configuration mode for Gi0/2 and change `spanning-tree vlan 1 cost` to 6, then 10, then 4. After each change, run `show spanning-tree vlan 1` on all three switches. With the stated costs, SW3's root path cost should be 6, 8, then 4. At 10, the indirect path through SW1 wins. When restoring 4 from 10, poll `show spanning-tree interface GigabitEthernet0/2` every few seconds to observe classic listening, learning and forwarding.

Evidence: [initial election](evidence/cisco-cli/05-three-switch-election.png), [indirect path](evidence/cisco-cli/06-indirect-root-path.png), [state transitions](evidence/cisco-cli/07-port-state-transitions.png).

## 4. RSTP negotiation

On all three switches, set `spanning-tree mode rapid-pvst` in global configuration mode. Verify `protocol rstp` using `show spanning-tree vlan 1`.

Capture on SW1–SW2. Shut down Gi0/3 at both ends, allow the remaining topology to settle, then re-enable SW1 followed by SW2. Filter:

```text
stp.flags.proposal == 1 || stp.flags.agreement == 1
```

Compare root ID, advertised cost, sender Ethernet MAC, BPDU bridge and port identifiers, role and flags. A proposal carrying inferior information need not be accepted. The original successful exchange contained a proposal from SW2 followed by an agreement from SW1. Measure the interval between corresponding frames, not the complete failover duration. Timing and exact frame order may differ on repeat runs.

Evidence: [proposal](evidence/wireshark/08-rstp-proposal.png), [agreement](evidence/wireshark/09-rstp-agreement.png).

## 5. Endpoint protection and recovery

Keep PC1 on SW1 Gi0/0. Configure:

```text
configure terminal
interface GigabitEthernet0/0
switchport mode access
spanning-tree portfast
spanning-tree bpduguard enable
end
show spanning-tree interface GigabitEthernet0/0 detail
```

Verify edge mode and BPDU Guard. Disconnect PC1 and connect a spare isolated managed switch port that sends BPDUs (a safer reproduction than adding another redundant path to the triangle). Expect `err-disabled` and BPDU Guard log messages. In my original lab I used a spare SW3 port.

Remove the test connection **before** restoring the protected interface. Reconnect PC1, enter interface configuration mode, run `shutdown` then `no shutdown`, and verify `show interfaces status`. Ping PC2. In the original lab the reply was successful, with a recorded RTT of 11.685 ms. This verifies connectivity restoration, not PortFast timing.

Evidence: [configuration](evidence/cisco-cli/08-edge-and-bpdu-guard.png), [intervention](evidence/cisco-cli/09-bpdu-guard-err-disabled.png), [recovery](evidence/cisco-cli/10-interface-recovery.png), [ping](evidence/cisco-cli/11-connectivity-restored.png).
