# Preparing a reusable Windows 11 template in VMware Workstation

When Windows asked me to name the device, I stopped. I wanted to install VMware Tools and prepare Windows once, while leaving each future workstation to get its own name and user account. I pressed **Ctrl + Shift + F3** to enter Audit Mode.

I prepared `WIN11-TEMPLATE` from a clean Windows 11 Pro installation and used VMware Workstation Pro to create a full clone named `CLIENT01`. **The clone wizard finished successfully. I have yet to start CLIENT01.**

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md) · [Evidence](#what-i-verified)

## Why I started in Audit Mode

For my [Windows Server template](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/virtualization/windows-server-template), I started with a copy of a server I had already used for file sharing. I had to identify and remove settings left by those exercises. With a fresh Windows 11 installation, I could decide what belonged in the template before creating an everyday user profile.

Windows normally leads a new user through the **Out-of-Box Experience (OOBE)**. Audit Mode let me work at the desktop using the built-in Administrator account while that first-run setup remained unfinished. I could install tools and restart Windows as needed. The Sysprep window opened automatically, but I closed it with **Cancel** while I worked.

| Decision | What I kept in the template | What I left for each workstation |
|---|---|---|
| Operating system | Windows 11 Pro and VMware Tools | First-run setup and local account |
| Network | NAT during preparation for access to updates | Lab network, IP address and DNS server |
| Identity | A generalised installation in a powered-off VM | Windows computer name and domain membership |

## What the BitLocker check revealed

I had selected VMware's option to encrypt the files needed for the virtual TPM. That setting alone could not tell me whether Windows had encrypted its own system volume. In an elevated PowerShell window inside the guest, I ran `manage-bde -status C:`.

| Field | First check | After decryption |
|---|---|---|
| Conversion status | Used Space Only Encrypted | Fully Decrypted |
| Percentage encrypted | 100.0% | 0.0% |
| Encryption method | XTS-AES 128 | None |
| Protection status | Protection Off | Protection Off |

The last row stayed the same throughout. If I had checked only that row, I would have missed the encrypted data. The first reading meant Windows had finished encrypting the used space. I confirmed decryption from **Fully Decrypted** and **0.0%** before running Sysprep.

[Before decryption](evidence/05-bitlocker-verification/encrypted.png) · [After decryption](evidence/05-bitlocker-verification/decrypted.png)

## How I prepared the copy

I used three settings together in Sysprep. **Generalize** removed installation-specific information, **OOBE** selected the setup experience for the next boot, and **Shutdown** left the source powered off so I could clone it before Windows started again.

I then used **Full Clone** in VMware. Sysprep prepared Windows inside the guest. VMware copied the virtual machine and gave the clone an independent virtual disk. These operations answer different questions when I check a deployment.

## What I verified

| Check | What I observed | Evidence |
|---|---|---|
| Virtual hardware | I configured 4 GB of RAM, two virtual CPU cores, an 80 GB NVMe disk, a virtual TPM and UEFI Secure Boot. | [Hardware](evidence/01-virtual-machine-configuration/hardware.webp) · [Secure Boot](evidence/01-virtual-machine-configuration/secure-boot.webp) |
| Windows installation | I installed Windows 11 Pro on the empty disk and reached device naming. | [Target disk](evidence/02-windows-installation/empty-disk.webp) · [OOBE](evidence/02-windows-installation/device-name.webp) |
| Audit Mode | I entered Audit Mode and closed Sysprep while I prepared Windows. | [Initial Sysprep window](evidence/03-audit-mode/sysprep-dialog.webp) |
| Servicing | I installed VMware Tools. Windows Update showed two updates awaiting a restart. | [Update status](evidence/04-windows-updates/pending-restart.webp) |
| System volume | Encryption fell from 100% of used space to 0%. | [Before](evidence/05-bitlocker-verification/encrypted.png) · [After](evidence/05-bitlocker-verification/decrypted.png) |
| Generalisation | I observed automatic shutdown after running Sysprep. | Recorded observation only |
| Full clone | VMware completed the full clone. | [Clone wizard](evidence/06-template-cloning/full-clone.webp) |

The Sysprep screenshot shows the initial defaults. I did not capture the final shutdown settings, a separate VMware Tools installation result or the final update status.

The next check belongs to **04. Domain Join**. I will boot `CLIENT01` while the template remains off, check that Windows reaches OOBE and verify the workstation's identity before joining it to `lab.test`. A reader who already has a suitable Windows workstation can start there.
