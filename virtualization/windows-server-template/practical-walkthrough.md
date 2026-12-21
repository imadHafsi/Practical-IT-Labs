# From SERVER1 to the first boot of DC01

[Overview](README.md) · [Quick reference](quick-reference.md)

I used VMware Workstation Pro and Windows Server with Desktop Experience. This is the sequence I followed in my lab. For a fresh reference build, start with a dedicated Windows installation in Audit Mode and skip the cleanup specific to my old server. Read the [support limits](README.md#scope-and-support) before deciding whether to reuse an existing installation.

## 1. Keep the original available

I shut down `SERVER1`. There were no existing snapshots to clone, so I used **Manage → Clone → The current state in the virtual machine → Create a full clone** and named the copy `WS-Template`. A full clone has independent virtual disks. A linked clone would retain a dependency on its parent.

I checked the disk paths under **Edit virtual machine settings**. Both files were in the copy’s directory. I kept 4 GB of memory and two virtual processors.

| Device | What I found | Decision |
|---|---|---|
| [System disk](evidence/hardware/system-disk.webp) | 80 GB NVMe, 22.8 GB on the host | Keep |
| [Data disk](evidence/hardware/data-disk.webp) | 40 GB NVMe, 35.8 MB on the host | Inspect partitions before detaching |
| [CD/DVD](evidence/hardware/iso.webp) | ISO configured to connect at startup | Clear **Connect at power on** |
| [Network adapter](evidence/hardware/network-adapter.webp) | VMnet1 configured to connect at startup | Clear **Connect at power on** before boot |

The settings screenshots show the initial state. [Virtual Network Editor](evidence/hardware/vmnet1.webp) showed VMnet1 as host-only, `192.168.100.0/24`, with VMware DHCP disabled. Other guests can still use that network. I kept the clone disconnected because it had inherited the original name and static address.

## 2. Identify the disk Windows needs

I opened `diskmgmt.msc` inside the copy. Disk 0 held the EFI partition, Windows, the page file and the recovery partition. Disk 1 held a 25 GB data volume and 14.98 GB of unallocated space. The small host file size alone could not tell me whether the disk mattered.

![Disk Management before detaching the data disk](evidence/hardware/disk-before.webp)

Before detaching a data disk, check its files and any shares, services or scheduled tasks that reference it. Keep the virtual disk file available for recovery. I shut down the copy, selected **Hard Disk 2 (NVMe), 40 GB** in VMware and removed that device from the copy. After restarting, I confirmed that Windows booted and Disk Management showed only Disk 0 and an empty DVD drive.

![Windows running with the system disk alone](evidence/hardware/disk-after.webp)

## 3. Inventory the settings inherited from earlier labs

I ran these read-only commands in an elevated Windows PowerShell session inside the isolated copy.

```powershell
Get-WindowsFeature | Where-Object Installed | Select-Object DisplayName, Name
Get-LocalUser | Select-Object Name, Enabled, Description
Get-LocalGroup | Select-Object Name
Get-LocalGroupMember -Group 'IT-Support'
Get-SmbShare | Select-Object Name, Path, Description
Get-ScheduledTask | Where-Object TaskPath -NotLike '\Microsoft\*' |
    Select-Object TaskName, TaskPath, State
Get-NetAdapter | Select-Object Name, Status, MacAddress
Get-NetIPAddress -InterfaceAlias 'Ethernet0' -AddressFamily IPv4 |
    Format-Table IPAddress, PrefixLength, PrefixOrigin, SuffixOrigin, AddressState
Get-DnsClientServerAddress -AddressFamily IPv4
```

| Evidence | What I found |
|---|---|
| [Installed roles and features](evidence/inventory/features.png) | File Server was installed. IIS, Windows Server Backup, AD DS and DNS Server were absent from the installed list. |
| [Users](evidence/inventory/users.webp) and [groups](evidence/inventory/groups.png) | The local test user Ahmed was enabled and the IT-Support group was still present. |
| [SMB shares](evidence/inventory/shares.png) | Only `ADMIN$`, `C$` and `IPC$` appeared. Removing a share can leave its folder on disk. |
| [Scheduled tasks](evidence/inventory/tasks.webp) | The daily disk report was still registered alongside Edge update tasks. |
| [IP configuration](evidence/inventory/addresses.webp) and [adapter details](evidence/inventory/interface.webp) | Ethernet0 was disconnected. Windows listed manual `192.168.100.10/24` and link-local `169.254.1.200/16`, both tentative. |
| [DNS and task action](evidence/inventory/dns-and-task-action.webp) | No IPv4 DNS server was listed. The report task pointed to `C:\LionraForge\Scripts\DiskSpaceReport.ps1`. |
| [Folders and group membership](evidence/inventory/files.webp) | Ahmed was the only listed member of IT-Support. The root directory also contained `inetpub`, which I left in place. |

## 4. Remove the lab settings from the copy

I checked the VMware tab before making changes. Both guests still identified themselves as `SERVER1`. I disabled the scheduled task and the test account first, then inspected the files and the matching firewall rules.

```powershell
$task = Get-ScheduledTask -TaskPath '\LionraForge\' -TaskName 'Daily Disk Space Report'
$task.Actions | Format-List Execute, Arguments, WorkingDirectory
Disable-ScheduledTask -InputObject $task
Disable-LocalUser -Name 'Ahmed'
Get-ChildItem -LiteralPath 'C:\LionraForge' -Recurse -Force |
    Select-Object FullName, Length
Get-NetFirewallRule |
    Where-Object DisplayName -Match 'LionraForge|Lab|Ahmed|IT-Support|AERO' |
    Format-Table DisplayName, Enabled, Direction, Action
```

[File inventory and disabled task](evidence/cleanup/disabled.webp) · [Disabled account and matching firewall rule](evidence/cleanup/rule-and-status.webp)

I found a CSV report, a PowerShell script and two XML exports. I removed the scheduled task, its lab files, the test account, the local group and the specific inbound ICMP rule. I left the administrative shares, update tasks and other firewall rules alone. A name filter only checks the matching rules.

**Use your own inventory.** Review any files you need to retain before removing a profile or folder. I kept the original VM separate. These checks show how I verified each change without running a bulk deletion script.

```powershell
Get-LocalUser | Select-Object Name, Enabled
Get-LocalGroup | Where-Object Name -eq 'IT-Support'
Get-ScheduledTask | Where-Object TaskName -eq 'Daily Disk Space Report'
Get-NetFirewallRule | Where-Object DisplayName -eq 'LionraForge - Allow ICMP from Host'
Test-Path -LiteralPath 'C:\LionraForge'
Get-CimInstance Win32_UserProfile | Where-Object Special -eq $false |
    Select-Object LocalPath, Loaded
```

![The account is gone while the profile still appears](evidence/cleanup/cleanup.webp)

### Why I checked the profile separately

The account no longer appeared in `Get-LocalUser`, yet `Win32_UserProfile` still returned `C:\Users\Ahmed` with `Loaded = False`. The two commands answer different questions. One checks the local account database. The other lists registered profiles.

To remove an unused profile through the GUI, open `sysdm.cpl` and select **Advanced → User Profiles → Settings**. Verify the profile identity and back up any required files before selecting **Delete**. An unresolved account name alone is insufficient identification. I ran the profile query again and found only the loaded Administrator profile among the non-special profiles.

![Final registered profile check](evidence/cleanup/profile.webp)

## 5. Record the identity before generalisation

I compared the following output on the isolated copy and the original. I kept the copy off while checking the original.

```powershell
hostname
Get-NetAdapter | Select-Object Name, Status, MacAddress
Get-LocalUser -Name 'Administrator' | Select-Object Name, SID
(Get-LocalUser -Name 'Administrator').SID.AccountDomainSid.Value
```

[Original SERVER1](evidence/identity/original-sid.webp) · [WS-Template before Sysprep](evidence/identity/template-sid.webp)

The local Administrator SID matched across both machines, even though the adapters had different MAC addresses. This gave me a baseline for the first boot test.

## 6. Generalise and shut down the reference copy

I returned to `WS-Template` with networking disconnected. I opened `C:\Windows\System32\Sysprep\sysprep.exe` and selected the following options.

![Sysprep with OOBE, Generalize and Shutdown selected](evidence/identity/sysprep.webp)

| Option | Why I chose it |
|---|---|
| Generalize | Remove installation-specific information before the next deployment. I saved my evidence first because this also clears event logs and restore points. |
| Enter System Out-of-Box Experience (OOBE) | Present the initial setup screens when the new copy boots. Audit Mode is useful when further customisation is needed. |
| Shutdown | Leave the reference copy powered off so the next startup happens on the new VM. |

I clicked **OK** and observed an automatic shutdown. That established the shutdown behaviour. I still needed a first boot and a SID comparison to verify the result. If Sysprep reports an error, inspect `%WINDIR%\System32\Sysprep\Panther\setuperr.log` and `setupact.log` before proceeding.

## 7. Start the new copy and verify Windows

I created a full clone named `DC01` from the powered-off, generalised state. If selecting a snapshot in the clone wizard, choose the state captured **after** generalisation. A pre-cleanup snapshot would bring the old settings back.

I started the new VM, completed the region, language, keyboard and licence screens, set a local Administrator password and reached the desktop after restart. I kept the credential screen out of the evidence. I repeated the identity checks from step 5 and ran the following commands.

```powershell
Get-NetIPAddress -AddressFamily IPv4 |
    Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
Get-Service -Name VMTools | Select-Object Name, Status, StartType
```

![New local SID, generated hostname, disconnected adapter and workgroup membership](evidence/identity/identity.png)

The new SID ended in `398187521` before the Administrator RID. The old static address was absent from the displayed IPv4 configuration. Ethernet0 showed `169.254.78.169/16` while disconnected. I could verify the local configuration from this output. Network connectivity and DNS still needed separate tests.

![VMware Tools running with automatic startup](evidence/identity/tools.png)

**Where I stopped.** I now had a bootable standalone Windows Server. A learner with an existing clean server can join the next lab at this same point. The Windows rename to `DC01`, static IPv4 and DNS settings, AD DS installation and promotion are separate work.

## References

- [Microsoft Learn, Sysprep options and the next startup](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/sysprep-command-line-options)
- [Microsoft Learn, deleting a Windows user profile](https://learn.microsoft.com/en-us/troubleshoot/windows-server/user-profiles-and-logon/delete-user-profile)
- [Microsoft Learn, support for duplicated Windows installations](https://learn.microsoft.com/en-us/troubleshoot/windows-server/setup-upgrade-and-drivers/windows-installations-disk-duplication)
