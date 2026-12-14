# Windows Server Installation and Configuration — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This guide explains how to reproduce my standalone Windows Server setup. I use the GUI for the main configuration steps and include PowerShell alternatives where useful. The screenshots record the actual lab checkpoints; optional commands are not presented as captured results.

## 1. Prepare the virtual machine

1. Download the Windows Server 2025 evaluation ISO from the [Microsoft Evaluation Center](https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025).
2. In VMware Workstation, select **File > New Virtual Machine** and choose **Typical**.
3. Select **I will install the operating system later** to avoid Easy Install and go through Windows Setup manually.
4. Select Microsoft Windows and Windows Server 2025 if available in the guest OS list.
5. Name the VM `SERVER1`, choose its storage location and configure the virtual hardware.
6. In **VM > Settings**, attach the Windows Server ISO to the virtual CD/DVD drive and check the hardware allocation.

| Setting | Value |
|---|---|
| CPU | 2 vCPUs |
| RAM | 4 GB |
| System disk | 80 GB virtual NVMe |
| Network | Lab network; temporary NAT for updates |

![VM hardware settings](evidence/06-vm-settings.png)

This screenshot was taken later during network configuration. It confirms the hardware allocation and shows VMnet1, which is covered in Lab 02.

## 2. Install Windows Server

1. Power on the VM and boot from the attached ISO.
2. Follow Windows Setup until the edition selection screen.
3. Select **Windows Server 2025 Standard Evaluation (Desktop Experience)**. Standard is sufficient for the planned labs, and Desktop Experience provides the graphical administration tools I want to practise.

![Windows Server edition options](evidence/01-edition-selection.webp)

The screenshot shows the available options before the final choice; the highlighted first option is Server Core. Select the second option for Desktop Experience.

4. Accept the licence terms and proceed to disk selection.
5. Select the empty **Disk 0 Unallocated Space (80 GB)**. Do not delete or format partitions on another disk. Windows Setup creates the required system partitions automatically.

![Installation destination](evidence/02-installation-disk.webp)

6. Continue the installation and allow the VM to restart. Do not boot from the ISO again when prompted.
7. Set a strong, unique Administrator password and sign in. Use VMware's Send Ctrl+Alt+Del option (or Ctrl+Alt+Insert) if needed.

![First graphical boot](evidence/03-first-boot.png)

## 3. Install VMware Tools

After Windows is installed:

1. In VMware Workstation, select **VM > Install VMware Tools**.
2. Inside the VM, open **File Explorer > This PC** and open the mounted VMware Tools CD/DVD drive (D: in this lab). If another drive letter is assigned, use that drive instead.
3. Run `setup64.exe`, select **Typical**, complete the installation and restart if prompted.
4. Use **View > Autosize > Autofit Guest** or adjust Windows display settings to fit the guest window.
5. If needed, check **VM > Settings > Options > Guest Isolation** for drag and drop and copy and paste. Enable these only where appropriate for the lab.

VMware Tools improves display resolution and resizing and supports drag and drop and copy and paste between the physical machine and the virtual machine in both directions, when permitted by the guest integration settings.

Optional verification in PowerShell:

```powershell
Get-Service -Name VMTools
```

Check that the service exists and is running. This is a suggested verification command, not a captured result from the original installation.

## 4. Inspect the initial baseline

1. Open **Server Manager > Local Server**.
2. Inspect the computer name, workgroup, Ethernet configuration, time zone, Windows Update, activation, firewall, antivirus and remote administration settings.
3. Record the initial state before making changes.

![Initial server properties](evidence/04-initial-server-properties.webp)

The baseline shows the automatically generated hostname, Pacific Time, DHCP addressing, no recorded update activity and an unactivated evaluation installation. Firewall and Defender real-time protection are enabled.

## 5. Configure the hostname and time zone

### Rename the server

1. In **Server Manager > Local Server**, click the computer name.
2. In **System Properties > Computer Name**, click **Change**.
3. Enter `SERVER1`, keep `WORKGROUP` and confirm the change.
4. Restart the server when prompted.

A predictable name makes administration easier and avoids unnecessary renaming after deploying infrastructure roles.

Optional elevated PowerShell alternative (restarts the server):

```powershell
Rename-Computer -NewName SERVER1 -Restart
```

### Configure the time zone

1. In **Server Manager > Local Server**, click the time zone.
2. Click **Change time zone** and select **(UTC+00:00) Dublin, Edinburgh, Lisbon, London**.
3. Keep automatic daylight saving adjustment enabled where available and apply the change.

Correct local time settings help interpret event timestamps and schedules. Changing a time zone is not the same as synchronising the system clock.

Optional PowerShell alternative and verification:

```powershell
Set-TimeZone -Id 'GMT Standard Time'
hostname
Get-TimeZone
```

## 6. Install initial updates and check activation

After installing Windows, I recommend using VMware NAT temporarily to provide Internet access for updates and activation. I used this approach in my lab.

1. Open **VM > Settings > Network Adapter**, choose **NAT**, and ensure the adapter is connected.
2. Inside Windows Server, use automatic IPv4 and DNS settings as appropriate for the NAT network.
3. Open **Settings > Windows Update**, check for updates, install applicable updates and restart if required.
4. Refresh **Server Manager > Local Server** and check the activation status and update timestamps.

Keep Windows Firewall and Defender enabled. NAT requires working Internet connectivity on the host. Once updates and activation checks are complete, the isolated host-only network can be configured as described in Lab 02.

## 7. Verify the initial configuration

Refresh **Server Manager > Local Server** and compare the results with the initial baseline.

![Configured server properties](evidence/05-configured-server-properties.webp)

| Check | Expected lab checkpoint |
|---|---|
| Computer name | SERVER1 |
| Membership | WORKGROUP |
| Time zone | Dublin |
| Updates | Initial update activity recorded |
| Activation | Activated |
| Firewall | Public: On |
| Defender | Real-time protection: On |
| Remote Management | Enabled |
| Remote Desktop | Disabled |
| IPv4 | DHCP at this checkpoint |

The screenshot confirms these observations. Activation does not establish permanent licensing, and the update timestamps do not prove that every available update is installed. No AD DS deployment is required here.

Optional read-only PowerShell checks:

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain, NumberOfLogicalProcessors
Get-TimeZone
Get-NetFirewallProfile | Select-Object Name, Enabled
Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10
slmgr.vbs /xpr
```

These are additional verification examples; compare your own outputs with the expected configuration. `Get-HotFix` is not a complete Windows Update history.