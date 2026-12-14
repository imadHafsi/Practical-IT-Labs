# Disk and Storage Management

## Introduction

I added a separate virtual disk to SERVER1 to practise provisioning and resizing storage without changing the operating system partition. I used a test file and SHA-256 to check its integrity.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the exercises. The [quick reference](quick-reference.md) summarises the commands and concepts.

## Lab Objectives

- Inspect disks, partitions and volumes using Disk Management and PowerShell.
- Understand GPT, MBR and the Windows system partition layout.
- Provision a separate virtual data disk and create an NTFS volume.
- Extend and shrink a volume while retaining test data.
- Verify capacity, health and file integrity.

## Contents

- [Lab environment](#lab-environment)
- [Storage concepts](#1-storage-concepts)
- [Disk and Storage Administration](#2-disk-and-storage-administration)
- [Lessons learned](#3-lessons-learned)

## Lab environment

| Component | Configuration |
|---|---|
| Host | Aero, VMware Workstation |
| Guest | SERVER1, Windows Server 2025 Standard Evaluation (Desktop Experience) |
| System disk | Disk 0, 80 GiB virtual NVMe, GPT |
| Additional disk | Disk 1, 40 GiB virtual NVMe, GPT |
| Data volume | E: (Data), NTFS |

## 1. Storage concepts

### Disks, partitions and volumes

| Concept | Meaning |
|---|---|
| Disk | Physical or virtual block storage device |
| Partition | Defined region of a disk |
| Volume | Logical storage exposed to Windows, usually formatted with a file system |
| File system | Organises files, directories and associated metadata |

### GPT vs MBR

| Property | GPT | MBR |
|---|---|---|
| Partition scheme | Modern, uses GUIDs | Older partition table |
| Typical capacity limit | Much larger than 2 TiB | 2 TiB with 512-byte logical sectors |
| Primary partitions | Up to 128 in Windows | Four, or use an extended partition |
| Partition table redundancy | Primary and backup tables | No built-in backup table |
| UEFI Windows boot | Supported | Not the standard Windows UEFI boot layout |

### Windows system partitions

| Partition | Observed size | Purpose |
|---|---:|---|
| EFI System | 200 MiB | FAT32 partition containing UEFI boot files |
| Microsoft Reserved (MSR) | 16 MiB | Reserved for Windows partition management |
| C: | 79.02 GiB | NTFS operating system volume |
| Recovery | 786 MiB | Windows recovery environment partition |

Disk Management does not normally display the MSR partition in its graphical layout. I used `Get-Partition` to inspect it. Windows labels C: as Boot because it contains the running operating system, whereas the EFI System Partition contains the boot files.

### NTFS and allocation units

NTFS supports access control, journaling and other Windows storage features. The allocation unit (cluster) is the unit of allocation for ordinary non-resident file data. The Data volume used 4096-byte (4 KiB) clusters. For example, an ordinary uncompressed non-resident 5 KiB file needs two 4 KiB clusters. Small resident files, sparse files and compression can behave differently.

PowerShell uses binary units: `1GB` equals 1 GiB. Windows graphical tools often label these sizes GB or MB.

## 2. Disk and Storage Administration

I inspected Disk 0 using Disk Management and PowerShell. The disk was GPT and online, with an EFI System Partition (200 MiB), Microsoft Reserved Partition (16 MiB), C: (79.02 GiB, NTFS) and a recovery partition (approximately 786 MiB). D: was the mounted installation ISO, not a writable data volume.

I added a separate 40 GiB virtual NVMe disk. When I inspected it, it was already online and initialised as GPT, with a reserved partition and no usable data volume. I created a 20 GiB NTFS volume labelled Data using drive letter E:, leaving approximately 19.98 GiB unallocated. Keeping the data volume separate allowed me to practise partition changes without modifying the system volume.

I created `E:\LabData\Test.txt` with the text `LionraForge - Storage Extension Verification` and calculated its SHA-256 hash. I extended E: to 30 GiB and then shrank it to 25 GiB. The file remained readable after extension. The clearly visible hashes after extension and shrinking match:

```text
8DAC7B78EA92A54861715C0B7113757A19FCF5B11BAC337B53F4E2CEB6D397CF
```

The original pre-extension hash screenshot is partially obscured by the cursor, so I do not claim a fully independently readable three-way hash comparison. The later matching hashes verify unchanged test-file content across the shrink operation. This test does not constitute a backup or verify every file on the volume.

| Stage | E: size | Result |
|---|---|---|
| Creation | 20 GiB | Healthy, NTFS |
| Extension | 30 GiB | Healthy; test file readable |
| Shrink | 25 GiB | Healthy; matching post-extension SHA-256 |

The final Disk Management view showed 14.98 GiB unallocated. `Get-PartitionSupportedSize` reported minimum 3.05 GiB and maximum 39.98 GiB at the time of inspection. These values depend on the layout and filesystem; they are not universal limits.

### Practical evidence

**Initial system disk in Disk Management.**

![Initial system disk in Disk Management.](evidence/01-system-disk.webp)

**Initial disk, partition and volume inventory.**

![Initial disk, partition and volume inventory.](evidence/02-system-disk-powershell.webp)

**Additional disk with unallocated space.**

![Additional disk with unallocated space.](evidence/03-new-disk.webp)

**Both GPT virtual disks visible in PowerShell.**

![Both GPT virtual disks visible in PowerShell.](evidence/04-new-disk-powershell.webp)

**Initial 20 GB data partition and remaining unallocated space.**

![Initial 20 GB data partition and remaining unallocated space.](evidence/05-data-volume-20g.webp)

**E: NTFS volume properties and health.**

![E: NTFS volume properties and health.](evidence/06-data-volume-properties.webp)

**Test file creation and original hash, partially obscured by cursor.**

![Test file creation and original hash, partially obscured by cursor.](evidence/07-original-file-hash.webp)

**30 GB volume, readable test file and SHA-256.**

![30 GB volume, readable test file and SHA-256.](evidence/08-extended-30g.webp)

**25 GB volume and remaining unallocated space.**

![25 GB volume and remaining unallocated space.](evidence/09-shrunk-25g.webp)

**Final volume health, supported sizes and matching SHA-256.**

![Final volume health, supported sizes and matching SHA-256.](evidence/10-final-hash.webp)

## 3. Lessons learned

I confirmed the correct disk before making changes and inspected the supported partition sizes before shrinking. The minimum supported size is not simply the amount of data stored: filesystem metadata and unmovable files may restrict shrinking. Contiguous unallocated space after the volume permits extension in this layout. A test file hash verifies that file, not the whole volume; backups remain essential.