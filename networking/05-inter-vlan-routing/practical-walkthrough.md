# Inter-VLAN Routing — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the three methods in sequence in an isolated GNS3 project. Keep the same endpoint addressing throughout. Commands are for Cisco IOSv/IOSvL2 and VPCS; console prefixes are not part of the commands.

## 1. Create the VLANs and endpoints

Create a project named `05-Inter-VLAN-Routing`. Add SW1 and four VPCS nodes. Connect PC1–PC4 to Gi0/0–Gi0/3 respectively.

SW1:

```text
configure terminal
vlan 10
 name IT-Management
exit
vlan 20
 name Employees
exit
interface range GigabitEthernet0/0 - 1
 switchport mode access
 switchport access vlan 10
 no shutdown
exit
interface range GigabitEthernet0/2 - 3
 switchport mode access
 switchport access vlan 20
 no shutdown
end
show vlan brief
```

Configure the four VPCS endpoints individually:

```text
PC1> ip 192.168.10.10/24 192.168.10.1
PC2> ip 192.168.10.20/24 192.168.10.1
PC3> ip 192.168.20.10/24 192.168.20.1
PC4> ip 192.168.20.20/24 192.168.20.1
```

Leave the gateways absent for now. Capture on the PC1 and PC3 links with `arp or icmp`. From PC1:

```text
ping 192.168.10.20 -c 1
ping 192.168.20.10 -c 1
```

The first should succeed without routing. The second should fail because the gateway does not exist. Look for an ARP request targeting 192.168.10.1, rather than PC3. The original capture showed three unanswered gateway ARP requests. See [baseline evidence](evidence/wireshark/01-before-routing.png).

## 2. Configure Legacy Inter-VLAN Routing

Add R1. Connect R1 Gi0/0 to SW1 Gi1/0 and R1 Gi0/1 to SW1 Gi1/1.

SW1:

```text
configure terminal
interface GigabitEthernet1/0
 switchport mode access
 switchport access vlan 10
 no shutdown
exit
interface GigabitEthernet1/1
 switchport mode access
 switchport access vlan 20
 no shutdown
end
show vlan brief
```

R1:

```text
configure terminal
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/1
 ip address 192.168.20.1 255.255.255.0
 no shutdown
end
show ip interface brief
show ip route
```

Check for the two connected /24 routes and the two local /32 routes. Capture on both router links and both endpoint links, then run `ping 192.168.20.10 -c 1` from PC1. Compare the same ICMP request before and after routing: the frame is untagged in all four captures, MAC addresses change at the router, IP addresses remain unchanged and TTL changes from 64 to 63. See [ingress](evidence/wireshark/03-legacy-router-ingress.png) and [egress](evidence/wireshark/04-legacy-router-egress.png).

## 3. Convert to Router-on-a-Stick

Remove the old gateway IP addresses from R1 before creating subinterfaces:

```text
configure terminal
interface GigabitEthernet0/0
 no ip address
exit
interface GigabitEthernet0/1
 no ip address
 shutdown
end
```

Remove the R1 Gi0/1 to SW1 Gi1/1 link in GNS3. Keep Gi0/0 to Gi1/0. Configure SW1:

```text
configure terminal
interface GigabitEthernet1/0
 switchport trunk encapsulation dot1q
 switchport mode trunk
 switchport trunk allowed vlan 10,20
 no shutdown
end
show interfaces trunk
```

If the platform only supports 802.1Q and does not accept the encapsulation selection command, omit that line. Both VLANs should be allowed and forwarding.

R1:

```text
configure terminal
interface GigabitEthernet0/0
 no ip address
 no shutdown
exit
interface GigabitEthernet0/0.10
 encapsulation dot1Q 10
 ip address 192.168.10.1 255.255.255.0
exit
interface GigabitEthernet0/0.20
 encapsulation dot1Q 20
 ip address 192.168.20.1 255.255.255.0
exit
end
show ip interface brief
show ip route
```

The two subinterfaces should be up/up with connected routes. The physical interface needs no gateway IP in this design. If old ARP mappings remain on endpoints, use `clear arp` on VPCS before repeating the test.

## 4. Analyse 802.1Q encapsulation

Capture on PC1–SW1, SW1–R1 and SW1–PC3. From PC1 run `ping 192.168.20.10 -c 1`.

Use `icmp.type == 8` to find the request. On the trunk, use `icmp.type == 8 and vlan.id == 10` and `icmp.type == 8 and vlan.id == 20` to distinguish ingress and egress routing frames. Compare the same packet using IPv4 identification and ICMP identifier/sequence.

Expected progression: untagged access frame → VLAN 10 tagged frame → VLAN 20 tagged frame → untagged access frame. The original screenshots showed 98-byte access frames and a 102-byte VLAN 20 trunk frame, with IP length 84 bytes. VLAN 10 tagging was confirmed in the transcribed packet fields. TTL decreases at R1 only. The two subinterfaces used the same physical MAC in this lab. See [trunk packet](evidence/wireshark/07-roas-vlan20-trunk.png).

## 5. Move the gateways to the Layer 3 switch

Check `ip routing ?` in global configuration mode on SW1. The original IOSvL2 image accepted the command. Disable the external router gateway before assigning the same IPs to SW1:

```text
R1# configure terminal
R1(config)# interface GigabitEthernet0/0
R1(config-if)# shutdown
R1(config-if)# end
```

Keep the router disabled for the remaining experiments. On SW1:

```text
configure terminal
interface vlan 10
 ip address 192.168.10.1 255.255.255.0
 no shutdown
exit
interface vlan 20
 ip address 192.168.20.1 255.255.255.0
 no shutdown
exit
end
show ip interface brief
show ip route
show running-config | include ^ip routing
```

Both SVIs should be up/up. A missing explicit `ip routing` line does not prove routing is disabled; defaults may be omitted. In the original lab, the connected routes were already present and endpoint forwarding worked without an explicit enable command at this stage. Clear outdated endpoint ARP mappings if necessary, capture on both endpoint links and ping PC3 from PC1. If your switch starts with routing disabled, use `ip routing` to enable it before the successful forwarding test.

Compare the ARP replies and TTL on both links. In the original test each SVI had its own MAC, and the echo request changed from TTL 64 to 63 across SW1. See [SVI traffic](evidence/wireshark/09-svi-pc1-traffic.png) and [successful ping](evidence/cisco-cli/07-svi-ping.png).

## 6. Disable routing and test local IP processing

On SW1:

```text
configure terminal
no ip routing
end
show ip route
show ip interface brief
```

On PC1:

```text
ping 192.168.10.20 -c 1
ping 192.168.10.1 -c 1
ping 192.168.20.10 -c 1
ping 192.168.20.1 -c 1
```

The original results were success, success, timeout and success respectively. The remote SVI address is owned by the switch and can be processed locally on this IOS image; that does not prove forwarding to PC3 works. Compare the capture and CLI evidence: [disabled routing](evidence/cisco-cli/08-routing-disabled.png), [ping tests](evidence/cisco-cli/09-routing-disabled-pings.png), [packet capture](evidence/wireshark/11-routing-disabled-traffic.png).

## 7. Restore routing

On SW1:

```text
configure terminal
ip routing
end
show ip route
```

On PC1:

```text
ping 192.168.20.10 -c 3
```

Check that connected and local routes are present again. The original ping returned two successful replies after one initial timeout. See [restored routes](evidence/cisco-cli/10-routing-restored.png) and [restored connectivity](evidence/cisco-cli/11-routing-restored-ping.png). This is the final verified state of the lab. Keep R1 disabled while the switch owns both gateway addresses.
