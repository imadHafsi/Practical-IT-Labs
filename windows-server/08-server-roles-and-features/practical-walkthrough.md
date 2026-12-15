# Server Roles and Features — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

The exercise uses SERVER1 and the Aero host on the existing isolated VMware network. Use an administrator account. Record the original state before changing roles and features. In production, review dependencies and arrange an appropriate maintenance window before removing roles or restarting a server.

## 1. Inspect Server Manager

Open Server Manager > Dashboard. Inspect Roles and Server Groups, Manageability and the Manage and Tools menus. Initially one role was displayed: File and Storage Services.

![dashboard](evidence/baseline/01-dashboard.webp)

## 2. Explore roles, role services and features

In Server Manager select Manage > Add Roles and Features. Continue through Before You Begin, choose Role-based or feature-based installation and select SERVER1 from the server pool. On Server Roles, inspect the available roles without selecting them yet.

![server roles](evidence/baseline/02-server-roles.webp)

Expand File and Storage Services and File and iSCSI Services. Storage Services was installed; the other eleven role services were not selected.

![storage role services](evidence/baseline/03-storage-role-services.webp)

Click Next to inspect Features. A checked Installed entry indicates an installed component; a filled square indicates a partially installed group in this view. The following screenshots record the available and installed features before the exercise.

![features top](evidence/baseline/04-features-top.webp)

![features middle](evidence/baseline/05-features-middle.webp)

![features bottom](evidence/baseline/06-features-bottom.webp)

## 3. Install Windows Server Backup using the GUI

1. In Features, select Windows Server Backup and click Next.
2. Review Confirmation. Only Windows Server Backup was listed. Leave automatic restart unchecked.
3. Click Install and inspect Results.

![backup confirmation](evidence/feature-management/01-backup-confirmation.webp)

![backup install progress](evidence/feature-management/02-backup-install-progress.webp)

![backup installed](evidence/feature-management/03-backup-installed.webp)

The installation succeeded on SERVER1. No restart request was displayed. Confirmation also provides options to export configuration settings or specify an alternate source path; neither was used in this exercise.

Close the wizard and open Server Manager > Tools > Windows Server Backup (or run `wbadmin.msc`). The console opened, with no backup status or next backup time displayed. Azure backup was not configured; this was not an installation failure.

![backup console](evidence/feature-management/04-backup-console.webp)

Verify the installed feature from PowerShell:


```powershell
Get-WindowsFeature -Name Windows-Server-Backup
```

![backup powershell installed](evidence/feature-management/05-backup-powershell-installed.webp)

The state was Installed. No backup job or recovery test was configured.

## 4. Remove the feature and verify the baseline

Close the backup console. Open Server Manager > Manage > Remove Roles and Features. Select SERVER1, leave Server Roles unchanged, and clear Windows Server Backup in Features. Continue through Confirmation and select Remove.

![backup deselected](evidence/feature-management/06-backup-deselected.webp)

![backup removal progress](evidence/feature-management/07-backup-removal-progress.webp)

![backup restart required](evidence/feature-management/08-backup-restart-required.webp)

The wizard required a restart to finish removal. Server Manager displayed the pending operation. The role count later briefly showed zero while the dashboard was updating; this was not proof that the storage role had been removed.

![dashboard pending](evidence/feature-management/09-dashboard-pending.webp)

![removal notification](evidence/feature-management/10-removal-notification.webp)

![dashboard refresh](evidence/feature-management/11-dashboard-refresh.webp)

Restart SERVER1 if prompted. After the restart and dashboard refresh, File and Storage Services was visible again.

![dashboard restored role](evidence/feature-management/12-dashboard-restored-role.webp)

I initially attempted to query `Windows-Server-Backup, FS-Storage-Service`. The latter was an incorrect internal name, so only the backup entry appeared. Its state was Available.

![backup available](evidence/feature-management/13-backup-available.webp)

I then listed installed components to identify the correct name and verify the storage baseline:


```powershell
Get-WindowsFeature |
    Where-Object {$_.Installed -eq $true} |
    Format-Table DisplayName, Name, InstallState -AutoSize
```

![installed components](evidence/feature-management/14-installed-components.png)

