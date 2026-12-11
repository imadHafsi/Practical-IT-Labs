# Practical walkthrough — TCP, UDP & Packet Analysis

[Lab overview](README.md) · [Quick reference](quick-reference.md)

Evidence screenshots are pending manual upload; image references use the intended filenames.

## 1. Topology and connectivity

I reused two Linux Docker endpoints connected through SW1 in GNS3. Use Client `192.168.10.10/24` and Server `192.168.10.20/24`, on eth0. If addresses are not already configured, set them using the container's network configuration or the following commands (requires appropriate privileges):

```bash
# Client only
ip addr add 192.168.10.10/24 dev eth0
ip link set eth0 up
# Server only (separate console)
ip addr add 192.168.10.20/24 dev eth0
ip link set eth0 up
```

Check `ip -br addr` before adding addresses; avoid duplicates. From Client, run `ping -c 4 192.168.10.20`. Connectivity was reported successful in this lab; no separate ping screenshot is included. Start Wireshark on the Client–SW1 link before generating traffic. The commands below run in the respective Linux consoles, not the Windows host.

## 2. Transport layer and sockets

IP addresses identify endpoints at Layer 3; TCP/UDP ports identify transport endpoints. A TCP flow is identified by the protocol and source/destination IP addresses and ports (5-tuple). Multiplexing lets applications share the network, and demultiplexing directs received data to the appropriate socket. Ephemeral ports are selected by the OS unless an application binds a specific local port. Their range depends on the OS. TCP and UDP have distinct port spaces.

## 3. TCP echo server and connection establishment

On Server:

```bash
cat > /tmp/tcp_server.py <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(('0.0.0.0', 8080))
    server.listen()
    print('Listening on TCP port 8080')
    while True:
        conn, addr = server.accept()
        with conn:
            print('Connected:', addr)
            while True:
                data = conn.recv(4096)
                if not data:
                    break
                print('Received:', data)
                conn.sendall(data)
            print('Connection closed')
PY
python3 -u /tmp/tcp_server.py
```

`bind` assigns the local endpoint, `listen` enables incoming connections, and `accept` returns a connected socket. The echo is application behaviour, not a TCP ACK.

On Client, with Wireshark filter `tcp.port == 8080`:

```bash
cat > /tmp/tcp_client.py <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.bind(('0.0.0.0', 50001))
    s.connect(('192.168.10.20', 8080))
    print('Connected')
    s.sendall(b'Hello Server')
    print('Received:', s.recv(4096).decode())
    input('Press Enter to close the connection...')
PY
python3 -u /tmp/tcp_client.py
```

The simple client uses one read for demonstration; robust TCP applications must handle partial reads. Press Enter to close the socket. If a repeat run fails because the fixed source port is unavailable, wait or use a different local port.

![SYN frame 259](evidence/tcp-connection/frame-259.webp)

The SYN and SYN ACK advertise MSS 1460, SACK permission, timestamps and window scaling. The SYN header is 40 bytes. Subsequent data headers in this capture are 32 bytes. Wireshark displays relative SEQ values for readability; the client's raw initial SEQ was 415013501 and the server's 1513524023. Each direction has its own sequence space.

## 4. Actual TCP connection lifecycle

```mermaid
sequenceDiagram
 participant C as Client 50001
 participant S as Server 8080
 C->>S: 259 SYN seq=0
 S->>C: 260 SYN ACK seq=0 ack=1
 C->>S: 261 ACK seq=1 ack=1
 C->>S: 262 PSH ACK seq=1 ack=1 len=12
 S->>C: 263 ACK seq=1 ack=13
 S->>C: 264 PSH ACK seq=1 ack=13 len=12
 C->>S: 265 ACK seq=13 ack=13
 C->>S: 347 FIN ACK seq=13 ack=13
 S->>C: 348 FIN ACK seq=13 ack=14
 C->>S: 349 ACK seq=14 ack=14
```

