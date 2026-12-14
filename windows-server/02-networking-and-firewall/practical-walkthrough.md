# Networking and Windows Firewall — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

## 1. Inspect the VMware network

On Aero, open VMware Workstation → Edit → Virtual Network Editor. Select Change Settings if needed, then select VMnet1. In this lab the following settings already existed:

| Setting | Value |
|---|---|
| Network type | Host-only |
| Host virtual adapter | Connected |
| VMware DHCP | Disabled |
| Subnet | 192.168.100.0 |
| Mask | 255.255.255.0 |

![Existing VMnet1](evidence/01-vmnet1.webp)

Reuse this network if the settings match. Otherwise, prepare an unused host-only VMnet with equivalent settings, avoiding subnet overlap and disrupting existing labs. Host-only networking permits communication with the host but does not normally provide external network access. Disabling VMware DHCP avoids competing DHCP services when Windows DHCP is introduced later.

## 2. Connect SERVER1 and assign a static IP

1. Open SERVER1 → VM → Settings → Network Adapter.
2. Select Connected and Connect at power on.
3. Choose Custom: Specific virtual network → VMnet1 (Host-only).
4. Inside SERVER1, press Win+R and run `ncpa.cpl`.
5. Right-click Ethernet0 → Properties → Internet Protocol Version 4 (TCP/IPv4) → Properties.
6. Select Use the following IP address and enter the values below. Leave IPv6 enabled.

![VM network adapter](evidence/02-vm-adapter.webp)

| IPv4 setting | Value |
|---|---|
| IP address | 192.168.100.10 |
| Subnet mask | 255.255.255.0 |
| Default gateway | Blank |
| Preferred and alternate DNS | Blank |

No gateway is needed for communication on the same subnet. DNS is not required for these IP-based ping tests.

On SERVER1, verify the configuration:

```powershell
ipconfig /all
Get-NetIPConfiguration
Get-NetConnectionProfile
```

![Static IP and profile](evidence/03-server-static-ip.webp)

The observed profile was Public (Unidentified network), DHCP was disabled and no default gateway was configured. The `NoTraffic` connectivity classification did not by itself prove a disconnected adapter.

On Aero, verify the host adapter:

```powershell
Get-NetIPAddress -InterfaceAlias 'VMware Network Adapter VMnet1' -AddressFamily IPv4
```

![Host adapter](evidence/04-host-adapter.webp)

The address was 192.168.100.1/24, interface index 17. Interface indexes may differ on other computers.

## 3. Investigate the initial failure

On Aero:

```powershell
ping 192.168.100.10
Get-NetNeighbor -IPAddress 192.168.100.10
```

![Initial ARP failure](evidence/05-arp-incomplete.webp)

The first response was Destination host unreachable from the local host, followed by three timeouts. No Echo Reply came from SERVER1. The neighbour state was Incomplete with an all-zero MAC. I checked VMnet attachment, adapter connectivity and addressing before modifying the firewall. The exact cause of the temporary ARP failure was not established.

On Aero:

```powershell
Get-NetAdapter | Format-Table Name, Status, MacAddress, LinkSpeed
Get-NetNeighbor -IPAddress 192.168.100.10
ping 192.168.100.10
```

![Host neighbour and timeout](evidence/06-host-neighbour-and-timeout.webp)

On SERVER1:

```powershell
ping 192.168.100.1
Get-NetNeighbor -IPAddress 192.168.100.1
```

![Server neighbour and timeout](evidence/07-server-neighbour-and-timeout.webp)

Both machines now showed valid cached MAC addresses in the Stale state, yet both pings timed out. Stale is not the same as Incomplete. This narrowed the investigation to traffic filtering or another IP-level issue rather than the original unresolved ARP entry.

## 4. Allow inbound ping on SERVER1 using the GUI

Open `wf.msc` on SERVER1 → Inbound Rules → New Rule. Use the original lab rule design:

| Wizard page | Selection |
|---|---|
| Rule type | Custom |
| Program | All programs |
| Protocol | ICMPv4 |
| Customize ICMP settings | Specific ICMP types → Echo Request |
| Local IP scope | 192.168.100.10 |
| Remote IP scope | 192.168.100.1 |
| Action | Allow the connection |
| Profile | Public only |
| Name | LionraForge - Allow ICMP from Host |

Select Finish. Do not disable the firewall. The name above is from the original procedure; no separate rule-properties screenshot was captured. The following PowerShell alternative also constrains the interface. Use one method, not both:

```powershell
New-NetFirewallRule `
    -DisplayName 'LionraForge - Allow ICMP from Host' `
    -Direction Inbound -Protocol ICMPv4 -IcmpType 8 `
    -LocalAddress 192.168.100.10 -RemoteAddress 192.168.100.1 `
    -InterfaceAlias Ethernet0 -Profile Public -Action Allow
```

Repeat the host-to-server ping, then the reverse ping. The first direction succeeded, but the reverse still failed.

![Host to server succeeds](evidence/08-host-to-server-success.png)

![Reverse timeout](evidence/09-server-to-host-timeout.webp)

Windows Firewall permits matching replies to allowed traffic; a new Echo Request in the reverse direction is a separate inbound operation.

## 5. Allow inbound ping on Aero

On the physical host, open an elevated PowerShell window. Inspect the VMnet1 profile (17 was the observed interface index):

```powershell
Get-NetConnectionProfile -InterfaceIndex 17
```

The original host-side procedure used this scoped rule:

```powershell
New-NetFirewallRule `
    -DisplayName 'LionraForge - Allow ICMP from SERVER1' `
    -Direction Inbound -Protocol ICMPv4 -IcmpType 8 `
    -LocalAddress 192.168.100.1 -RemoteAddress 192.168.100.10 `
    -InterfaceAlias 'VMware Network Adapter VMnet1' `
    -Profile Any -Action Allow
```

Although all profiles were selected, the rule was restricted to the VMnet1 interface, both IP addresses and Echo Requests. It did not open ping on Wi-Fi. The host profile itself was not independently established in the supplied evidence.

![Intermediate successful ping output](evidence/10-ping-recovery.png)

This capture alone does not establish two-way peer connectivity because the source machine is not identified and one destination could be its own address.

## 6. Verify both directions from distinct machines

On Aero:

```powershell
hostname
ping 192.168.100.10
```

![Aero to SERVER1](evidence/11-aero-to-server.png)

On SERVER1:

```powershell
hostname
ping 192.168.100.1
```

![SERVER1 to Aero](evidence/12-server-to-aero.webp)

Both tests returned four replies and zero packet loss. Keep the two narrowly scoped rules for the lab if required. A successful ping establishes ICMP reachability, not that every service or port is accessible. No additional experiments are needed for this lab.