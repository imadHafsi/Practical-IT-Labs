# 07. Domain File Server and Resource Permissions

I wanted to know what would happen to a Finance employee's files on the day he moved to HR. John needed to edit Finance documents while working in Finance. In HR he still needed to read the same documents, but he should lose the ability to change them. Could I make that happen without editing a single permission on the file server during the transfer?

I built one share, `\\FS01\Finance`, and tested it from a domain workstation. I used three ordinary accounts so that successful access, limited access and refused access each had a place in the test.

| Employee | Initial department | What I wanted to happen |
| --- | --- | --- |
| John | Finance | Create a document and update an existing one |
| Smith | HR | Read the document and receive an error when saving a change |
| Keith | IT Support | Receive a permission error when opening the share |
| John after transfer | HR | Get the same read-only experience as Smith |

[Practical walkthrough](practical-walkthrough.md) · [How I traced the inherited permissions](permissions-and-inheritance.md) · [Revision questions](quick-reference.md)

## Where I started

In [Lab 06](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/06-security-groups-and-group-scopes) I had created security groups and explored what appeared in a user's access token. I had restored John to `GG-Finance` in Active Directory. His last client session could still reflect the earlier test, so I needed a fresh sign-in for the file tests.

I already had the first three parts of **AGDLP**. The account belonged to a global group representing a job function. That group belonged to a domain local group representing a level of access to a resource. I still needed to attach permissions to the resource itself.

| Account | Global group | Domain local group | Permission to implement |
| --- | --- | --- | --- |
| John | `GG-Finance` | `DL-Finance-Modify` | Edit Finance documents |
| Smith | `GG-HR` | `DL-Finance-Read` | Read Finance documents |
| Keith | `GG-IT-Support` | No Finance assignment | No access |

This separation answered a practical question. If HR needed to read Finance documents, I could give the HR group that relationship once. I could keep Smith's account in HR and avoid adding individual names to the folder.

## Building a place for the files

I kept this exercise in my isolated `lab.test` environment on VMware VMnet1.

| Computer | Role | IPv4 address |
| --- | --- | --- |
| DC01 | Existing domain controller and DNS server | `192.168.100.11` |
| FS01 | New Windows Server domain member | `192.168.100.12` |
| CLIENT01 | Domain workstation used by employees | `192.168.100.21` |

I chose a separate server so I could manage disks, shares and maintenance independently of the domain controller. A full data volume or a file server restart should have as little impact as possible on sign-in and name resolution. The VMs still shared a physical host, so this design provided no protection against host failure.

I created a full clone of my [generalised Windows Server template](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/virtualization/windows-server-template). The clone had its own virtual disk. Sysprep had prepared Windows to generate a new machine identity at first start. Those were two different parts of the preparation.

The VMware library already called the VM `FS01`. Inside Windows, `hostname` still returned `WIN-KSD01TT9J4Q`. I was using the local Administrator account, the machine belonged to `WORKGROUP` and `Ethernet0` was disconnected. I recorded the Administrator SID because I wanted to see what would survive a rename and a domain join.

### From a connected adapter to a discoverable domain

Once I connected the adapter, Windows assigned itself `169.254.191.48`. That link-local address explained why putting both VMs on VMnet1 was insufficient. I still needed an address on the same IPv4 subnet as DC01. The DNS service on DC01 could answer name queries, while automatic address assignment would require a DHCP service or another configuration mechanism.

I configured `192.168.100.12/24` with preferred DNS `192.168.100.11`. I left the gateway blank because the three hosts could communicate on the same subnet. A stable address also made the server easier to locate and troubleshoot if name resolution failed.

I could now resolve `dc01.lab.test` to `192.168.100.11`. The domain locator also returned DC01 for `lab.test`. At this point I had established that the server could find the domain controller. Membership still required a join.

### Two identities on the same server

I renamed Windows to `FS01` and joined `lab.test` as a member server. I signed in with `.\Administrator` after the restart. This was the most useful comparison from the preparation stage.

| Observation | Before | After |
| --- | --- | --- |
| Computer name | `WIN-KSD01TT9J4Q` | `FS01` |
| User context | Local Administrator | `fs01\administrator` |
| Directory membership | `WORKGROUP`, False | `lab.test`, True |
| Local Administrator SID | `S-1-5-21-1932877075-3945989706-664607344-500` | Unchanged |
| Machine relationship | Standalone | Member server, `DomainRole = 3`, secure channel True |

The sign-in account explained who was using PowerShell. The computer account `LAB\FS01$` allowed the machine to maintain its own trust relationship with the domain. This explained why the secure channel test succeeded during a local sign-in and why I could still manage local accounts. I did not need to install AD DS on FS01.

<details>
<summary>My local Administrator session on FS01 showed a healthy domain relationship and the original local SID.</summary>

![My local Administrator session on FS01 showed a healthy domain relationship and the original local SID.](evidence/02-domain-join/01-member-server.png)

</details>

On DC01 I moved the computer object from the default Computers container into the Servers OU. Its distinguished name became `CN=FS01,OU=Servers,DC=lab,DC=test`. Its AD SID ended in `1114` and shared the domain prefix with John's SID. The primary group remained Domain Computers, the same as CLIENT01. I could now target server policies separately while controlling file access through groups.

