# DC01 revision guide

[Overview](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Identify the stage from the evidence

I use these short cases for revision. I try to identify the stage before expanding the answer.

<details>
<summary>1. The computer is called DC01. Both roles are Available. Which account database handles a local sign-in?</summary>

**Standalone Windows Server.** DC01 is just a name at this point. Windows uses the computer's SAM for local accounts. A name such as `DC01\Administrator` tells me which computer owns the account. The static address and preferred DNS value do not install server roles.

</details>

<details>
<summary>2. AD DS is Installed, NTDS is Stopped, and PartOfDomain is False. Can I create a local user? Should I start NTDS?</summary>

**Role installed, promotion pending.** Local accounts are still available. I can create a local user here, but the account I want for the domain should be created in AD after promotion. I would select the promotion link and configure the directory. Manually starting NTDS would not create a forest.

</details>

<details>
<summary>3. Netlogon already existed on the standalone machine. Why did NETLOGON appear only later?</summary>

**One is a service, the other is an SMB share.** Get-Service can list the service before any domain exists. Get-SmbShare lists the directory published for scripts after SYSVOL is initialised. The share name NETLOGON points to a directory named SCRIPTS.

</details>

<details>
<summary>4. The login name still says Administrator. How do I establish which account I am using?</summary>

I check the authority before the backslash and the complete SID from `whoami /user`. I compare the latter with `Get-ADUser Administrator`. In my lab both queries identified the same account, ending in RID 500. The RID by itself would be insufficient because different domains can each have an Administrator with that RID.

</details>

<details>
<summary>5. All four services are running. What else can I check before saying the shares exist?</summary>

I check `Get-SmbShare` for SYSVOL and NETLOGON. If I saw only ADMIN$, C$ and IPC$, I would know the domain shares were missing at that moment. In my lab I saw both and recorded their local target paths.

</details>

## Deployment decisions

I used the first row. The others are planning examples.

| Goal | Wizard selection | New domain SID? |
|---|---|---|
| Start lab.test | Add a new forest | Yes |
| Add DC02 to lab.test | Add a domain controller to an existing domain | No |
| Create hr.lab.test | Add a new domain to an existing forest → Child Domain | Yes |
| Create company.test in the same forest | Add a new domain to an existing forest → Tree Domain | Yes |

The first **domain** is the forest root. Retiring the first DC correctly while another healthy DC serves that domain leaves the root unchanged. Each domain has its own SID. All trees in the forest share one schema. Extending the user class with an attribute such as `employeeParkingNumber` makes it available across the forest. Values still need to be assigned.

### Worked example using the same forest

Only the first row describes my deployment. The totals below accumulate as the example grows.

| Change | Forests | Trees | Domains | DCs | Domain SIDs |
|---|---:|---:|---:|---:|---:|
| DC01 creates lab.test | 1 | 1 | 1 | 1 | 1 |
| DC02 also serves lab.test | 1 | 1 | 1 | 2 | 1 |
| DC03 creates hr.lab.test | 1 | 1 | 2 | 3 | 2 |
| DC04 creates company.test in the same forest | 1 | 2 | 3 | 4 | 3 |

The suffix explains the tree count. `hr.lab.test` is a child of `lab.test`. The name `company.test` starts a separate DNS hierarchy. All four servers would still use one forest schema.

**Account identity.** A domain user's SID combines a domain SID and a relative identifier (RID). Replicating Ahmed to another DC in the same domain preserves that user's SID. Creating another Ahmed in the child domain produces a distinct identity, even if the usernames and RIDs match. Each DC also has its own computer account.

## Recall the promotion options

- **Functional levels** determine AD capabilities and compatible DC versions. Server 2022 and 2025 DCs can coexist at 2016 levels. There is no 2022 functional level.
- **DNS** provides discovery through SRV records. An address record locates a host. An SRV record identifies a server providing a particular service.
- **Global Catalog** holds the full domain replica for its own domain and a partial replica for other domains. Changes to a remote user require a writable DC for that user's domain.
- **RODC** supports branch deployments. Password Replication Policy controls which credentials may be cached. Read-only access does not protect a stolen disk from disclosure.
- **DSRM** provides recovery access when directory services are offline.

### Compatibility decisions

| Proposed system | At my 2025 levels | Why |
|---|---|---|
| Server 2022 as DC02 | Cannot be promoted | Its AD DS version does not support these levels. |
| Server 2025 as DC03 | Supported | It meets the DC version requirement. |
| Server 2022 as FS01 | Eligible as a member | Serving files does not require the DC role. |
| Windows 11 Pro as CLIENT01 | Eligible as a member | The edition supports traditional domain join. |

### Three support situations I reviewed

**Which DNS server should CLIENT01 use?** I would check its preferred DNS server. A client using `8.8.8.8` on this isolated network has no route to that public resolver. Even with internet access, the resolver would not host my private AD records. The lab client should query `192.168.100.11` for service records such as `_ldap._tcp.dc._msdcs.lab.test`.

**A helpdesk agent can find a user in another domain but cannot edit the account.** A GC can return attributes included in the partial attribute set. A write requires a writable DC for the user's domain and appropriate permissions. During a link outage, a search can still return the last replicated value.

**A branch lacks a secure server room.** An RODC can limit the credentials stored locally through its Password Replication Policy. Permitting caching does not establish that a password is already cached. If the branch loses connectivity, authentication through the RODC depends on the credentials it has available. A stolen server can still expose local data.

## Connect the services to the data

I use the example of a Finance policy that restricts Control Panel to remember the two halves of a GPO. This is a study example for a future multi-DC lab.

| What changes | Where it lives | How another DC receives it |
|---|---|---|
| Ahmed's department or group membership | Directory objects in AD DS | Active Directory replication |
| Group Policy Container (GPC) | Directory metadata for the policy | Active Directory replication |
| Group Policy Template (GPT) | Files under SYSVOL | DFS Replication |
| A logon script placed in the domain scripts folder | SYSVOL, also exposed through NETLOGON | DFS Replication |

If a user account appears on both DCs but a script differs, I would examine the file replication path. Seeing the account on both servers tells me little about the script.

| Component | How I remember it |
|---|---|
| SAM | Local accounts before promotion |
| NTDS | Windows service that runs AD DS |
| ntds.dit | Directory database under `%SystemRoot%\NTDS` |
| Transaction logs | Record transactions for database recovery |
| LDAP | Protocol for directory queries and updates |
| KDC | Issues Kerberos tickets |
| Netlogon service | Supports secure channels and DC registration |
| NETLOGON share | Exposes the scripts folder at `\\lab.test\NETLOGON` |
| SYSVOL share | Publishes policy files and scripts at `\\lab.test\SYSVOL` |

## Read-only command reminders

| Question | Command |
|---|---|
| Who signed in and with which SID? | `whoami /user` |
| What domain and forest exist? | `Get-ADDomain` and `Get-ADForest` |
| Which roles are installed? | `Get-WindowsFeature AD-Domain-Services, DNS` |
| Which services are running? | `Get-Service NTDS, DNS, KDC, Netlogon` |
| Which shares are published? | `Get-SmbShare` |


## Common terms I keep separate

| Pair | Distinction |
|---|---|
| DNS client and DNS Server | The adapter setting chooses where queries go. The server role provides answers. |
| DNS delegation and delegation of control | The former refers DNS queries to another zone. The latter grants administrative permissions over directory objects. |
| Role installation and promotion | The first supplies components. The second configures the directory and DC. |
| Netlogon and NETLOGON | I check the service with Get-Service and the shared folder with Get-SmbShare. |
| Transaction logs and event logs | AD DS uses transaction logs for database recovery. I use event logs to diagnose recorded failures. |
| DSRM and ordinary sign-in | DSRM supports offline recovery. I use my domain identity for day-to-day directory administration. |

## Questions that connect the concepts

**Why can DC02 have the same domain SID as DC01 but a different identity?**

Both controllers would host the same domain and return the same DomainSID from Get-ADDomain. Each server also has a separate computer object with its own SID. A user replicated to both servers remains one user.

**Why does an OU move affect some permissions and leave others unchanged?**

Moving Ahmed from Finance to HR can change which user policies apply and who has delegated authority to reset his password. His existing Finance security group membership can still grant file access. Moving the user object does not remove that membership. These are three independent decisions about policy scope, directory administration and file access.

**Could a Global Catalog replace a writable DC for another domain?**

A GC can help locate Mohamed in another domain. If his email is in the Partial Attribute Set, the GC can return its last replicated value. A password reset must reach a writable controller for his domain. Having permission to perform the reset and reaching a writable copy are separate requirements.

**Why do I need both a database and transaction logs?**

Suppose I create Ahmed and power is lost after the database engine commits the change but before every modified page reaches the database file. The engine can replay the committed changes recorded in the logs. The logs support recovery. They do not replace backups.

**Does a recovery password become my everyday Administrator password?**

No. The initial domain Administrator credential followed the local Administrator credential in this new forest. The DSRM password I set separately is for recovery when AD DS is offline.

**Which parts of a normal sign-in depend on which service?**

| Question | Component to remember |
|---|---|
| Which server provides directory services? | DC Locator uses DNS SRV records. |
| Where does the account live? | AD DS manages the object in ntds.dit. |
| What protocol can a directory client use to query it? | LDAP. |
| Who issues Kerberos tickets? | The KDC. |
| What supports the computer's secure channel? | Netlogon. |
| Who decides whether Ahmed can modify a shared file? | The file server evaluates effective share and NTFS permissions. |
| Where would I look for a domain logon script? | The NETLOGON share, backed by the scripts folder within SYSVOL. |

## Microsoft references

- [Installing AD DS and creating a forest](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/deploy/install-active-directory-domain-services--level-100-/)
- [How Windows locates a domain controller](https://learn.microsoft.com/en-us/troubleshoot/windows-server/identity/how-domain-controllers-are-located)
- [Kerberos Key Distribution Center](https://learn.microsoft.com/en-us/windows/win32/secauthn/key-distribution-center)
- [Group Policy storage](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/policy/group-policy-storage)

- [AD DS functional levels and compatibility](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/active-directory-functional-levels)
