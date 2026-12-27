# 04. Domain Join

At the end of [DNS and Active Directory Integration](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/03-dns-and-active-directory-integration), I could sit at DC01, look up `lab.test` and find the records Windows uses to locate a domain controller. I had done all of that on the server that hosted the records. I still needed to see what happened on a computer that had never joined the domain.

I wanted to set up a Windows 11 workstation for a new employee. I would prepare the computer using a local administrator account, join it to the domain and hand it over to John. He would need to sign in with his own account, choose his own password and work without my administrator credentials.

**What would I have to configure on the workstation, what would happen on DC01, and how would I know the computer was ready for John?**

[Repeat the steps with screenshots](practical-walkthrough.md) · [Review the questions](quick-reference.md)

## What I had before starting

In [Domain Controller Deployment](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory/02-domain-controller-deployment), I had promoted DC01 to the first domain controller in a new forest. That gave me a place to create and manage users and computers. In the DNS exercise, I had checked the records that let clients find those services.

| Already available | What I could use it for |
|---|---|
| DC01 running Windows Server 2025 | Manage the directory and authenticate domain accounts |
| `lab.test` and its short name `LAB` | Identify the domain when joining a machine or signing in |
| DNS on `192.168.100.11` | Answer queries for internal hosts and directory services |
| VMware host-only network `192.168.100.0/24` | Connect the workstation and server on the same isolated subnet |

I still needed a client operating system, a local account to configure it, a working path from that client to the directory, and an ordinary domain user to test the result. I decided to build the workstation first. That would give me a chance to see what the computer could do before I created John.

## Why I prepared a template before joining a computer

I could have installed Windows directly on CLIENT01. I also wanted to be able to add another workstation later and repeat the same exercise without another installation. That raised a practical question during Windows Setup. **Which settings should every workstation inherit, and which belong to one computer only?**

I created `WIN11-TEMPLATE` in VMware Workstation Pro and installed Windows 11 Pro on its new 80 GB virtual disk. I chose Pro because I needed support for joining an on-premises Active Directory domain. At **Name your device** I stopped. If I named the reference installation CLIENT01 and created John's profile there, I would be putting details of the first deployment into every future copy.

I entered Audit Mode with **Ctrl + Shift + F3**, installed VMware Tools and used NAT for Windows Update. I also checked BitLocker inside the guest. The first reading showed **Protection Off** alongside **100% encrypted**. I waited until Windows actually reported **Fully Decrypted** before generalising this lab image.