SYN and FIN each consume one sequence number. Pure ACKs do not. PSH requests prompt delivery of available data, not a message boundary. ACK can accompany payload. The server combines its FIN and acknowledgement of the client FIN, so this close uses three packets rather than four.

![Client data](evidence/tcp-connection/frame-262.webp)

![Server FIN ACK](evidence/tcp-connection/frame-348.webp)

## 5. Segmentation — 4,000 bytes

Keep the echo server running. Start a new capture or isolate the new TCP stream. On Client:

```bash
python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.connect(('192.168.10.20', 8080))
    data = b'A' * 4000
    s.sendall(data)
    received = b''
    while len(received) < len(data):
        chunk = s.recv(4096)
        if not chunk:
            break
        received += chunk
    print('Bytes sent:', len(data))
    print('Bytes received:', len(received))
PY
```

With MTU 1500, IPv4 header 20 and TCP header 32 bytes (timestamps included), the effective payload is 1448 bytes. The advertised MSS was 1460, based on fixed headers. The observed segments were 1448, 1448 and 1104 bytes. One `sendall` does not guarantee one segment or one read. Virtual offloading and different TCP options can change observed sizes.

![Actual 4000-byte exchange](evidence/tcp-segmentation/4000-byte-stream.webp)

## 6. Actual sequence and ACK analysis

Client port 45736, server port 8080. All numbers below are relative. C = Client, S = Server.

| Frame | Direction | Flags | SEQ | ACK | LEN | Observation |
|---:|---|---|---:|---:|---:|---|
| 5 | C→S | SYN | 0 | — | 0 | Initiates connection |
| 6 | S→C | SYN ACK | 0 | 1 | 0 | Accepts request |
| 7 | C→S | ACK | 1 | 1 | 0 | Handshake completes |
| 8 | C→S | ACK | 1 | 1 | 1448 | First data segment |
| 9 | C→S | PSH ACK | 1449 | 1 | 1448 | Second segment |
| 10 | C→S | PSH ACK | 2897 | 1 | 1104 | Third segment |
| 11 | C→S | PSH ACK | 2897 | 1 | 1104 | Retransmission |
| 12 | S→C | ACK | 1 | 1449 | 0 | First 1448 bytes acknowledged |
| 13 | S→C | PSH ACK | 1 | 1449 | 1448 | First echo |
| 14 | C→S | ACK | 4001 | 1449 | 0 | Acknowledges echo |
| 15 | S→C | PSH ACK | 1449 | 2897 | 1448 | Second echo and cumulative ACK |
| 16 | C→S | ACK | 4001 | 2897 | 0 | Acknowledges second echo |
| 17 | S→C | PSH ACK | 2897 | 4001 | 1104 | Final echo; all client bytes ACKed |
| 18 | C→S | ACK | 4001 | 4001 | 0 | All server bytes ACKed |
| 19 | C→S | FIN ACK | 4001 | 4001 | 0 | Client closes sending direction |
| 20 | S→C | ACK | 4001 | 4001 | 0 | Duplicate ACK with D-SACK |
| 21 | S→C | FIN ACK | 4001 | 4002 | 0 | Server FIN and ACK |
| 22 | C→S | ACK | 4002 | 4002 | 0 | Final ACK |

Frame 8 carries data even without PSH. The exact reason for PSH placement cannot be determined from the capture alone. Frame 14 uses SEQ 4001 because the client has sent its 4000 unique bytes; receiving server data only advances its receive sequence (ACK). The sender can combine outgoing data and an ACK (piggybacking).

## 7. Retransmission and SACK

Frames 10 and 11 cover the same range, 2897–4000. The retransmission appears 23.188 ms after the original. Frame 20 reports SACK left edge 2897 and right edge 4001 (exclusive), below the cumulative ACK of 4001. This is consistent with D-SACK: duplicate data reached the receiver. The original loss or precise recovery trigger cannot be established from this capture. Do not equate every retransmission with congestion or proven packet loss.

