# From a Windows 11 ISO to a powered-off CLIENT01

[Overview](README.md) · [Quick reference](quick-reference.md)

I used VMware Workstation Pro on my Aero laptop. All Windows setup and disk commands below apply to the guest VM. I kept the host and the existing domain controller outside this procedure.

## 1. Create the reference VM

I opened **File → New Virtual Machine → Custom (advanced)**. I selected **I will install the operating system later** so I could control Windows Setup and enter Audit Mode myself. I selected **Microsoft Windows → Windows 11 x64**.

| Setting | My selection |
|---|---|
| VMware name | `WIN11-TEMPLATE` |
| VM folder | `D:\LionraForge\Virtual-Machines\WIN11-TEMPLATE` |
| Compatibility | Workstation 25H2 or later |
| Firmware | UEFI with Secure Boot enabled |
| Security | Virtual TPM, with encryption limited to the files VMware needs for TPM support |
| CPU and memory | 2 virtual CPU cores and 4096 MB RAM |
| Network | NAT during preparation |
| Storage | New 80 GB NVMe virtual disk, stored as a single file, without preallocating all space |

I chose an 80 GB maximum so the virtual disk could grow as I installed updates. On the host, I still need to budget space for every full clone. Before finishing the wizard, check the disk file path separately from the VM folder. Keeping both together makes the VM easier to move.

Keep the VMware encryption password in a secure password manager. Access to a saved credential on one host may be unavailable on another. Keep credentials and recovery keys out of screenshots.

### What I checked in the wizard

| Stage | Screenshots | What to look for |
|---|---|---|
| VM creation | [Compatibility](evidence/01-virtual-machine-configuration/compatibility.webp) · [ISO detection](evidence/01-virtual-machine-configuration/iso-detection.webp) · [Guest OS](evidence/01-virtual-machine-configuration/guest-os.webp) · [Name and folder](evidence/01-virtual-machine-configuration/vm-location.webp) | VMware recognised the ISO during the initial selection. I attached it manually later. |
| Security | [Encryption scope](evidence/01-virtual-machine-configuration/encryption.png) · [Initial UEFI selection](evidence/01-virtual-machine-configuration/initial-firmware.webp) · [Final firmware settings](evidence/01-virtual-machine-configuration/secure-boot.webp) | Secure Boot was unchecked in the wizard capture. I confirmed it was enabled in the final settings. |
| Connectivity and storage | [NAT](evidence/01-virtual-machine-configuration/nat.png) · [SCSI controller](evidence/01-virtual-machine-configuration/scsi-controller.webp) · [NVMe](evidence/01-virtual-machine-configuration/nvme.webp) · [New virtual disk](evidence/01-virtual-machine-configuration/new-disk.png) | The SCSI controller choice and the NVMe disk type are separate settings. |
| Disk placement | [Capacity](evidence/01-virtual-machine-configuration/capacity.png) · [Initial disk path](evidence/01-virtual-machine-configuration/initial-disk-path.webp) | The initial path places the disk one level above the VM folder. I flagged this for correction. The summary alone cannot verify the final disk path. |
| Final review | [Summary](evidence/01-virtual-machine-configuration/summary.png) · [ISO connection](evidence/01-virtual-machine-configuration/mount-iso.webp) · [Hardware](evidence/01-virtual-machine-configuration/hardware.webp) | The CD/DVD drive connects at startup. The completed VM lists the virtual TPM. |

## 2. Install Windows 11 Pro

Under **Customize Hardware → CD/DVD (SATA)**, I selected the Windows 11 ISO and enabled **Connect at power on**. Once VMware created the VM, I checked **Hardware** for the NVMe disk and virtual TPM, then **Options → Advanced** for UEFI and Secure Boot.

I booted from the ISO, selected **Install Windows 11** and chose **Windows 11 Pro**. In this new VM, the only destination was **Disk 0 Unallocated Space, 80.0 GB**. I selected it and let Setup create the partitions. I checked the edition and **Keep nothing** on the confirmation screen before starting the installation.

If the disks or partitions differ from this example, identify the target before continuing. On subsequent restarts, let Windows boot from the virtual disk.

