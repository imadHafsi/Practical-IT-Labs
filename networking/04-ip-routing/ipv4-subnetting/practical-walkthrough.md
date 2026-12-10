# IPv4 Subnetting — Practical Walkthrough

[Main lab](README.md) · [Quick reference](quick-reference.md) · [IP Routing](../README.md)

Use a separate isolated GNS3 project. These steps reproduce the experiments; the main README records the actual observations. Deliberate errors interrupt connectivity. Commands are for IOSv, IOSvL2 and VPCS.

## 1. Build the topology and configure endpoints

Connect R1 Gi0/0 to SW1 Gi1/0, and PC1–PC4 to SW1 Gi0/0–Gi0/3 respectively. Start with the access ports in VLAN 1 and no configured router gateway. Verify the actual port names before applying commands.

```text
PC1> ip 192.168.10.2/26 192.168.10.1
PC2> ip 192.168.10.66/27 192.168.10.65
PC3> ip 192.168.10.98/27 192.168.10.97
PC4> ip 192.168.10.130/28 192.168.10.129
```

Run `show ip` on each PC. Capture on PC1 and PC2 links using `arp || icmp`. From PC1, run `ping 192.168.10.66 -c 1`. Expect ARP for .1 on both links, no reply and a failed ping.

## 2. Separate the VLANs

On SW1:

```text
configure terminal
vlan 10
 name DEVELOPMENT
vlan 20
 name FINANCE
vlan 30
 name IT-SUPPORT
vlan 40
 name HR
interface GigabitEthernet0/0
 switchport mode access
 switchport access vlan 10
interface GigabitEthernet0/1
 switchport mode access
 switchport access vlan 20
interface GigabitEthernet0/2
 switchport mode access
 switchport access vlan 30
interface GigabitEthernet0/3
 switchport mode access
 switchport access vlan 40
end
show vlan brief
```

Repeat the same ping, capturing both links. Expect unchanged ARP target on PC1 but no corresponding broadcast on PC2. The gateway is still unavailable. The original lab verified VLAN membership and ARP generation, not a separate post-change PC2 capture.

## 3. Test overlapping networks

On R1:

```text
configure terminal
interface GigabitEthernet0/0
 no shutdown
 exit
interface GigabitEthernet0/0.10
 encapsulation dot1Q 10
 ip address 192.168.10.1 255.255.255.0
 exit
interface GigabitEthernet0/0.20
 encapsulation dot1Q 20
 ip address 192.168.10.65 255.255.255.224
end
show ip interface brief
show ip route connected
show running-config interface GigabitEthernet0/0.20
```

Expect the second IP assignment to be rejected due to overlap. The subinterface and VLAN encapsulation remain configured. If the parent link is operational, the incorrect /24 and its local /32 appear in the routing table.

## 4. Correct the addressing and inspect routes

```text
configure terminal
interface GigabitEthernet0/0.10
 ip address 192.168.10.1 255.255.255.192
 exit
interface GigabitEthernet0/0.20
 ip address 192.168.10.65 255.255.255.224
 exit
interface GigabitEthernet0/0.30
 encapsulation dot1Q 30
 ip address 192.168.10.97 255.255.255.224
 exit
interface GigabitEthernet0/0.40
 encapsulation dot1Q 40
 ip address 192.168.10.129 255.255.255.240
 exit
end
show ip interface brief
show ip route connected
show ip cef 192.168.10.80
show ip cef 192.168.10.65
show ip cef 192.168.10.200
```

Expect four connected routes and four local routes when the interfaces are operational. The CEF lookups should indicate attached, receive and no route respectively.

## 5. Configure the trunk and test

On SW1:

```text
configure terminal
interface GigabitEthernet1/0
 switchport trunk encapsulation dot1q
 switchport mode trunk
 switchport trunk allowed vlan 10,20,30,40
 no shutdown
end
show interfaces trunk
```

Omit the encapsulation selection command if the switch supports only fixed 802.1Q. Allow STP to converge and confirm the VLANs are forwarding. Capture the trunk and PC1 link, using `arp || icmp`.

```text
PC1> ping 192.168.10.1 -c 1
PC1> ping 192.168.10.66 -c 1
PC1> ping 192.168.10.98 -c 1
PC1> ping 192.168.10.130 -c 1
PC1> ping 192.168.10.200 -c 1
```

Expect the first four to succeed. Without a matching route, the last should fail; in the original experiment IOS returned ICMP Host Unreachable. Inspect the tags, MAC addresses and TTL in the trunk capture. The request to another department appears twice on the trunk, once towards R1 and once back towards SW1 in the destination VLAN.

## 6. Observe an incorrect mask and Proxy ARP

On R1 inspect `show ip interface GigabitEthernet0/0.10`. For this isolated experiment, if Proxy ARP is disabled, explicitly enable it on that subinterface before testing; record the original setting first.

```text
PC1> ip 192.168.10.2/24 192.168.10.1
PC1> clear arp
PC1> ping 192.168.10.1 -c 1
PC1> ping 192.168.10.66 -c 1
```

Expect PC1 to ARP for .66 directly. If Proxy ARP is enabled and eligible, the router replies with its own MAC, allowing the ping to succeed despite the mask mismatch.

On R1:

```text
configure terminal
interface GigabitEthernet0/0.10
 no ip proxy-arp
end
show ip interface GigabitEthernet0/0.10
```

On PC1:

```text
clear arp
ping 192.168.10.66 -c 1
```

Expect unanswered ARP requests for .66 and a failed ping. Clearing the ARP cache prevents a previously learned proxy mapping from hiding the result.

## 7. Recover and close

Keep Proxy ARP disabled while restoring PC1:

```text
ip 192.168.10.2/26 192.168.10.1
clear arp
show ip
ping 192.168.10.66 -c 1
```

Expect successful gateway ARP and a successful ping. Normal routing does not require Proxy ARP in this topology.

For final closure, restore the original Proxy ARP setting (enabled in the original lab) with `ip proxy-arp` under Gi0/0.10. Check `show interfaces trunk` on SW1 and repeat connectivity tests if needed. Save router and switch with `copy running-config startup-config` and each VPCS with `save`. These closure actions are instructions, not confirmed results from the original session.