Illustrative loss scenario (not a captured experiment): assume segment B, bytes 1449–2896, is lost; C arrives out of order. The receiver can buffer C, repeat ACK 1449 and report SACK [2897,4001). Once B arrives, cumulative ACK advances to 4001. The retransmission reuses SEQ 1449 rather than advancing the sender's next new SEQ beyond 4001. One duplicate ACK alone is not the traditional three-duplicate-ACK fast retransmit trigger.

## 8. Buffers and application reads

The OS stores outgoing data in a send buffer and received data in a receive buffer. TCP can acknowledge contiguous bytes before Python reads them. `recv(4096)` requests up to 4096 available bytes; it does not wait for exactly 4096 on a normal blocking socket. It returns an empty byte string after an orderly peer shutdown once buffered bytes are drained. A TCP application must define its own message boundaries (length, delimiter or closure, for example). Reading data frees buffer capacity but does not advance the ACK by itself.

## 9. Flow control and Zero Window

I stopped the echo server with Ctrl+C and used a separate receiver that pauses before reading. This makes the receive window, rather than application response time, the focus of the experiment.

On Server:

```bash
cat > /tmp/tcp_flow_server.py <<'PY'
import socket
import time
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 8192)
    server.bind(('0.0.0.0', 8080))
    server.listen(1)
    print('Listening on TCP port 8080')
    conn, addr = server.accept()
    with conn:
        print('Connected:', addr)
        print('Receive buffer:', conn.getsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF))
        print('Not reading data for 30 seconds...')
        time.sleep(30)
        print('Starting to read data...')
        total = 0
        while True:
            data = conn.recv(4096)
            if not data:
                break
            total += len(data)
        print('Total bytes received:', total)
PY
python3 -u /tmp/tcp_flow_server.py
```

Start a fresh capture with `tcp.port == 8080`. On Client:

```bash
cat > /tmp/tcp_flow_client.py <<'PY'
import socket
import time
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 8192)
    s.connect(('192.168.10.20', 8080))
    data = b'A' * (1024 * 1024)
    print('Connected')
    print('Sending', len(data), 'bytes...')
    start = time.monotonic()
    s.sendall(data)
    print('Transmission submitted successfully')
    print('Elapsed time:', round(time.monotonic() - start, 2), 'seconds')
PY
python3 -u /tmp/tcp_flow_client.py
```

Linux normally doubles requested socket buffer sizes for accounting. Buffer capacity, available space and advertised window are not interchangeable. `sendall` may block while the receiver's window is closed; successful return means data was accepted for sending, not that the remote application read it.

![Flow control capture](evidence/tcp-flow-control/window-full-and-zero-window.webp)

Client port 46262, server port 8080. The server negotiated a window scaling factor of 1; the client negotiated 512. The values in the Info column are calculated windows (SYN windows are not scaled).

| Frame | Sender | SEQ | ACK | LEN | Advertised window | Observation |
|---:|---|---:|---:|---:|---:|---|
| 8 | C | 0 | — | 0 | 64240 | SYN |
| 9 | S | 0 | 1 | 0 | 7240 | SYN ACK |
| 10 | C | 1 | 1 | 0 | 64512 | ACK |
| 11 | C | 1 | 1 | 1448 | 64512 | Data |
| 12 | C | 1449 | 1 | 1448 | 64512 | Data |
| 13 | C | 2897 | 1 | 1448 | 64512 | Data |
| 14 | C | 4345 | 1 | 1448 | 64512 | Data |
| 15 | C | 5793 | 1 | 1448 | 64512 | Window Full |
| 16 | S | 1 | 1449 | 0 | 8688 | ACK and larger window |
| 17 | C | 7241 | 1 | 1448 | 64512 | Data |
| 18 | C | 8689 | 1 | 1448 | 64512 | Window Full |
| 19 | S | 1 | 2897 | 0 | 7240 | ACK |
| 20 | S | 1 | 4345 | 0 | 5792 | ACK |
| 21 | C | 8689 | 1 | 1448 | 64512 | Retransmission; Window Full |
| 22 | S | 1 | 10137 | 0 | 0 | Zero Window; SACK 8689–10137 (exclusive) |
| 23 | C | 10136 | 1 | 0 | 64512 | Wireshark Keep-Alive label |
| 24 | S | 1 | 10137 | 0 | 0 | Zero Window |
| 25 | C | 10136 | 1 | 0 | 64512 | Keep-Alive label |
| 27 | C | 10136 | 1 | 0 | 64512 | Keep-Alive label |
| 28 | S | 1 | 10137 | 0 | 0 | Zero Window |
| 29 | C | 10136 | 1 | 0 | 64512 | Keep-Alive label |

