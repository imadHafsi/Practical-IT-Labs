# Firewall Fundamentals — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Routing, filtering and security zones

| Concept | Meaning |
|---|---|
| Routing | Selects where packets should go |
| Firewall filtering | Determines whether packets may pass |
| Stateful firewall | Tracks allowed flows and matching return traffic |
| Stateless ACL | Matches individual packets without ordinary connection tracking |
| NAT | Changes addresses or transport ports |
| WAN | External/untrusted network boundary |
| LAN | Internal network |
| DMZ | Separate network for services with controlled exposure |

A firewall can route between directly connected subnets; it does not replace Layer 2 switching for connecting many devices. Successful ARP only establishes link-layer address resolution, not permission for IP traffic.

## 2. Rule behaviour

| Action | Behaviour |
|---|---|
| Pass | Allows matching traffic and normally creates state |
| Block | Drops matching packets silently |
| Reject | Denies traffic and sends an appropriate rejection (TCP reset for TCP) |
| Default deny | Denies new traffic without a matching pass rule |

Normal interface rules apply on ingress, in order, first matching rule wins. Existing states and automatic/floating rules can affect processing. For a new flow, put specific exceptions before broad matches. Anti-lockout protects management access on LAN; do not disable it without an alternative verified management path.

## 3. Lab policy reference

| Interface | Action | Source | Destination | Protocol |
|---|---|---|---|---|
| DMZ | Pass | 192.168.30.10 | DMZ address | ICMP Echo Request |
| WAN | Pass | 192.168.42.187 | WAN address | ICMP Echo Request |
| WAN | Pass | 192.168.42.187 | 192.168.30.10 | TCP/80 |
| LAN | Reject (disabled after test) | 192.168.10.20 | 192.168.30.10 | TCP/80 |

The default LAN pass rules and WAN bogon block remain. The port forward maps WAN TCP/8080 to SERVER1 TCP/80 for CLIENT-WAN only. DHCP addresses can change; use current lab addresses.

Incoming destination NAT occurs before the ordinary WAN filter evaluates the translated destination. A port forward with no matching filter permission does not allow access. Matching replies use the state and reverse translation. The final manual WAN rule matches the translated IP and port, not TCP/8080 on the firewall itself.

## 4. pfSense diagnostics

| Menu | Use |
|---|---|
| Interfaces > Assignments | Verify adapters and zone names |
| Diagnostics > Routes | Check connected networks and default route |
| Status > Gateways | Monitor target, RTT, loss |
| Firewall > Rules | Rule order, source, destination, protocol, logging |
| Firewall > NAT > Port Forward | Destination translation and rule association |
| Diagnostics > States | Filter connection states by address |
| Status > System Logs > Firewall | Identify the matching permit/deny rule |

Use filtered state removal only when necessary; it interrupts matching flows. Gateway monitoring can generate periodic ICMP requests even without user traffic. An online gateway is not proof of Internet access.

## 5. Linux and VPCS commands

```sh
ip addr show eth0
ip route
ip route get 192.168.10.10
ip neigh show
ping -c 3 -W 2 192.168.30.1
python3 -c "import socket; s=socket.create_connection(('192.168.42.164',8080), timeout=5); print('Connected'); s.close()"
python3 -c "import urllib.request; r=urllib.request.urlopen('http://192.168.42.164:8080', timeout=5); print(r.status, r.read().decode())"
```

VPCS: `ping 192.168.30.10 -c 3`.

## 6. Wireshark filters

| Filter | Purpose |
|---|---|
| `arp or icmp` | Address resolution and ping |
| `icmp.type == 8` | Echo requests |
| `tcp.port == 80 && ip.addr == 192.168.30.10` | DMZ HTTP traffic |
| `tcp.port == 8080 && ip.addr == 192.168.42.187` | WAN side of port forward |
| `tcp.flags.reset == 1` | TCP resets |
| `tcp.analysis.retransmission` | Retransmitted segments |
| `http` | HTTP messages |

## 7. Support workflow

1. Verify link, IP address, subnet and route.
2. Test the actual protocol and service rather than relying solely on ping.
3. Capture at ingress and egress to find where packets stop or change.
4. Check the matching firewall rule and state table.
5. For NAT, compare the pre-translation capture and post-translation rule destination.
6. Make one controlled change, test a new flow, and restore temporary rules or routes.

A timeout can have several causes. A reset can come from an endpoint or a rejecting firewall. HTTP 404 proves an HTTP response was received, while 304 is cache revalidation. Use logs and captures to distinguish these cases.
