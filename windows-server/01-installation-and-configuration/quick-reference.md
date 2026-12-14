# Windows Server Installation and Configuration — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. Core concepts

| Term | Meaning |
|---|---|
| Windows Server | Operating system supporting infrastructure services |
| Standard / Datacenter | Editions with different capabilities and licensing rights |
| Server Core | Installation without the full desktop shell |
| Desktop Experience | Graphical installation option |
| Role | Major server function, e.g. AD DS or DNS Server |
| Feature | Supporting or additional capability |
| Workgroup | Standalone/local administration without AD domain membership |
| VMware Tools | Guest integration utilities and drivers |

## 2. Lab configuration

| Setting | Value |
|---|---|
| OS | Windows Server 2025 Standard Evaluation, Desktop Experience |
| VM resources | 2 vCPUs, 4 GB RAM, 80 GB NVMe |
| Hostname | SERVER1 |
| Time zone ID | GMT Standard Time |
| Membership | WORKGROUP |

## 3. Administrative tools

| Tool | Purpose |
|---|---|
| Server Manager > Local Server | Configuration baseline |
| `sysdm.cpl` | Computer name and system properties |
| `timedate.cpl` | Date and time settings |
| `winver` | Windows version |
| Windows Update | Updates |
| VMware > VM > Settings | Virtual hardware and network adapter |
| VMware > VM > Install VMware Tools | Mount the guest tools installer |
| File Explorer > This PC > D: | Open the mounted VMware Tools media when assigned D: |
| Server Manager > Local Server > Product ID | Activation status |
| Settings > Windows Update | Check and install updates |
| VMware > VM > Settings > Options > Guest Isolation | Drag and drop and copy and paste settings |

## 4. PowerShell reference

### Read-only verification (optional reference)

These commands are useful alternatives to GUI checks; they are not a record of every command executed in this lab.

```powershell
hostname
Get-TimeZone
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
Get-Service VMTools
Get-NetFirewallProfile | Select-Object Name, Enabled
Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled
Get-HotFix
slmgr.vbs /xpr
```

`Get-HotFix` lists supported installed hotfix records, not every type of Windows update.

### Configuration commands (optional alternatives)

Run in an elevated PowerShell session. Renaming restarts the server:

```powershell
Rename-Computer -NewName SERVER1 -Restart
Set-TimeZone -Id 'GMT Standard Time'
```

## 5. Troubleshooting reference

| Symptom | First checks |
|---|---|
| Guest integration | Install VMware Tools; check display and Guest Isolation settings as needed |
| Wrong hostname after rename | Restart and check `hostname` |
| Incorrect displayed time | Check time zone, then clock synchronisation separately |
| Activation or update failure | Verify temporary network access, DNS, date/time and evaluation status |
| Server not a domain controller | Confirm role installation and promotion; OS installation alone is insufficient |

Keep the firewall and antivirus enabled. Capture the before/after baseline and record actual results before proceeding to additional roles.

## 6. Official references

- [Windows Server 2025 Evaluation — Microsoft Evaluation Center](https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025)
- [Windows Server overview — Microsoft Learn](https://learn.microsoft.com/en-us/windows-server/get-started/overview)
- [Server Core vs. Desktop Experience — Microsoft Learn](https://learn.microsoft.com/en-us/windows-server/get-started/install-options-server-core-desktop-experience)
- [Server Manager — Microsoft Learn](https://learn.microsoft.com/en-us/windows-server/administration/server-manager/server-manager)
- [Manage the local server — Microsoft Learn](https://learn.microsoft.com/en-us/windows-server/administration/server-manager/manage-the-local-server-and-the-server-manager-console)
- [VMware Tools manual installation and troubleshooting — Broadcom](https://knowledge.broadcom.com/external/article/303397/uninstalling-and-manually-installing-vmw.html)
- [Set-TimeZone — Microsoft PowerShell documentation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/set-timezone)