Frame 15 reaches the boundary 1 + 7240 = 7241 (exclusive), not a buffer-overflow event. Frame 16 changes that boundary to 1449 + 8688 = 10137. With next new SEQ 7241, the client can send another 2896 bytes under the receive-window limit, exactly frames 17 and 18. The client's WIN 64512 describes its own receive direction, not the server's.

The repeated zero-length probes use SEQ one below the acknowledged sequence and are labelled Keep-Alive by Wireshark in this capture; the context is a closed receive window. Do not relabel them as Wireshark's `TCP ZeroWindowProbe` without evidence. The expected next stage is that reading data opens the window and allows transmission to resume. No screenshot of that stage or terminal byte count was supplied, so the complete 1 MiB transfer is not verified.

Useful filters: `tcp.analysis.window_full`, `tcp.analysis.zero_window`, `tcp.analysis.zero_window_probe`, `tcp.analysis.zero_window_probe_ack`, `tcp.analysis.window_update`, `tcp.analysis.keep_alive`.

## 10. Congestion control (theory only)

Flow control protects the receiver; congestion control limits pressure on the network. The sender maintains cwnd internally; it is not a TCP header field. The effective flight limit is approximately min(rwnd, cwnd), with outstanding data also accounted for before sending new bytes. Loss, timeouts, duplicate ACKs, ECN and delay can provide feedback, depending on the algorithm. They do not all prove congestion.

In a simplified Reno model, slow start grows cwnd roughly exponentially per RTT; congestion avoidance grows it roughly one MSS per RTT. Three duplicate ACKs can trigger fast retransmit before RTO, with fast recovery reducing the window rather than restarting at one MSS. For example, with 12 MSS in flight, a loss response can set ssthresh to 6 MSS and temporarily inflate cwnd to 9 MSS during fast recovery, then deflate it to 6 on recovery. A timeout instead resets cwnd to 1 MSS in this model. Modern Linux algorithms differ. No congestion-control experiment was performed by choice; `ss -tin` can inspect internal TCP state if a later lab needs it.

## 11. TCP Reset — closed port

With no listener expected on TCP 9999, filter `tcp.port == 9999` and run on Client:

```bash
python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.settimeout(5)
    try:
        s.connect(('192.168.10.20', 9999))
        print('Connected')
    except OSError as e:
        print(e)
PY
```

![TCP reset](evidence/tcp-reset/frame-4-rst-ack.webp)

Frame 3 is SYN from 45552 to 9999, raw SEQ 2299429959. Frame 4 is RST ACK from 9999 to 45552, raw SEQ 0 and raw ACK 2299429960 (relative SEQ 1, ACK 1 in Wireshark). SYN consumes one sequence number. RST carries no data and has a 20-byte header; the SYN header is 40 bytes. RST window zero is not flow-control Zero Window. The handshake never completes. The packet rejection is verified; the terminal error and listener state were not independently captured.

## 12. UDP echo

On Server:

```bash
cat > /tmp/udp_server.py <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as server:
    server.bind(('0.0.0.0', 8080))
    print('Listening on UDP port 8080')
    while True:
        data, addr = server.recvfrom(4096)
        print('Received:', data)
        print('From:', addr)
        server.sendto(data, addr)
PY
python3 -u /tmp/udp_server.py
```

Filter `udp.port == 8080`. On Client:

