# Networking

This section documents my practical exploration of networking concepts through hands-on labs, packet analysis, configuration experiments, and troubleshooting.

The aim is to understand how network communication works, why different protocols are needed, and how network configurations affect connectivity.

Each topic combines technical explanations with practical examples and observations from the lab.

## Topics

| Topic | Concepts Covered |
|---|---|
| [Direct Network Communication](01-direct-connection/README.md) | MAC and IP addressing, Ethernet, ARP, encapsulation, ICMP, subnet masks, route selection, transport protocols, ports and troubleshooting. |
| [Ethernet Switching, STP and RSTP](02-ethernet-switching/README.md) | MAC learning and aging, frame forwarding, multiple switches, STP and RSTP, redundant paths, PortFast, BPDU Guard and troubleshooting. |
| [VLAN & Trunking — Network Segmentation](03-vlan-and-trunking/README.md) | VLAN creation and assignment, access and trunk ports, 802.1Q, native VLAN, PVID inconsistency, allowed VLANs, DTP and troubleshooting. |
| [IPv4 Addressing, Subnetting & IP Routing](04-ip-routing/README.md) | CIDR, FLSM, VLSM, address planning, overlapping subnets, route summarisation, connected and static routes, proxy ARP, default routing, route selection, RIB and FIB, floating routes, IP SLA, ECMP, TTL, OSPF and routing metrics. |
| [Inter-VLAN Routing](05-inter-vlan-routing/README.md) | Legacy inter-VLAN routing, Router-on-a-Stick, 802.1Q encapsulation, subinterfaces, Layer 3 switching, SVIs and local IP processing versus forwarding. |
| [DHCP & DNS](06-dhcp-and-dns/README.md) | DHCP pools, DORA, lease management, address reallocation, DHCP relay, DNS name resolution, Option 6, ICMP Redirect and troubleshooting. |
| [NAT & PAT](07-nat-and-pat/README.md) | Static NAT, dynamic NAT, address pool exhaustion, PAT overload, ICMP identifiers, TCP and UDP port translation, port collision handling, translation timeouts, port forwarding and troubleshooting. |
| [Access Control Lists (ACLs)](08-access-control-lists/README.md) | Standard and extended ACLs, wildcard masks, host and subnet filtering, protocol and port filtering, inbound and outbound placement, stateless filtering, rule order, implicit deny and troubleshooting. |
| [Firewall Fundamentals](09-firewall-fundamentals/README.md) | pfSense, WAN, LAN and DMZ security zones, stateful filtering, ICMP and TCP state tracking, default deny, firewall rules and logging, Block vs Reject, NAT and port forwarding, network isolation and troubleshooting. |
| [TCP, UDP & Packet Analysis](10-tcp-udp-packet-analysis/README.md) | TCP handshake, segmentation, acknowledgements, retransmission, flow control, congestion control theory, RST, UDP datagrams, ICMP Port Unreachable and Wireshark analysis. |
