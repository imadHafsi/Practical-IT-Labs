# Server Roles and Features

## Introduction

Installing a role or feature is only part of managing a Windows server. I also need to know which components are required, how to verify that they work and how to remove them without affecting unrelated services.

For this lab, I installed Windows Server Backup and configured IIS on SERVER1. I tested a simple website from my Aero laptop, examined the HTTP logs and verified the removal of both components.

[Practical walkthrough](practical-walkthrough.md) · [Quick reference](quick-reference.md)

## Lab objectives

- Understand server roles, role services and features.

- Inspect the installed and available roles and features.

- Install and remove a feature using Server Manager.

- Select IIS role services and distinguish management tools from runtime requirements.

- Verify local and network access to a web server and inspect HTTP logs.

- Preview and remove a server role using PowerShell and verify the final state.

## Lab environment

| Property | Configuration |
| --- | --- |
| Server | SERVER1 |
| Operating system | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Environment | Standalone VMware VM, WORKGROUP |
| Network | VMnet1, host-only |
| Server IP | 192.168.100.10 |
| Client | Aero, 192.168.100.1 |
| Administration | Administrator, Server Manager, PowerShell, IIS Manager |
| Exercise date | 15 December 2026 |

## 1. Server Manager

Server Manager provides an overview of managed servers, roles, services and management tools. Initially it showed one server, one server group and one role: File and Storage Services.

![dashboard](evidence/baseline/01-dashboard.webp)

## 2. Roles, role services and features

| Component | Purpose | Example |
| --- | --- | --- |
| Server role | Main function delivered by a server | Web Server (IIS) |
| Role service | Specific functionality within a role | HTTP Logging |
| Feature | Additional functionality or administrative support | Windows Server Backup |

A server can provide multiple roles. I inspected the available roles, expanded File and Storage Services and found Storage Services was the only installed component of the twelve listed role services. I also reviewed the features list, including .NET Framework 4.8, Defender, Windows PowerShell, RSAT, Group Policy Management and backup tools.

![storage role services](evidence/baseline/03-storage-role-services.webp)

## 3. Installing and removing Windows Server Backup

I selected Windows Server Backup in Add Roles and Features Wizard and reviewed the confirmation page. I left automatic restart disabled. Installation succeeded and I opened the backup console to verify that the administrative tool was available.

![backup installed](evidence/feature-management/03-backup-installed.webp)

![backup console](evidence/feature-management/04-backup-console.webp)

I verified its state using `Get-WindowsFeature -Name Windows-Server-Backup`. The result was Installed. I did not configure or test a backup or restore operation.

I removed the feature using Remove Roles and Features Wizard. Unlike installation, removal required a restart. Afterwards the feature returned to Available. A subsequent inventory of installed components confirmed that Storage Services remained installed.

![backup restart required](evidence/feature-management/08-backup-restart-required.webp)

![installed components](evidence/feature-management/14-installed-components.png)

## 4. Installing Web Server (IIS)

I chose IIS to practise role installation without introducing Active Directory, DHCP or DNS services into the existing lab network. The wizard offered IIS Management Console; it is an administrative tool, not a requirement for serving HTTP from the same computer.

I selected the basic static website components and excluded Directory Browsing because the exercise did not need it. FTP, application development and additional authentication role services were not selected.

![iis confirmation](evidence/iis-installation/04-iis-confirmation.webp)

Installation succeeded. Server Manager showed two roles. The selected components were later confirmed using PowerShell, including HTTP Logging and Request Filtering. Directory Browsing remained Available, not Installed.

![iis installed](evidence/iis-installation/05-iis-installed.webp)

## 5. Website configuration and network verification

I opened the default IIS page from Aero using `http://192.168.100.10`. The default website was running and IIS Manager showed its HTTP binding on port 80. The binding used All Unassigned IP addresses and an empty host name.

![default page aero](evidence/iis-verification/01-default-page-aero.webp)

![site bindings](evidence/iis-verification/03-site-bindings.webp)

The default website files were located in `C:\inetpub\wwwroot`. I added a separate HTML page without replacing the default page and opened `http://192.168.100.10/lab.html` from Aero.

![custom page](evidence/iis-verification/05-custom-page.webp)

The [test HTML source](website/lab.html) is reproduced from the exercise instructions. The browser displayed Not secure because this test used HTTP rather than HTTPS. No TLS configuration was performed.

## 6. HTTP log analysis

I inspected Logging in IIS Manager. Logging was enabled per site, using W3C format, UTF-8 encoding and log-file-only output in `%SystemDrive%\inetpub\logs\LogFiles`.

![logging configuration](evidence/iis-verification/06-logging-configuration.webp)

The [original IIS log](logs/u_ex261215.log) contains nine requests: six from Aero and three using IPv6 loopback (`::1`) on SERVER1. Five returned HTTP 200 and four returned HTTP 404.

| Time (UTC) | Client | Resource | HTTP status | Win32 status |
| --- | --- | --- | --- | --- |
| 16:49:29 | 192.168.100.1 | `/` | 200 | 0 |
| 16:56:25 | ::1 | `/` | 200 | 0 |
| 17:02:37 | 192.168.100.1 | `/lab` | 404 | 2 |
| 17:02:40 | 192.168.100.1 | `/lab.html` | 200 | 0 |

The last request recorded 49 ms in the `time-taken` field. The failed `/lab` request returned Win32 status 2 (file not found). The subsequent request for `/lab.html` succeeded. The server was reachable in both cases; the unsuccessful request was for a missing resource rather than a failure to establish connectivity. Other 404 responses involved the missing favicon and another requested path.

This was an actual log observation, not a simulated incident. The complete nine-request timeline is in the walkthrough.

## 7. Removing IIS using PowerShell

After verifying the website and collecting the log, I previewed removal with `-WhatIf`. The preview listed fourteen IIS entries, including the management console, and reported that a restart might be necessary. It did not perform removal.

![whatif removal](evidence/iis-removal/01-whatif-removal.webp)

I then ran `Uninstall-WindowsFeature -Name Web-Server -IncludeManagementTools`. The operation reported success and required a restart. I did not request an automatic restart in the command.

![removal restart required](evidence/iis-removal/02-removal-restart-required.webp)

After restarting, I verified the final installation states.

![final verification](evidence/iis-removal/03-final-verification.webp)

| Component | Final state |
| --- | --- |
| Storage Services | Installed |
| Web Server (IIS) | Available |
| IIS Management Console | Available |
| Windows Server Backup | Available |

## Results and limitations

I verified feature installation and removal through Server Manager, role installation with selected role services, actual local and remote HTTP access, log analysis and role removal through PowerShell.

The final check confirms the four targeted installation states; it does not establish that every file, service setting or firewall rule is identical to the original baseline. IIS content and logs may remain after removal. I did not test backup and recovery, HTTPS, advanced IIS authentication, or the absence of a listening HTTP endpoint after removal. No Active Directory role was installed during this exercise.
