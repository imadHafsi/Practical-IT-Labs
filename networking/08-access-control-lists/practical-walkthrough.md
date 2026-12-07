# Access Control Lists (ACLs) — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the experiments in an isolated GNS3 project. Commands are for Cisco IOSv, VPCS and Python Linux containers. Refer to the main lab for actual results and packet captures. The fault simulations are for the lab only, not a live network.

## 1. Build the topology and verify connectivity

Add R1, SW1, SW2, SW3, PC1, PC2, PC3 and SERVER1. Connect the router interfaces Gi0/0, Gi0/1 and Gi0/2 to Gi0/0 on SW1, SW2 and SW3 respectively. Connect PC1 to SW1, PC2 to SW2 and PC3 and SERVER1 to SW3 using available access ports. Keep the ports within the default VLAN on each separate switch. Use the `python:3.12-alpine` Docker template with one adapter and a shell console for SERVER1.

On R1:

```text
configure terminal
hostname R1
interface GigabitEthernet0/0
 description Employees Network
 ip address 192.168.10.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/1
 description IT Support Network
 ip address 192.168.20.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/2
 description Servers Network
 ip address 192.168.30.1 255.255.255.0
 no shutdown
end
show ip interface brief
show ip route
```

On PC1, PC2 and PC3 respectively:

```text
ip 192.168.10.10/24 192.168.10.1
```
```text
ip 192.168.20.10/24 192.168.20.1
```
```text
ip 192.168.30.20/24 192.168.30.1
```

On SERVER1:

```sh
ip addr add 192.168.30.10/24 dev eth0
ip link set eth0 up
ip route add default via 192.168.30.1
```

These Linux commands assume a fresh container without a conflicting address or default route. On PC1:

```text
ping 192.168.10.1 -c 1
ping 192.168.20.10 -c 1
ping 192.168.30.10 -c 1
ping 192.168.30.20 -c 1
```

Expect all four tests to succeed before proceeding. Check the [baseline evidence](evidence/cisco-cli/03-baseline-pc1.png).

## 2. Configure a standard ACL for one host

On R1:

```text
configure terminal
access-list 10 deny host 192.168.10.10
access-list 10 permit any
interface GigabitEthernet0/2
 ip access-group 10 out
end
```

Start Wireshark on the three router links and use the display filter `icmp`. Repeat the four PC1 pings above. On PC2 ping SERVER1 (`ping 192.168.30.10 -c 1`); on PC3 ping PC1 (`ping 192.168.10.10 -c 1`). Expect PC1 to reach its gateway and PC2 but not SERVER1 or PC3; PC2 should reach SERVER1. PC3's request should reach PC1, but its reply should be blocked outbound on Gi0/2.

Add PC4 to SW1:

```text
ip 192.168.10.20/24 192.168.10.1
ping 192.168.30.10 -c 1
ping 192.168.30.20 -c 1
```

Both should succeed because only PC1 is denied. On R1:

```text
show access-lists
show ip interface GigabitEthernet0/2
show ip route
```

Compare rule counters, attachment and routing. Counters are cumulative; compare before/after differences rather than assuming they start at zero. Inspect [Employees](evidence/wireshark/02-standard-employees.png) and [Servers](evidence/wireshark/03-standard-servers.png) captures to locate the dropped packet.

## 3. Extend the restriction to the subnet

On R1:

```text
configure terminal
ip access-list standard 10
 no 10
 10 deny 192.168.10.0 0.0.0.255
end
show access-lists
```

The ACL remains attached to Gi0/2 outbound. On PC1 ping SERVER1 and PC2. On PC4 ping PC3, PC1 and PC2. On PC2 ping SERVER1. Expect employee traffic towards the Servers network to be denied, local traffic and traffic to IT Support to remain permitted, and PC2 to reach SERVER1. Compare [PC4 results](evidence/cisco-cli/11-subnet-pc4.png).

## 4. Prepare the HTTP service and establish a new baseline

Detach the standard ACL but retain its definition:

```text
configure terminal
interface GigabitEthernet0/2
 no ip access-group 10 out
end
```

Add CLIENT1 to SW1 and CLIENT2 to SW2 using the Python Docker template. On CLIENT1:

