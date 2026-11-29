# Ethernet Switching — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. What a switch does with a frame

Learn the **source MAC** on the incoming port and VLAN; use the **destination MAC** to decide where to send it. Learning is conditional on the port state and frame eligibility.

| Concept | Rule |
|---|---|
| Learning | New source → create dynamic entry |
| Refreshing | Existing source on same port → refresh lifetime |
| Aging | Remove inactive dynamic entries |
| Move | Same source on another port → update mapping |
| Flapping | Repeated moves → investigate loops or duplicate MACs |
| Known unicast | Forward to learned eligible destination port |
| Unknown unicast | Flood eligible ports in VLAN except ingress |
| Broadcast | Flood eligible ports in VLAN except ingress |
| Filtering | Known destination on ingress → do not forward back |
| Multicast | Group and protocol dependent; reserved control traffic may be processed locally |

ARP cache = IP-to-MAC mapping at the endpoint. Switch MAC table = MAC-to-port mapping within a VLAN. A link can be up while the destination entry is missing or stale.

## 2. STP decision order

- **Root bridge:** lowest bridge priority (including system ID extension), then lowest bridge MAC.
- **Root port:** best root ID, cumulative root path cost, sender BID, sender port ID, local port ID.
- **Designated port:** best advertised root ID, cost, BID, port ID on the segment.
- **Alternate:** redundant path to root; normally discarding/blocking.
- **Backup:** redundant designated connection from the same bridge to the same shared segment.

| Classic state | Learn MAC | Forward data |
|---|---|---|
| Blocking / Listening | No | No |
| Learning | Yes | No |
| Forwarding | Yes | Yes |

RSTP combines disabled, blocking and listening into discarding. An enabled discarding port can still process BPDUs. Role and state are different; a root port can be listening. Root and designated ports in forwarding carry user traffic in both directions.

| Timer / setting | Value observed in lab |
|---|---:|
| Bridge priority | 32768 (4096 on chosen root) |
| Port priority | 128 (64 on selected port) |
| Gigabit port cost, short method | 4 |
| Hello | 2 s |
| Max Age | 20 s |
| Forward Delay | 15 s |
| Normal MAC aging | 300 s |

## 3. STP versus RSTP

| Classic STP | RSTP |
|---|---|
| Version 0, configuration type 0x00 | Version 2, type 0x02 |
| Timer-based transitions | Rapid transitions via synchronization and proposal/agreement where suitable |
| TCN → acknowledgement → root TC announcement | TC flag propagated in RSTP BPDUs |
| Accelerated aging (15 s observed) | Flush affected dynamic entries (theory in this lab) |

Captured RSTP flags: `0x0E` = designated proposal, `0x79` = root agreement + TC + learning + forwarding, `0x3C` = designated learning + forwarding. Inspect Ethernet source separately from the BPDU priority information during negotiation.

## 4. Troubleshooting checklist

| Symptom | First check |
|---|---|
| No link | `show interfaces status` |
| Link up, no MAC | `show mac address-table dynamic`; verify source traffic |
| Wrong learned port | Compare current topology with MAC table and capture |
| Redundant path blocked | `show spanning-tree vlan 1`; may be expected |
| Unexpected root | Compare BID values and priorities |
| Unexpected root port | Compare cumulative costs and sender port IDs |
| Endpoint err-disabled | Check logs and BPDU Guard; remove cause before reset |

PortFast enables rapid endpoint access; it does not disable STP. BPDU Guard shuts down a protected port when it receives a BPDU. After removing the cause, `shutdown` followed by `no shutdown` can restore the interface. Verify both link status and endpoint communication.

## 5. Evidence at a glance

- [MAC aging](evidence/cisco-cli/01-mac-aging.png) and [MAC move](evidence/cisco-cli/02-mac-move.png)
- [Three-switch election](evidence/cisco-cli/05-three-switch-election.png) and [indirect root path](evidence/cisco-cli/06-indirect-root-path.png)
- [Listening → Learning → Forwarding](evidence/cisco-cli/07-port-state-transitions.png)
- [RSTP proposal](evidence/wireshark/08-rstp-proposal.png) and [agreement](evidence/wireshark/09-rstp-agreement.png)
- [BPDU Guard intervention](evidence/cisco-cli/09-bpdu-guard-err-disabled.png) and [successful recovery ping](evidence/cisco-cli/11-connectivity-restored.png)

The captured negotiation intervals are not end-to-end recovery times. MAC flushing, Root Guard, uncontrolled loops and precise convergence benchmarking were not experimentally verified.
