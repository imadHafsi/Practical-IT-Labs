# Firewall Fundamentals — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide reproduces the experiments in an isolated GNS3 project. The main lab contains the actual observations. The configuration steps and Python service below are reproducible instructions, not a byte-for-byte export of the original configuration. Do not expose this lab to a production network or forward ports from your physical Internet router.

## 1. Install pfSense CE and prepare the interfaces

Download the AMD64 ISO for virtual machines from the [Netgate installer download page](https://www.pfsense.org/download/). The lab used Netgate Installer v1.2 and installed CE 2.9.2; offered releases may change. In GNS3 create a QEMU x86_64 VM with VNC console, 2 GB RAM, two vCPUs, a writable QCOW2 disk (20 GB is a suggested lab allocation, not a recorded measurement), and three Intel e1000 adapters. Attach the installer ISO to CD/DVD and boot from CD/DVD. Connect Ethernet0 to a GNS3 NAT node for installation connectivity.

Select Install, use WAN DHCP without VLAN tagging, choose Install CE when subscription validation offers it, and select the intended virtual disk using ZFS/GPT. Complete installation. Stop the VM, remove the installer media if desired and change boot priority to HDD. Start it and verify the installed console version.

Use console option 1 (Assign Interfaces), answer `n` for VLANs, assign `em0` to WAN, `em1` to LAN and `em2` to OPT1, then confirm. Use option 2 to set LAN to 192.168.10.1/24 and OPT1 to 192.168.30.1/24. Keep WAN on DHCP. Do not enter an upstream gateway on LAN or OPT1. Use static client addresses for this guide; DHCP on these internal segments is not required. Keep HTTPS administration enabled.

## 2. Build the LAN and DMZ

Add SW1 for LAN and SW2 for DMZ. Connect FW1 Ethernet1 to SW1 Gi0/0 and Ethernet2 to SW2 Gi0/0. Connect PC1 and ADMIN1 to available SW1 access ports, SERVER1 to SW2. Keep each switch in its own separate Layer 2 segment. Use VPCS for PC1, Webterm for ADMIN1 and a Python Linux container (e.g. `python:3.12-alpine`) for SERVER1.

On PC1:

```text
ip 192.168.10.10/24 192.168.10.1
ping 192.168.10.1 -c 3
```

For ADMIN1, stop the container and use GNS3 Edit config to set its network interface configuration:

```text
auto eth0
iface eth0 inet static
    address 192.168.10.20
    netmask 255.255.255.0
    gateway 192.168.10.1
    up echo nameserver 192.168.10.1 > /etc/resolv.conf
```

Start ADMIN1, open its VNC browser and navigate to `https://192.168.10.1/`. For the isolated lab, verify the expected firewall address before accepting its initial self-signed certificate. Sign in with the initial credentials if unchanged (`admin` / `pfsense`), change the password immediately, and use the setup wizard to set hostname `FW1`, domain `lab.lionraforge.test`, timezone Europe/Dublin and WAN DHCP. Keep LAN address unchanged. For this private simulated WAN only, ensure Block private networks is unchecked under Interfaces > WAN; retain other protections unless there is a specific verified need. Do not apply this exception to a real public WAN. Under Interfaces > OPT1, enable the interface and change its description to DMZ, retaining static IPv4 192.168.30.1/24. Save and apply.

On SERVER1 (fresh container without conflicting addresses):

```sh
ip addr add 192.168.30.10/24 dev eth0
ip link set eth0 up
ip route add default via 192.168.30.1
ip addr show eth0
ip route
```

On PC1:

```text
ping 192.168.30.10 -c 3
```

On SERVER1:

```sh
ping -c 3 -W 2 192.168.10.10
ping -c 3 -W 2 192.168.30.1
```

Expect PC1 to reach SERVER1 with default LAN permissions; both new DMZ-originated pings should fail while DMZ has no user pass rules. Inspect Firewall > Rules on each interface and Status > System Logs > Firewall. Compare the [default deny evidence](evidence/pfsense/12-dmz-default-deny.png).

## 3. Inspect routing and gateway monitoring

Open Diagnostics > Routes and confirm connected LAN, DMZ and WAN networks plus a default route via the NAT gateway. Open Status > Gateways and compare monitor address, RTT and loss. Capture the WAN link with `icmp && ip.addr == 192.168.42.1` (substitute your actual gateway). Repeated probes can be normal gateway monitoring; do not disable monitoring just to reduce capture noise.

## 4. Observe ICMP and TCP states

Open Diagnostics > States, filter for `192.168.30.10`, then run the PC1 ping again. Refresh immediately and again after the flow expires. Observe matching return traffic and entries for LAN/DMZ; do not assume the expiry time is exactly 30 seconds.

On SERVER1, prepare a simple HTTP service:

```sh
mkdir -p /tmp/www
printf '%s\n' '<h1>LionraForge DMZ Web Server</h1>' > /tmp/www/index.html
python3 -u -m http.server 80 --bind 0.0.0.0 --directory /tmp/www
```

Leave the server running. Use another console if available for subsequent commands, or run the server in the background with output redirected. From ADMIN1 browse to `http://192.168.30.10/`. Capture on LAN and DMZ with `tcp.port == 80 && ip.addr == 192.168.30.10`. Verify SYN, SYN/ACK, ACK, GET and a valid response. A 304 response indicates cache revalidation; use Ctrl+F5 or a fresh resource if needed. A 404 is an application response, not a failed TCP connection.

Refresh the state table during a request and after completion. Short HTTP connections may close too quickly to observe ESTABLISHED. Repeat as needed without claiming a particular timing or state must appear. Compare [actual TCP states](evidence/pfsense/10-tcp-established.png).

## 5. Permit only SERVER1 ping to its gateway

Go to Firewall > Rules > DMZ and add the following rule:

| Field | Value |
|---|---|
| Action | Pass |
| Address family | IPv4 |
| Protocol | ICMP |
| ICMP subtype | Any initially, then Echo Request |
| Source | Single host 192.168.30.10 |
| Destination | DMZ address |
| Log | Enabled |
| Description | Allow SERVER1 to ping DMZ gateway |

Save and Apply Changes. Repeat both SERVER1 ping tests from section 2. The gateway ping should work, and PC1 should remain unreachable from new DMZ-originated pings. Narrow the subtype to Echo Request, apply and repeat the gateway test. Inspect the rule and logs.

## 6. Compare Block and Reject

First verify the web page still loads. In Firewall > Rules > LAN, add a rule above the default IPv4 allow rule (leave anti-lockout in place):

| Field | Value |
|---|---|
| Action | Block |
| Address family | IPv4 |
| Protocol | TCP |
| Source | Single host 192.168.10.20 |
| Source port | Any |
| Destination | Single host 192.168.30.10 |
| Destination port | HTTP (80) |
| Log | Enabled |
| Description | Block ADMIN1 HTTP access to SERVER1 |

Save and apply. Close the old browser request; if necessary, use Diagnostics > States with filter `192.168.30.10` to remove relevant existing states only. This interrupts matching connections. Never reset an entire production firewall state table casually.

Start a fresh HTTP request with `http://192.168.30.10/?test=block`. Check LAN capture for unanswered SYN retransmissions and logs for the custom rule. Edit the same rule to Reject, update the description and apply. Test with `?test=reject`. Expect a TCP RST/ACK and connection failure instead of silent retries. Compare [block capture](evidence/wireshark/06-block-syn-retransmissions.png) and [reject capture](evidence/wireshark/07-reject-tcp-reset.png).

Disable (do not delete) the temporary rule, apply, and visit `http://192.168.30.10/?test=restore`. Confirm new HTTP traffic succeeds. Stop any previous retrying browser request before continuing.

## 7. Add the external client and test WAN policy

Add SW3 between NAT1 and FW1 Ethernet0, connecting the firewall to Gi0/0 on SW3. Connect CLIENT-WAN (Python container with one adapter) to another access port. Configure its eth0 for DHCP. Inspect addresses and routes:

```sh
ip addr show eth0
ip route
ip neigh show
ping -c 3 -W 2 192.168.42.1
ping -c 3 -W 2 192.168.42.164
```

Use actual DHCP values throughout. The observed client was 192.168.42.187 and firewall WAN 192.168.42.164. Capture ARP and ICMP on WAN; expect successful ARP and a blocked new ping to WAN before adding a pass rule. Confirm the deny log.

In Firewall > Rules > WAN, add a logged Pass rule, IPv4 ICMP Echo Request, source single host CLIENT-WAN (192.168.42.187), destination WAN address. Description: `Allow CLIENT-WAN to ping WAN interface`. Save and apply. Repeat the ping, then test HTTP:

```sh
python3 -c "import urllib.request; print(urllib.request.urlopen('http://192.168.42.164', timeout=5).read().decode())"
```

Expect ping success and HTTP failure. Confirm logs; do not enable WAN management access. The failed HTTP test does not require the service to be listening because the firewall log independently confirms filtering.

## 8. Configure port forwarding with an associated rule

Use this TCP test from CLIENT-WAN before and after creating the mapping:

```sh
python3 -c "import socket; s=socket.create_connection(('192.168.42.164',8080), timeout=5); print('Connected'); s.close()"
```

Initially expect a timeout and default deny on WAN. In Firewall > NAT > Port Forward, add:

| Field | Value |
|---|---|
| Interface | WAN |
| Address family | IPv4 |
| Protocol | TCP |
| Source | Single host 192.168.42.187 |
| Source port | Any |
| Destination | WAN address |
| Destination port range | 8080 to 8080 |
| Redirect target IP | 192.168.30.10 |
| Redirect target port | 80 |
| Filter rule association | Add associated filter rule |
| Description | Forward WAN TCP 8080 to DMZ SERVER1 HTTP |

Save and apply. Verify the associated WAN rule and repeat the socket test. Expect Connected if SERVER1 is still listening. This is a private WAN simulation; no physical-router port forwarding is required.

## 9. Separate translation from filtering

Edit the port forward, change Filter rule association to None, save and apply. Confirm that the associated WAN pass rule is gone or disabled; remove only that temporary rule if necessary. Keep the NAT mapping and WAN ping rule. Remove relevant old test states if necessary. Repeat the socket test. Expect timeout; inspect the WAN log for the translated destination 192.168.30.10:80. The capture on WAN still shows destination 192.168.42.164:8080.

Create a manual WAN rule:

| Field | Value |
|---|---|
| Action | Pass |
| Address family | IPv4 |
| Protocol | TCP |
| Source | Single host 192.168.42.187 |
| Destination | Single host 192.168.30.10 |
| Destination port | HTTP (80) |
| Log | Enabled |
| Description | Allow CLIENT-WAN HTTP access to DMZ SERVER1 |

Save and apply. Keep NAT association None. Capture WAN with `tcp.port == 8080 && ip.addr == 192.168.42.187` and DMZ with `tcp.port == 80 && ip.addr == 192.168.42.187`.

```sh
python3 -c "import urllib.request; r=urllib.request.urlopen('http://192.168.42.164:8080', timeout=5); print('HTTP Status:', r.status); print(r.read().decode())"
```

Expect HTTP 200 and the page. Compare addresses and ports before and after translation on both captures. See [WAN capture](evidence/wireshark/15-forwarded-http-wan.png) and [DMZ capture](evidence/wireshark/16-forwarded-http-dmz.png).

## 10. Verify selective exposure and WAN-to-LAN isolation

On CLIENT-WAN:

```sh
python3 - <<'PY'
import socket
host = '192.168.42.164'
for port in [22, 80, 443, 8080, 8081]:
    try:
        with socket.create_connection((host, port), timeout=3):
            print(f'TCP {port}: Connected')
    except OSError as e:
        print(f'TCP {port}: Failed - {e}')
PY
```

Only 8080 should connect under the final policy. Check the deny logs rather than concluding that every timeout proves firewall filtering. This test is restricted to the lab WAN interface.

Temporarily add an explicit route to LAN so the ping reaches the intended firewall:

```sh
ip route add 192.168.10.0/24 via 192.168.42.164
ip route get 192.168.10.10
ping -c 3 -W 2 192.168.10.10
ip route del 192.168.10.0/24 via 192.168.42.164
ip route
```

Expect failure with WAN default deny logs despite the correct route. Do not add a WAN-to-LAN pass rule just to make the test succeed. Verify the temporary route has been removed. Compare final rules and NAT mapping with the main lab. These are isolated learning policies; production hardening, backup export, outbound NAT and IPv6 validation are separate tasks.
