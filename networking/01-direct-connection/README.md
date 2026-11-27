# Direct Network Communication

## Introduction

Before working with switches, routers and more complex network topologies, I wanted to understand how two directly connected devices communicate.

In this lab, I use GNS3, VPCS and Wireshark to explore how network communication works, from address resolution to packet encapsulation and IP communication.

The lab also demonstrates how different network configurations can affect connectivity, even when two devices are directly connected.

## Contents

- [Lab Environment](#1-lab-environment)
- [Understanding MAC and IP Addresses](#2-understanding-mac-and-ip-addresses)
- [Understanding Ethernet](#3-understanding-ethernet)
- [Understanding ARP](#4-understanding-arp)
- [Gratuitous ARP](#5-gratuitous-arp)
- [IP Address Conflicts](#6-ip-address-conflicts)
- [Encapsulation](#7-encapsulation)
- [Decapsulation](#8-decapsulation)
- [Understanding ICMP and Ping](#9-understanding-icmp-and-ping)
- [Understanding Subnet Masks](#10-understanding-subnet-masks)
- [Understanding Route Selection](#11-understanding-route-selection)
- [Transport Protocols and Port Numbers](#12-transport-protocols-and-port-numbers)
- [Network Troubleshooting Fundamentals](#13-network-troubleshooting-fundamentals)

## 1. Lab Environment

### Tools

- **GNS3:** Building the network topology.
- **VPCS:** Simulating lightweight computers.
- **Wireshark:** Capturing and analysing network traffic.

### Network Topology

```text
PC1 ─────── Ethernet Link ─────── PC2
```

The topology consists of two directly connected devices, without a switch, router or default gateway.

### Network Configuration

| Parameter | PC1 | PC2 |
|---|---|---|
| IPv4 Address | 192.168.1.10 | 192.168.1.20 |
| Subnet Mask | 255.255.255.0 | 255.255.255.0 |
| Prefix Length | /24 | /24 |
| MAC Address | 00:50:79:66:68:00 | 00:50:79:66:68:01 |
| Default Gateway | None | None |

### Initial Configuration

Before assigning IP addresses, I inspected the initial network configuration of both devices using:

```bash
show ip
```

Both devices already had MAC addresses, despite having no configured IP addresses.

I then configured their IPv4 addresses.

**PC1:**

```bash
ip 192.168.1.10/24
```

**PC2:**

```bash
ip 192.168.1.20/24
```

Both devices belong to the same IPv4 subnet:

```text
192.168.1.0/24
```

No default gateway is required for direct communication between these two devices.

### Traffic Capture

Before testing connectivity, I started a Wireshark capture on the Ethernet link between PC1 and PC2 to observe the actual frames exchanged during communication.

## 2. Understanding MAC and IP Addresses

Before assigning IPv4 addresses to the two devices, I inspected their network configuration using `show ip`.

The devices had the following addresses:

| Device | MAC Address | IPv4 Address |
|---|---|---|
| PC1 | 00:50:79:66:68:00 | Not configured |
| PC2 | 00:50:79:66:68:01 | Not configured |

This raises an important question: **Why do network devices need both MAC and IP addresses?**

These addresses serve different purposes:

- A MAC address is used to deliver frames between network interfaces within a local network.
- An IP address provides logical addressing and allows packets to travel within and between networks.

In this lab, both devices are directly connected. The destination MAC address and destination IP address therefore identify the same receiving device. When routers are introduced, the distinction between these addresses becomes more important.

## 3. Understanding Ethernet

Knowing the destination address is not enough. Devices also need a common format for exchanging information over the network.

Ethernet provides this format through Ethernet frames.

### What does an Ethernet frame contain?

```text
| Destination MAC | Source MAC | EtherType | Payload | FCS |
|     6 bytes     |  6 bytes   |  2 bytes  |         | 4 B |
```

The Ethernet header answers three questions:

- Where should this frame be delivered?
- Which interface sent it?
- What type of information does it carry?

The payload contains the actual message being transported, while the FCS is used to detect transmission errors.

### Why does the Ethernet header not contain IP addresses?

Ethernet operates at Layer 2. Its responsibility is local frame delivery using MAC addresses.

It does not require an IP packet to perform this function. Ethernet can carry different protocols, including those that operate without IP addressing.

### How does a device know what is inside an Ethernet frame?

The EtherType field identifies the protocol contained in the payload.

| EtherType | Payload |
|---|---|
| 0x0806 | ARP |
| 0x0800 | IPv4 |
| 0x86DD | IPv6 |
| 0x88CC | LLDP |

Consider two examples:

```text
Ethernet II
├── Destination MAC
├── Source MAC
├── EtherType: 0x0806
└── ARP Message
```

```text
Ethernet II
├── Destination MAC
├── Source MAC
├── EtherType: 0x0800
└── IPv4 Packet
    └── ICMP Message
```

In the first example, the receiving device processes the payload as an ARP message.

In the second example, it processes the payload as an IPv4 packet. The IPv4 header then identifies the protocol carried inside it.

Each header provides the information needed to process the next part of the message.

### What happens when the destination MAC address is unknown?

After configuring the IPv4 addresses, PC1 knows that it wants to communicate with `192.168.1.20`.

However, knowing the destination IP address does not mean that it already knows the destination MAC address.

Before sending its first ping, PC1 needs to resolve this address.

This is where the Address Resolution Protocol (ARP) comes into play.

## 4. Understanding ARP

PC1 wants to communicate with PC2 at `192.168.1.20`. Both devices belong to the same subnet, but PC1 does not yet know the MAC address of PC2.

Before sending the ICMP echo request, PC1 needs to discover this address using the Address Resolution Protocol (ARP).

### 4.1 Capturing the First Ping

With Wireshark running on the Ethernet link, I executed the following command from PC1:

```bash
ping 192.168.1.20 -c 1
```

Wireshark captured four frames:

1. ARP Request
2. ARP Reply
3. ICMP Echo Request
4. ICMP Echo Reply

The first two frames resolve the destination MAC address. The remaining two perform the actual connectivity test.

![First and second ping captured in Wireshark](evidence/wireshark/01-first-and-second-ping.png)

### 4.2 How does an ARP Request work?

PC1 knows the destination IP address but not the destination MAC address. It therefore sends a broadcast frame asking which device owns the requested IP address.

```text
Who has 192.168.1.20?
Tell 192.168.1.10.
```

To understand how this request is transmitted, I inspected the Ethernet and ARP fields in Wireshark.

![ARP Request analysis](evidence/wireshark/02-arp-request.png)

**Ethernet II Header**

| Field | Value |
|---|---|
| Destination MAC | FF:FF:FF:FF:FF:FF |
| Source MAC | 00:50:79:66:68:00 |
| EtherType | ARP (0x0806) |

**ARP Message**

| Field | Value |
|---|---|
| Hardware Type | Ethernet (1) |
| Protocol Type | IPv4 (0x0800) |
| Hardware Size | 6 bytes |
| Protocol Size | 4 bytes |
| Opcode | Request (1) |
| Sender MAC | 00:50:79:66:68:00 |
| Sender IP | 192.168.1.10 |
| Target MAC | FF:FF:FF:FF:FF:FF |
| Target IP | 192.168.1.20 |

In this VPCS capture, the unknown target MAC field contains the broadcast address. Other implementations may use an all-zero address in this field.

### Why does ARP need an Ethernet header if it already contains MAC addresses?

The two headers serve different purposes.

The Ethernet header controls how the frame is delivered across the local network and identifies the type of message it carries.

The ARP message contains the information required to resolve an IPv4 address to a MAC address.

```text
Ethernet Frame
├── Ethernet II Header
│   ├── Destination MAC: Broadcast
│   ├── Source MAC: PC1
│   └── EtherType: ARP
│
└── ARP Request
    ├── Sender MAC: PC1 MAC
    ├── Sender IP: 192.168.1.10
    ├── Target MAC: Unknown
    └── Target IP: 192.168.1.20
```

Notice that there is no IPv4 header between Ethernet and ARP. The ARP message is carried directly inside the Ethernet frame.

### Does every device receiving the ARP Request respond?

No. Devices within the same broadcast domain can receive the frame, but normally only the device that owns the target IP address responds.

For example, if a third device with the address `192.168.1.30` received this request, it would:

1. Accept the Ethernet frame because its destination MAC is the broadcast address.
2. Identify the payload as ARP using EtherType.
3. Read the target IP address.
4. Determine that the requested address does not belong to it.
5. Not send an ARP reply.

This demonstrates the difference between accepting an Ethernet frame and processing its contents.

### 4.3 How does an ARP Reply work?

PC2 receives the request and recognises its own IPv4 address in the Target IP field.

It then creates an ARP reply containing its MAC address.

![ARP Reply analysis](evidence/wireshark/03-arp-reply.png)

Unlike the original request, the reply is sent directly to PC1 using unicast.

| Field | ARP Request | ARP Reply |
|---|---|---|
| Ethernet Source MAC | PC1 MAC | PC2 MAC |
| Ethernet Destination MAC | Broadcast | PC1 MAC |
| ARP Sender IP | 192.168.1.10 | 192.168.1.20 |
| ARP Sender MAC | PC1 MAC | PC2 MAC |
| ARP Target IP | 192.168.1.20 | 192.168.1.10 |
| ARP Target MAC | Unknown | PC1 MAC |
| Opcode | Request (1) | Reply (2) |

### How does PC2 know the MAC address of PC1?

PC2 does not need to send another ARP request. The original request already contains both the IP address and MAC address of PC1.

Once the reply reaches PC1, both devices have the information needed to communicate directly.

### 4.4 Understanding the ARP Cache

Repeating the same ping produced a different result.

```bash
ping 192.168.1.20 -c 1
```

The second ping generated only two frames.

| Message | First Ping | Second Ping |
|---|---|---|
| ARP Request | Yes | No |
| ARP Reply | Yes | No |
| ICMP Echo Request | Yes | Yes |
| ICMP Echo Reply | Yes | Yes |
| Total Frames | 4 | 2 |

PC1 did not need to resolve the destination MAC address again because it had already learned and cached it during the first exchange.

The ARP cache temporarily stores mappings between IPv4 addresses and MAC addresses.

For example:

```text
192.168.1.20 → 00:50:79:66:68:01
```

ARP cache entries do not remain valid indefinitely. They can expire or be updated when network information changes.

The following VPCS command displays the ARP cache:

```bash
show arp
```

The cache can also be cleared manually:

```bash
clear arp
```

If the cache is cleared and the same ping is repeated, a new ARP exchange is expected before the ICMP messages are transmitted.

### Communication Sequence

```mermaid
sequenceDiagram
    participant PC1
    participant PC2

    PC1->>PC2: ARP Request (Broadcast)
    PC2->>PC1: ARP Reply (Unicast)
    Note over PC1,PC2: MAC address resolution
    PC1->>PC2: ICMP Echo Request
    PC2->>PC1: ICMP Echo Reply
    Note over PC1,PC2: Second ping
    PC1->>PC2: ICMP Echo Request
    PC2->>PC1: ICMP Echo Reply
```

The captured traffic demonstrates why ARP is necessary for IPv4 communication over Ethernet when the next-hop MAC address is unknown.

## 5. Gratuitous ARP

While changing the subnet mask on PC1, I noticed that Wireshark captured three ARP messages, even though I had not initiated a ping.

![Gratuitous ARP captured after network configuration](evidence/wireshark/05-gratuitous-arp.png)

Unlike the previous ARP request, these messages contained the same sender and target IP address.

| Field | Normal ARP Request | Gratuitous ARP Request |
|---|---|---|
| Sender IP | 192.168.1.10 | 192.168.1.10 |
| Target IP | 192.168.1.20 | 192.168.1.10 |
| Sender MAC | 00:50:79:66:68:00 | 00:50:79:66:68:00 |
| Ethernet Destination MAC | Broadcast | Broadcast |

### Why would a device send an ARP request for its own IP address?

Gratuitous ARP (GARP) allows a device to announce its own IP-to-MAC address mapping without receiving a request from another device.

It can be used to:

- Announce a newly configured IP address.
- Help other devices update their ARP caches.
- Assist in detecting IP address conflicts.
- Announce a change in the MAC address associated with an IP address.

In this experiment, VPCS transmitted three announcements after the network configuration was changed. The number and timing of these announcements can vary between implementations.

## 6. IP Address Conflicts

What happens when two devices on the same local network use the same IPv4 address?

To explore this, I temporarily configured both devices with the same address.

**PC1:**

```bash
ip 192.168.1.10/28
```

**PC2:**

```bash
ip 192.168.1.10/28
```

The resulting configuration was:

| Device | IPv4 Address | MAC Address |
|---|---|---|
| PC1 | 192.168.1.10 | 00:50:79:66:68:00 |
| PC2 | 192.168.1.10 | 00:50:79:66:68:01 |

Wireshark detected the conflict and displayed a duplicate IP address warning.

![Duplicate IP address detected by Wireshark](evidence/wireshark/06-duplicate-ip-detection.png)

### How did Wireshark detect the conflict?

By analysing the captured ARP messages, Wireshark identified two different MAC addresses associated with the same IPv4 address.

```text
192.168.1.10
    |
    +-- 00:50:79:66:68:00 (PC1)
    |
    +-- 00:50:79:66:68:01 (PC2)
```

The warning was generated by Wireshark during traffic analysis. It was not a field contained in the original Ethernet frame or ARP message.

### How can an IP address conflict affect communication?

Consider a third device on the same local network that wants to communicate with `192.168.1.10`.

If it broadcasts an ARP request for that address, both PC1 and PC2 may respond, depending on how their network stacks handle the conflict.

The third device could therefore receive two different MAC addresses for the same IP address.

This may cause:

- Incorrect or changing ARP cache entries.
- Traffic reaching an unintended device.
- Intermittent connectivity.
- Unstable application connections.

These are possible consequences of an IP address conflict. In this lab, the duplicate address warning was observed, but communication from a third device was not tested.

### Troubleshooting an IP Address Conflict

When investigating a suspected conflict:

1. Check the IP configuration of the affected devices.
2. Inspect ARP cache entries.
3. Capture ARP traffic using Wireshark.
4. Identify the devices using the same IP address.
5. Correct the conflicting configuration.
6. Retest connectivity.

The original unique IP addresses were restored before continuing with the subnet mask experiments.

This experiment demonstrates how ARP traffic can help identify addressing problems that may not be immediately obvious from a failed ping.

## 7. Encapsulation

After completing the ARP exchange, PC1 knows the MAC address of PC2 and can proceed with sending the ping request.

However, the original data cannot simply be placed inside an Ethernet frame. The receiving device also needs to know the purpose of the message and how to process it.

This is achieved through encapsulation, where each protocol adds its own header to the information it receives.

### Step 1 — Creating the ICMP Message

The purpose of this communication is to test connectivity and measure response time.

ICMP (Internet Control Message Protocol) provides the messages required for this operation.

An ICMP Echo Request contains the following fields:

| Field | Purpose |
|---|---|
| Type | Identifies the message as an Echo Request (8) |
| Code | Provides additional information about the message type |
| Checksum | Detects errors in the ICMP message |
| Identifier | Helps associate replies with the corresponding ping operation |
| Sequence Number | Identifies individual requests |
| Data | Contains the original test data |

The ICMP header is added to the data:

```text
+-------------+----------------+
| ICMP Header |      Data      |
+-------------+----------------+
```

However, this message does not contain the source or destination IP address.

### Step 2 — Adding the IPv4 Header

The IPv4 header provides the information required to address and route the packet.

In this experiment:

| Field | Value |
|---|---|
| Source IP | 192.168.1.10 |
| Destination IP | 192.168.1.20 |
| Protocol | ICMP (1) |
| TTL | 64 |

The IPv4 header is added before the ICMP message:

```text
+-------------+-------------+----------+
| IPv4 Header | ICMP Header |   Data   |
+-------------+-------------+----------+
```

The result is an IPv4 packet.

The Protocol field tells the receiving device how to interpret the contents of the packet.

| Protocol Number | Protocol |
|---|---|
| 1 | ICMP |
| 6 | TCP |
| 17 | UDP |

### Step 3 — Creating the Ethernet Frame

The IPv4 packet must now be carried across the local Ethernet link.

Since PC1 already resolved the destination MAC address through ARP, it has the information needed to create the Ethernet frame.

| Field | Value |
|---|---|
| Destination MAC | 00:50:79:66:68:01 |
| Source MAC | 00:50:79:66:68:00 |
| EtherType | IPv4 (0x0800) |

The complete frame can be represented as follows:

```text
+----------+--------+--------+------+-----+
| Ethernet | IPv4   | ICMP   | Data | FCS |
| Header   | Header | Header |      |     |
+----------+--------+--------+------+-----+
```

Each protocol has a specific responsibility:

| Protocol | Responsibility |
|---|---|
| Ethernet | Local frame delivery |
| IPv4 | Logical addressing and routing |
| ICMP | Connectivity testing and network control messages |

### Observing Encapsulation in Wireshark

I inspected the ICMP Echo Request captured during the first ping.

![ICMP Echo Request and encapsulation analysis](evidence/wireshark/04-icmp-echo-request.png)

The captured frame shows the following structure:

```text
Ethernet II
├── Source MAC
├── Destination MAC
├── EtherType: IPv4 (0x0800)
│
└── Internet Protocol Version 4
    ├── Source IP
    ├── Destination IP
    ├── Protocol: ICMP (1)
    ├── TTL
    │
    └── Internet Control Message Protocol
        ├── Type: Echo Request (8)
        ├── Code: 0
        ├── Checksum
        ├── Identifier
        ├── Sequence Number
        └── Data
```

Each header identifies the information required to process the next part of the message.

Ethernet identifies IPv4 through EtherType, while IPv4 identifies ICMP through its Protocol field.

### Why does Wireshark display both Frame and Ethernet II?

When selecting a captured packet, Wireshark displays several sections.

| Section | Description |
|---|---|
| Frame | Capture information, including frame number, length and arrival time |
| Ethernet II | Actual Ethernet header |
| IPv4 | Internet Protocol header |
| ICMP | Connectivity test message |
| Data | Original test data |

The Frame section contains information generated by Wireshark about the capture. It is not an additional protocol header transmitted by PC1.

Although Wireshark commonly uses the term *packet* for captured traffic, the captured unit in this lab is an Ethernet frame.

## 8. Decapsulation

When PC2 receives the Ethernet frame, it performs the reverse process.

### Processing the Ethernet Header

PC2 checks whether the destination MAC address belongs to its interface.

It then reads the EtherType field. Since the value is `0x0800`, the payload is passed to the IPv4 processing component.

### Processing the IPv4 Header

PC2 checks the destination IP address.

Since `192.168.1.20` belongs to PC2, the packet can be processed locally.

The Protocol field contains the value `1`, indicating that the payload is an ICMP message.

### Processing the ICMP Message

PC2 reads the ICMP Type field and recognises the message as an Echo Request.

It can then generate an Echo Reply.

```mermaid
flowchart TD
    A[Receive Ethernet Frame] --> B[Check Destination MAC]
    B --> C[Read EtherType: IPv4]
    C --> D[Check Destination IP]
    D --> E[Read Protocol: ICMP]
    E --> F[Read ICMP Type: Echo Request]
    F --> G[Generate Echo Reply]
```

### What happens if the destination MAC is correct but the destination IP is not?

Consider the following hypothetical frame received by PC2:

```text
Ethernet II:
    Destination MAC: PC2 MAC

IPv4:
    Destination IP: 192.168.1.30
```

PC2 can accept the frame at Layer 2 because the destination MAC address belongs to its interface.

However, the IPv4 destination address does not belong to PC2.

An ordinary host with IP forwarding disabled normally discards such a unicast packet rather than forwarding it.

A router behaves differently. If the packet is not addressed to the router itself, it consults its routing table to determine whether and where the packet should be forwarded.

This explains the distinction between accepting an Ethernet frame and accepting an IP packet.

## 9. Understanding ICMP and Ping

### Creating the Echo Reply

Once PC2 processes the Echo Request, it creates an Echo Reply and sends it back to PC1.

The following table compares the request and reply in this directly connected network:

| Field | Echo Request | Echo Reply |
|---|---|---|
| Source MAC | PC1 MAC | PC2 MAC |
| Destination MAC | PC2 MAC | PC1 MAC |
| Source IP | 192.168.1.10 | 192.168.1.20 |
| Destination IP | 192.168.1.20 | 192.168.1.10 |
| ICMP Type | 8 | 0 |
| ICMP Code | 0 | 0 |
| Identifier | Original | Unchanged |
| Sequence Number | Original | Unchanged |
| Data | Original | Unchanged |

The source and destination addresses are reversed, the ICMP message type changes, and the relevant checksums are recalculated.

The original data is returned unchanged.

### How does the sender associate each reply with its request?

When multiple ping requests are sent, they can have identical source and destination addresses.

ICMP uses the Identifier and Sequence Number fields to help associate each reply with its corresponding request.

For example:

```text
PC1                          PC2
 |                            |
 |--- Echo Request (Seq 1) -->|
 |<-- Echo Reply   (Seq 1) ---|
 |                            |
 |--- Echo Request (Seq 2) -->|
 |<-- Echo Reply   (Seq 2) ---|
 |                            |
 |--- Echo Request (Seq 3) -->|
 |<-- Echo Reply   (Seq 3) ---|
```

### How is response time measured?

The sender records when a request is transmitted and measures the time until the corresponding reply is received.

This is known as Round Trip Time (RTT).

```text
RTT = Reply reception time - Request transmission time
```

RTT includes both the outgoing and return journeys, as well as the processing time involved.

### Does a missing reply mean that the request never reached its destination?

Not necessarily.

Several situations can produce the same timeout:

- The Echo Request was lost before reaching the destination.
- The destination received the request but did not generate a reply.
- The destination generated a reply, but it was lost on the return path.
- The reply arrived after the sender's timeout.

This distinction is important when troubleshooting network connectivity.

### Can ARP succeed while ping fails?

Yes. Successful ARP resolution demonstrates that the devices were able to exchange address-resolution messages over the local network.

However, it does not guarantee successful IP communication.

Incorrect subnet masks, missing routes, firewall rules or other network conditions can prevent the ICMP exchange from completing.

The next experiment demonstrates this behaviour by changing the subnet masks while keeping the Ethernet connection unchanged.

## 10. Understanding Subnet Masks

So far, both devices have communicated successfully using a direct Ethernet connection.

However, does knowing the destination MAC address and having a working Ethernet link guarantee successful IP communication?

To answer this question, I tested three different subnet mask configurations without changing the topology or adding a router.

### Experiment 1 — Both Devices in the Same Subnet

| Parameter | PC1 | PC2 |
|---|---|---|
| IPv4 Address | 192.168.1.10 | 192.168.1.20 |
| Prefix Length | /24 | /24 |
| Network Address | 192.168.1.0 | 192.168.1.0 |
| Default Gateway | None | None |

```text
PC1                                         PC2
192.168.1.10/24 ─────────────────── 192.168.1.20/24

             Network: 192.168.1.0/24
```

Both devices consider each other part of their local subnet.

When PC1 sends a ping, it can resolve the MAC address of PC2 directly and transmit the Ethernet frame without involving a default gateway.

**Result:** Successful communication, as verified in the earlier Wireshark capture.

### Experiment 2 — Devices in Different Subnets

I changed the subnet masks on both devices without changing their IP addresses.

**PC1:**

```bash
ip 192.168.1.10/28
```

**PC2:**

```bash
ip 192.168.1.20/28
```

The resulting configuration was:

| Parameter | PC1 | PC2 |
|---|---|---|
| IPv4 Address | 192.168.1.10 | 192.168.1.20 |
| Subnet Mask | 255.255.255.240 | 255.255.255.240 |
| Network Address | 192.168.1.0 | 192.168.1.16 |
| Usable Host Range | .1 – .14 | .17 – .30 |
| Broadcast Address | 192.168.1.15 | 192.168.1.31 |

```text
PC1                                         PC2
192.168.1.10/28 ─────────────────── 192.168.1.20/28

192.168.1.0/28                   192.168.1.16/28
     Subnet A                        Subnet B
```

Although the devices remain directly connected, their IP addresses now belong to different subnets.

I attempted to ping PC2 from PC1:

```bash
ping 192.168.1.20 -c 1
```

VPCS returned:

```text
No gateway found
```

Wireshark did not capture any traffic associated with this ping attempt.

### Why was there no ARP Request?

Before resolving a MAC address, PC1 must determine how to reach the destination IP address.

Using its own subnet mask, PC1 determines that `192.168.1.20` is outside its local subnet.

Since no suitable route or default gateway is available, the communication attempt stops before ARP resolution.

This demonstrates that route selection takes place before MAC address resolution.

### Experiment 3 — Different Subnet Masks

For the third experiment, I configured PC1 with a `/24` prefix and kept PC2 configured with `/28`.

**PC1:**

```bash
ip 192.168.1.10/24
clear arp
```

**PC2:**

```bash
ip 192.168.1.20/28
clear arp
```

| Parameter | PC1 | PC2 |
|---|---|---|
| IPv4 Address | 192.168.1.10 | 192.168.1.20 |
| Prefix Length | /24 | /28 |
| Network Address | 192.168.1.0 | 192.168.1.16 |
| Default Gateway | None | None |

Each device determines whether a destination is local using its own subnet mask.

From the perspective of PC1, PC2 belongs to the local subnet.

From the perspective of PC2, PC1 belongs to a different subnet.

```text
PC1                                         PC2
192.168.1.10/24 ─────────────────── 192.168.1.20/28

         Same subnet from PC1's perspective
         ─────────────────────────────────>

       Different subnet from PC2's perspective
         <─────────────────────────────────
```

I initiated a ping from PC1:

```bash
ping 192.168.1.20 -c 1
```

Wireshark captured three frames:

| Frame | Message | Direction |
|---|---|---|
| 36 | ARP Request | PC1 → PC2 |
| 37 | ARP Reply | PC2 → PC1 |
| 38 | ICMP Echo Request | PC1 → PC2 |

No ICMP Echo Reply was captured.

![Subnet mask mismatch captured in Wireshark](evidence/wireshark/07-subnet-mask-mismatch.png)

### Why did ARP succeed while ping failed?

The ARP request was delivered using Ethernet broadcast.

PC2 recognised its own IP address in the ARP request and returned its MAC address directly to PC1.

PC1 then had the information required to transmit the ICMP Echo Request.

However, when PC2 attempted to return the ICMP Echo Reply, its own subnet mask placed PC1 outside the local subnet.

Without a suitable route or default gateway, PC2 could not complete the return communication.

```mermaid
sequenceDiagram
    participant PC1 as PC1 (/24)
    participant PC2 as PC2 (/28)

    PC1->>PC2: ARP Request
    PC2->>PC1: ARP Reply
    PC1->>PC2: ICMP Echo Request
    Note over PC2: Destination outside local subnet
    Note over PC2: No gateway configured
    Note over PC1,PC2: No ICMP Echo Reply
```

### Why could PC2 not simply use the MAC address already stored in its ARP cache?

The ARP cache is not a routing table.

Even if PC2 already knows the MAC address of PC1, it must first determine whether the destination is directly reachable or whether the packet must be sent through a gateway.

An ARP cache entry does not override IP routing decisions.

### Comparing the Three Experiments

| PC1 Prefix | PC2 Prefix | Observed Result |
|---|---|---|
| /24 | /24 | Successful ping |
| /28 | /28 | No gateway found; no ping traffic transmitted |
| /24 | /28 | ARP succeeds and Echo Request is transmitted, but no Echo Reply is captured |

All three experiments used the same IP addresses and the same Ethernet connection. Only the subnet masks changed.

## 11. Understanding Route Selection

The previous experiments demonstrate the order in which a host prepares to send an IPv4 packet.

In the simplified network used in this lab, the process can be represented as follows:

```mermaid
flowchart TD
    A[Destination IP Address] --> B{Destination in local subnet?}
    B -->|Yes| C[Next hop is destination]
    B -->|No| D{Gateway available?}
    D -->|Yes| E[Next hop is gateway]
    D -->|No| F[Communication fails]
    C --> G{Next-hop MAC in ARP cache?}
    E --> G
    G -->|Yes| H[Build Ethernet frame]
    G -->|No| I[Send ARP Request]
    I --> J{ARP Reply received?}
    J -->|Yes| H
    J -->|No| F
    H --> K[Transmit frame]
```

This diagram represents the simplified routing behaviour of the current lab. In more complex networks, the host consults its routing table to select the most appropriate route.

### What is the purpose of a default gateway?

A default gateway provides a next hop for destinations that cannot be reached through a more specific route.

When a host sends a packet through its default gateway:

- The destination IP remains the address of the intended remote device.
- The destination MAC in the Ethernet frame is the MAC address of the gateway.

This distinction will be explored practically when routers are introduced in a later lab.

### Troubleshooting Lesson

A working Ethernet connection and successful ARP resolution do not guarantee successful IP communication.

Both the outgoing path and the return path must be valid.

When investigating connectivity issues, it is therefore important to check:

- IPv4 addresses.
- Subnet masks on both devices.
- Routing configuration.
- Default gateway configuration.
- Captured ARP and ICMP traffic.

Changing a single network parameter can affect communication even when the underlying Ethernet connection remains unchanged.

## 12. Transport Protocols and Port Numbers

So far, the lab has focused on Ethernet, IPv4 and ICMP communication.

However, a computer can run multiple applications and communicate with several services at the same time. MAC and IP addresses alone are not enough to distinguish between these application connections.

This is where transport protocols and port numbers become important.

### Where does the transport header fit?

Unlike the ping messages examined earlier, communication using TCP or UDP includes a transport header.

```text
Ping:
| Ethernet | IPv4 | ICMP | Data |

HTTP communication:
| Ethernet | IPv4 | TCP | HTTP Data |
```

The Ethernet header identifies IPv4 through its EtherType field, while the IPv4 header identifies the encapsulated transport protocol.

| Protocol | IPv4 Protocol Number |
|---|---|
| ICMP | 1 |
| TCP | 6 |
| UDP | 17 |

TCP and UDP operate at the Transport Layer (Layer 4) and use port numbers.

### Why do we need port numbers?

Consider a server with the IP address `192.168.1.20` running several services.

| Service | Default Port |
|---|---|
| HTTP | 80 |
| HTTPS | 443 |
| SSH | 22 |
| FTP Control | 21 |

All these services can use the same IP address. Port numbers allow the operating system to distinguish between their network endpoints.

```text
Server: 192.168.1.20
    |
    +-- Port 80  --> HTTP
    +-- Port 443 --> HTTPS
    +-- Port 22  --> SSH
    +-- Port 21  --> FTP Control
```

These are conventional service ports. Applications can also be configured to listen on different ports.

### Why do we need both source and destination ports?

Suppose PC1 establishes two separate TCP connections to the same web server.

| Field | Connection 1 | Connection 2 |
|---|---|---|
| Source IP | 192.168.1.10 | 192.168.1.10 |
| Source Port | 51000 | 51001 |
| Destination IP | 192.168.1.20 | 192.168.1.20 |
| Destination Port | 80 | 80 |

The destination port identifies the server-side endpoint, while the different source ports help distinguish the two connections.

When the server sends its responses, the source and destination ports are reversed.

```text
PC1                         Web Server
 |                               |
 |------ 51000 --> 80 ---------->|
 |<----- 51000 <-- 80 -----------|
 |                               |
 |------ 51001 --> 80 ---------->|
 |<----- 51001 <-- 80 -----------|
```

The operating system typically selects a temporary source port for an outgoing connection. This is known as an ephemeral port.

### Can two different computers use the same source port?

Yes. Consider two computers connecting to the same web server using identical source and destination port numbers.

| Field | Connection 1 | Connection 2 |
|---|---|---|
| Source IP | 192.168.1.10 | 192.168.1.30 |
| Source Port | 51000 | 51000 |
| Destination IP | 192.168.1.20 | 192.168.1.20 |
| Destination Port | 80 | 80 |

There is no conflict because the source IP addresses are different.

A TCP connection is identified by four elements, commonly referred to as the TCP 4-tuple:

- Source IP address
- Source port
- Destination IP address
- Destination port

The combination of these four values distinguishes one TCP connection from another.

### Why does ping not use port numbers?

Ping uses ICMP rather than TCP or UDP.

ICMP operates at the Network Layer and does not contain source or destination port fields.

Instead, ICMP Echo messages use the Identifier and Sequence Number fields to associate replies with their corresponding requests.

### Bringing the Three Layers Together

| Layer | Addressing Information | Responsibility |
|---|---|---|
| Layer 2 | MAC Address | Local frame delivery |
| Layer 3 | IP Address | Logical addressing and routing |
| Layer 4 | Port Number | Identifying transport endpoints |

Each layer solves a different communication problem.

Understanding these differences is particularly useful when troubleshooting a device that is reachable over the network but whose applications or services are inaccessible.

*The transport protocol examples in this section are theoretical. TCP and UDP traffic analysis will be explored in separate practical experiments.*

## 13. Network Troubleshooting Fundamentals

Understanding the responsibilities of different network protocols helps identify where a communication problem may occur.

A failed ping does not necessarily mean that a device is offline. Similarly, a successful ping does not guarantee that its applications and services are accessible.

### What does each network test tell us?

| Test | What it helps verify |
|---|---|
| ARP | Local address resolution |
| Ping | IP connectivity using ICMP |
| TCP Connection | Accessibility of a specific TCP port |
| HTTP Request | Response from a web service |

Each test provides different information about the communication process.

### Can ARP succeed while ping fails?

Yes. This was demonstrated in the subnet mask mismatch experiment.

Both devices successfully exchanged ARP messages, but the ICMP exchange could not complete because the receiving device had no suitable return route.

Other possible causes include firewall filtering, incorrect network configuration and packet loss.

Successful ARP resolution alone is not sufficient to confirm IP connectivity.

### Can a website work even when ping fails?

Yes. A firewall can allow or block traffic based on its protocol and port number.

Consider the following example of firewall rules on a web server:

| Protocol | Destination Port | Action |
|---|---|---|
| ICMP Echo Request | N/A | Block |
| TCP | 80 | Allow |
| TCP | 443 | Allow |
| TCP | 22 | Block |

With these rules, ping requests can be blocked while web connections are permitted.

This demonstrates why ping should not be the only test used to diagnose network connectivity.

### Does allowing a port guarantee that a service works?

No. Allowing TCP port 80 through a firewall does not mean that a web server is running.

The application must also be running and listening on the appropriate port.

For example, a web server may be:

- Stopped or incorrectly configured.
- Listening on a different port, such as 8080.
- Listening only on the loopback interface.
- Blocked by a firewall.

### A Layered Troubleshooting Approach

When investigating an inaccessible network service, I can work through the following checks:

1. Verify the network interface and link status.
2. Check IP addresses and subnet masks.
3. Verify routing and gateway configuration.
4. Inspect ARP resolution.
5. Test IP connectivity.
6. Test the required transport port.
7. Check firewall rules.
8. Verify that the application is running and listening.

The objective is to identify the point at which communication fails rather than immediately assuming a particular cause.

Wireshark can support this process by showing which messages are transmitted, which responses are received, and where an expected exchange stops.

*The firewall and application-service scenarios in this section are theoretical examples. They will be explored through separate practical experiments using full operating systems.*
