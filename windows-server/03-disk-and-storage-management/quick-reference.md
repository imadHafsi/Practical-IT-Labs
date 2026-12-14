# Disk and Storage Management — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Storage concepts

| Term | Meaning |
|---|---|
| Disk | Physical or virtual block device |
| Partition | Region of a disk |
| Volume | Logical storage accessible to the OS |
| GPT | Modern partition scheme with backup table |
| MBR | Older scheme; typically limited to 2 TiB with 512-byte sectors |
| EFI System Partition | UEFI boot files |
| MSR | Reserved space for Windows partition management |
| Recovery partition | Windows recovery tools |
| NTFS | File system supporting permissions and journaling |
| Allocation unit | Cluster; observed size 4096 bytes |
| Unallocated space | Disk space not assigned to a partition |
| SHA-256 | File content digest used to compare integrity |

## Observed layout

| Component | Value |
|---|---|
| Disk 0 | 80 GiB GPT, system disk |
| C: | 79.02 GiB NTFS |
| D: | Installation DVD, UDF |
| Disk 1 | 40 GiB GPT, data disk |
| E: | 20 → 30 → 25 GiB, NTFS, Data |
| Final unallocated space | 14.98 GiB |
| Observed supported size range before shrink | 3.05–39.98 GiB |

PowerShell `1GB` means 1 GiB (1024 MiB). Disk Management often labels binary sizes GB and MB.

## GUI navigation

| Task | Path |
|---|---|
| Add virtual disk | VMware → VM Settings → Add → Hard Disk |
| Inspect disks | Win+R → `diskmgmt.msc` |
| Initialize empty disk | Right-click disk label → Initialize Disk |
| Create volume | Right-click unallocated space → New Simple Volume |
| Extend | Right-click data volume → Extend Volume |
| Shrink | Right-click data volume → Shrink Volume |

## Commands — read-only inspection

| Command | Purpose |
|---|---|
| `Get-Disk` | Disk state, size and partition scheme |
| `Get-Partition` | Partition layout, including MSR |
| `Get-Volume` | File system, capacity and health |
| `Get-PartitionSupportedSize -DriveLetter E` | Current supported resize bounds |
| `Get-Content E:\LabData\Test.txt` | Read test content |
| `Get-FileHash E:\LabData\Test.txt -Algorithm SHA256` | Compare file content digests |

## Configuration and test commands

`New-Item` creates the test directory; `Set-Content` writes or replaces file contents. The walkthrough records the actual test commands. `Resize-Partition -DriveLetter E -Size 30GB` is an optional alternative to GUI extension, not an additional verified experiment. Check the target and supported sizes first. The size parameter is the final size, not the amount to add.

## Troubleshooting

| Symptom | First checks |
|---|---|
| New virtual disk missing | VM hardware settings, Disk Management rescan |
| Disk offline or uninitialized | Confirm identity and whether it is genuinely new before making changes |
| Extend Volume unavailable | Check contiguous unallocated space on the same disk and supported file system |
| Limited shrink capacity | Check supported sizes, unmovable files and metadata |
| Hash differs | Check file contents, encoding and whether the file changed |
| Missing MSR in GUI | Inspect with Get-Partition |

Never initialize or format a disk containing required data. Confirm the correct disk before resizing and keep backups. A matching hash proves the compared file contents match to a very high degree of confidence; it is not a full-volume integrity check or backup.