The inventory returned fourteen entries, including File and Storage Services and `Storage-Services`, but not Windows Server Backup. Available means not installed with installation payload available; it differs from Removed, where the payload has been removed from the component store.

## 5. Select IIS and inspect role services

Open Add Roles and Features again, select Role-based or feature-based installation and SERVER1. Select Web Server (IIS). The wizard offers IIS Management Console under Management Tools. Keep Include management tools selected and click Add Features. These tools help administer IIS; the console does not have to reside on the web server for HTTP serving to work.

![management tools](evidence/iis-installation/01-management-tools.webp)

Continue through Features and the IIS introduction to Role Services. Inspect the default selections and the optional components.

![role services http](evidence/iis-installation/02-role-services-http.webp)

![role services security](evidence/iis-installation/03-role-services-security.webp)

For this static website exercise I cleared Directory Browsing and kept Default Document, HTTP Errors, Static Content, HTTP Logging, Static Content Compression, Request Filtering and IIS Management Console. I did not select FTP or application development components. Installing Directory Browsing is distinct from enabling directory listing at a site; I excluded it because it was not needed.

Click Next and check Confirmation. Leave automatic restart unchecked.

![iis confirmation](evidence/iis-installation/04-iis-confirmation.webp)

Click Install. The wizard reported installation succeeded on SERVER1. Close it and inspect the Dashboard; IIS and File and Storage Services were now displayed.

![iis installed](evidence/iis-installation/05-iis-installed.webp)

![dashboard two roles](evidence/iis-installation/06-dashboard-two-roles.webp)

## 6. Verify website access and inspect IIS Manager

On Aero, open `http://192.168.100.10` in a browser. The IIS welcome page appeared, confirming HTTP access to SERVER1 from another computer on VMnet1.

![default page aero](evidence/iis-verification/01-default-page-aero.webp)

On SERVER1 open Server Manager > Tools > Internet Information Services (IIS) Manager, or run `inetmgr`. Expand SERVER1 > Sites > Default Web Site. Inspect the Features View and Actions pane. Stop was available and Start unavailable, consistent with the website running.

![iis manager](evidence/iis-verification/02-iis-manager.webp)

Under Actions > Bindings, inspect the existing entry. It uses HTTP, port 80, All Unassigned (`*`) and no host name. Do not change the binding. All Unassigned is not a guarantee of internet reachability; network and firewall configuration still apply.

![site bindings](evidence/iis-verification/03-site-bindings.webp)

Close the binding dialog without saving changes. Inspect the website folder `C:\inetpub\wwwroot` using File Explorer or Explore in IIS Manager. The screenshot shows the default HTML and PNG files with extensions hidden. Their expected default names are `iisstart.htm` and `iisstart.png` (the latter also appears in the actual HTTP log).

![website files](evidence/iis-verification/04-website-files.webp)

## 7. Create a test HTML page

Open Notepad as Administrator. Create the following page and save as `C:\inetpub\wwwroot\lab.html`, using All files and UTF-8. Do not overwrite the default IIS content.


```html
<!DOCTYPE html>
<html>
<head>
    <title>LionraForge - IT Lab</title>
</head>
<body>
    <h1>Welcome to LionraForge</h1>
    <h2>Windows Server IIS Lab</h2>

    <p>Server: SERVER1</p>
    <p>IP Address: 192.168.100.10</p>
    <p>Web Server: Microsoft IIS</p>
</body>
</html>
```

The [HTML source](website/lab.html) included here reproduces the content supplied in the exercise; the original server file was not exported separately. On Aero open `http://192.168.100.10/lab.html`.

![custom page](evidence/iis-verification/05-custom-page.webp)

The page displayed successfully. The Not secure indicator corresponds to the HTTP connection; HTTPS was not configured.

## 8. Inspect and analyse IIS logs

In IIS Manager select Default Web Site > Logging. Inspect the format, directory, encoding and log event destination without changing them. The observed configuration was W3C, UTF-8, per-site logging and Log file only, with `%SystemDrive%\inetpub\logs\LogFiles` as the directory. A schedule-based rollover was selected; its detailed interval was not captured.

![logging configuration](evidence/iis-verification/06-logging-configuration.webp)

