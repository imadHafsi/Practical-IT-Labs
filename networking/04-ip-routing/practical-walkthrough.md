# IP Routing — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the core experiments in sequence. Expected results are distinguished from the original observations in the main lab. Use an isolated GNS3 project: deliberate link shutdowns, missing routes and routing loops interrupt connectivity. Commands are for Cisco IOSv and VPCS; console prefixes are not part of commands.

For the separate address-planning topology, see the [IPv4 subnetting practical walkthrough](ipv4-subnetting/practical-walkthrough.md). It covers VLSM, overlap detection and incorrect endpoint masks. Do not apply those addresses to the topology below.

## 1. Route between directly connected networks

Connect PC1 to R1 Gi0/0 and PC2 to R1 Gi0/1. Configure the PCs:

```text
PC1> ip 192.168.10.10/24 192.168.10.1
PC2> ip 192.168.20.10/24 192.168.20.1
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
show ip arp
```

Verify the connected /24 routes and local /32 routes. Capture on both LAN links with `arp or icmp`, then ping 192.168.20.10 from PC1. Compare the same echo request across the router: MAC addresses change, IP addresses remain, TTL decreases by one. Observe ARP for the gateway and outgoing destination.

## 2. Introduce a remote network

Move PC2 to R2 Gi0/0. Connect R1 Gi0/3 to R2 Gi0/3. Update PC2 to `ip 192.168.20.20/24 192.168.20.1`.

R1:

```text
configure terminal
interface GigabitEthernet0/1
 shutdown
 no ip address
exit
interface GigabitEthernet0/3
 ip address 10.0.12.1 255.255.255.252
 no shutdown
end
```

R2:

```text
configure terminal
interface GigabitEthernet0/0
 ip address 192.168.20.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/3
 ip address 10.0.12.2 255.255.255.252
 no shutdown
end
```

Check `show ip interface brief` and `show ip route` on both routers. From PC1, `ping 192.168.20.20 -c 1` should fail without a route. Capture the host-unreachable response on the PC1 link.

On R1 add `ip route 192.168.20.0 255.255.255.0 10.0.12.2` in global configuration mode. Repeat the test, capturing on the transit and PC2 links. Expect the request to reach PC2 but no successful return because R2 lacks a route to PC1. Add on R2:

```text
configure terminal
ip route 192.168.10.0 255.255.255.0 10.0.12.1
end
```

Repeat the ping and verify both directions. Check TTL across the two routers.

## 3. Compare static route forms and proxy ARP

Ensure proxy ARP is enabled on R2 Gi0/3 for the first part (`ip proxy-arp` in interface configuration mode). On R1 replace the route:

```text
configure terminal
no ip route 192.168.20.0 255.255.255.0 10.0.12.2
ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3
end
show ip route
```

Capture `arp or icmp` on Gi0/3. Ping PC2 and inspect `show ip arp`. Expect R2 to answer on behalf of the remote IP if proxy ARP is enabled and eligible. The remote PC's IP may map to the R2 transit MAC.

Disable proxy ARP on R2 Gi0/3 (`no ip proxy-arp`). Ensure the old proxy mapping is no longer usable on R1 before testing. In the original lab, ARP clearing commands refreshed entries; the reliable disruptive reset was `shutdown` followed by `no shutdown` on R1 Gi0/3. Use this only in the isolated lab, then verify the link and route have returned and the dynamic remote mapping is absent. Ping again and inspect ARP. Expect an unresolved remote destination and failed forwarding.

R1:

```text
configure terminal
no ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3
ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3 10.0.12.2
end
show ip route
show ip arp
```

Ping PC2 again. Verify success and next-hop resolution, without re-enabling proxy ARP on R2. Evidence: [incomplete ARP](evidence/cisco-cli/03-proxy-arp-disabled-incomplete.png), [successful ping](evidence/cisco-cli/05-fully-specified-ping.png).

## 4. Use a default route

R1:

```text
configure terminal
no ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3 10.0.12.2
ip route 0.0.0.0 0.0.0.0 10.0.12.2
end
show ip route
```

From PC1, ping 192.168.20.20 and 8.8.8.8 once each. The first should succeed; the second should reach R2 but fail because R2 has no matching route. Capture `icmp` on Gi0/3 and inspect the source of the error. This is an isolated routing test, not internet access.

## 5. Configure a redundant link and floating static routes

Connect R1 Gi0/2 to R2 Gi0/2. Configure `ip address 10.0.13.1 255.255.255.252` on R1 and `ip address 10.0.13.2 255.255.255.252` on R2 in the corresponding interface mode, with `no shutdown`. Verify both interfaces and ping 10.0.13.2 from R1.

R1:

```text
configure terminal
no ip route 0.0.0.0 0.0.0.0 10.0.12.2
ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3 10.0.12.2 1
ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/2 10.0.13.2 10
end
```

R2:

```text
configure terminal
no ip route 192.168.10.0 255.255.255.0 10.0.12.1
ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/3 10.0.12.1 1
ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/2 10.0.13.1 10
end
```

On both routers run `show running-config | include ^ip route` and `show ip route`. Use `show ip cef 192.168.20.20` on R1 and `show ip cef 192.168.10.10` on R2. Both configured routes should be present, but only the AD 1 route installed. Capture `icmp` on both transit links and ping PC2 three times from PC1. Expect six endpoint ICMP packets on the primary link and none on the backup.

## 6. Simulate a one-sided failure and track reachability

Shut down R1 Gi0/3 only. Run `show ip interface brief` and `show ip route` on both routers. The original emulator kept R2 Gi0/3 up/up, so only R1 switched to its backup route. If your platform detects the remote link failure automatically, the observed one-sided failure may not reproduce; do not treat that difference as an error.

