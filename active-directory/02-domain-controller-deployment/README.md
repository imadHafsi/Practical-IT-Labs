# 02. Domain Controller Deployment

I started with a Windows Server called `DC01`. By the end of the exercise, I could sign in as `LAB\Administrator` and query a directory that held that account. The computer name stayed the same throughout. What changed was **which system managed the account, which services the server provided and what other computers could discover on the network**.

I used Windows Server 2025 Standard Evaluation in VMware Workstation. I built one forest, one tree and one domain, all rooted at `lab.test`, with DC01 as the first writable domain controller. I used Server Manager for deployment and PowerShell to record the differences.

[Follow the lab with 18 screenshots](practical-walkthrough.md) · [Review the questions and worked examples](quick-reference.md)

## The three stages at a glance

I paused after installing the role because I wanted to find out exactly when Windows started acting as a domain controller. The middle column is the key to understanding the deployment.

| Observation | Standalone server | AD DS role installed | After promotion |
|---|---|---|---|
| Computer name | DC01 | DC01 | DC01 |
| Membership | WORKGROUP | WORKGROUP | lab.test |
| Administrator context | Local SAM | Local SAM | LAB domain |
| AD DS role | Available | Installed | Configured as the first DC |
| DNS Server | Available | Available | Running |
| NTDS | Not returned | Stopped, disabled | Running |
| KDC | Not returned | Stopped, disabled | Running |
| Netlogon service | Stopped, manual | Stopped, manual | Running |
| ADMIN$, C$, IPC$ | Present | Present | Present |
| SYSVOL and NETLOGON shares | Absent | Absent | Published |

## Stage 1. Windows Server in a workgroup

I began with a standalone machine on the host-only network `192.168.100.0/24`. I named it DC01 to describe its intended job. At this stage, Windows had no domain called `lab.test` to consult.

### Who checks a local password?

When I signed in as `DC01\Administrator`, the part before the backslash identified the computer responsible for the account. Windows used its local Security Accounts Manager (SAM) database. The result of `Get-LocalUser` showed that Administrator was enabled. Guest, DefaultAccount and WDAGUtilityAccount were disabled.

To see why this matters, imagine I created a local account called Ahmed on both PC01 and SERVER1. Each machine would assign its own security identifier (SID). Even if both names and passwords matched and Ahmed opened a share without another prompt, each server would still manage its own account. Disabling one would leave the other enabled.

In a domain, I can create one directory account and use it across joined computers. The file server still decides whether that identity can read or change a file. This distinction between authentication and authorisation becomes important when I introduce groups and shared folders.

### How could DC01 point to itself for DNS before DNS was installed?

I assigned `192.168.100.11/24` and entered the same address as the preferred DNS server. These fields answer different questions. The first gives the adapter its address. The second tells the DNS client where to send requests.

At this point the DNS client had a destination, but no DNS Server service on DC01 could answer those requests yet. I chose this arrangement because I was building the first DNS server for an isolated forest. For an additional DC in an existing domain, I would start with a DNS server that can already locate that domain.

[Inspect the original workgroup and SID](evidence/01-preparation/01-identity.png) · [Inspect the original roles, accounts, services and shares](evidence/02-installation/01-baseline.webp)

## Stage 2. Windows Server with AD DS installed

I selected **Active Directory Domain Services (AD DS)** in Add Roles and Features. Windows installed the components that run the directory and the tools I would use to manage it. I compared the result with my baseline before touching the promotion link.

| Question I asked | What I observed | What I concluded |
|---|---|---|
| Did the installation work? | AD-Domain-Services changed from Available to Installed. | Windows had added the role. |
| Did I create a domain? | The server still reported WORKGROUP and PartOfDomain was False. | I could still manage accounts locally through SAM. |
| Did I install DNS with AD DS? | DNS remained Available. | DNS would be installed through my later promotion choices. |
| Why could I see NTDS and KDC now? | Both appeared as Stopped with startup type Disabled. | The components existed, but my server had no configured directory to serve. |
| Was the domain ready to distribute policies? | Only ADMIN$, C$ and IPC$ appeared. | No domain policy or logon script shares had been published. |

This also answered a question I had about local users. I could still create `DC01\Ahmed` at this checkpoint. I would wait until promotion to create `LAB\Ahmed` as a directory user. These names illustrate two possible account authorities. I did not create Ahmed in this lab.

[Compare the installed role with the unchanged local users and shares](evidence/02-installation/04-roles-shares.webp)

### Why I left NTDS and KDC stopped

The role installation placed the service components and management tools on DC01. At that point, I had yet to supply a domain name, choose a forest or initialise a directory database. Starting services by hand would have skipped those decisions. I used the promotion wizard and compared the results again after restart.

![NTDS and KDC stopped while DC01 still belongs to WORKGROUP](evidence/02-installation/05-services-workgroup.png)


## Stage 3. Promoting DC01 and creating lab.test

The promotion wizard asked me which directory this server would host. I had no existing forest, so I chose **Add a new forest**. That one choice created the forest and its first domain together. The first domain is the **forest root domain**. It keeps that role even if I later replace the first server with another healthy DC in the same domain.

### What each wizard decision meant

