# NAT & PAT — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the experiments in sequence in an isolated GNS3 project. Commands are for Cisco IOSv, VPCS and Python Linux containers. The main lab contains the original observations and packet comparisons. The Python examples below are reproducible equivalents of the lab services, not archived copies of the original scripts. Use the addressing table in the main lab. Do not connect this documentation-address topology to a production network.

## 1. Build the topology and verify routing without NAT

Add R1, R2, SW1, PC1, PC2 and PC3. Connect PC1 and PC2 to SW1 Gi0/0 and Gi0/1; connect SW1 Gi1/0 to R1 Gi0/0. Connect R1 Gi0/1 to R2 Gi0/0 and R2 Gi0/1 directly to PC3. Keep the switch ports in the same access VLAN.

On R1:

```text
configure terminal
hostname R1
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/1
 ip address 198.51.100.2 255.255.255.0
 no shutdown
exit
ip route 0.0.0.0 0.0.0.0 198.51.100.1
end
```

On R2:

```text
configure terminal
hostname R2
interface GigabitEthernet0/0
 ip address 198.51.100.1 255.255.255.0
 no shutdown
exit
interface GigabitEthernet0/1
 ip address 203.0.113.1 255.255.255.0
 no shutdown
end
```

On PC1, PC2 and PC3 respectively:

```text
ip 192.168.10.10/24 192.168.10.1
```
```text
ip 192.168.10.20/24 192.168.10.1
```
```text
ip 203.0.113.10/24 203.0.113.1
```

Check `show ip interface brief` and `show ip route` on both routers. Test the local gateways, PC1 to PC2, R1 to R2 and R2 to PC3. Start captures on the LAN, transit and external links using `arp or icmp`. From PC1, ping 203.0.113.10. Expect the request to reach PC3 but no successful return to PC1.

## 2. Compare routing with translation

Temporarily add a return route on R2:

```text
configure terminal
ip route 192.168.10.0 255.255.255.0 198.51.100.2
end
```

Repeat the ping and inspect the unchanged private source address. Remove the route again before continuing:

```text
configure terminal
no ip route 192.168.10.0 255.255.255.0 198.51.100.2
end
```

## 3. Configure static NAT

On R1:

```text
configure terminal
interface GigabitEthernet0/0
 ip nat inside
exit
interface GigabitEthernet0/1
 ip nat outside
exit
ip nat inside source static 192.168.10.10 198.51.100.10
end
show ip nat translations
show ip nat statistics
```

Ping PC3 from PC1 and compare source addresses and return traffic at the three capture points. Check the static entry before traffic and after the ping. See [static mapping](evidence/cisco-cli/01-static-nat-before-traffic.png).

## 4. Configure dynamic NAT and observe expiry

On R1:

```text
clear ip nat translation *
configure terminal
no ip nat inside source static 192.168.10.10 198.51.100.10
access-list 1 permit 192.168.10.0 0.0.0.255
ip nat pool PUBLIC-POOL 198.51.100.100 198.51.100.103 netmask 255.255.255.0
ip nat inside source list 1 pool PUBLIC-POOL
end
```

Ping PC3 from PC1 and PC2. Inspect `show ip nat translations`, `show ip nat translations verbose` and `show ip nat statistics`. Compare the simple and extended ICMP entries. Allocation order can differ between runs.

To reproduce the shortened timer experiment, clear the dynamic table, set the timeout, and generate traffic again:

```text
clear ip nat translation *
configure terminal
ip nat translation timeout 120
end
```

Observe the ICMP entry expire after roughly 60 seconds and the simple entry after roughly 120 seconds of inactivity. Repeat with traffic before expiry to see reuse. Restore the original default:

```text
configure terminal
no ip nat translation timeout
end
clear ip nat translation *
```

## 5. Exhaust the dynamic pool

Add PC4, PC5 and PC6 to free SW1 access ports, using 192.168.10.30, .40 and .50 with /24 and gateway 192.168.10.1. Send one ping to PC3 from PC1, PC2, PC4 and PC5. Check the table and pool statistics, then ping from PC6. Expect Host Unreachable when all four simple mappings are allocated.