## Why I paused before sharing the folder

I added a second 40 GB virtual disk, initialised it with GPT and created an NTFS volume labelled `Data (E:)`. This let me manage data capacity separately from Windows on `C:`. I chose NTFS because the folder needed access rules that recognised Windows security identities.

I created `E:\Shares\Finance` and a small file called `Finance-Test.txt`. Before adding the Finance groups, I opened **Security > Advanced**. Six permission entries were already present. The two for `FS01\Users` changed the way I approached the rest of the lab.

<details>
<summary>The original Finance folder inherited broad access from the root of the data volume.</summary>

![The original Finance folder inherited broad access from the root of the data volume.](evidence/03-storage-and-folder/02-original-acl.webp)

</details>

I first thought the local Users group represented only local accounts. Its membership included `LAB\Domain Users` and `NT AUTHORITY\Authenticated Users`. An ordinary domain employee could therefore benefit from an entry labelled with the server's name. The second Users entry, labelled **Special**, even allowed file and folder creation within its scope.

I also had to reconsider how Windows combines permissions. If John had Read through one group and Modify through another on the same NTFS object, both applicable Allow entries contributed rights. The Read entry would not restrict him to reading. The restriction I remembered applied when an operation had to pass both the SMB share check and the NTFS check.

The [permissions investigation](permissions-and-inheritance.md) follows those two Users entries from the volume root through local group membership to the individual rights. It also explains why I kept the local group intact.

## Giving the folder a deliberate set of permissions

I disabled inheritance on Finance and converted the inherited entries into explicit entries. This gave me a starting point I could edit while keeping SYSTEM and Administrators in place. I removed both Users entries and the broad CREATOR OWNER grant. I left inheritance available to the files and subfolders below Finance.

I then assigned the domain local groups to the folder and published it over SMB. The local path and the network name now led to the same data through different access checks.

| Principal | NTFS on Finance and inheriting contents | SMB share Finance |
| --- | --- | --- |
| `FS01\Administrators` | Full control | Full Control |
| `SYSTEM` | Full control | No separate entry |
| `LAB\DL-Finance-Modify` | Modify | Change and Read |
| `LAB\DL-Finance-Read` | Read & execute | Read |

I kept administrative access for managing the folder and SYSTEM access for local services. I avoided an explicit Deny for IT Support. With no applicable grant, an ordinary employee outside the permitted groups already lacked access. A Deny could complicate a later, authorised assignment.

For John to save an edit over the network, both layers had to allow writing. Had I left his share permission at Read, he could have opened a file but failed to save it even with NTFS Modify. Conversely, an SMB Change grant alone could never supply missing NTFS write rights.

## Testing the employee experience

I used `\\FS01\Finance` on CLIENT01 so the tests exercised both layers. Opening `E:\Shares\Finance` as a local administrator on FS01 would have answered a different question.

### John could work with the documents

The share initially contained a 44-byte Finance test file. I created `John-Test.txt` in John's test and updated the existing document. The new file showed `LAB\john` as its owner. The original grew to 45 bytes and retained Administrators as its owner. That distinction mattered because an employee can edit a document that someone else owns. The properties record size, time and ownership. They do not identify the last editor.

### Smith could read the same document

Smith's PowerShell session identified the user as `lab\smith` on CLIENT01. Reading the file returned its contents. Trying to append a line produced `UnauthorizedAccessException`. The error was the expected result for HR. I had already demonstrated a working path to the exact file in the same session.

### Keith reached the access boundary

In the IT Support test, Windows reported that the user lacked permission to open `\\FS01\Finance`. The dialog recorded the refusal but omitted the signed-in account. I associate it with Keith through the test sequence. The dialog alone cannot establish the identity or which permission check refused the request.

## Transferring John to HR

I kept the same username, workstation, share and test document. The important change was the group membership representing John's job. Moving an account into the HR OU and changing its Department field alone would have left the original Finance grant in place in this design.

I replaced John's Finance membership with HR membership and started a fresh session. The filtered group output now showed `GG-HR` and `DL-Finance-Read`. John could still read the document. His attempt to append a line failed.

<details>
<summary>John could read Finance-Test.txt after the transfer and Windows refused the write.</summary>

![John could read Finance-Test.txt after the transfer and Windows refused the write.](evidence/08-employee-transfer/01-john-hr-session.webp)

</details>

This was the result I had set out to achieve. I changed the employee's access through Active Directory and left the resource permissions on FS01 in place. The final session demonstrates the effective group change and file behaviour.

## What I would use in IT Support

If an employee reports that a document opens but will not save, I would begin with the exact user, path and failed operation. I would compare the employee's current groups with the intended role, then check share and file permissions where needed. A successful read already gives me useful information about connectivity. Granting Full Control as a first response would hide the reason for the failure.

The reverse case matters just as much. When an employee changes department, I need to check which old rights have disappeared as well as which new rights have arrived. In this lab the successful read and the refused write together gave me that answer.