Open View Log Files or navigate to the configured directory and inspect the relevant site's log file. I collected [u_ex261215.log](logs/u_ex261215.log), which records IIS 10.0 and the W3C `#Fields` header. Use that header to interpret the columns. W3C timestamps are UTC.

| Time (UTC) | Server IP | Client IP | URI | HTTP | Substatus | Win32 | ms |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 16:49:29 | 192.168.100.10 | 192.168.100.1 | `/` | 200 | 0 | 0 | 175 |
| 16:49:29 | 192.168.100.10 | 192.168.100.1 | `/iisstart.png` | 200 | 0 | 0 | 12 |
| 16:49:29 | 192.168.100.10 | 192.168.100.1 | `/favicon.ico` | 404 | 0 | 2 | 67 |
| 16:56:25 | ::1 | ::1 | `/` | 200 | 0 | 0 | 72 |
| 16:56:25 | ::1 | ::1 | `/iisstart.png` | 200 | 0 | 0 | 247 |
| 16:56:25 | ::1 | ::1 | `/favicon.ico` | 404 | 0 | 2 | 97 |
| 17:02:32 | 192.168.100.10 | 192.168.100.1 | `/مضلا` | 404 | 0 | 2 | 52 |
| 17:02:37 | 192.168.100.10 | 192.168.100.1 | `/lab` | 404 | 0 | 2 | 44 |
| 17:02:40 | 192.168.100.10 | 192.168.100.1 | `/lab.html` | 200 | 0 | 0 | 49 |

All nine requests used GET and port 80, with no username recorded. Five requests succeeded and four returned 404. The three IPv6 loopback requests demonstrate local access. The six other requests originated from Aero. `time-taken` is IIS's recorded request duration in milliseconds, not a ping measurement.

The requests for `/lab` and `/lab.html` were three seconds apart. The first returned 404.0 with Win32 status 2 (file not found); the second returned 200.0 with status 0. This distinguishes a missing resource from a network connectivity failure. Missing `/favicon.ico` is not evidence that the site itself is down. The reason for the other requested path was not independently established.

## 9. Verify IIS components using PowerShell


```powershell
Get-WindowsFeature -Name Web-* |
    Where-Object {$_.Installed -eq $true} |
    Format-Table DisplayName, Name, InstallState -AutoSize

Get-WindowsFeature -Name Web-Dir-Browsing
```

![iis powershell verification](evidence/iis-verification/07-iis-powershell-verification.webp)

Fourteen IIS entries were installed, including parent groups. Directory Browsing was Available. This verified the installation selection rather than assuming it from the GUI.

## 10. Preview and remove IIS using PowerShell

Close IIS Manager. Preview removal before modifying the server:


```powershell
Uninstall-WindowsFeature -Name Web-Server -IncludeManagementTools -WhatIf
```

![whatif removal](evidence/iis-removal/01-whatif-removal.webp)

The preview listed fourteen IIS entries. Success was True, Restart Needed was Maybe and Exit Code was Success. This only describes the preview; it is not evidence of actual removal. The preview does not guarantee that applications will be unaffected.

Execute the removal without `-WhatIf` and without `-Restart`:


```powershell
Uninstall-WindowsFeature -Name Web-Server -IncludeManagementTools
```

![removal restart required](evidence/iis-removal/02-removal-restart-required.webp)

Success was True, Restart Needed was Yes, and the Exit Code display was truncated (`SuccessRest...`). PowerShell explicitly required a restart to finish the operation. Save work and restart SERVER1, not the physical host. The equivalent PowerShell restart command is `Restart-Computer`; the exact restart method was not recorded.

## 11. Final verification

After the restart, verify the targeted components:


```powershell
Get-WindowsFeature -Name Web-Server, Web-Mgmt-Console, Windows-Server-Backup, Storage-Services
```

![final verification](evidence/iis-removal/03-final-verification.webp)

Storage Services remained Installed. Web Server (IIS), IIS Management Console and Windows Server Backup were Available. This confirms removal of the targeted components. Do not manually delete `inetpub` as part of this exercise. Website data, logs and other configuration remnants were not separately audited after removal. No further HTTP connectivity test was recorded after the removal.