| Decision | Why I chose it | What it means later |
|---|---|---|
| Forest and domain functional levels | I selected Windows Server 2025 for both. | I can add a 2025 DC. A 2022 file server could join as a member, but could not serve as a DC at these levels. |
| DNS Server | I wanted DC01 to host the records that clients use to find AD services. | A client must use a resolver that knows the private zone. |
| Global Catalog (GC) | The first DC of the forest must be a GC. The wizard locked the selection. | In a larger forest I could search other domains from a GC without keeping every attribute locally. |
| Writable DC | The first DC has to initialise the directory. | A read-only DC would need an existing writable source. |
| Directory Services Restore Mode (DSRM) | I set a separate recovery password. | If the directory were unavailable, I could use the recovery account in DSRM. |
| DNS delegation | My isolated lab had no parent DNS infrastructure that needed a referral to lab.test. | I continued without creating a delegation. |
| NetBIOS domain name | I accepted LAB. | It identifies the account authority in `LAB\Administrator`. |

[Review the promotion settings](evidence/03-promotion/06-review.webp) · [See the prerequisite check](evidence/03-promotion/07-prerequisites.webp)

### How I verified the change in identity

The login screen showed LAB after the reboot. I wanted stronger evidence than the label on the screen, so I compared the security identifier of my session with the Administrator object returned by Active Directory.

| Evidence | Value I recorded |
|---|---|
| Local account SID prefix before promotion | `S-1-5-21-3736860243-236401197-398187521` |
| Domain SID after promotion | `S-1-5-21-3736860243-236401197-398187521` |
| SID from both the signed-in session and the AD account | `S-1-5-21-3736860243-236401197-398187521-500` |
| Distinguished name | `CN=Administrator,CN=Users,DC=lab,DC=test` |

The prefix stayed the same in this first-DC deployment. The final component, `500`, identifies the built-in Administrator within that account authority. The matching full SIDs tied my session to the directory object. The initial local command returned only the prefix, so I kept that comparison separate from the two full SIDs captured after promotion.

[Before promotion](evidence/01-preparation/01-identity.png) · [After promotion](evidence/04-verification/02-domain-identity.png)

### What the two new shares revealed

I had seen the Netlogon service on DC01 before installing AD DS. The NETLOGON share appeared only after promotion. The service and the share have different jobs, and the paths showed me how SYSVOL and NETLOGON fit together.

| Share | Local path | What a client can find there |
|---|---|---|
| `\\DC01\SYSVOL` | `C:\Windows\SYSVOL\sysvol` | Domain folders containing policy files and scripts |
| `\\DC01\NETLOGON` | `C:\Windows\SYSVOL\sysvol\lab.test\SCRIPTS` | The scripts directory exposed directly |

![Four running services and both new shares with their local paths](evidence/04-verification/03-services-shares.png)

A useful consequence for troubleshooting is that a Group Policy object has data in two places. Its directory component lives in AD DS, and its files live under SYSVOL. A successful directory query alone cannot establish that a client can read the policy files.


## How the services work together

I saw four services running after restart. Each service has a distinct role in domain discovery, authentication or directory access.

| Windows service | Job | What it contributes |
|---|---|---|
| **DNS** · DNS Server | Publishes and answers queries for names and service records. | A client asks which hosts provide directory services for lab.test, then resolves the returned host name to an address. |
| **Netlogon** | Supports discovery of DCs and secure communication between domain members and DCs. | On the DC it registers service records. On a member, its DC Locator process helps select a suitable DC. |
| **NTDS** · Active Directory Domain Services | Maintains directory objects and answers directory operations. | Account attributes, group membership and computer identities are available to directory clients and authentication services. |
| **KDC** · Kerberos Key Distribution Center | Uses AD account information to issue Kerberos tickets. | A user obtains a ticket-granting ticket and can later request a ticket for a particular service. |

## Where the data lives

I selected three paths in the wizard. Two pointed to the same folder because the database and the transaction logs were stored together. They still serve different purposes.

| Item | Location in this lab | Example |
|---|---|---|
| Directory database | `C:\Windows\NTDS\ntds.dit` | User objects, group membership, computer accounts, OUs and GPO metadata. |
| Transaction logs | `C:\Windows\NTDS` | Records that allow the database engine to recover committed changes after an interruption. |
| SYSVOL | `C:\Windows\SYSVOL` | Policy files and scripts that computers can retrieve over SMB. |

**Why would a policy need two places?** Imagine I configure a policy to restrict Control Panel for Finance users. Its Group Policy Container (GPC) in AD holds properties such as the policy version. Its Group Policy Template (GPT) under SYSVOL holds the files that implement the setting. The client needs to find the applicable policy and read its files.

If I added DC02, AD replication would carry directory changes and DFS Replication (DFSR) would synchronise SYSVOL files. Seeing the same user on both servers would establish little about whether a particular script had arrived. This is why I checked the shares separately from my directory queries.

## What I can demonstrate from this build

I recorded the workgroup baseline, installed AD DS, created the forest, signed in with the domain Administrator account and queried AD DS. I confirmed the selected functional levels, saw the four services running and found both shares published locally.

The next exercise is to follow a DNS request from a workstation to DC01. Client discovery, policy application and replication between two controllers require separate demonstrations.

[Step-by-step evidence](practical-walkthrough.md) · [Worked examples and revision questions](quick-reference.md)
