# DHCP & DNS — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. DHCP messages and fields

| Message | Purpose |
|---|---|
| Discover | Locate servers |
| Offer | Propose address and settings |
| Request | Select offer or request lease continuation |
| ACK | Confirm allocation/settings |
| NAK | Reject request |
| Release | Relinquish address; no ACK required |

Client/server UDP ports: 68/67. Relay-to-server and server-to-relay use 67 → 67 in this lab. Initial Discover: 0.0.0.0 → 255.255.255.255. Initial Request normally broadcasts; VPCS used an Ethernet unicast frame with IP broadcast in this lab.

| Field | Meaning |
|---|---|
| xid | Transaction ID |
| ciaddr | Current client IP where applicable |
| yiaddr | Offered/assigned client IP |
| giaddr | Relay address, identifies remote subnet |
| chaddr | Client hardware address |
| hops | DHCP request relay count, not IP TTL |

Options: 1 mask, 3 router, 6 DNS, 12 hostname, 50 requested IP, 51 lease, 53 message type, 54 server ID, 58 T1, 59 T2, 61 client ID.

Lease observed: 24h; T1 12h; T2 21h. Manual VPCS reacquisition used full DORA; standard T1 renewal usually uses unicast Request/ACK.

## 2. Cisco commands

```text
show ip interface brief
show ip route
show ip dhcp pool
show ip dhcp binding
show ip dhcp server statistics
show ip dhcp conflict
show running-config | section ip dhcp
show running-config interface GigabitEthernet0/1
show hosts
show running-config | include ^ip dns|^ip host
```

Configuration essentials: `service dhcp`, `ip dhcp excluded-address`, `ip dhcp pool`, `network`, `default-router`, `dns-server`, `lease`, `ip helper-address` (client-facing interface), `ip dns server`, `ip host`.

## 3. VPCS commands

```text
ip dhcp
ip dhcp -r
ip dhcp -x
show ip
ip dns 192.168.10.1
ping 192.168.10.1 -c 3
ping pc2.lab.test -c 1
```

## 4. Wireshark filters

```text
udp.port == 67 or udp.port == 68
dhcp
dns
udp.port == 53
dhcp or dns or arp or icmp
icmp.type == 5
```

## 5. DNS essentials

DNS normally uses UDP or TCP port 53. Client uses an ephemeral source port. A maps a name to IPv4; AAAA maps to IPv6; PTR supports reverse lookup; CNAME is an alias; MX identifies mail exchangers; NS identifies name servers. Only A was tested here.

DNS TTL measures cache lifetime; IP TTL limits forwarding; DHCP lease limits address allocation lifetime. Static DNS entries need manual maintenance if client addresses change.

## 6. Support workflow

Check client IP/mask/gateway/DNS → ping gateway → ping destination IP → test hostname → inspect DHCP binding and DNS reply → check relay and routing if needed. Avoid changing several variables at once.

Evidence: [DORA](evidence/wireshark/02-dora-overview.png), [relayed Discover](evidence/wireshark/12-relayed-discover.png), [DNS exchange](evidence/wireshark/19-dns-icmp-sequence.png), [remote Option 6](evidence/wireshark/24-remote-ack-option6.png).
