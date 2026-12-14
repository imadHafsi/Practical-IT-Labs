# Disk and Storage Management — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

This walkthrough follows my storage exercises on SERVER1. Disk changes were performed through the GUI, with PowerShell used for inspection, test data and verification. Use a disposable lab disk and back up any important data before changing partitions.

## 1. Inspect the existing system disk

Press Win+R, enter `diskmgmt.msc`, and inspect Disk 0 and the mounted installation DVD (D:).

![Initial system disk](evidence/01-system-disk.webp)

Open PowerShell as Administrator and run:

```powershell
Get-Disk | Format-Table Number, FriendlyName, PartitionStyle, OperationalStatus, Size
Get-Partition | Format-Table DiskNumber, PartitionNumber, DriveLetter, Type, Size
Get-Volume | Format-Table DriveLetter, FileSystemLabel, FileSystem, HealthStatus, SizeRemaining, Size
```

![System disk inventory](evidence/02-system-disk-powershell.webp)

Disk 0 was an online 80 GiB GPT disk with four partitions, including the MSR not displayed in Disk Management. C: was healthy with 79.02 GiB capacity. Do not modify Disk 0 during the following exercises.

## 2. Add a separate virtual disk

Shut down SERVER1 normally. In VMware Workstation, open VM → Settings → Hardware → Add → Hard Disk.

| Setting | Value |
|---|---|
| Disk type | NVMe |
| Disk source | Create a new virtual disk |
| Maximum disk size | 40 GB |
| Allocate all disk space now | Unchecked |
| Storage | Store virtual disk as a single file |
| Proposed filename | SERVER1-Data.vmdk |

These are the original provisioning instructions; the screenshots verify the disk capacity and type, not every VMware wizard choice. Leaving preallocation unchecked allows the backing file to grow as needed rather than reserving the entire capacity immediately.

Start SERVER1 and open Disk Management. Identify the new empty 40 GiB disk by its capacity and disk number. If it is offline, bring it online. If it is not initialized, initialize only the new empty disk using GPT. In my lab it was already online and initialized when inspected.

![New disk](evidence/03-new-disk.webp)

Repeat the inventory commands from step 1.

![Both GPT disks](evidence/04-new-disk-powershell.webp)

Disk 1 contained a reserved partition of approximately 16 MiB and no data volume yet. Initializing a disk establishes a partition scheme; it does not format a data volume.

## 3. Create and format a 20 GiB volume

In Disk Management, right-click the unallocated space on Disk 1 and select New Simple Volume. Follow the wizard:

| Option | Value |
|---|---|
| Volume size | 20480 MB (20 GiB) |
| Drive letter | E: |
| File system | NTFS |
| Allocation unit size | Default |
| Volume label | Data |
| Quick format | Checked |
| File and folder compression | Unchecked |

Finish the wizard. Leave the remaining space unallocated for the extension experiment. D: was occupied by the installation DVD, so E: was selected for data.

![20 GiB data partition](evidence/05-data-volume-20g.webp)

Verify the partition and volume:

```powershell
Get-Partition -DiskNumber 1 | Format-Table PartitionNumber, DriveLetter, Type, Size
Get-Volume -DriveLetter E | Format-List
```

![Data volume properties](evidence/06-data-volume-properties.webp)

The volume was healthy, NTFS, with 4096-byte allocation units and approximately 19.98 GiB unallocated on Disk 1. The GUI crop does not show the drive letter, but the PowerShell output confirms E:.

## 4. Create test data and record its hash

Run these commands once in the new lab volume. Do not overwrite an existing file containing important data.

```powershell
New-Item -Path 'E:\LabData' -ItemType Directory
Set-Content -Path 'E:\LabData\Test.txt' -Value 'LionraForge - Storage Extension Verification'
Get-Content 'E:\LabData\Test.txt'
Get-FileHash 'E:\LabData\Test.txt' -Algorithm SHA256
```

![Original test file and hash](evidence/07-original-file-hash.webp)

Save the hash as text before resizing. A different encoding, punctuation or line ending can produce a different hash even when the displayed text looks similar. The original screenshot is partially obscured by the pointer.

## 5. Extend the volume from 20 to 30 GiB

In Disk Management, right-click Data (E:) → Extend Volume → Next. Select the available space on Disk 1, enter 10240 MB and finish. The expected capacity is 30 GiB. In this basic NTFS layout, extension is possible because unallocated space is immediately after E: on the same disk.

Verify the capacity, health, content and hash:

```powershell
Get-Volume -DriveLetter E | Select-Object DriveLetter, FileSystemLabel, FileSystem, HealthStatus, @{Name='SizeGB';Expression={[math]::Round($_.Size / 1GB, 2)}}
Get-Content 'E:\LabData\Test.txt'
Get-FileHash 'E:\LabData\Test.txt' -Algorithm SHA256
```

![Extension verification](evidence/08-extended-30g.webp)

The volume was healthy at 30 GiB and the file remained readable. Approximately 9.98 GiB remained unallocated (calculated from the earlier layout).

## 6. Shrink the volume from 30 to 25 GiB

Before shrinking, inspect the supported sizes:

```powershell
Get-PartitionSupportedSize -DriveLetter E | Select-Object @{Name='MinimumGB';Expression={[math]::Round($_.SizeMin / 1GB, 2)}}, @{Name='MaximumGB';Expression={[math]::Round($_.SizeMax / 1GB, 2)}}
```

The observed minimum was 3.05 GiB and maximum was 39.98 GiB. These limits can change as the filesystem changes.

Right-click Data (E:) → Shrink Volume. Enter 5120 MB as the amount to shrink, not the desired final size. Confirm that enough shrinkable space is available and click Shrink.

![Final disk layout](evidence/09-shrunk-25g.webp)

Repeat the volume and hash checks:

```powershell
Get-Volume -DriveLetter E | Select-Object DriveLetter, FileSystemLabel, FileSystem, HealthStatus, @{Name='SizeGB';Expression={[math]::Round($_.Size / 1GB, 2)}}
Get-FileHash 'E:\LabData\Test.txt' -Algorithm SHA256
```

![Final capacity and hash](evidence/10-final-hash.webp)

The final volume was healthy, 25 GiB, with 14.98 GiB unallocated. The post-extension and post-shrink SHA-256 hashes match exactly:

```text
8DAC7B78EA92A54861715C0B7113757A19FCF5B11BAC337B53F4E2CEB6D397CF
```

The visible characters of the pre-extension hash agree, but the cursor hides part of that earlier capture. The hash verifies the test file, not all volume contents.

## 7. Troubleshooting and optional PowerShell alternatives

If the new disk is missing, verify the VM hardware settings and use Action → Rescan Disks in Disk Management. If Extend Volume is unavailable, inspect the partition layout and whether unallocated space is contiguous and on the correct disk. If shrinking is limited, check supported sizes and remember that unmovable data and filesystem metadata can limit the operation.

The following are optional PowerShell alternatives, not additional operations performed in this lab. Use them instead of the corresponding GUI resize, only after confirming the correct disk, volume and supported bounds:

```powershell
Get-PartitionSupportedSize -DriveLetter E
# Choose only the intended target size for the current stage:
Resize-Partition -DriveLetter E -Size 30GB
# For the later shrink stage, check supported sizes again before using:
Resize-Partition -DriveLetter E -Size 25GB
```

Verify after each operation. Keep Disk 0 unchanged and retain E: at 25 GiB for future exercises. No additional storage changes are needed.