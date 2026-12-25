# Deploying DC01 in a new forest

[Lab overview](README.md) · [Quick reference](quick-reference.md)

I started with a standalone Windows Server 2025 VM and local Administrator access. A fresh installation also works. I documented template preparation separately so that readers can begin here with an existing clean server.

**How I used this guide.** I worked in Server Manager for the installation and used Windows PowerShell on DC01 to capture the results. The checks are read-only. Promotion changes the server identity and triggers a restart.

| Checkpoint | What to capture before continuing |
|---|---|
| Before installing the role | Workgroup membership, local SID prefix, IP settings, roles and shares |
| Before selecting Promote | Role state, service startup types and unchanged membership |
| After restart | Signed-in identity, directory results, shares and event timestamps |

## Stage 1. Prepare standalone Windows Server

I set the computer name to `DC01` and checked its identity after restart. In Server Manager, the computer name under **Local Server** opens the system settings for renaming a server. I kept the machine in WORKGROUP.

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
(Get-LocalUser -Name "Administrator").SID.AccountDomainSid.Value
```

The first command returned `PartOfDomain = False`. The second displayed the common SID prefix for local accounts. I saved it for comparison after promotion.

![Identity](evidence/01-preparation/01-identity.png)

In **Ethernet0 Properties → Internet Protocol Version 4 (TCP/IPv4)**, I assigned `192.168.100.11`, mask `255.255.255.0`, and preferred DNS `192.168.100.11`. I left the gateway and alternate DNS empty. I checked the active settings with `ipconfig /all`.

I chose a stable address because clients will use DC01 for DNS. Setting the preferred DNS address tells the client where to send queries. The DNS Server role came later during promotion.

I used **Server Manager → Local Server → Ethernet0** to reach the adapter settings. To reproduce this on another subnet, choose an unused address on that subnet and adjust the examples below. A blank gateway works here because both endpoints are local.

| Field in ipconfig /all | Value on DC01 | Why I checked it |
|---|---|---|
| DHCP Enabled | No | The guest had a manually assigned IPv4 address. |
| IPv4 Address | 192.168.100.11 | This address would remain stable when DC01 began hosting DNS. |
| Subnet Mask | 255.255.255.0 | Both .1 and .11 were in the same subnet. |
| Primary DNS Suffix | Blank | I captured the original setting before creating lab.test. |
| DNS Servers | 192.168.100.11 | I confirmed the client setting independently of the DNS role. |

![Ipv4](evidence/01-preparation/03-ipv4.webp)
![Ipconfig](evidence/01-preparation/02-ipconfig.png)

### Capture the standalone server baseline

I ran these checks before installation and again before promotion.

```powershell
Get-WindowsFeature AD-Domain-Services, DNS
Get-LocalUser | Select-Object Name, Enabled
Get-SmbShare | Select-Object Name, Path
Get-Service -Name NTDS, DNS, KDC, Netlogon -ErrorAction SilentlyContinue |
    Select-Object Name, Status, StartType
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
```

Both roles initially showed **Available**. The only shares were ADMIN$, C$ and IPC$. The service query returned only Netlogon. I used SilentlyContinue because some service names were absent. An omitted service and a service marked Stopped are different observations.

| Command | How I read the output |
|---|---|
| Get-WindowsFeature | Available means the role can be installed. Installed tells me the role components are present. |
| Get-LocalUser | Only Administrator was enabled. Guest, DefaultAccount and WDAGUtilityAccount were disabled. |
| Get-SmbShare | ADMIN$ pointed to Windows, C$ to the volume root, and IPC$ had no ordinary folder path. |
| Get-Service | Status tells me whether a service is running now. StartType tells me how Windows is configured to start it. |
| Get-CimInstance | The Domain field can display a workgroup name. I read it together with PartOfDomain. |

![Baseline](evidence/02-installation/01-baseline.webp)

## Stage 2. Install AD DS and pause before promotion

In **Server Manager → Manage → Add Roles and Features**, I selected role-based installation, chose DC01 and selected **Active Directory Domain Services**. I accepted the management tools, including Group Policy Management and the Active Directory PowerShell module. I reviewed the selection and clicked **Install**.

### What the Add Features prompt included

| Tool | When I would use it |
|---|---|
| Group Policy Management | Create, edit and link GPOs. |
| Active Directory module for Windows PowerShell | Query domain settings, users and forest details, as I did after restart. |
| Active Directory Administrative Center | Browse and manage directory objects graphically. |
| AD DS snap-ins and command-line tools | Work with consoles such as Active Directory Users and Computers. |

I left **Include management tools** selected. The confirmation page gave me a record of what I had requested before any change took effect.

![Required tools](evidence/02-installation/02-required-tools.webp)
![Selections](evidence/02-installation/03-selections.webp)

### Repeat the baseline before opening the promotion wizard

I ran the same five queries again. This checkpoint is easy to miss because the notification to promote the server is already visible. To reproduce the comparison, save the output here before selecting that link.

After installation, AD DS showed **Installed** and DNS remained **Available**. NTDS and KDC were stopped and disabled. Local users were still visible, the share list was unchanged and the server was still in WORKGROUP. I proceeded to promotion without starting the services manually.

![Roles shares](evidence/02-installation/04-roles-shares.webp)
![Services workgroup](evidence/02-installation/05-services-workgroup.png)

## Stage 3. Promote DC01 and create the forest

From the Server Manager notification, I selected **Promote this server to a domain controller**. I chose **Add a new forest** and entered `lab.test`. This was the first domain in the forest.

I decided which operation to select by asking two questions. Does the forest already exist? If it does, am I adding a server to an existing domain or creating another domain? In this lab the answer to the first question was no. The [worked expansion example](quick-reference.md#deployment-decisions) covers the other choices.

| Choice in Deployment Configuration | Situation where I would use it |
|---|---|
| Add a domain controller to an existing domain | I already have `lab.test` and want a second DC with a replica of that domain. |
| Add a new domain to an existing forest | I want another domain with its own SID, either a child such as `hr.lab.test` or a new tree such as `company.test`. |
| Add a new forest | I am starting the first directory. This is the operation I used on DC01. |

![New forest](evidence/03-promotion/01-new-forest.webp)

I chose Windows Server 2025 for both functional levels. This suits my single 2025 DC. A design with both Server 2022 and 2025 domain controllers would require the 2016 functional levels. Member servers and workstations have different compatibility requirements.

I kept DNS selected. The wizard required the first DC to be a Global Catalog and writable. I set a separate Directory Services Restore Mode (DSRM) password for recovery. I kept credentials out of the evidence.

### Reading the Domain Controller Options page

I considered the following before continuing.

1. **Which systems must become DCs?** A functional level limits supported DC versions and the directory features available. I had a single 2025 DC. I would have chosen 2016 levels if a second DC had to run Windows Server 2022.
2. **Where will clients find this domain?** I kept DNS selected so the wizard would install the service on DC01. This is the server address I had already entered under IPv4 properties.
3. **Which boxes were fixed?** Global Catalog was selected and read-only was unavailable for this new forest. A disabled control can reflect a required setting.
4. **Which password will I need after restart?** The two DSRM fields configure the recovery password. Normal sign-in uses the Administrator account described on the Review Options page.

![Dc options](evidence/03-promotion/02-dc-options.webp)

### Interpret the DNS delegation warning

The wizard could not create a delegation in the parent zone. My isolated lab had no existing parent DNS infrastructure serving `test` that needed to refer queries to DC01. I continued without delegation. In an existing hierarchy I would check how clients outside the new zone locate it.

For comparison, if an existing DNS server managed `company.test` and another server hosted `hr.company.test`, a delegation in the parent could direct resolvers to the child zone's name servers. That is a DNS routing decision. Giving a helpdesk group permission to reset passwords in an OU is a separate use of the word delegation.

![Delegation](evidence/03-promotion/03-delegation.webp)

### Review the paths and promote

I accepted `LAB` as the short domain name and retained the default storage paths.

I used the following naming check before proceeding.

| Name | What it identifies |
|---|---|
| `DC01` | Computer name I set before installation |
| `lab.test` | Full DNS name of the domain |
| `DC01.lab.test` | Expected fully qualified host name after promotion |
| `LAB` | Short NetBIOS domain name |
| `LAB\Administrator` | Domain-qualified sign-in name |

![Netbios](evidence/03-promotion/04-netbios.webp)

| Folder | What I expected to find |
|---|---|
| `C:\Windows\NTDS` | Directory database ntds.dit and transaction logs |
| `C:\Windows\SYSVOL` | Domain policy files and scripts |

Although the wizard listed the same folder twice, the database and log files have different jobs. AD DS records transactions in logs to support recovery if the server stops before it writes all changed database pages to disk. Windows Event Viewer serves a different purpose. I used its event records later to understand service failures.

I kept the defaults for a small lab. This screen documents the paths selected in the wizard. I did not open or modify the live database.

![Paths](evidence/03-promotion/05-paths.webp)

I reviewed the forest name, DNS selection, Global Catalog and storage paths. The wizard indicated that the initial domain Administrator password would match the existing local Administrator password. DSRM uses its own recovery credential.

![Review](evidence/03-promotion/06-review.webp)

The prerequisite checks passed with the delegation warning. I clicked **Install** and allowed DC01 to restart.

![Prerequisites](evidence/03-promotion/07-prerequisites.webp)

## After restart. Verify the domain identity and services

Server Manager displayed `lab.test` and the original static address. I used the session identity as evidence of who signed in.

![Server manager](evidence/04-verification/01-server-manager.webp)

```powershell
whoami
whoami /user
Get-ADDomain | Select-Object Name, DNSRoot, NetBIOSName, DomainMode, DomainSID
Get-ADUser -Identity Administrator |
    Select-Object Name, SamAccountName, SID, DistinguishedName, Enabled