I selected **Generalize**, **Out-of-Box Experience** and **Shutdown** in Sysprep. With the source powered off, I made a full clone named CLIENT01. I kept the installation, update status and disk checks in the [Windows 11 template walkthrough](https://github.com/imadHafsi/Practical-IT-Labs/blob/main/virtualization/windows-11-template/practical-walkthrough.md).

At this point VMware could show me a VM named CLIENT01. I had never started that copy. What name would Windows report, and what would DC01 know about it?

## 1. Start CLIENT01 and establish who controls it

I left the template off and started the clone. Windows returned to the device naming screen. This time I entered [CLIENT01](evidence/01-client/01-device-name.webp). The same screen had appeared twice for two different reasons. On the template I wanted to postpone assigning an identity. On the clone I was ready to assign one.

I selected **Set up for work or school → Sign-in options → Domain join instead**. I expected to be asked for the domain name. Windows let me create a local account, so I called it `LocalAdmin` and completed setup.

### Had I already joined the domain?

I opened PowerShell and checked the computer and the person using it separately.

```powershell
hostname
whoami
whoami /user
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name,Domain,PartOfDomain,UserName
```

![First desktop on CLIENT01 before joining the domain](evidence/01-client/04-local-baseline.webp)

The computer had the right name. The prefix in `CLIENT01\LocalAdmin` told me which computer held the account. The membership check showed `WORKGROUP` and `False`. I saved the full SID because I wanted to find out what would happen to that account when I joined the computer.

I now had a working local desktop. My next task was to make sure that typing `lab.test` on this machine would lead Windows to the correct server.

## 2. Give the workstation a way to find the domain

I had used NAT to prepare Windows. For the domain exercise I needed CLIENT01 on the same VMware network as DC01. In the guest I opened the IPv4 properties of Ethernet0 and worked through the fields one at a time.

| Field | What I entered | Why |
|---|---|---|
| IP address | `192.168.100.21` | I needed a unique address. DC01 was already using .11. |
| Subnet mask | `255.255.255.0` | With this mask, .21 and .11 belong to the same subnet. |
| Default gateway | Left blank | The workstation could send directly to DC01 on the local link. |
| Preferred DNS | `192.168.100.11` | This was the server that knew the private zone and the service records I had inspected in Lab 03. |
| Alternate DNS | Left blank | I had one internal DNS server in this lab. |

[Ethernet0 configuration](evidence/01-client/05-ipv4.webp)

### Would internet access and a public DNS server have been enough?

Even if the workstation could reach `8.8.8.8`, that resolver would have no copy of my private `lab.test` zone. Putting it in the alternate field could still lead to failures whenever Windows consulted it for internal names. For redundancy I would need another resolver that could answer those same internal queries.

### What should work before I click Join?

I started with a name I already knew, then worked back to the information Windows would have when I supplied only the domain name.

| What I knew | What I asked | What came back |
|---|---|---|
| The server's full name | `nslookup dc01.lab.test` | `192.168.100.11` |
| The domain and the service I needed | `nslookup -type=SRV _ldap._tcp.dc._msdcs.lab.test` | `dc01.lab.test` on port 389 |
| Only the domain name | `nltest /dsgetdc:lab.test /force` | DC01, its address, site and advertised capabilities |

![DC Locator succeeds while the workstation remains in a workgroup](evidence/01-client/06-discovery.webp)

I repeated my membership check in that same window. It still returned False. **CLIENT01 could find the service it needed before it had an account in the directory.**

## 3. Check what exists on DC01 before changing anything

I opened **Active Directory Users and Computers** on DC01 and expanded `lab.test`. I wanted to see where a computer would appear and whether I needed to create it myself.

I found [an empty Computers container](evidence/01-client/07-empty-computers.webp). At first that raised another question. If DC01 was a computer in this domain, where was it? I opened [the Domain Controllers OU](evidence/01-client/08-domain-controllers.webp) and found DC01 listed there as a Global Catalog.

I left Computers empty and chose to let the join create the account. This gave me a clear comparison for the next step.

### Why does the computer need an account when John will have one?

Imagine switching on a workstation on Monday morning and leaving it at the sign-in screen. Windows may already need to identify the computer and process computer policy. It cannot depend on knowing which employee will arrive first or on knowing that person's password.

That is the job of the computer account. In this lab I could test that explanation simply by joining the workstation before creating John.

## 4. Join CLIENT01 to lab.test

On CLIENT01 I opened **System Properties → Computer Name → Change**, selected **Domain** and entered `lab.test`. I already had local administrative rights. Windows still [asked me for an account permitted to join the domain](evidence/02-join/02-credential-prompt.webp).

**Why did I need two sets of credentials?** My local account could change the workstation's settings. DC01 also needed to authorise creating an object in its directory. I used `LAB\Administrator` in the lab. In a support team I could delegate the required rights in the intended OU without giving a technician full administrative control of the domain.

Windows [welcomed the computer to lab.test](evidence/02-join/03-welcome.webp). Before accepting the restart, I went back to DC01.

![CLIENT01 appears after refreshing the previously empty Computers container](evidence/02-join/04-computer-created.webp)

### What had Windows created before the restart?

I opened the object and compared its properties with what I had entered manually.

| What I found | What surprised me |
|---|---|
| `CLIENT01$` | The computer had its own account name, distinct from the user who authorised the join. |
| `CLIENT01.lab.test` and Windows 11 Pro | I could identify the workstation and operating system from the server. |
| `Domain Computers` | I had never added CLIENT01 to a group manually. It was already the primary group. |
| `CN=CLIENT01,CN=Computers,DC=lab,DC=test` | The default Computers location was a container. Its distinguished name used CN. |
| Created and PasswordLastSet at 09:20:41 | A machine password had been established even though I had never typed one for the computer. |

[Computer attributes on DC01](evidence/02-join/08-computer-identity.webp) · [Primary group](evidence/02-join/07-primary-group.webp)

The administrator password authorised the join. Windows manages the computer's own secret separately. That distinction gave me a way to reason about a future support call. If the machine's secure channel breaks, resetting an employee's password does not repair the computer relationship.

## 5. Restart the computer and sign in locally again

I deliberately signed in with `.\LocalAdmin` after the restart. If I went straight to a domain user, I would change two things at once. I wanted to keep the person using the computer constant and see what had happened to the computer.

![Local user and a healthy machine secure channel on a domain member](evidence/02-join/09-secure-channel.webp)

| Check | Before joining | After restarting |
|---|---|---|
| Interactive account | `CLIENT01\LocalAdmin` | `CLIENT01\LocalAdmin` |
| Local user SID ending | 1002 | 1002, same full SID |
| Domain field | WORKGROUP | lab.test |
| PartOfDomain | False | True |
| Secure channel | No domain relationship yet | True |

John still did not exist. The secure channel was already healthy. The workstation could establish its relationship with the domain using `LAB\CLIENT01$` while I continued to use a local desktop.

## 6. Prepare the user who will receive the workstation

I switched to DC01 and created [John under Users](evidence/03-user/01-john.webp). I wanted to test an ordinary employee account, so I left local administration with LocalAdmin. I could sign in as `LAB\john` or use the user principal name `john@lab.test`. Both referred to the same directory object.

I supplied a temporary password and selected [User must change password at next logon](evidence/03-user/02-first-logon-option.webp). I wanted John to choose a password the person preparing his account would not know.

### What happened at the first sign-in?

I signed out of LocalAdmin on CLIENT01 and selected **Other user**. Windows asked John to change the password. I entered the current password and the proposed replacement twice. Only after I submitted that form did Windows report that the username or password was incorrect.

I reset the password on DC01 and tried again. The same thing happened. When I cleared the requirement, John reached the desktop using the administrator-defined password. I still needed to find out why he could not complete the change himself.

| Question I investigated | Evidence that moved the investigation forward |
|---|---|
| Did the administrator reset work? | [4724 showed Audit Success](evidence/04-password/04-reset-4724.webp), with Administrator as subject and John as target. |
| Why were earlier failures missing? | [Three audit categories recorded only successes](evidence/04-password/06-audit-settings.png). I enabled failure auditing and repeated the test. |
| Which operation failed? | [4723 showed John as both subject and target](evidence/04-password/13-change-failure.webp). I could distinguish his attempted change from my reset. |
| Which requirement had I overlooked? | [PowerShell returned error 1325](evidence/04-password/15-error-1325.webp). One candidate contained the account name John. The name check ignores case. |

I also corrected my understanding of password history. The value 24 applies to the password history of the individual account. A password used only by another user does not enter John's history. I had no evidence that history caused a particular rejection.

I kept the policy in place and repeated the forced change at the original sign-in screen with a compliant password.

![Windows confirms John's password change](evidence/03-user/05-change-confirmed.webp)

[Read the event timeline, commands and complete password investigation](password-investigation.md)

## 7. Check what belongs to John and what belongs to CLIENT01

I opened PowerShell normally as John and compared the results with the two accounts I had already inspected.

| Account | Where the account lives | SID prefix | RID |
|---|---|---|---|
| `CLIENT01\LocalAdmin` | Local SAM | `S-1-5-21-4069636378-3160206634-2340728954` | 1002 |
| `LAB\CLIENT01$` | Active Directory | `S-1-5-21-3736860243-236401197-398187521` | 1106 |
| `LAB\john` | Active Directory | `S-1-5-21-3736860243-236401197-398187521` | 1107 |

The two domain objects shared a prefix. Each had its own relative identifier (RID). I matched [John's complete SID](evidence/03-user/06-online-identity.webp) to the account in event 4723. Then I opened `C:\Users`.

![John, LocalAdmin and Public folders on CLIENT01](evidence/03-user/07-profiles.webp)

### Would John find the same desktop on another computer?

I originally expected his files to follow him because his account would be the same. The path `C:\Users\john` gave me a reason to reconsider. The directory held the account. The C drive holding this particular profile belonged to CLIENT01. On a new CLIENT02, the same domain SID could receive a new profile with the same path on a different disk.

That suggested a test I could perform with the machines I already had. I saved a text file on John's desktop and chose a second path that I knew depended on DC01.

## 8. Find out what John can still open when DC01 is unavailable

I checked `John-Domain-Logon-Test.txt` and `\\DC01\SYSVOL`. [Both returned True](evidence/05-cache/01-online.webp). I then shut down DC01 in the isolated lab and restarted CLIENT01. I wanted Windows to create a fresh session. Leaving John signed in would only show whether an existing session survived.

John reached the desktop again. I ran the same checks.

![John's offline session, local file, failed share check and error 1355](evidence/05-cache/02-offline.webp)

I could still see `LAB\john`, the same SID, `C:\Users\john` and the local file. Membership remained True. SYSVOL returned False and a fresh search for the controller returned error 1355. Yet `$env:LOGONSERVER` still displayed `\\DC01`.

**How could I prove which sign-in method Windows had used?** I needed the event describing the creation of this session on CLIENT01.

## 9. Compare the two sessions on the workstation

[Event Viewer denied access](evidence/05-cache/03-access-denied.webp) when I opened the Security log as John. I needed administrative access to inspect the log. I could use the local administrator for the viewer while keeping John's original PowerShell window open for the next test.

I compared the **New Logon** fields in two events on 27 December. The Subject identified the system process requesting the logon. The New Logon section identified the user whose session Windows created.

| Time | Account | Event | Type | New Logon ID |
|---|---|---|---|---|
| 10:56:03 | `LAB\john` | [4624](evidence/05-cache/04-interactive.webp) | 2, Interactive | `0x693DB0` |
| 11:34:14 | `LAB\john` | [4624](evidence/05-cache/05-cached.webp) | 11, CachedInteractive | `0x5ABB4` |

Type 11 explained the desktop. Windows could verify John's sign-in locally using information retained from an earlier domain sign-in. A new employee who had never used this workstation would have no such entry here.

I checked [the local security policy](evidence/05-cache/06-cache-policy.webp). It showed 10. That is space for ten different users. John could sign in fifty times and still occupy one place. I left the setting unchanged.

## 10. Bring DC01 back without ending John's session

I wanted to know whether an employee who signed in away from the office would need to sign out again to use a network share when connectivity returned. I started DC01, waited for its services and ran the checks in the same window.

[DNS and DC Locator found DC01 again](evidence/06-recovery/01-services.webp). SYSVOL and NETLOGON both returned True. I also [opened SYSVOL in File Explorer](evidence/06-recovery/02-sysvol.webp). I had not restarted CLIENT01 or rejoined the domain.

One question remained. Could I connect the Kerberos tickets I could see now to the offline session I had recorded earlier?

![The ticket cache in John's original PowerShell session](evidence/06-recovery/03-tickets.webp)

I read the header before the ticket names. `0:0x5abb4` matched the New Logon ID in the type 11 event. Entry #1 was the primary ticket-granting ticket. Its start time was 12:09:37, **35 minutes and 23 seconds after the cached sign-in**. Entry #2 showed `cifs/DC01`. The original event still described the way the session began.

## What I would check on a support call

If John told me “I can sign in but I cannot open the shared folder”, I would start by asking which device he used and whether he had signed in there before. I would check his identity, test a local file and the actual share, then check whether the workstation could find a controller. I would use the workstation log to confirm how the session started and the current ticket cache to see what happened after connectivity returned.

This is why I kept the first workgroup capture. At the beginning CLIENT01 could find DC01 without being a member. Later it remained a member while it could no longer find DC01. The two results answer different questions.

[Reproduce the lab](practical-walkthrough.md) · [Work through the revision questions](quick-reference.md)
