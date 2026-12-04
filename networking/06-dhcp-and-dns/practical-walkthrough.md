# DHCP & DNS — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the experiments in sequence in an isolated GNS3 project. Commands are for Cisco IOSv and VPCS; console prefixes are not part of the commands. The main lab contains the original observations and detailed packet comparisons.

## 1. Create the local network and test DHCP without a pool

Add R1, SW1, PC1 and PC2. Connect PC1 to SW1 Gi0/0, PC2 to Gi0/1 and R1 Gi0/0 to SW1 Gi1/0. Keep the three switch ports in the same access VLAN. Start captures on all three links with `udp.port == 67 or udp.port == 68`.

Configure R1:

```text
configure terminal
hostname R1
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
end
```

On PC1 run `ip dhcp`. Expect Discover retries and no Offer. Compare the transaction ID on all three links. See [baseline capture](evidence/wireshark/01a-discover-pc1.png).

## 2. Configure the DHCP pool

```text
configure terminal
service dhcp
ip dhcp excluded-address 192.168.10.1 192.168.10.99
ip dhcp pool EMPLOYEES
 network 192.168.10.0 255.255.255.0
 default-router 192.168.10.1
 lease 1
exit
end
```

```text
show running-config | section ip dhcp
show ip dhcp pool
show ip dhcp binding
show ip dhcp server statistics
```

Check that the pool has no leases before the client request. The excluded range reserves .1–.99 from dynamic allocation. Leave DNS unconfigured for now.

## 3. Capture DORA and verify the binding

On PC1:

```text
ip dhcp
show ip
ping 192.168.10.1 -c 3
```

```text
show ip dhcp binding
show ip dhcp pool
show ip dhcp server statistics
show ip dhcp conflict
```

Expect the first available address .100/24, gateway .1 and a one-day lease. Compare Ethernet, IPv4, UDP, transaction ID, client identifier and options for each DORA message. Check the PC2 capture for broadcast versus unicast delivery. See [DORA](evidence/wireshark/02-dora-overview.png) and [binding](evidence/cisco-cli/04-binding-and-conflicts.png).

## 4. Reacquire and release the lease

On PC1:

```text
show ip
ip dhcp -r
show ip
```

Compare the lease countdown and `show ip dhcp binding` on R1. Observe the full DORA exchange in this VPCS version. Then release:

```text
ip dhcp -x
show ip
```

Check the Release packet and confirm the binding disappears on R1. On PC2 run `ip dhcp` and `show ip`. In the original lab PC2 received .101, not the released .100. See [release](evidence/wireshark/08-release.png) and [new binding](evidence/cisco-cli/08-pc2-reallocation.png).

## 5. Introduce a remote network and DHCP relay

Move PC1 to R2 Gi0/1. Connect R2 Gi0/0 to SW1 Gi1/1. Keep R1 and PC2 connected to SW1.

```text
! R2
configure terminal
hostname R2
interface GigabitEthernet0/0
 ip address 192.168.10.2 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/1
 ip address 192.168.20.1 255.255.255.0
 no shutdown
end
```

```text
! R1
configure terminal
ip dhcp excluded-address 192.168.20.1 192.168.20.99
ip dhcp pool REMOTE-EMPLOYEES
 network 192.168.20.0 255.255.255.0
 default-router 192.168.20.1
 lease 1
exit
ip route 192.168.20.0 255.255.255.0 192.168.10.2
end
```

Check `show ip interface brief` and `show ip route` on both routers. Capture on PC1–R2 and R2–SW1, then request DHCP on PC1. Expect Discover only on the client link before enabling relay.

```text
! R2
configure terminal
interface GigabitEthernet0/1
 ip helper-address 192.168.10.1
end
```

Repeat `ip dhcp` and `show ip` on PC1. Verify the remote binding on R1. Compare Discover and Offer on both links, especially `giaddr`, `hops`, `chaddr`, UDP ports and Option 54. See [original Discover](evidence/wireshark/11-original-discover.png) and [relayed Discover](evidence/wireshark/12-relayed-discover.png).

## 6. Verify routing and observe ICMP Redirect

On PC1:

```text
ping 192.168.20.1 -c 3
ping 192.168.10.1 -c 3
ping 192.168.10.101 -c 3
```

On PC2:

```text
ping 192.168.20.100 -c 3
```

Expect connectivity in both directions. Capture on PC2 and filter `icmp.type == 5` to inspect the redirect if generated. Compare reply TTLs and the forward/return paths. See [redirect](evidence/wireshark/15-icmp-redirect.png).

## 7. Configure DNS and compare name and IP connectivity

Before enabling DNS, run on PC1:

```text
ping pc2.lab.test -c 1
ping 192.168.10.101 -c 1
```

Expect name resolution to fail while IP connectivity succeeds. Configure R1:

```text
! R1
configure terminal
ip dns server
ip host r1.lab.test 192.168.10.1
ip host r2.lab.test 192.168.20.1
ip host pc1.lab.test 192.168.20.100
ip host pc2.lab.test 192.168.10.101
end
show hosts
show running-config | include ^ip dns|^ip host
```

On PC1:

```text
ip dns 192.168.10.1
show ip
ping pc2.lab.test -c 1
```

Capture with `dns or arp or icmp`. Compare query and response transaction IDs, UDP ports, flags, record type, answer address and DNS TTL. Observe the ICMP request after resolution. See [DNS exchange](evidence/wireshark/19-dns-icmp-sequence.png).

## 8. Distribute DNS settings through DHCP

```text
! R1
configure terminal
ip dhcp pool EMPLOYEES
 dns-server 192.168.10.1
exit
ip dhcp pool REMOTE-EMPLOYEES
 dns-server 192.168.10.1
exit
end
show running-config | section ip dhcp
```

Capture on PC2 with `dhcp or dns or arp or icmp`. On PC2:

```text
show ip
ip dhcp -r
show ip
ping pc1.lab.test -c 1
```

Verify Option 6 in the ACK and the client DNS setting. Then test the remote client. To isolate automatic configuration, clear the manually assigned DNS setting on PC1 (`ip dns 0.0.0.0`, if supported), and check `show ip` before reacquiring:

```text
ip dhcp -r
show ip
ping pc2.lab.test -c 1
```

On R1:

```text
show ip dhcp binding
show running-config | section ip dhcp
```

Confirm both clients have DNS 192.168.10.1 and can ping each other by name. Inspect Option 6 and `giaddr` in the remote ACK. See [local ACK](evidence/wireshark/21-local-ack-option6.png) and [remote ACK](evidence/wireshark/24-remote-ack-option6.png). If a client receives a different IP, update the corresponding static `ip host` entry before testing its hostname.