Capture `arp or icmp` on both links and run `ping 192.168.20.20 -c 3`. In the original test the requests crossed Gi0/2, replies crossed Gi0/3, and PC1 timed out.

With R1 Gi0/3 still disabled, configure on R2:

```text
configure terminal
ip sla 1
 icmp-echo 10.0.12.1 source-interface GigabitEthernet0/3
 frequency 5
exit
ip sla schedule 1 life forever start-time now
end
show ip sla configuration 1
show ip sla statistics 1
```

Verify the operation configuration and statistics. Probe failures should be visible while the monitored interface is unavailable.

```text
configure terminal
track 1 ip sla 1 reachability
end
show track 1
```

When Track 1 is Down, link the primary route to it:

```text
configure terminal
no ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/3 10.0.12.1
ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/3 10.0.12.1 track 1
end
show track 1
show ip route 192.168.10.0
show ip cef 192.168.10.10
```

Expect AD 10 via Gi0/2. Ping again: the original result was 3/3. Re-enable R1 Gi0/3 using `no shutdown`. Check R2 SLA statistics, Track 1, route and CEF again after a successful probe. Expect Track Up and AD 1 via Gi0/3. Verify endpoint traffic on the primary link. Evidence: [failover](evidence/cisco-cli/09-tracked-failover.png), [failback](evidence/cisco-cli/10-tracked-failback.png).

## 7. Install equal-cost paths

With both links operational and Track 1 Up, replace the AD 10 routes on R1 and R2 respectively:

```text
! R1 (global configuration mode)
no ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/2 10.0.13.2 10
ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/2 10.0.13.2
! R2 (global configuration mode)
no ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/2 10.0.13.1 10
ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/2 10.0.13.1
```

Check both routing tables and CEF entries. Capture ICMP on both links and ping PC2 from PC1. A fixed address pair may use one link consistently; the reverse direction can use another. Verify the selected paths:

```text
R1# show ip cef exact-route 192.168.10.10 192.168.20.20
R2# show ip cef exact-route 192.168.20.20 192.168.10.10
R1# show ip cef exact-route 192.168.10.11 192.168.20.20
```

The last lookup requires no change to PC1's address. The original selected interfaces were Gi0/3, Gi0/2 and Gi0/3 respectively. Results may differ on other platforms or hash configurations.

## 8. Observe a routing loop and TTL expiration

In the isolated lab only, configure on R1 `ip route 172.16.100.0 255.255.255.0 10.0.12.2` and on R2 `ip route 172.16.100.0 255.255.255.0 10.0.12.1`. Capture on the primary link with `icmp and ip.addr == 192.168.10.10`. From PC1 send a single `ping 172.16.100.10 -c 1`.

Observe repeated echo requests with decreasing TTL and the ICMP Time Exceeded error. Remove both routes using the exact corresponding `no ip route` commands. Verify absence in `show ip route` and the running configuration. Evidence: [loop](evidence/wireshark/09-routing-loop-ttl.png), [expiration](evidence/wireshark/10-icmp-time-exceeded.png).

## 9. Replace static routing with OSPF

Remove the remaining static routes and tracking configuration to isolate OSPF. R1:

```text
configure terminal
no ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/3 10.0.12.2
no ip route 192.168.20.0 255.255.255.0 GigabitEthernet0/2 10.0.13.2
end
```

R2:

```text
configure terminal
no ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/3 10.0.12.1 track 1
no ip route 192.168.10.0 255.255.255.0 GigabitEthernet0/2 10.0.13.1
no track 1
no ip sla schedule 1
no ip sla 1
end
```

Verify `show ip route` contains only C and L entries and `show running-config | include ^ip route` is empty. Enable OSPF on both routers:

R1:

```text
configure terminal
router ospf 1
 router-id 1.1.1.1
 network 192.168.10.0 0.0.0.255 area 0
 network 10.0.12.0 0.0.0.3 area 0
 network 10.0.13.0 0.0.0.3 area 0
 passive-interface GigabitEthernet0/0
end
```

R2:

```text
configure terminal
router ospf 1
 router-id 2.2.2.2
 network 192.168.20.0 0.0.0.255 area 0
 network 10.0.12.0 0.0.0.3 area 0
 network 10.0.13.0 0.0.0.3 area 0
 passive-interface GigabitEthernet0/0
end
```

The network statements match local interfaces using wildcard masks. Allow initial election and adjacency formation. Run `show ip ospf neighbor`, `show ip ospf interface brief` and `show ip route ospf` on both routers. Expect two FULL adjacencies to the same neighbour and two equal-cost next hops for the remote LAN. The exact DR/BDR roles depend on election timing. The original routes were `[110/2]`.

## 10. Change OSPF cost and verify final connectivity

Confirm all interface costs are 1 using `show ip ospf interface brief`. On R1 only:

```text
configure terminal
interface GigabitEthernet0/2
 ip ospf cost 50
end
show ip ospf interface brief
show ip route ospf
```

Run `show ip route ospf` on R2 as well. Expect R1 to retain only Gi0/3 with metric 2 (alternative calculated cost 51), while R2 retains both paths with metric 2. From PC1 run `ping 192.168.20.20 -c 3`. The original final test succeeded 3/3.

Evidence: [R1 selection](evidence/cisco-cli/18-ospf-r1-cost-selection.png), [R2 selection](evidence/cisco-cli/19-ospf-r2-cost-selection.png), [final connectivity](evidence/cisco-cli/20-final-ospf-ping.png).

This is the final verified state of the lab. Save the router configurations if you want to reuse this topology; saving was not separately verified in the original experiment. To restore default automatic cost later, use `no ip ospf cost` on R1 Gi0/2; that restoration was not part of the original final test.
