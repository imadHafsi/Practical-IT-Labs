# Preparing a reusable Windows Server template in VMware Workstation

I wanted to keep `SERVER1` available for my file sharing labs and avoid repeating the same Windows installation for every new VM. I made a full clone, removed the settings left by my earlier exercises and used Sysprep to prepare a copy for reuse.

The first clone had a different MAC address and **exactly the same Windows machine SID** as `SERVER1`. I checked again after the first boot of a VM created from the generalised template. This time the SID had changed, the built-in Administrator still had RID `500`, and VMware Tools was running.

[Follow the walkthrough](practical-walkthrough.md) · [Review the checks](quick-reference.md) · [See the final output](evidence/identity/identity.png)

> **Starting with a clean Windows Server?** You can skip this entire exercise. My next lab starts with a working standalone server. Renaming it, assigning a static address, configuring DNS and promoting it to a domain controller belong to that lab.

## The three machines I compared

| VMware name | What I used it for | Windows name at the time of the check | Ethernet MAC |
|---|---|---|---|
| `SERVER1` | Original workgroup server | `SERVER1` | `00-0C-29-9E-42-28` |
| `WS-Template` | Isolated copy before generalisation | `SERVER1` | `00-0C-29-43-70-2B` |
| `DC01` | First full clone started after generalisation | `WIN-08VFA730V94` | `00-0C-29-3E-51-05` |

I used the VMware tab and the MAC address to distinguish the first two machines during cleanup. Running `hostname` alone would have given me the same answer on both.

## What I verified

| Check | Observation | Evidence |
|---|---|---|
| Remove the extra disk | Windows started with the 80 GB system disk alone. | [Before](evidence/hardware/disk-before.webp) · [After](evidence/hardware/disk-after.webp) |
| Remove the test account | The local account disappeared. Its unloaded profile remained until I removed it separately. | [Account and profile](evidence/cleanup/cleanup.webp) · [Final profile check](evidence/cleanup/profile.webp) |
| Compare the original with the first clone | The local Administrator SIDs matched, including the machine-specific portion. | [Original](evidence/identity/original-sid.webp) · [First clone](evidence/identity/template-sid.webp) |
| Prepare the template | I selected Generalize, OOBE and Shutdown. I observed the automatic shutdown. | [Sysprep settings](evidence/identity/sysprep.webp) |
| Boot the new VM | I completed Windows setup. The system had a new machine SID and remained in `WORKGROUP`. | [Identity and network](evidence/identity/identity.png) · [VMware Tools](evidence/identity/tools.png) |

## What changed inside Windows

I extracted the machine SID from the local Administrator account. Its final component, `500`, identifies the built-in Administrator relative to the local account database.

| Observation | Machine SID | Administrator RID |
|---|---|---|
| Original and first clone | `S-1-5-21-1594157934-3827077868-3811643800` | `500` |
| New VM after first boot | `S-1-5-21-3736860243-236401197-398187521` | `500` |

The VMware name `DC01` describes the role I intend to give the VM. At this point Windows reported `PartOfDomain = False`. I measured the local machine SID here. A computer account in Active Directory has its own SID once that account exists.

## Scope and support

I tested one deployment from this template in an isolated home lab. I reused a copy of a server that had already been in service. Microsoft limits Sysprep support to image preparation and requires generalisation before capturing an image for deployment. Cleaning an existing installation does not make that earlier deployment a supported reference build.

For a repeatable deployment process, I would start with a fresh reference installation, customise it in Audit Mode, generalise it before capture and test a separate copy. I would also check the installed roles and protect the image from access to any retained data. A successful first boot establishes only the checks recorded above.

[Microsoft’s imaging support policy](https://learn.microsoft.com/en-us/troubleshoot/windows-server/setup-upgrade-and-drivers/windows-installations-disk-duplication) · [Sysprep overview](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/sysprep--system-preparation--overview)