```sh
ip addr add 192.168.10.30/24 dev eth0
ip link set eth0 up
ip route add default via 192.168.10.1
```

On CLIENT2:

```sh
ip addr add 192.168.20.30/24 dev eth0
ip link set eth0 up
ip route add default via 192.168.20.1
```

On SERVER1:

```sh
mkdir -p /tmp/www
cat > /tmp/www/index.html <<'HTML'
<html>
<head>
    <title>Lab 08 - Access Control Lists</title>
</head>
<body>
    <h1>LionraForge Internal Web Server</h1>
    <p>SERVER1 - 192.168.30.10</p>
    <p>Extended ACL Lab</p>
</body>
</html>
HTML
python3 -u -m http.server 80 --bind 0.0.0.0 --directory /tmp/www
```

Keep the server running. On both clients:

```sh
ping -c 1 -W 2 192.168.30.10
python3 -c "import urllib.request; print(urllib.request.urlopen('http://192.168.30.10', timeout=5).read().decode())"
```

Both services should work before applying the extended ACL. Container IP settings and temporary files may need to be recreated after a restart.

## 5. Configure an extended ACL and verify protocol filtering

On R1:

```text
configure terminal
access-list 100 permit tcp 192.168.10.0 0.0.0.255 host 192.168.30.10 eq 80
access-list 100 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
access-list 100 permit ip any any
interface GigabitEthernet0/0
 ip access-group 100 in
end
show access-lists 100
show ip interface GigabitEthernet0/0
```

Start captures on the three router links with `icmp or tcp.port == 80`. Repeat the ping and HTTP commands from Section 4 on both clients. Expect CLIENT1's ping to fail while HTTP succeeds; both tests on CLIENT2 should succeed.

On PC1:

```text
ping 192.168.30.20 -c 1
ping 192.168.20.10 -c 1
ping 192.168.10.30 -c 1
ping 192.168.30.10 -c 1
```

The first three should succeed; the final ping should be denied. Inspect `show access-lists 100`. Compare [Employees](evidence/wireshark/04-extended-employees.png) and [Servers](evidence/wireshark/06-extended-servers.png) captures. Verify that ICMP to SERVER1 does not cross the router while TCP/80 completes the handshake and HTTP exchange. Count only packets crossing Gi0/0 inbound when interpreting the ACL counters.

## 6. Reproduce incorrect rule order

On R1:

```text
configure terminal
ip access-list extended 100
 no 20
 5 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
end
show access-lists 100
```

Repeat the HTTP command on CLIENT1 and CLIENT2. CLIENT1 should fail while CLIENT2 should succeed. Inspect the counters; the broad deny is now encountered before the HTTP permit. See [incorrect order](evidence/cisco-cli/23-wrong-order-counters.png).

Restore the original order:

```text
configure terminal
ip access-list extended 100
 no 5
 20 deny ip 192.168.10.0 0.0.0.255 host 192.168.30.10
end
show access-lists 100
```

Repeat CLIENT1's HTTP test to verify recovery before continuing.

## 7. Reproduce implicit deny

On R1:

```text
configure terminal
ip access-list extended 100
 no 30
end
show access-lists 100
```

Repeat HTTP on both clients. On PC1:

```text
ping 192.168.30.10 -c 1
ping 192.168.30.20 -c 1
ping 192.168.10.20 -c 1
ping 192.168.20.10 -c 1
```

Expect both HTTP requests and the local PC1–PC4 ping to succeed. The ping to SERVER1 is explicitly denied; the pings to PC3 and PC2 are implicitly denied. Compare the [PC1 results](evidence/cisco-cli/26-implicit-pc1.png).

## 8. Restore the original policy and verify recovery

```text
configure terminal
ip access-list extended 100
 30 permit ip any any
end
show access-lists 100
```

On PC1 repeat the pings to PC3, PC2 and SERVER1. Repeat the HTTP command on CLIENT1. The first two pings and HTTP should succeed, while ICMP to SERVER1 should remain denied. Check the [final ACL](evidence/cisco-cli/28-final-acl.png). These are the final acceptance tests; the original lab's recovery was confirmed without separate final client-output screenshots.