[Language settings](evidence/02-windows-installation/language.webp) · [Install Windows 11](evidence/02-windows-installation/setup-option.webp) · [80 GB of unallocated space](evidence/02-windows-installation/empty-disk.webp) · [Device naming in OOBE](evidence/02-windows-installation/device-name.webp)

## 3. Enter Audit Mode before creating a user

At **Name your device**, I clicked inside the VM and pressed **Ctrl + Shift + F3**. Windows restarted into Audit Mode and opened **System Preparation Tool 3.14** on the desktop.

I clicked **Cancel**. This dismissed the tool and left the session in Audit Mode. Windows can return to this mode across restarts until I direct it to OOBE. I left the Windows name and user account for the deployed copy.

![Sysprep at the start of Audit Mode with Generalize unchecked and Reboot selected](evidence/03-audit-mode/sysprep-dialog.webp)

*These are the initial options. I changed them only when I was ready to prepare the template in step 6.*

## 4. Install tools and service Windows

I installed VMware Tools using **VM → Install VMware Tools**. If the installer does not open automatically, open the VMware Tools DVD under **This PC** and start the Windows installer. Follow the installer and restart when prompted.

I opened **Settings → Windows Update**. The December Windows security update and .NET Framework update showed **Pending restart** in my capture. For a repeat build, restart when prompted and check again before generalising. My evidence ends before that final update check.

[Windows Update showing both pending restarts](evidence/04-windows-updates/pending-restart.webp)

## 5. Check the system volume inside WIN11-TEMPLATE

I opened PowerShell as Administrator **inside the reference VM** and ran this read-only check.

```powershell
manage-bde -status C:
```

I found `Used Space Only Encrypted`, `100.0%` and `Protection Off`. For this clean lab image, I chose to decrypt the Windows volume before generalisation. Only run the following command on a reference volume you intend to decrypt. Skip it if the volume is already fully decrypted.

```powershell
manage-bde -off C:
```

I repeated the status check until it showed `Fully Decrypted`, `0.0%` and `Encryption Method: None`. I left the virtual TPM and Secure Boot in place. The [before-and-after readings](README.md#what-the-bitlocker-check-revealed) show why I checked more than protection status.

![Before decryption, used space was 100% encrypted with protection off](evidence/05-bitlocker-verification/encrypted.png)

![After decryption, the system volume was fully decrypted with 0.0% encrypted](evidence/05-bitlocker-verification/decrypted.png)

## 6. Generalise Windows and shut down

I opened `C:\Windows\System32\Sysprep\Sysprep.exe` and selected the following options.

| Control | Selection |
|---|---|
| System Cleanup Action | Enter System Out-of-Box Experience (OOBE) |
| Generalize | Checked |
| Shutdown Options | Shutdown |

I clicked **OK** and waited for the VM to power off automatically. I left it off. If Sysprep reports an error, inspect `%WINDIR%\System32\Sysprep\Panther\setuperr.log` before making a copy.

## 7. Create the first full clone

With the source powered off, check that the virtual CD/DVD drive will not reconnect the installation ISO at power-on. In VMware, I used **Manage → Clone** and made a full clone of the current state.

| Setting | Value |
|---|---|
| Source | `WIN11-TEMPLATE` |
| Clone type | Create a full clone |
| New VM name | `CLIENT01` |
| Intended destination | `D:\LionraForge\Virtual-Machines\CLIENT01` |

The wizard displayed **Creating full clone** and **Done** with check marks. I stopped here. The VMware name identifies the copy in the library. I still need to set or confirm its Windows computer name during deployment.

![VMware checked off Preparing clone operation, Creating full clone and Done](evidence/06-template-cloning/full-clone.webp)

## References

- [Microsoft Learn – Boot Windows to Audit Mode or OOBE](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/boot-windows-to-audit-mode-or-oobe?view=windows-11)
- [Microsoft Learn – Generalise a Windows installation](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/sysprep--generalize--a-windows-installation?view=windows-11)
- [Microsoft Learn – manage-bde status](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/manage-bde-status)
- [Microsoft Learn – manage-bde off](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/manage-bde-off)