```bash
cat > /tmp/udp_client.py <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.bind(('0.0.0.0', 50001))
    s.settimeout(5)
    s.sendto(b'Hello Server', ('192.168.10.20', 8080))
    data, addr = s.recvfrom(4096)
    print('Received:', data.decode())
    print('From:', addr)
PY
python3 -u /tmp/udp_client.py
```

UDP requires no `listen` or `accept`. `recvfrom` returns a datagram and its source address; `sendto` sends the echo to that address. The response is application data, not a UDP ACK.

```mermaid
sequenceDiagram
 participant C as Client 50001
 participant S as Server 8080
 C->>S: 156 UDP Hello Server (12 B)
 S->>C: 157 UDP Hello Server (12 B)
```

![UDP request](evidence/udp-communication/frame-156-request.webp)

![UDP response](evidence/udp-communication/frame-157-response.webp)

Both frames are 54 bytes, IPv4 length 40, UDP length 20, payload 12. Source and destination IPs, MACs and ports reverse. The response follows after 3.312 ms in the capture. Both UDP checksums are 0x3835, marked unverified; swapping source and destination values leaves their one's-complement sum unchanged. The request's UDP header bytes are `c3 51 1f 90 00 14 38 35`. UDP header is eight bytes. No sequence or acknowledgement fields exist.

## 13. Stream versus datagrams (theory)

Two writes of `Hello` and `World` on TCP form an ordered stream; a read can return part of one write or bytes from both. With UDP, two sends form two datagrams; each `recvfrom` reads at most one. On Linux, if the application reads only three bytes, the remainder of that datagram is discarded. This was explored conceptually and in an interactive simulation, not as a separate captured socket experiment.

## 14. UDP closed port and ICMP

Filter `udp.port == 9999 || icmp`. With no UDP listener expected on 9999, run:

```bash
python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.sendto(b'Hello Server', ('192.168.10.20', 9999))
    print('Datagram sent')
PY
```

![UDP and ICMP response](evidence/udp-port-unreachable/frames-458-459.webp)

Frame 458 is UDP from port 34751 to 9999, 54 bytes. Frame 459 is ICMP Destination Unreachable, Type 3 Code 3, 82 bytes, observed 5.618 ms later. A successful send does not prove delivery to an application.

![ICMP header](evidence/udp-port-unreachable/frame-459-icmp.webp)

![Original UDP datagram](evidence/udp-port-unreachable/frame-459-original-datagram.webp)

The ICMP checksum is 0x9291 (Good). Outer IPv4 total length is 68; ICMP length is 48. The outer IP header carries protocol 1 (ICMP), server to client. Inside the ICMP message, the original IP header carries protocol 17 (UDP), client to server; the UDP header identifies 34751 to 9999 and length 20. The entire original 12-byte `Hello Server` payload is included here. ICMP need not include the entire original payload in general.

Frame length: 14 Ethernet + 20 outer IPv4 + 8 ICMP + 20 original IPv4 + 8 UDP + 12 data = 82 bytes. The quoted original packet identifies the failed transmission; it is not a second UDP transmission. A firewall or ICMP rate limiting may suppress this response.

## 15. Troubleshooting and verification

- If no packets appear, check capture link, IP configuration, destination port and filter; check service binding with `ss -lnt` or `ss -lnu` if available.
- TCP refusal differs from a timeout; a reset may also be generated by an active firewall rejection. UDP silence is ambiguous.
- For stream analysis, isolate `tcp.stream eq N` using the actual stream number. For raw SEQ, expand the TCP header. For checksum claims, distinguish Good, Bad and Unverified.
- A small advertised window can indicate receiver pressure, but Window Full alone is not proof of congestion. Retransmission alone is not proof of packet loss.
- Keep the evidence scope explicit: no full-transfer terminal output or reopened-window capture was provided; no congestion-control practical test was run.

See the [quick reference](quick-reference.md) for formulas and filters. I completed the planned learning topics and captured the main TCP/UDP behaviours; the unverified items above remain limitations of the practical evidence.
