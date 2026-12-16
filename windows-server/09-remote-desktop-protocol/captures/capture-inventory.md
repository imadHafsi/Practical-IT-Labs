# Capture inventory

Original file: `rdp-session.pcapng` (copied without modification).

A basic PCAPNG block parser counted 2,878 Enhanced Packet Blocks. It decoded Ethernet IPv4 TCP/UDP headers only; it did not decode TLS, RDP application payloads, other link types, or IPv6. Counts below are records, not unique sessions.

| Category | Records |
| --- | ---: |
| TCP | 134 |
| UDP | 2,740 |
| Other IPv4 TCP/UDP | 2 |

| Transport | Source | Destination | Records on port 3389 |
| --- | --- | --- | ---: |
| TCP | 192.168.100.1 | 192.168.100.10 | 68 |
| TCP | 192.168.100.10 | 192.168.100.1 | 66 |
| UDP | 192.168.100.1 | 192.168.100.10 | 1,147 |
| UDP | 192.168.100.10 | 192.168.100.1 | 1,593 |

Protocol-level findings in the walkthrough are based on the Wireshark screenshots. Review the raw capture for unrelated traffic, identifiers and sensitive metadata before public release.
