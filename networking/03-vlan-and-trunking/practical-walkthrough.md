# VLAN & Trunking — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide groups the experiments into a reproducible sequence. Expected results are distinguished from the original observations in the main lab. Use an isolated GNS3 project; changes to trunking can interrupt connectivity.

## 1. Establish a baseline

Create two Cisco IOSvL2 switches and four VPCS devices. Connect PC1 and PC2 to SW1 Gi0/0 and Gi0/1, PC3 and PC4 to the corresponding ports on SW2, and connect Gi0/3 on both switches. Start the devices. Configure each PC using its respective command:

```text
PC1> ip 192.168.1.10/24
PC2> ip 192.168.1.20/24
PC3> ip 192.168.1.30/24
PC4> ip 192.168.1.40/24
```

The `PCn>` prefixes identify the console, not part of the command. No gateway is needed. On both switches run `show vlan brief` and `show interfaces trunk`. The original lab started with all ports in VLAN 1 and no operational trunks. Wait for forwarding and ping each other endpoint from PC1.

Evidence: [baseline configuration](evidence/cisco-cli/01-default-vlan-and-no-trunk.png), [successful pings](evidence/cisco-cli/02-baseline-connectivity.png).

## 2. Create and assign VLANs

On both switches:

```text
configure terminal
vlan 10
 name IT-MANAGEMENT
exit
vlan 20
 name EMPLOYEES
exit
end
show vlan brief
```

Creating VLANs alone should leave existing connectivity unchanged. Next assign the endpoint ports:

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
interface GigabitEthernet0/3
 switchport mode access
 switchport access vlan 1
end
show vlan brief
```

Start a capture on the inter-switch link. From PC1, run `clear arp` and ping .20, .30 and .40. Expect all three tests to fail: VLAN 20 is a different broadcast domain, and VLAN 10 has no forwarding path between switches. Filter `arp` on the inter-switch link. In the original test, PC1's ARP request did not cross this link.

## 3. Carry one VLAN on an access link

On both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport mode access
 switchport access vlan 20
end
```

After STP settles, clear ARP and ping PC4 from PC2 (`ping 192.168.1.40 -c 1`). Expect success. PC1 to PC3 should fail. Filter `arp or icmp` on the inter-switch link. Expand Ethernet II: the frame should be untagged. The original captured ICMP frames were 98 bytes.

Optionally change the access VLAN to 10 on both ends and repeat the pings. The command replaces VLAN 20; it does not add another access VLAN. Restore the access VLAN to 20 before continuing so that the later DTP test uses the same saved access setting as the original lab.

Evidence: [untagged PC2–PC4 traffic](evidence/wireshark/01-access-link-untagged-vlan20.png).

## 4. Carry both VLANs on a trunk

On both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk encapsulation dot1q
 switchport mode trunk
end
show interfaces trunk
```

On an 802.1Q-only platform, omit the encapsulation selection command if unsupported. Verify native VLAN 1 and VLANs 10 and 20 in the forwarding list. Clear ARP and ping PC3 from PC1 and PC4 from PC2. Expect success for each same-VLAN pair, and failure between different VLANs.

Capture on the inter-switch link using `vlan.id == 10 && icmp` and `vlan.id == 20 && icmp`. Expand Ethernet II and 802.1Q. Compare TPID, PCP, DEI, VID, IPv4 length and TTL with the preceding untagged capture. The original captures showed 102 bytes, TPID 0x8100, PCP 0, DEI 0, VID 10 or 20, and IPv4 length 84 bytes.

Evidence: [trunk status](evidence/cisco-cli/03-trunk-operational.png), [VLAN 10](evidence/wireshark/02-trunk-tagged-vlan10.png), [VLAN 20](evidence/wireshark/03-trunk-tagged-vlan20.png).

## 5. Native VLAN and deliberate mismatch

Set SW1 Gi0/3 native VLAN to 10 and SW2 Gi0/3 native VLAN to 20 using `switchport trunk native vlan 10` or `20` in interface configuration mode. Leave STP enabled. Observe console messages, then run on both:

```text
show spanning-tree inconsistentports
show interfaces trunk
```

The original lab showed CDP native mismatch warnings, two inconsistent VLAN segments on each switch, and only VLAN 1 remaining in the forwarding list. Do not disable STP to force traffic through the inconsistent link.

Correct SW2 only:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk native vlan 10
end
```

