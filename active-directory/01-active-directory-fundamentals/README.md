# 01. Active Directory Fundamentals

I could edit a file on SERVER1. When I opened the same folder from AERO as `SERVER1\Ahmed`, I could read the file but couldn’t rename it. The account had NTFS Modify. The SMB share allowed only Read. When I changed the share permission to Change and kept NTFS Modify, I could create, rename and delete files over the network.

That experiment gave me a starting point for Active Directory Domain Services (AD DS). I knew where to check permissions on one server. If Ahmed had accounts on five servers and changed departments, how would I find every place he still had access?

[Quick revision](#quick-revision) · [Five SMB tests](#what-i-verified-on-server1) · [Finance to HR](#ahmed-moves-from-finance-to-hr) · [Dublin to Limerick](#ahmed-visits-limerick)

| Scope | What I covered |
|---|---|
| **Tested in my Windows Server lab** | I compared local and network access, changed one permission layer at a time and [recorded five results with screenshots](https://github.com/imadHafsi/Practical-IT-Labs/blob/main/windows-server/04-local-users-groups-and-permissions/smb-and-share-permissions.md#12-results). |
| **Worked examples in this guide** | I traced how account location, group membership, policy, replication and network location affect support decisions. |
| **Planned for Lab 02** | I will promote the first domain controller (DC) for `lab.test` and verify the deployment. The AD scenarios below are predictions I can test as the lab grows. |

## Contents

1. [From a workgroup to a domain](#from-a-workgroup-to-a-domain)
2. [Following an SMB request](#following-an-smb-request)
3. [Objects, attributes and the schema](#objects-attributes-and-the-schema)
4. [Domains and domain controllers](#domains-and-domain-controllers)
5. [Replication and conflicting changes](#replication-and-conflicting-changes)
6. [Trees, forests and trusts](#trees-forests-and-trusts)
7. [Organising Finance and managing access](#organising-finance-and-managing-access)
8. [The Global Catalog](#the-global-catalog)
9. [Sites and domain controller discovery](#sites-and-domain-controller-discovery)
10. [Quick revision](#quick-revision)
11. [What I plan to test](#what-i-plan-to-test)
12. [Microsoft Learn references](#microsoft-learn-references)

## From a workgroup to a domain

When I see `Ahmed` in a support request, my first question is which computer or domain owns the account. In a workgroup, each standalone Windows machine maintains its own **Security Accounts Manager (SAM)** database. It stores local account details, password hashes, local group membership, security identifiers (SIDs) and account state.

```mermaid
flowchart TD
    A["PC01"] --> B["PC01 local SAM"]
    C["PC02"] --> D["PC02 local SAM"]
    E["SERVER1"] --> F["SERVER1 local SAM"]
    B --> G["Ahmed on PC01"]
    F --> H["Ahmed on SERVER1"]
```

Windows treats the two Ahmed accounts as separate **security principals**, identities to which I can grant permissions. Giving them the same password does not change that. These illustrative SIDs show why comparing the username or the final number alone can be misleading.

| Local account | Example SID |
|---|---|
| `PC01\Ahmed` | `S-1-5-21-111111111-222222222-333333333-1001` |
| `SERVER1\Ahmed` | `S-1-5-21-444444444-555555555-666666666-1001` |

Both accounts happen to have a relative identifier (RID) of `1001`. The machine-specific parts differ. Windows uses the full SID in access control entries.

To see how quickly the workload grows, I used a company with 100 employees, 100 workstations, ten departments, two offices and several file servers. If each employee needed a separate local account on five servers, that could mean 500 server accounts before counting workstations.

| Task | Independent local accounts | Domain accounts |
|---|---|---|
| Onboard Ahmed | Create accounts wherever local authentication is required | Create one domain identity and grant the access his job requires |
| Reset a forgotten password | Identify which machine owns the account | Reset the domain password on an appropriate writable DC |
| Change departments | Check each resource and local group | Review group memberships, delegated access, policies and any direct grants |
| Apply a standard configuration | Coordinate local settings or scripts | Manage common settings through Group Policy |
| Investigate file activity | Correlate separate machine accounts and logs | Trace a domain SID across systems where suitable auditing is enabled |
| Offboard Ahmed | Find every remaining local account | Disable the domain account and review outstanding access, sessions and any independent accounts |

Disabling `PC01\Ahmed` leaves local accounts on SERVER1, SERVER2 and SERVER3 active. Ahmed could still authenticate to those servers from another computer if he knows the credentials and network access is allowed. Disabling a domain account centralises a large part of that work. Replication delays, existing sessions, issued tickets and cached offline sign-in still matter during offboarding.

## Following an SMB request

Server Message Block (SMB) is the protocol I used to reach files over the network. I used to open **File Explorer → Network**, select a computer and browse its shared folders. In the lab I typed a path directly. Both approaches can reach the same SMB share.

| Method | Example | What it depends on |
|---|---|---|
| Browse | Network → SERVER1 → IT-Support | Discovery and the ability to enumerate shares |
| UNC path by name | `\\SERVER1\IT-Support` | Working name resolution and SMB connectivity |
| UNC path by address | `\\192.168.100.10\IT-Support` | Reachable address and SMB service |
| Mapped drive | `Z:` mapped to the UNC path | The same underlying share, credentials and permissions |

If SERVER1 disappears from **Network**, I try the full path before investigating permissions. With Network Discovery off, a direct path may still work. I would check the address, name resolution, share name, SMB service and firewall rules for file and printer sharing, including TCP 445. In a domain, using the server name also matters for normal Kerberos service identification. An IP path can change which authentication mechanism is used.

### Why there may be no password prompt

Suppose Ahmed signs in to PC01 and opens a share on SERVER1. In a workgroup where NTLM is permitted, Windows may use the current sign-in credentials automatically. This is one possible exchange for a new session.

```mermaid
sequenceDiagram
    participant C as PC01
    participant S as SERVER1
    participant A as Local SAM on SERVER1
    C->>S: Start an SMB session
    S-->>C: NTLM challenge
    C->>S: Account information and challenge response
    S->>A: Validate local account through Windows security services
    A-->>S: Account validated
    C->>S: Request a file operation
    S->>S: Evaluate share and file permissions
    S-->>C: Allow or deny the operation
```

The response uses password-derived information. The plaintext password does not travel in the challenge-response exchange. With matching local credentials, SERVER1 can authenticate its own Ahmed account and use that account's SID and group memberships. It does not need the SID of `PC01\Ahmed` to match.

If Ahmed changes his password only on PC01, a new automatic attempt may fail. With no existing session or saved credentials, Windows may ask for the credentials of `SERVER1\Ahmed`, whose password is unchanged.

Before concluding that a connection used Guest, I would also consider an existing SMB session, credentials saved in Windows Credential Manager or domain single sign-on (SSO).

### The classroom example

I remember enabling Network Discovery and File and Printer Sharing, turning off Password Protected Sharing and sharing a folder with Everyone. A useful example is a teacher distributing lessons to 20 classroom PCs. I did not verify which identity those older connections used. Guest access is one possible explanation where both client and server permitted it.

| Term | Meaning for file sharing |
|---|---|
| Guest | A connection mapped to a limited guest identity. Several people may appear under the same identity. |
| Anonymous Logon | A connection without an authenticated user identity. Windows treats it separately from Guest. |
| Everyone | A broad security principal used in permissions. It excludes anonymous logons by default on modern Windows. |
| Authenticated Users | Identities that authenticated successfully, excluding Guest and anonymous access. |

Password Protected Sharing affects the server's sharing requirements. Granting Everyone access changes an access control list (ACL). It does not switch off authentication. Modern Windows clients can also block insecure guest sessions. I would keep those protections in place.

If a student deleted a file, an IP address might help identify a machine. A shared Guest identity would make it much harder to identify the person. Individual accounts and appropriate auditing give a better trail, whether the server validates a local account or accepts a domain identity.

### Authentication can succeed while access fails

**Authentication** establishes who connected. **Authorisation** determines what that identity can do. For an SMB request, I check whether both the share and the NTFS file system allow the specific operation.

**Effective network permissions = operations allowed by the share ∩ operations allowed by NTFS**

I check the user's security token, including group memberships, against the explicit and inherited permissions at each layer. I also look for applicable deny entries. Ownership and special rights can affect ACL management. Local disk access bypasses the share layer.

### What I verified on SERVER1

I used a standard account and compared the local folder with the same folder opened over SMB. Tests 2 and 3 isolate the effect of changing the share permission. Tests 3 and 4 show what happens when I keep the share setting and restrict NTFS instead.

| Test | Access | Share | NTFS | What I observed |
|---|---|---|---|---|
| 1 | Local | Read | Modify | I could create, write and read a file locally. |
| 2 | SMB | Read | Modify | Reading worked. Creating and renaming failed. |
| 3 | SMB | Change | Modify | Creating, renaming and deleting worked. |
| 4 | SMB and local | Change | Read and list | Reading worked. The tested write operations failed through both paths. |
| 5 | SMB | Full Control | Modify | I could create a file with content. Changing the folder ACL failed. |

Test 5 also showed why I test the exact operation the user needs. I could write data, but an attempt to change the folder permissions failed.

### How I would investigate a second user

Suppose Everyone has Share Full Control. Ahmed has NTFS Modify and Mohamed has no applicable NTFS access. Both can authenticate. Ahmed can modify files, while Mohamed is denied even a read. Resetting Mohamed's password would leave the missing permission unchanged.

| Symptom | Where I would start |
|---|---|
| Incorrect username or password | Account prefix, stored credentials and account state |
| Access is denied | Actual session identity, requested operation and both permission layers |
| Network path was not found | Name resolution, route, firewall and SMB availability |
| Network name cannot be found | Share name and whether the server still publishes it |

These messages are starting points. I would verify the suspected cause before changing anything.

## Objects, attributes and the schema

A directory reminds me of a contact list. I can find a person by name, read their phone number and update one field without replacing the whole entry. AD DS also stores computers, groups, organisational units (OUs) and published resources such as printers.

| Term | Example | Meaning |
|---|---|---|
| Class | `user` | A defined type of object |
| Object | Ahmed's account | One instance of that class |
| Attribute | `department` | A named property |
| Value | `Finance` | The information held in that property |

Setting `department` to Finance does not add Ahmed to a group called Finance. That group is another object with its own membership.

| Example | Attributes I would inspect |
|---|---|
| User | `givenName`, `sn`, `displayName`, `mail`, `department`, `title` |
| Sign-in names | `sAMAccountName` such as `ahmed`, and `userPrincipalName` such as `ahmed@lab.test` |
| Computer | `name`, `dNSHostName`, `operatingSystem`, `operatingSystemVersion` |
| Class and identity | `objectClass`, `objectGUID` and, for security principals, `objectSID` |

The user principal name (UPN) can look like an email address even when the mailbox address differs. A workstation called PC01 normally has a legacy account name of `PC01$`. The trailing dollar sign is the machine account naming convention. Its DNS name might be `pc01.lab.test`.

### How I use SQL and Java to understand the schema

The **schema** defines which kinds of objects the directory can hold, which properties each kind accepts and what values are valid. I found it easiest to separate the definition from the data.

In SQL I define the structure before inserting a record. In this example the username is required and the department is optional.

```sql
CREATE TABLE Users (
    id INT PRIMARY KEY,
    username VARCHAR(50) NOT NULL,
    department VARCHAR(100)
);

INSERT INTO Users (id, username, department)
VALUES (1, 'Ahmed', 'Finance');

ALTER TABLE Users ADD employeeParkingNumber VARCHAR(100);
```

The last statement changes what the table can store. Existing users have no assigned parking space until I enter a value.

In Java, the difference between defining a class and assigning an instance value is just as useful.

```java
class User {
    String username;
    String department;
}

class Computer {
    String hostname;
}

class Group {
    String name;
}

class Example {
    public static void main(String[] args) {
        User ahmed = new User();
        ahmed.username = "Ahmed";
        ahmed.department = "Finance";
        // ahmed.employeeParkingNumber = "A-12";
    }
}
```

Uncommenting the last assignment would fail because the class has no such field. These are analogies. AD has its own schema, class inheritance and attribute rules. It defines which attributes a class requires or permits, their syntax and whether they hold one value, like `department`, or several, like a group's `member` attribute.

In this example, I would define `employeeParkingNumber` as an optional, single-valued Unicode string permitted on user objects. I could then assign space `A-12` to Ahmed and leave Mohamed’s parking number unset. Using a string lets me keep the letter that identifies the parking zone. Schema extension affects the whole forest and deserves separate planning. I have not modified a schema.

## Domains and domain controllers

Active Directory is a family of directory technologies. **AD DS** is the Windows Server role that provides the domain directory, including identity, authentication and directory queries. A **domain** groups accounts, computers and other objects under a shared directory and authentication system. A **domain controller** is a physical or virtual server running those services for a domain.

Several DCs can serve `lab.test`. Members can be on different switches, VLANs, subnets or sites if they can locate and reach the required services. I associate Kerberos with obtaining tickets for services and the Lightweight Directory Access Protocol (LDAP) with searching and updating the directory. DCs also replicate changes and distribute Group Policy. The directory holds policy information and SYSVOL holds the associated policy files.

| Question | Local SAM | AD DS |
|---|---|---|
| Typical database path | `C:\Windows\System32\config\SAM` | `C:\Windows\NTDS\ntds.dit` |
| Identity example | `PC01\Ahmed` | `LAB\Ahmed` |
| Scope | Local machine accounts and groups | Directory objects and replicated partitions |
| Where do changes go? | Stay on the local machine | Replicate to other DCs holding the relevant partition |

On a domain-joined PC01, `.\Ahmed` selects the local machine for interactive sign-in. `PC01\Ahmed` explicitly names it. `LAB\Ahmed` and `Ahmed@lab.test` can identify the same domain account. Its SID differs from the local account's SID even if the spelling and passwords match.

A promoted DC handles ordinary sign-ins through the domain. Its Directory Services Restore Mode (DSRM) Administrator account is a recovery exception. A member workstation keeps its normal local account database.

## Replication and conflicting changes

When I create Ahmed independently on two workgroup servers, I get two identities. When I create him once on a writable DC and the account replicates, both DCs hold copies of the same object. Its SID identifies the security principal. Its globally unique identifier (`objectGUID`) identifies the directory object. Both identifiers match across the two replicas.

In a single-writer design, changes originate on a designated server. AD DS uses **multi-master replication** for most directory changes. An administrator with the right permissions can update a user on either writable DC. Some operations require a designated Flexible Single Master Operations (FSMO) role holder.

```mermaid
flowchart LR
    A["Dublin administrator"] --> B["DC01"]
    C["Limerick administrator"] --> D["DC02"]
    B <-->|Replicated changes| D
```

### A new account during a network outage

For this example, I placed DC01 in Dublin and DC02 in Limerick, both serving `lab.test`. The link fails for two hours. During the outage, an administrator creates Mohamed on DC02. Assume local DNS works, DC02 has an available RID and Dublin has no other path to a DC that knows the account.

| Stage | DC01 in Dublin | DC02 in Limerick |
|---|---|---|
| Before creation | Ahmed only | Ahmed only |
| During the outage | Ahmed only | Ahmed and Mohamed |
| After successful replication | Ahmed and Mohamed | Ahmed and Mohamed |

Mohamed can sign in through DC02 with valid credentials and logon rights. DC01 cannot validate a new account it has never received. There is no previous cached domain sign-in for this new user. Restoring the link allows replication to resume. The change becomes visible after it arrives.

A local DC can keep sign-ins working during a wide area network (WAN) outage. If the branch can sign in but cannot open a share in Dublin, I would check the route to that file server before resetting a password.

### Writable DC or read-only DC?

A small branch without a secure server room might use a **read-only domain controller (RODC)** to limit the credentials exposed if the machine is stolen.

| Capability | Writable DC | RODC |
|---|---|---|
| Read directory data | Yes | Yes, for its replicated data |
| Originate normal domain account changes | Yes | Requires a writable DC |
| Receive replicated changes | Yes | Yes |
| Authenticate locally during WAN failure | For accounts it can validate | Password authentication depends on credentials actually cached under its Password Replication Policy |

Permission to cache a password does not mean it is already cached. This matters when diagnosing why one branch employee can sign in during an outage and another cannot.

### When two administrators edit the same account

AD resolves ordinary single-valued attribute conflicts separately for each attribute. An update carries replication metadata. A receiving DC compares the originating edits in this order.

```mermaid
flowchart TD
    A{"Different attribute versions?"} -->|Yes| B["Higher version wins"]
    A -->|No| C{"Different originating timestamps?"}
    C -->|Yes| D["Later timestamp wins"]
    C -->|No| E["Compare originating invocation IDs"]
```

Assume both copies start with `department = Finance` at version 1. Each row is a separate example.

| Dublin update | Limerick update | Value after convergence |
|---|---|---|
| HR at 10:00, version 2 | IT at 10:15, version 2 | IT, because the versions tie and the recorded time is later |
| HR then Marketing at 10:05, version 3 | IT at 10:15, version 2 | Marketing, because version takes priority over time |
| Department to IT and title to IT Support Specialist | Telephone to 999999 | All three edits survive because they concern different attributes |

In the second example, I would expect Marketing even if the IT edit reached the other DC first. The comparison uses the metadata attached to each change. The version belongs to the individual attribute, so changing a phone number does not increase the version of the department field.

## Trees, forests and trusts

I read a domain name from right to left to trace its place in a tree. A domain tree follows a contiguous DNS namespace, so each child adds a label to its parent’s name. A forest can contain multiple trees that share a schema and configuration. It is the principal AD DS security boundary. Each domain has its own domain directory partition, accounts and domain-level policies.

```mermaid
flowchart TD
    subgraph F["One forest"]
        A["company.test"] --> B["sales.company.test"]
        A --> C["it.company.test"]
        C --> D["dublin.it.company.test"]
        E["technology.test"] --> G["development.technology.test"]
    end
```

I count six domains in two trees. To find the parent in this example, I remove just the leftmost label. The immediate parent of `dublin.it.company.test` is `it.company.test`. Its grandparent, `company.test`, is the root of that tree. If `company.test` was created first when the forest was established, it is also the forest root. The names alone do not tell me which tree came first.

A schema extension for the user class would affect the available definitions in all six domains. It would not assign values to all six domains' users. Separate offices or departments alone need no extra domains.

### Which way does trust work?

For a separate example, assume two independent forests with a single one-way trust. Here `alpha.test` trusts `beta.test`. Ahmed and FS01 belong to Alpha. Mohamed and FS02 belong to Beta.

```mermaid
flowchart LR
    A["alpha.test trusting domain"] -->|Trusts| B["beta.test trusted domain"]
    M["Mohamed in Beta"] -.->|May receive access| S["FS01 in Alpha"]
```

I read the two arrows separately. Alpha trusts Beta, so an administrator in Alpha can grant Mohamed access to FS01 using his existing Beta account. Ahmed cannot use that relationship in reverse for FS02. Mohamed still needs to pass applicable authentication restrictions and both file access checks. Trust alone gives him no right to read a document.

Two-way trust supports both directions. Transitivity allows a trust path to extend through intermediate domains where the trust type permits it. Two separate non-transitive relationships from A to B and B to C do not create an A-to-C path.

| Trust | Creation | Direction | Scope |
|---|---|---|---|
| Parent-child | Automatic | Two-way | Transitive within the forest |
| Tree-root | Automatic | Two-way | Transitive between tree roots and the forest root |
| Shortcut | Manual | One or two-way | Shortens a transitive path within a forest |
| External | Manual | One or two-way | Non-transitive between specified domains |
| Forest | Manual | One or two-way | Extends across the paired forests, without automatically including a third forest |
| Realm | Manual | One or two-way | Transitivity configurable with a non-Windows Kerberos realm |

## Organising Finance and managing access

One word caused most of my confusion here. *Finance* could be a department value, an OU, a group or the name of a shared folder. Giving them the same name creates no automatic relationship.

For this example, Ahmed and Mohamed work in Finance, Sara and Amine in HR, and Imad and Yacine in IT. FS01 hosts `\\FS01\Finance`, `\\FS01\HR` and `\\FS01\IT`.

| Decision I need to make | Mechanism | Example |
|---|---|---|
| Where should I put the account? | Organisational unit (OU) | Place Ahmed under Employees → Finance. |
| Who needs access? | Security group | Grant the Finance group permission to modify files. |
| Which Windows settings should apply? | Group Policy Object (GPO) | Block USB storage on Finance PCs. |
| Who may administer these accounts? | Delegation of Control | Allow Finance Helpdesk to reset passwords for Finance users. |

An OU is a container. A security group has a SID that I can place on a file's ACL. A GPO holds settings that I can link to a site, domain or OU. Delegation is the act of granting administrative rights over selected objects. I can use a security group as the recipient of those rights too.

### Where I place the account

I could organise OUs by department, location or object type. A hybrid design might place Finance employees under **Employees → Finance** and their computer accounts under **Workstations → Finance**. Nested OUs let me apply settings or delegate administration at different levels. I would choose the hierarchy according to who manages the objects and which settings they need.

An object has one direct parent in the directory. A user can also belong to many groups. The default Users and Computers containers are ordinary containers, not OUs. I cannot link a GPO directly to them.

### Who can open the Finance folder?

I would grant the security group `GG-Finance` NTFS Modify and allow Change at the share. Here I use `GG` as a naming convention for a global group. Assume current group memberships and no other access paths.

| Employee | Inside Finance users OU | Member of GG-Finance | Modify through this group |
|---|---|---|---|
| Ahmed | Yes | Yes | Yes |
| Mohamed | Yes | Yes | Yes |
| Ali | Yes | No | No |
| Sara | No | Yes | Yes |

Ali is easy to find in the Finance OU but cannot open the folder through this group. Sara has the opposite result. For a temporary project, I could keep Ahmed in Finance and give him read access through `GG-IT-Project` without giving him administrative control over IT accounts.

### Which Windows settings apply?

A **security group** identifies people or computers that can receive rights. An **access permission** allows an operation such as Modify. A **security policy** defines a rule such as an account lockout threshold. I can use a security group to filter a policy, but I cannot link the GPO directly to the group.

To block USB storage on Finance PCs regardless of who signs in, I would configure a computer setting and link the GPO to the OU containing those **computer accounts**. For a Control Panel restriction that should follow Finance employees, I would use a user setting and scope it to their **user accounts**.

GPOs can link to sites, domains and OUs. Inheritance, filtering and processing rules determine which settings take effect. Other examples include screen locking, firewall settings, mapped drives, software deployment and Windows Update configuration.

### Who can reset Ahmed's password?

I would delegate password resets and unlocks on the Finance user objects to a Helpdesk group. Delegating those tasks alone gives the technicians no permission to delete accounts, change domain settings, administer protected accounts or read the contents of Finance files. This is how I would apply least privilege to an everyday support task.

```mermaid
flowchart TD
    H["Finance Helpdesk"] -->|Delegated resets| O["Finance users OU"]
    O -->|Contains| A["Ahmed"]
    A -->|Member of| G["GG-Finance"]
    A -->|Member of| P["GG-IT-Project"]
    G -->|Modify| F["Finance share"]
    P -->|Read| I["IT project folder"]
```

### Ahmed moves from Finance to HR

Suppose I move only Ahmed's user account into the HR OU. His old manager expects access to Finance files to end immediately. I would check that assumption before closing the request.

In this example, each department delegates password resets through its own OU. The user policies have refreshed, the account inherits permissions from the new OU, and there are no other grants or conflicting policies.

| Check | Before | After the OU move |
|---|---|---|
| User policy | `GPO-Finance` blocks Control Panel | `GPO-HR` blocks Command Prompt. Control Panel is available again. |
| Reset or unlock | Yacine through `GG-Helpdesk-Finance` | Imad through `GG-Helpdesk-HR` |
| Financial files | Ahmed has Modify through `GG-Finance` | Ahmed still has Modify because his membership did not change |
| Imad's personal access to Finance files | None assumed | No access gained through delegation |

**My conclusion for this request.** Ahmed can still edit the Finance files. If his new role no longer requires that access, I would remove him from `GG-Finance` and check for other ways he could still reach the files.

This is how **privilege creep** can start. The user receives new access but keeps old permissions. I would retest both the old and new access with a refreshed session. Moving a user account also leaves the computer account in its own OU.

## The Global Catalog

For this separate three-domain example, I am supporting Mohamed from Ireland. I know his name but need to find which domain owns his account. A **Global Catalog (GC)** lets me search across the forest. A DC can host the GC role alongside its normal domain services.

| Domain in this example | DC for that domain | What the Irish GC server DC02 holds |
|---|---|---|
| `company.test` | DC01 | Partial, read-only domain replica |
| `ireland.company.test` | DC02 | Full writable domain replica |
| `france.company.test` | DC03 | Partial, read-only domain replica |

A partial replica covers the objects in the remote domain but stores only selected attributes. The **Partial Attribute Set (PAS)** determines which attributes are included. GC searches help directory applications find objects, resolve user principal names and support universal group membership lookup during sign-in.

The schema answers whether a user *can have* a `employeeParkingNumber` value. Setting `isMemberOfPartialAttributeSet` to true on its attribute definition includes it in the PAS. If excluded, Ahmed's home domain could store `A-12` without that value appearing in a remote partial replica.

### Why can I find Mohamed but not reset his password here?

Two conditions must hold. My account needs permission to reset Mohamed's password, and a writable DC for `france.company.test` must process the change. Even an attribute I can read in the partial replica, such as `mail`, cannot be edited there.

```mermaid
sequenceDiagram
    participant A as Admin tool in Ireland
    participant B as DC02 Global Catalog
    participant C as DC03 in France
    A->>B: Search for Mohamed
    B-->>A: Account in the French domain
    A->>C: Request an authorised reset
    C->>C: Check rights and process the change
    C-->>A: Return the result
```

This is a logical example. I can administer the French account from Ireland when I can reach an appropriate DC. The GC search interface itself is read-only, even on a server that also accepts normal domain writes through its directory service.

| Directory connection | Standard TCP port | TLS from connection start |
|---|---|---|
| LDAP on a DC | 389 | 636 |
| Forest-wide GC search | 3268 | 3269 |

### What happens if the link to France fails?

Assume the GC had already received Mohamed's record, I have read access and his email is in the PAS. I can still search for him and read the earlier address. If France changes that address during the outage, DC02 continues showing the old value until successful replication. With no reachable writable French DC, I cannot update his email or reset his password. If two searches return different addresses, I would check which server answered each request and when the change replicated.

## Sites and domain controller discovery

The planned [LionraForge environment](https://github.com/imadHafsi/LionraForge) models 60 employees in Dublin and 40 in Limerick. Both offices would use one domain, `ad.lionraforge.test`. I use the planned addressing below to connect what I learnt about subnets with the way Windows locates a DC.

| VLAN and purpose | Dublin site | Limerick site |
|---|---|---|
| 10 · IT management | `10.10.10.0/24` | `10.20.10.0/24` |
| 20 · Employee workstations | `10.10.20.0/24` | `10.20.20.0/24` |
| 30 · Development and QA | `10.10.30.0/24` | `10.20.30.0/24` |
| 40 · Internal servers | `10.10.40.0/24` | `10.20.40.0/24` |

A site represents well-connected IP subnets. I would map these subnets in **Active Directory Sites and Services**. Sites are forest-wide topology objects. A site can contain DCs from different domains and a domain can span several sites.

```mermaid
flowchart TD
    subgraph D["Dublin site"]
        A["Dublin workstation subnet"] --> B["DC01-DUB"]
    end
    subgraph L["Limerick site"]
        C["Limerick workstation subnet"] --> E["DC02-LIM"]
    end
    B <-->|Intersite replication| E
    B --- F["Both serve ad.lionraforge.test"]
    E --- F
```

### How the client locates a DC

Consider `PC01-LIM` at `10.20.20.45/24` with `10.20.40.10` as an illustrative DNS server. Here is a simplified discovery path when the client needs to locate a DC.

1. DC Locator uses DNS SRV records to find candidates that offer the required service.
2. The client sends an LDAP ping to a candidate DC. A responding DC uses the client IP address and AD subnet mappings to identify its site.
3. If necessary, the client queries site-specific records and selects a suitable reachable DC. Here it would normally prefer `DC02-LIM`.
4. The client can use the selected DC for domain services. If the local DC is unavailable, it may find `DC01-DUB` if DNS, routing and service availability allow it.

Local service discovery can reduce WAN traffic and delays during sign-in and Group Policy retrieval. A client can cache a previous selection, so I would check the actual DC before assuming one from the IP address.

### Replication links

| Within a site | Between sites |
|---|---|
| DCs normally notify partners promptly about changes. | Replication normally follows a schedule and interval. |
| Traffic is generally uncompressed on fast local links. | Larger transfers can use compression to conserve bandwidth. |

A site link describes the connectivity AD can use. **Cost** influences path preference, **schedule** defines available windows and **interval** controls how often scheduled replication runs within them. Creating a site link does not configure a route, build a VPN or open a firewall.

### Ahmed visits Limerick

I start again with Ahmed in Finance. This time he takes his laptop to a meeting in Limerick. The laptop obtains a new DHCP lease and discovers its current site. Nobody moves his account or edits his group memberships.

| Property | In Dublin | In Limerick |
|---|---|---|
| Laptop IP | `10.10.20.50` | `10.20.20.75` |
| Workstation subnet | `10.10.20.0/24` | `10.20.20.0/24` |
| AD site | Dublin | Limerick |
| Preferred suitable DC | `DC01-DUB` | `DC02-LIM` |
| Domain | `ad.lionraforge.test` | `ad.lionraforge.test` |
| User and SID | Ahmed's domain identity | Same identity and SID |
| User location | Dublin / Finance OU | Dublin / Finance OU |
| Group and file permission | `GG-Finance`, Modify | Same group and permission |

The address helps identify the network site through a configured mapping. It cannot tell me the domain of Ahmed's account. He can still access Finance files in Dublin if the server is reachable and the permissions allow it.

## Quick revision

When I revisit this topic, I start by identifying **what changed**. I can use the three cases below to predict the result before checking the last column.

| Change | What stays the same | Expected effect |
|---|---|---|
| I move Ahmed's user account to the HR OU | His SID and existing group memberships | Applicable user policy and inherited delegation can change. He may retain Finance access. |
| I remove Ahmed from `GG-Finance` | His OU and department attribute | After session renewal, he loses access supplied solely by that group. |
| Ahmed connects his laptop in Limerick | His domain, OU and groups | The new subnet can change the detected AD site and preferred DC. |

### How I narrow down a support issue

| When investigating… | I would check… |
|---|---|
| Which devices share a Layer 2 broadcast domain? | VLAN configuration |
| Is the destination local or routed? | IP address, subnet prefix and routing table |
| Which DC should the client prefer? | AD site, subnet mapping and DNS records |
| Which server handled the request? | Actual DC selected and its available services |
| Where does the identity belong? | Domain and account SID |
| Which policies and inherited administrative rights apply? | Object location, GPO scope and delegated permissions |
| Why can Ahmed access a file? | Security token, group memberships and resource ACLs |

### Distinctions I want to remember

| If I see this… | I still need to establish… |
|---|---|
| Two accounts with the same name | Which authority issued each SID |
| Successful authentication | Whether both share and NTFS permissions allow the operation |
| A trust between two domains | Which side trusts the other and who has resource access |
| A newer timestamp on a conflicting edit | Whether the two attribute versions are equal |
| A schema definition | Whether the attribute is included in the partial attribute set |
| A successful GC search | Whether the data is current and a writable DC for the account is reachable |
| A successful local sign-in | Whether the relevant network services and remote resources are reachable |

[Back to contents](#contents)

## What I plan to test

The first check I want to make in **Lab 02** is what actually changes when a standalone Windows Server becomes a DC. The proposed isolated VMware host-only network uses `lab.test` with the short domain name `LAB`. These addresses depend on verifying the existing virtual network.

| Proposed machine | Address | Purpose |
|---|---|---|
| DC01 | `192.168.100.10` | First writable DC and DNS |
| CLIENT01 | `192.168.100.20` | Domain-capable Windows client |
| DC02 | `192.168.100.11` | Later replication exercises |

I previously used `192.168.100.10` for SERVER1. Before assigning it to DC01 I will check whether SERVER1 still uses it. Two active machines on the same subnet must not share that address.

| Stage | What I will do | Evidence I will look for |
|---|---|---|
| Lab 02. Deployment | Compare the server before and after promotion. Inspect the AD administration tools and default containers. | Domain and forest names, DNS service records, SYSVOL and NETLOGON shares |
| Identity | Create nested OUs and disposable accounts. Recreate one account with the same name. | The original and replacement SIDs and object GUIDs |
| Access | Change one OU or group membership at a time, then test Helpdesk delegation. | Applied settings, successful and denied file operations, and the limits of each delegated task |
| Sign-in | Join CLIENT01 and follow one domain sign-in. | Kerberos tickets, relevant Event Viewer entries and a Wireshark capture |
| Replication | Introduce DC02 and briefly isolate the two lab DCs. | Attribute values and replication metadata on both servers before, during and after recovery |

I will keep the first deployment small. Before adding users and policies, I want to be able to show how the client finds the domain and which server answers its requests.

## Microsoft Learn references

- [Windows logon scenarios](https://learn.microsoft.com/en-us/windows-server/security/windows-authentication/windows-logon-scenarios) and [network access validation](https://learn.microsoft.com/en-us/troubleshoot/windows-server/windows-security/network-access-validation-algorithms)
- [The Active Directory logical model](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/understanding-the-active-directory-logical-model)
- [Replication model](https://learn.microsoft.com/en-us/windows/win32/ad/a-programmerampaposs-model-of-replication-in-active-directory-domain-services) and [replication metadata](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-drsr/aef7ebde-c305-4224-95fd-585c86b19c38)
- [Security groups](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/understand-security-groups), [delegating administration](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/delegating-administration-by-using-ou-objects) and [Group Policy scope](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/group-policy/group-policy-scope)
- [Global Catalog behaviour](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/54fb1015-3590-44e2-b4a1-b6bf4abaf7ba) and [attributes included in the GC](https://learn.microsoft.com/en-us/windows/win32/ad/attributes-included-in-the-global-catalog)
- [DC Locator](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/dc-locator) and [site link design](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/creating-a-site-link-design)

[Back to contents](#contents)
