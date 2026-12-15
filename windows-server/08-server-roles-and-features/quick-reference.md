# Server Roles and Features — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## 1. GUI navigation

| Task | Location |
| --- | --- |
| Inspect server health | Server Manager > Dashboard |
| Install roles or features | Manage > Add Roles and Features |
| Remove roles or features | Manage > Remove Roles and Features |
| Review installation or restart status | Notifications > Task Details |
| Open Windows Server Backup | `wbadmin.msc` |
| Open IIS Manager | `inetmgr` |
| Inspect website binding | Sites > Default Web Site > Bindings |
| Inspect content path | Default Web Site > Explore / Basic Settings |
| Inspect HTTP logging | Default Web Site > Logging |

## 2. Role, role service and feature

| Item | Meaning | Example |
| --- | --- | --- |
| Role | Main server function | AD DS, DNS, DHCP, IIS |
| Role service | Specific function within a role | File Server, HTTP Logging |
| Feature | Additional capability or support | Backup, BitLocker, RSAT |
| Management tool | Administration interface or utility | IIS Management Console |
| Dependency | Component required by another component | Depends on the selected role service |

| File and Storage role service | Purpose |
| --- | --- |
| Storage Services | Storage management |
| File Server | File sharing |
| BranchCache for Network Files | Cache network file content |
| Data Deduplication | Reduce duplicate stored data |
| DFS Namespaces | Logical shared-folder paths |
| DFS Replication | Replicate selected folders |
| File Server Resource Manager | Quotas, file screening and reporting |
| File Server VSS Agent Service | Support VSS backup of SMB share data |
| iSCSI Target Server | Provide block storage over IP |
| iSCSI Target Storage Provider | iSCSI storage management and snapshot support |
| Server for NFS | NFS file sharing |
| Work Folders | Synchronise work files |

## 3. Useful PowerShell commands


```powershell
Get-WindowsFeature
Get-WindowsFeature -Name Windows-Server-Backup
Get-WindowsFeature | Where-Object {$_.Installed -eq $true} |
    Format-Table DisplayName, Name, InstallState -AutoSize
Get-WindowsFeature -Name Web-* | Where-Object {$_.Installed -eq $true}
Get-WindowsFeature -Name Web-Dir-Browsing
```

Commands used for IIS removal:


```powershell
Uninstall-WindowsFeature -Name Web-Server -IncludeManagementTools -WhatIf
Uninstall-WindowsFeature -Name Web-Server -IncludeManagementTools
Get-WindowsFeature -Name Web-Server, Web-Mgmt-Console, Windows-Server-Backup, Storage-Services
```

Additional reference (installation through PowerShell was not performed in this lab):


```powershell
Install-WindowsFeature -Name Windows-Server-Backup -WhatIf
Install-WindowsFeature -Name Windows-Server-Backup
```

Use `-WhatIf` to preview supported changes; it is not a complete impact assessment. `-IncludeManagementTools` includes applicable administration tools. `-Restart` allows automatic restart when required; it was deliberately omitted in the removal exercise.

| Install state | Meaning |
| --- | --- |
| Installed | Component installed |
| Available | Not installed; installation payload available |
| Removed | Not installed; payload removed |

## 4. IIS configuration reference

| Item | Lab value |
| --- | --- |
| Server | 192.168.100.10 |
| Client | 192.168.100.1 |
| Protocol / port | HTTP / TCP 80 |
| Site binding | All Unassigned, empty host name |
| Website directory | `C:\inetpub\wwwroot` |
| Test URL | `http://192.168.100.10/lab.html` |
| Log directory | `%SystemDrive%\inetpub\logs\LogFiles` |
| Logging format | W3C, UTF-8 |

| Selected IIS component | Internal name |
| --- | --- |
| Web Server (IIS) | Web-Server |
| Default Document | Web-Default-Doc |
| HTTP Errors | Web-Http-Errors |
| Static Content | Web-Static-Content |
| HTTP Logging | Web-Http-Logging |
| Static Content Compression | Web-Stat-Compression |
| Request Filtering | Web-Filtering |
| IIS Management Console | Web-Mgmt-Console |
| Directory Browsing (not installed) | Web-Dir-Browsing |

## 5. HTTP logs and status codes

| Field | Meaning |
| --- | --- |
| date / time | UTC timestamp in W3C |
| s-ip / c-ip | Server / client IP |
| cs-method | HTTP request method |
| cs-uri-stem / cs-uri-query | Resource path / query |
| s-port | Server port |
| cs-username | Recorded user name |
| cs(User-Agent) / cs(Referer) | Client identification / referring URL |
| sc-status / sc-substatus | HTTP status / IIS substatus |
| sc-win32-status | Windows status |
| time-taken | Recorded duration in milliseconds |

| HTTP code | Meaning |
| --- | --- |
| 200 | OK (observed) |
| 301 | Permanent redirect |
| 400 | Bad request |
| 401 | Authentication required or unsuccessful |
| 403 | Forbidden |
| 404 | Not found (observed) |
| 500 | Internal server error |
| 503 | Service unavailable |

Win32 status 2 indicates file not found. Status 0 indicates no Win32 error recorded. `::1` is IPv6 loopback, equivalent in purpose to IPv4 `127.0.0.1`. A 404 response establishes that an HTTP response was received; it is not by itself evidence that the server is unreachable.

## 6. Troubleshooting reference

| Symptom | Check |
| --- | --- |
| Feature not returned | Correct internal Name, not only DisplayName |
| Restart pending | Finish the operation with a controlled restart and verify |
| Role temporarily missing from Dashboard | Refresh and verify with Get-WindowsFeature |
| HTTP connection fails | Site state, binding, listening port, network and firewall |
| HTTP 404 | URI, file existence, default document, IIS status and Win32 status |
| Browser Not secure | HTTP rather than HTTPS; check TLS configuration when relevant |
| Removal preview succeeds | Actual removal still required |

## 7. Final installation states

| Name | State |
| --- | --- |
| Storage-Services | Installed |
| Web-Server | Available |
| Web-Mgmt-Console | Available |
| Windows-Server-Backup | Available |

[Original HTTP log](logs/u_ex261215.log) · [Test HTML source reproduced from exercise](website/lab.html)
