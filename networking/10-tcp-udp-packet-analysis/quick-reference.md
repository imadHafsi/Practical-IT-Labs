# TCP, UDP & Packet Analysis — Quick reference

[Lab overview](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Transport protocols

| Feature | TCP | UDP |
|---|---|---|
| IPv4 protocol | 6 | 17 |
| Minimum header | 20 B | 8 B |
| Data model | Ordered byte stream | Datagram |
| Handshake | SYN, SYN ACK, ACK | None |
| Delivery/retransmission | Reliable transport with failure reporting | No built-in guarantee or retransmission |
| Message boundaries | Application-defined | Preserved for received datagrams |
| Flow and congestion control | Built in | Application may implement them |
| Closed port (typical) | RST ACK | ICMP Type 3 Code 3 |
| Python socket | SOCK_STREAM | SOCK_DGRAM |

UDP checksum is optional in IPv4, generally required in IPv6. TCP checksum is mandatory. Applications over UDP may implement reliability and congestion control (e.g. QUIC).

## TCP fields and flags

| Item | Meaning |
|---|---|
| SEQ | First sequence number in this segment; next sequence for pure ACKs |
| ACK number | Next contiguous sequence expected from peer |
| Window | Receive window advertised by the sender of this header |
| SYN | Synchronise sequence numbers; consumes one |
| ACK flag | Acknowledgement field is valid |
| PSH | Request prompt delivery, not a message delimiter |
| FIN | End sending direction; consumes one |
| RST | Reject or abort connection; consumes no sequence space |
| MSS | Maximum TCP payload based on fixed IP/TCP headers |
| SACK | Reports received noncontiguous ranges (right edge exclusive) |
| D-SACK | Reports duplicate data |

## Calculations

For ordinary data in order (no wraparound):

- Next SEQ = SEQ + payload length; SYN and FIN each add one.
- ACK = next expected contiguous sequence; pure ACK does not advance SEQ.
- Effective TCP payload = MTU − actual IP header − actual TCP header. In this lab: 1500 − 20 − 32 = 1448.
- Highest allowed byte = ACK + advertised receive window − 1 (nonzero window).
- Additional new data under receive-window limit = max(0, ACK + rwnd − next new SEQ). Congestion control may further restrict it.
- Effective flight limit approximately min(rwnd, cwnd).
- UDP length = 8 + payload; IPv4 total = IP header + transport header + payload; captured Ethernet length adds 14 for untagged Ethernet without padding/FCS.

## Flow and congestion

`rwnd` is advertised by the receiver; `cwnd` is maintained internally by the sender. Window Full is a Wireshark interpretation that a segment reaches the advertised boundary. Zero Window is a receiver advertisement to pause new data. Probes and window updates enable resumption.

Traditional Reno: slow start roughly doubles cwnd per RTT, congestion avoidance grows about one MSS per RTT, three duplicate ACKs can trigger fast retransmit and fast recovery, timeout resets cwnd to one MSS. These are simplified models, not measured Linux results in this lab.

## Socket operations

| TCP | UDP |
|---|---|
| bind, listen, accept | bind |
| connect | sendto (or optional connect) |
| sendall | sendto |
| recv(n) reads up to n stream bytes | recvfrom(n) reads one datagram, truncates excess on Linux |

A buffer is temporary OS memory. ACK does not wait for the application to read data. Reading changes buffer occupancy, not the cumulative ACK by itself. A successful send is not proof of remote application receipt.

## Wireshark filters

| Purpose | Filter |
|---|---|
| TCP port | `tcp.port == 8080` |
| UDP port | `udp.port == 8080` |
| TCP payload | `tcp.len > 0` |
| One TCP stream | `tcp.stream eq 0` (replace index) |
| SYN | `tcp.flags.syn == 1` |
| FIN | `tcp.flags.fin == 1` |
| RST | `tcp.flags.reset == 1` |
| Retransmissions | `tcp.analysis.retransmission` |
| Duplicate ACKs | `tcp.analysis.duplicate_ack` |
| Window Full | `tcp.analysis.window_full` |
| Zero Window | `tcp.analysis.zero_window` |
| Zero Window Probe | `tcp.analysis.zero_window_probe` |
| Probe ACK | `tcp.analysis.zero_window_probe_ack` |
| Window Update | `tcp.analysis.window_update` |
| Keep-Alive label | `tcp.analysis.keep_alive` |
| ICMP port unreachable | `icmp.type == 3 && icmp.code == 3` |
| UDP refusal exchange | `udp.port == 9999 || icmp` |

Analysis labels are Wireshark interpretations, not TCP header flags. Inspect the raw fields and context before diagnosing a problem.

## Troubleshooting checklist

1. Verify addresses, connectivity and capture point.
2. Verify service port and transport protocol; use `ss -lnt` / `ss -lnu` on Linux if available.
3. Distinguish TCP refusal from timeout and UDP ICMP error from silence.
4. Check SEQ, ACK, lengths and advertised window in both directions.
5. Separate application responses from transport acknowledgements.
6. Record what the capture proves, and what remains an inference.