In the original experiment PC4 used 198.51.100.102. Substitute the current address from your own table when clearing a specific mapping:

```text
clear ip nat translation inside 198.51.100.102 192.168.10.30
```

If IOS refuses because an extended entry is active, wait for that entry to expire before retrying. Check pool utilisation, then ping from PC6 and PC4 again. See [pool exhaustion](evidence/cisco-cli/03-pool-exhaustion-statistics.png).

## 6. Switch to PAT and test ICMP

```text
clear ip nat translation *
configure terminal
no ip nat inside source list 1 pool PUBLIC-POOL
no ip nat pool PUBLIC-POOL
ip nat inside source list 1 interface GigabitEthernet0/1 overload
end
```

Ping PC3 from all five internal PCs. Verify that every client uses the same inside global address 198.51.100.2. Send five pings from PC1 and compare ICMP identifiers in Wireshark and the NAT table. The tested VPCS version used a new identifier for each request.

## 7. Add Linux clients and the external server

Create a GNS3 Docker template using `python:3.12-alpine`, one network adapter, `/bin/sh` and a Telnet console. Add CLIENT1 and CLIENT2 to SW1. Insert SW2 between R2 Gi0/1 and PC3, connecting R2 to SW2 Gi1/0. Connect SERVER1 and PC3 to free SW2 access ports. Verify that R2 Gi0/1 still has the address and is up.

On CLIENT1:

```sh
ip addr add 192.168.10.60/24 dev eth0
ip link set eth0 up
ip route add default via 192.168.10.1
```

Repeat on CLIENT2 with 192.168.10.70/24 and the same gateway. On SERVER1 use 203.0.113.20/24 and gateway 203.0.113.1. These commands assume fresh containers with no conflicting address or default route. Verify with `ip addr` and `ip route`.

Check each gateway and local peer. Ping SERVER1 concurrently from both Linux clients, inspect the translation table, then stop with Ctrl+C. Compare the identifier within a single Linux ping process to the VPCS results. Watch the inactivity countdown. Runtime IP settings and files under `/tmp` may need to be recreated after restarting or replacing containers.

## 8. Test TCP port translation and collisions

On SERVER1 create a threaded echo service:

```sh
cat > /tmp/tcp_server.py <<'PY'
import socket, threading

def handle(conn, addr):
    with conn:
        print('Connected:', addr, flush=True)
        while True:
            data = conn.recv(4096)
            if not data:
                break
            print('Received:', addr, data, flush=True)
            conn.sendall(data)

with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(('0.0.0.0', 8080))
    server.listen()
    while True:
        conn, addr = server.accept()
        threading.Thread(target=handle, args=(conn, addr), daemon=True).start()
PY
python3 -u /tmp/tcp_server.py
```

On each client create the same test script:

```sh
cat > /tmp/tcp_client.py <<'PY'
import socket, sys
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.settimeout(5)
    s.bind(('0.0.0.0', int(sys.argv[1])))
    s.connect(('203.0.113.20', 8080))
    s.sendall(sys.argv[2].encode())
    print(s.recv(4096).decode())
    input('Press Enter to close: ')
PY
```

Run `python3 /tmp/tcp_client.py 50001 CLIENT1` on CLIENT1 and `python3 /tmp/tcp_client.py 50002 CLIENT2` on CLIENT2. Keep the connections open while inspecting the NAT table. Capture `tcp.port == 8080` on all three boundaries. Compare the handshake and echo traffic.

Close the sessions, allow TCP source ports to become reusable (or use fresh clients), and clear dynamic translations on R1. Repeat with source port 50001 on both clients, leaving the first connection open before starting the second. Expect different global ports; 1024 was observed in the original lab, but the selected value can vary. Check the return destination port inside the network. Stop the TCP server when finished.

## 9. Repeat using UDP

On SERVER1:

