# Windows Server Installation and Configuration

## Introduction

After completing the networking labs, I moved to discover Windows Server administration.

I created a Windows Server 2025 virtual machine in VMware Workstation, installed the operating system and VMware Tools, explored Server Manager and established an initial configuration baseline. I then renamed the server, configured the time zone, installed initial updates and checked the activation status.

The [practical walkthrough](practical-walkthrough.md) explains how to reproduce the setup. The [quick reference](quick-reference.md) summarises the main concepts, tools and commands.

## Lab Objectives

- Understand Windows Server editions, installation options, roles and features.
- Create and configure a Windows Server virtual machine.
- Install Windows Server and VMware Tools.
- Explore Server Manager and establish an initial configuration baseline.
- Configure the hostname and time zone.
- Check activation, initial updates and security settings.

## Contents

- [Lab Environment](#1-lab-environment)
- [Windows Server vs Windows Client](#2-windows-server-vs-windows-client)
- [Editions and Installation Options](#3-editions-and-installation-options)
- [Roles and Features](#4-roles-and-features)
- [Virtual Machine and Installation](#5-virtual-machine-and-installation)
- [VMware Tools](#6-vmware-tools)
- [Server Manager and Initial Baseline](#7-server-manager-and-initial-baseline)
- [Initial Configuration](#8-initial-configuration)
- [Verification](#9-verification)
- [Lessons Learned](#10-lessons-learned)

## 1. Lab Environment

| Component | Configuration |
|---|---|
| Host | Gigabyte Aero 15, Intel Core i7-9750H |
| Hypervisor | VMware Workstation |
| Guest OS | Windows Server 2025 Standard Evaluation (Desktop Experience) |
| Virtual CPU | 2 vCPUs |
| Memory | 4 GB |
| System disk | 80 GB virtual NVMe |
| Server name | SERVER1 (after configuration) |
| Domain membership | WORKGROUP |

I used a standalone virtual machine so I could learn basic server administration independently of the enterprise Active Directory environment.

## 2. Windows Server vs Windows Client

Windows Server is designed to provide and administer services for other systems, while Windows client editions are primarily designed for end-user workloads. They share many management tools and operating system concepts, but their supported infrastructure roles differ.

| Capability | Windows Server | Windows 11 Pro |
|---|---|---|
| Join an AD domain | Yes, as a member server | Yes |
| Become an AD DS domain controller | Yes, after role installation and promotion | No |
| Host AD DS, DNS and DHCP server roles | Supported | Not supported as Windows Server roles |
| Local accounts, NTFS and PowerShell | Supported | Supported |

Installing Windows Server alone does not create a domain controller. At this stage SERVER1 remained in a workgroup.

## 3. Editions and Installation Options

Standard and Datacenter are editions; Server Core and Desktop Experience are installation options. These are separate decisions.

| Option | Main distinction |
|---|---|
| Standard | General-purpose server workloads; suitable for this lab |
| Datacenter | Additional datacenter capabilities and different virtualisation licensing rights |
| Server Core | No full desktop shell; administration through command-line and remote tools |
| Desktop Experience | Full graphical desktop and management tools |

I used Desktop Experience to practise GUI administration alongside PowerShell. Server Core can run AD DS without a full desktop interface. Evaluation media is intended for evaluation, not permanent production licensing.

![Available Windows Server editions](evidence/01-edition-selection.webp)

The setup screenshot shows all four choices, with the Core option highlighted at the time of capture. The later graphical Server Manager confirms that the installed system uses Desktop Experience; the screenshot alone does not establish which selection was submitted.

## 4. Roles and Features

A role provides a major server function, while a feature supplies supporting or additional capabilities. For example, AD DS, DNS Server and DHCP Server are roles. A single Windows Server can host multiple compatible roles, although production placement depends on security, availability and operational requirements.

## 5. Virtual Machine and Installation

I provisioned the VM with two virtual processors, 4 GB RAM and an 80 GB virtual NVMe disk. The following settings screenshot was captured later during networking configuration, but confirms the hardware allocation.

![VM hardware settings](evidence/06-vm-settings.png)

I used the Windows Server 2025 ISO from the [Microsoft Evaluation Center](https://www.microsoft.com/en-us/evalcenter/download-windows-server-2025). I booted the Windows Server installation media and selected the unallocated virtual disk as the installation destination. Windows Setup created the necessary system partitions automatically.

![Installation destination](evidence/02-installation-disk.webp)

After installation, Windows reached the graphical sign-in screen.

![First boot](evidence/03-first-boot.png)

## 6. VMware Tools

After installing Windows Server, I installed VMware Tools. In VMware Workstation, selecting **VM > Install VMware Tools** mounts the installer in the guest's virtual CD/DVD drive (D: in this lab).

VMware Tools improves display resolution and automatic resizing and supports drag and drop and copy and paste between the physical host and the virtual machine in both directions, provided the relevant Guest Isolation settings allow them. These are capabilities of VMware Tools, not separate tests recorded in this lab.

## 7. Server Manager and Initial Baseline

I opened Server Manager > Local Server to inspect the system before making changes.

![Initial local server properties](evidence/04-initial-server-properties.webp)


The baseline made it possible to compare the system before and after the initial changes rather than assuming that setup had configured everything correctly.

## 8. Initial Configuration

I renamed the server to SERVER1 to make its identity predictable, changed the time zone to Dublin and used temporary NAT networking to install initial Windows updates. I also checked activation. Consistent time settings make log interpretation easier.

![Configured local server properties](evidence/05-configured-server-properties.webp)

| Property | Before configuration | After configuration |
|---|---|---|
| Hostname | WIN-UTH09J5TB7Q | SERVER1 |
| Time zone | Pacific Time (US & Canada) | Dublin, Edinburgh, Lisbon, London |
| Updates | Never checked / never installed | Checked at 1:44 PM; installed at 2:02 PM, as displayed |
| Activation | Not activated | Activated |
| Workgroup | WORKGROUP | WORKGROUP |
| IPv4 | DHCP | DHCP |
| IPv6 | Enabled | Enabled |
| Firewall | Public: On | Public: On |
| Defender | Real-time protection: On | Real-time protection: On |
| Remote Management | Enabled | Enabled |
| Remote Desktop | Disabled | Disabled |
| IE Enhanced Security | On | On |

At this checkpoint IPv4 was still shown as DHCP-assigned. Static addressing and isolation will be covered in the next labs. The product identifier is masked in the evidence image. Activation does not mean the evaluation edition has a permanent licence, and the update timestamps do not prove that every available update was installed.

## 9. Verification

| Check | Expected | Actual | Evidence |
|---|---|---|---|
| OS installation | Graphical sign-in and management tools | Passed | [First boot](evidence/03-first-boot.png), [Server Manager](evidence/04-initial-server-properties.webp) |
| Hardware allocation | 2 vCPUs, 4 GB, 80 GB disk | Observed | [VM settings](evidence/06-vm-settings.png) |
| VMware Tools | Installed | Completed | — |
| Hostname | SERVER1 | Passed | [Final properties](evidence/05-configured-server-properties.webp) |
| Time zone | Dublin | Passed | [Final properties](evidence/05-configured-server-properties.webp) |
| Initial updates | Update activity recorded | Observed | [Final properties](evidence/05-configured-server-properties.webp) |
| Activation | Activated | Passed | [Final properties](evidence/05-configured-server-properties.webp) |
| Baseline security | Firewall and Defender on | Observed | [Final properties](evidence/05-configured-server-properties.webp) |

## 10. Lessons Learned

The installation is only the first part of deploying a server. Naming, time settings, update status and security checks are equally important when establishing a known baseline. VMware Tools provides useful integration between the host and guest, making everyday lab administration easier.

SERVER1 is now prepared for the networking and Windows Firewall lab. No domain controller or additional infrastructure role is claimed as implemented here.