Wait for STP convergence and repeat both show commands. Expect zero inconsistencies and VLANs 1,10,20 forwarding. No interface reset should be necessary. Ping the same-VLAN pairs and capture `icmp`. Expand the Ethernet headers to verify the presence or absence of the tag: with ordinary native VLAN behaviour, VLAN 10 is untagged and VLAN 20 tagged. The original packet-list evidence showed 98 and 102 bytes respectively; the native-tagging global setting was not collected.

Evidence: [mismatch](evidence/cisco-cli/04-native-vlan-mismatch.png), [recovery](evidence/cisco-cli/05-native-vlan-recovery.png), [frame lengths](evidence/wireshark/04-native-vlan-frame-lengths.png).

## 6. Restrict and restore the allowed list

On both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk allowed vlan 10
end
show interfaces trunk
show vlan brief
show interfaces GigabitEthernet0/3 switchport
```

Expect VLAN 20 to remain active locally with Gi0/1 assigned, but only VLAN 10 to forward across the trunk. Test PC1 to PC3 and PC2 to PC4 after clearing ARP. Expected results: success and failure respectively. The original CLI evidence confirms the forwarding restriction; no separate ping result was retained at this stage.

Restore on both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport trunk allowed vlan add 20
end
show interfaces trunk
```

Expect allowed VLANs 10,20. Verify both same-VLAN pairs again. Do not use `switchport trunk allowed vlan 20` to add VLAN 20; that replaces the list.

Evidence: [restricted list and retained membership](evidence/cisco-cli/06-allowed-vlan-10.png), [stored access and trunk settings](evidence/cisco-cli/07-switchport-details.png).

## 7. Negotiate a trunk using DTP

Keep access VLAN 20, native VLAN 10 and allowed VLANs 10,20 stored on both inter-switch interfaces. Ensure DTP is enabled (`no switchport nonegotiate` if previously disabled and supported). Configure both Gi0/3 interfaces:

```text
configure terminal
interface GigabitEthernet0/3
 switchport mode dynamic auto
end
show interfaces GigabitEthernet0/3 switchport
show interfaces trunk
```

Expect administrative mode dynamic auto and operational static access. The saved access VLAN 20 applies. The trunk list should be empty. Capture `dtp` to observe negotiation traffic. Change only SW1 to `switchport mode dynamic desirable` in interface configuration mode, leaving SW2 auto. Recheck both ports after negotiation. Expect both operational modes to become trunk and encapsulation dot1q.

Evidence: [auto + auto](evidence/cisco-cli/08-dtp-auto-auto.png), [desirable + auto](evidence/cisco-cli/09-dtp-desirable-auto.png).

## 8. Disable negotiation and verify final state

On both switches:

```text
configure terminal
interface GigabitEthernet0/3
 switchport mode trunk
 switchport nonegotiate
end
show interfaces GigabitEthernet0/3 switchport
show interfaces trunk
```

Expect administrative and operational trunk, negotiation off, native VLAN 10 and allowed VLANs 10,20. Start a fresh capture on the inter-switch link and filter `dtp`; observe long enough to cover the previous advertisement interval. Verify no DTP messages appear during that interval. The original test reported DTP messages stopped, but no dedicated screenshot was retained.

Clear ARP and run:

| Source | Command | Expected result |
|---|---|---|
| PC1 | `ping 192.168.1.30 -c 1` | Success |
| PC2 | `ping 192.168.1.40 -c 1` | Success |
| PC1 | `ping 192.168.1.20 -c 1` | Failure |
| PC1 | `ping 192.168.1.40 -c 1` | Failure |

Same-VLAN connectivity was reported successful after disabling DTP. The final cross-VLAN failures are directly documented in the [isolation screenshot](evidence/cisco-cli/10-final-isolation.png). Save the lab configuration if you intend to reuse it.