```sh
cat > /tmp/udp_server.py <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.bind(('0.0.0.0', 8080))
    while True:
        data, addr = s.recvfrom(4096)
        print(addr, data, flush=True)
        s.sendto(data, addr)
PY
python3 -u /tmp/udp_server.py
```

On both clients:

```sh
cat > /tmp/udp_client.py <<'PY'
import socket, sys
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.settimeout(5)
    s.bind(('0.0.0.0', int(sys.argv[1])))
    s.sendto(sys.argv[2].encode(), ('203.0.113.20', 8080))
    print(s.recvfrom(4096))
PY
```

Clear dynamic translations before starting. Run `python3 /tmp/udp_client.py 50001 CLIENT1` and `python3 /tmp/udp_client.py 50002 CLIENT2`, then repeat using 50001 on both clients before the earlier mappings expire. Capture `udp.port == 8080`. Verify the port collision and return translation. Observe the table until the five-minute idle entries expire. Stop the UDP server.

## 10. Configure static PAT for an internal HTTP server

Add SERVER2 to SW1. Configure its eth0 with 192.168.10.80/24 and default gateway 192.168.10.1 as in Section 7. Verify local connectivity.

```sh
mkdir -p /tmp/www
cat > /tmp/www/index.html <<'HTML'
<html>
<head><title>Lab 07 - NAT and PAT</title></head>
<body>
<h1>Internal Web Server</h1>
<p>SERVER2 - 192.168.10.80</p>
<p>Static PAT and Port Forwarding Lab</p>
</body>
</html>
HTML
python3 -u -m http.server 80 --bind 0.0.0.0 --directory /tmp/www
```

On CLIENT1, verify the local service:

```sh
python3 -c "import urllib.request; print(urllib.request.urlopen('http://192.168.10.80:80', timeout=5).read().decode())"
```

On SERVER1 try the same private address and then `http://198.51.100.2:8080`. Expect failure before port forwarding. Keep the HTTP server running and configure R1:

```text
configure terminal
ip nat inside source static tcp 192.168.10.80 80 198.51.100.2 8080 extendable
end
show ip nat translations
```

Repeat from SERVER1:

```sh
python3 -c "import urllib.request; print(urllib.request.urlopen('http://198.51.100.2:8080', timeout=5).read().decode())"
```

Capture `tcp.port == 80 or tcp.port == 8080` on all three links. Verify the destination IP/port translation, source translation on the return path, TCP handshake and HTTP 200 OK. Compare the session-specific translation with the permanent static entry. See [external HTTP result](evidence/cisco-cli/11-external-http-success.png).

## 11. Verify coexistence and reproduce the faults

Keep PC1 pinging PC3 while repeating the external HTTP request. Verify both services and stop the ping. Clear dynamic entries before each fault test. Do not use these disruptive commands on a live network.

First remove the inside role on R1:

```text
clear ip nat translation *
configure terminal
interface GigabitEthernet0/0
 no ip nat inside
end
```

Test PC1 to PC2, its gateway and PC3. Capture `icmp or arp`. Check the private source crossing R1 unchanged and the return failure at R2. Restore `ip nat inside` on Gi0/0 and verify the external ping.

Next remove the outside role:

```text
clear ip nat translation *
configure terminal
interface GigabitEthernet0/1
 no ip nat outside
end
show ip nat translations
show ip nat statistics
```

Test PC1 to its gateway and PC3. Then repeat the HTTP request from SERVER1. Capture `icmp or tcp.port == 80 or tcp.port == 8080`. Verify that the static entry remains but the inbound SYN is refused and does not appear on the LAN capture.

Restore the outside role and repeat both tests:

```text
configure terminal
interface GigabitEthernet0/1
 ip nat outside
end
show ip nat statistics
```

On PC1 run `ping 203.0.113.10 -c 1`. On SERVER1 repeat the HTTP command in Section 10. Check `show ip nat translations` and `show ip nat statistics` immediately afterwards. Expect the ICMP and TCP session entries alongside the static mapping. Compare pre-fix and post-fix captures. See [WAN recovery capture](evidence/wireshark/20-outside-recovery-wan.png).