Get-ADForest | Select-Object Name, RootDomain, ForestMode, Domains, GlobalCatalogs
```

I matched the SID from `whoami /user` to the enabled Administrator object in `CN=Users,DC=lab,DC=test`. The domain SID matched the local account SID prefix I recorded before creating this forest. The Administrator RID was 500. I would not use this observation to identify a newly added DC in an existing domain.

The output confirmed `Windows2025Domain` and `Windows2025Forest`. The screenshot ends at ForestMode, so I used the wizard review as evidence of the selected GC option.

### Reading the results line by line

| Output | Interpretation |
|---|---|
| `lab\administrator` | The session used the short domain name LAB. Letter case made no difference here. |
| `Name = lab`, `DNSRoot = lab.test` | The short directory name and full DNS domain name appear as separate properties. |
| `NetBIOSName = LAB` | This matches the prefix in the sign-in name. |
| `Enabled = True` | The Administrator object returned by AD was enabled. |
| `CN=Administrator,CN=Users,DC=lab,DC=test` | I read the path from the account outwards. Users is the default container. DC here means domain component. |
| `RootDomain = lab.test` | This is the first domain in the forest. The server name remains DC01. |

The initial domain Administrator password came from the local Administrator account during this new-forest operation. If directory services become unavailable, the recovery credential I set in the wizard serves a different purpose. It allows access in DSRM.

![Domain identity](evidence/04-verification/02-domain-identity.png)

```powershell
Get-Service NTDS, DNS, KDC, Netlogon
Get-SmbShare | Select-Object Name, Path
```

All four services were running. SYSVOL pointed to `C:\Windows\SYSVOL\sysvol`. NETLOGON exposed the `lab.test\SCRIPTS` subfolder through its own share name.

| Service | What running means for this deployment | What I would test separately |
|---|---|---|
| NTDS | AD DS has started. | Can I query a directory object? My Administrator query succeeded. |
| DNS | The server process has started. | Can a client resolve the AD service records? |
| KDC | The Kerberos ticket service has started. | Can a domain client obtain the tickets it needs? |
| Netlogon | The service supporting domain operations has started. | Can a member establish its secure channel? |

The share list showed local publication. To demonstrate access from a member workstation I would need a separate client-side test.

![Services shares](evidence/04-verification/03-services-shares.png)


### Read the evidence as a sequence

| What I wanted to establish | Evidence I used | Limit of that observation |
|---|---|---|
| The role was installed | Get-WindowsFeature at the middle checkpoint | A role can be installed before the directory exists. |
| The current session used a domain account | whoami /user and Get-ADUser returned the same SID | One sign-in on DC01 does not demonstrate a client join. |
| This was the root domain | Get-ADForest returned lab.test as RootDomain | Forest information does not verify each service. |
| The DC was publishing domain content | Get-SmbShare exposed SYSVOL and NETLOGON | Publication alone does not demonstrate a particular user's access. |

If I were revising this exercise from screenshots alone, I would begin with [the role installation results](evidence/02-installation/05-services-workgroup.png), then compare them with [the domain identity](evidence/04-verification/02-domain-identity.png) and [the final share list](evidence/04-verification/03-services-shares.png). Together they show when the account authority and the server's responsibilities changed.

[Return to the explanation](README.md) · [Test my understanding](quick-reference.md)
