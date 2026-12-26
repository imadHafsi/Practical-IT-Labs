# Windows 11 template | Quick reference

[Overview](README.md) · [Walkthrough](practical-walkthrough.md)

## Which machine should I start?

| Goal | My choice |
|---|---|
| Continue the Active Directory lab | Start `CLIENT01` when ready for first-run setup. First boot is pending. |
| Create another workstation | Keep `WIN11-TEMPLATE` off and make a full clone into a new folder. |
| Check whether the image starts correctly | Boot a disposable copy or the intended workstation. Leave the source off. |

## Which action do I need?

| Stage | Action | What I look for |
|---|---|---|
| First-run setup | Press **Ctrl + Shift + F3** inside the VM | Windows restarts into Audit Mode. |
| Preparing Windows | Click **Cancel** in Sysprep | I can continue installing tools without leaving Audit Mode. |
| Before generalisation | Check Windows Update | Resolve pending restarts before running Sysprep. |
| Check the guest volume | Run `manage-bde -status C:` | For this build, I want **Fully Decrypted** and **0.0%**. |
| Prepare the source | Select **OOBE**, tick **Generalize** and choose **Shutdown** | The source powers off automatically. |
| Create a copy | **Manage → Clone → Current state → Full clone** | VMware completes the copy. First boot is a separate check. |

## Evidence for comparison

| What I want to check | Open the original screenshots |
|---|---|
| Virtual TPM and firmware | [Hardware](evidence/01-virtual-machine-configuration/hardware.webp) · [Secure Boot](evidence/01-virtual-machine-configuration/secure-boot.webp) |
| Where I entered Audit Mode | [Device naming](evidence/02-windows-installation/device-name.webp) · [Initial Sysprep dialog](evidence/03-audit-mode/sysprep-dialog.webp) |
| Which updates needed a restart | [Windows Update](evidence/04-windows-updates/pending-restart.webp) |
| Whether the system volume was decrypted | [Used space encrypted](evidence/05-bitlocker-verification/encrypted.png) · [Fully decrypted](evidence/05-bitlocker-verification/decrypted.png) |
| How far deployment progressed | [Full clone complete](evidence/06-template-cloning/full-clone.webp) |

## If a result is unexpected

- **Protection Off and 100% encrypted appear together.** Check conversion status. The used space can still be encrypted. See [the volume check](practical-walkthrough.md#5-check-the-system-volume-inside-win11-template).
- **Sysprep opens again after a restart.** During preparation, Windows can return to Audit Mode. Cancel the dialog to keep working.
- **The clone starts Windows Setup from the ISO.** Check the clone's CD/DVD connection and boot from its NVMe disk. Avoid starting another installation.
- **VMware shows CLIENT01.** This tells me which VM I selected. After OOBE, I can use `hostname` inside Windows to check the computer name.

## First boot checks for the next lab

Once I complete OOBE on the copy, I will use these read-only commands inside `CLIENT01`.

```powershell
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name, Domain, PartOfDomain
Get-Service -Name VMTools
```

Before joining the domain, I expect the name `CLIENT01`, `PartOfDomain` set to `False` and VMware Tools running. I have not collected these results yet.
