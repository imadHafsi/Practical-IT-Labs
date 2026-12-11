# TCP, UDP & Packet Analysis

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Introduction

In my earlier networking labs I used TCP and UDP to test NAT, firewall rules, DHCP and DNS. In this lab I wanted to understand what happens underneath those applications: how TCP establishes a connection, tracks bytes, recovers from loss and controls transmission, and how UDP differs. I used Python sockets to generate predictable traffic and Wireshark to compare my predictions with actual packets.

## Lab environment

```mermaid
flowchart LR
 C[Client Linux Docker<br/>192.168.10.10/24] --- SW[SW1] --- S[Server Linux Docker<br/>192.168.10.20/24]
```

Both endpoints are on the same subnet. No router or default gateway is needed for this exchange. I reused the Linux containers from my earlier networking experiments. Wireshark captured traffic on the Client–SW1 link (Client eth0 to SW1 Gi0/0).

| Tool | Purpose |
|---|---|
| GNS3 | Isolated network topology |
| Linux Docker containers | TCP and UDP endpoints |
| Python 3 | Generate application traffic and control socket behaviour |
| Wireshark | Inspect headers, payloads and protocol behaviour |

## Objectives and results

| Objective | Result |
|---|---|
| TCP handshake, data exchange and FIN termination | Verified in frames 259–265 and 347–349 |
| TCP segmentation and cumulative ACKs | Verified with 4,000-byte echo exchange |
| Retransmission and duplicate SACK | Observed; exact retransmission trigger not established |
| Out-of-order delivery and deliberate packet loss | Theory/simulation only |
| Buffers and TCP sliding window | Covered; window boundaries verified |
| Window Full and Zero Window | Observed; window reopening and full transfer not verified |
| Congestion control, slow start, fast retransmit/recovery | Theory covered; practical experiment intentionally skipped |
| TCP connection refusal | RST, ACK observed |
| UDP header and echo exchange | Verified in frames 156–157 |
| TCP stream vs UDP datagram boundaries | Theory/simulation covered |
| UDP closed port and ICMP error | Verified in frames 458–459 |

## Key findings

- TCP sequence numbers count bytes independently in each direction; an ACK identifies the next contiguous byte expected.
- A single application write may produce multiple TCP segments. My 4,000-byte transfer appeared as 1,448 + 1,448 + 1,104 bytes.
- TCP Window Full is a Wireshark analysis label, whereas a zero advertised window is a value actually carried in a TCP header.
- UDP preserves datagram boundaries but provides no built-in reliable delivery or acknowledgement.
- A reachable host can reject TCP with RST or report an unavailable UDP port using ICMP. Silence alone does not establish whether a port is open or filtered.

## Evidence

Screenshots are pending manual upload. The links below use the intended filenames and will resolve once the evidence is uploaded.

| Experiment | Capture |
|---|---|
| TCP handshake | [SYN](evidence/tcp-connection/frame-259.webp), [SYN ACK](evidence/tcp-connection/frame-260.webp), [ACK](evidence/tcp-connection/frame-261.webp) |
| TCP data | [Request](evidence/tcp-connection/frame-262.webp), [ACK](evidence/tcp-connection/frame-263.webp), [Echo](evidence/tcp-connection/frame-264.webp), [ACK](evidence/tcp-connection/frame-265.webp) |
| TCP close | [FIN](evidence/tcp-connection/frame-347.webp), [FIN ACK](evidence/tcp-connection/frame-348.webp), [ACK](evidence/tcp-connection/frame-349.webp) |
| Segmentation | [4,000-byte stream](evidence/tcp-segmentation/4000-byte-stream.webp) |
| Flow control | [Window Full and Zero Window](evidence/tcp-flow-control/window-full-and-zero-window.webp) |
| TCP refusal | [SYN](evidence/tcp-reset/frame-3-syn.webp), [RST ACK](evidence/tcp-reset/frame-4-rst-ack.webp) |
| UDP echo | [Request](evidence/udp-communication/frame-156-request.webp), [Response](evidence/udp-communication/frame-157-response.webp) |
| UDP refusal | [Packet list](evidence/udp-port-unreachable/frames-458-459.webp), [ICMP header](evidence/udp-port-unreachable/frame-459-icmp.webp), [Embedded datagram](evidence/udp-port-unreachable/frame-459-original-datagram.webp) |

The learning objectives are covered. Packet-level results are distinguished from simulations and unverified outcomes in the walkthrough. The screenshots are evidence of the captured traffic, not a claim that every optional test was completed.
