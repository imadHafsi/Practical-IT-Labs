# From a powered-off Windows 11 clone to John's first workstation

[Lab overview](README.md) · [Password investigation](password-investigation.md) · [Quick reference](quick-reference.md)

I ended the DNS exercise by asking DC01 to find a controller for its own domain. This time I wanted a workstation to discover the same services, join the domain and let an ordinary user sign in.

## Before I switched on CLIENT01

I had two pieces of work to bring together. The [directory and DNS labs](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/active-directory) gave me a running domain. The [template lab](https://github.com/imadHafsi/Practical-IT-Labs/tree/main/virtualization/windows-11-template) gave me a copy of Windows that had never joined it.

| In VMware Workstation | What I needed for this exercise |
|---|---|
| WIN11-TEMPLATE | Leave it powered off. I had already used Audit Mode, installed VMware Tools, generalised Windows and made the full clone. |
| CLIENT01 | Start this copy. I needed Windows 11 Pro to complete setup, a local administrator and a unique Windows name. |
| DC01 | Run the existing controller before the discovery checks. I used its own console for all directory changes. |

The template used NAT for updates. For the private lab, open **VM → Settings → Network Adapter** on the clone and select the same host-only network as DC01. Check **Connected** when running or **Connect at power on** before boot. Use the actual network selected for the controller. A host-only label by itself does not identify a particular virtual switch.

I used `192.168.100.21` for this example and `192.168.100.11` for the existing server. On another network, check for an unused address before assigning one. I kept the local administrator available throughout because I needed a way to manage the client even when my only controller was switched off.

**How I followed the exercise.** I captured the state before each change. The expandable questions below are the ones I used to decide what I expected. The scenarios involving Ahmed, Mohamed or a second workstation are thought exercises. I used John in the actual tests.

| Checkpoint | What to capture before continuing |
|---|---|
| Before joining | Local SID, workgroup, DNS answers, controller discovery and the empty Computers container |
| Before restarting | Welcome message and computer object on DC01 |
| Before signing in as John | Local session on a joined machine and a working secure channel |
| Before shutting down DC01 | A local file and a network path that both exist |
| Before restoring DC01 | Offline identity, discovery failure and the New Logon ID |
| After recovery | The same session ID, ticket start time and accessible shares |

## Stage 1. Prepare the workstation and find DC01

### 1. Give the clone its own name

I powered on the clone and left the template shut down. At **Name your device** I entered `CLIENT01` and allowed Windows to restart. I used the computer name here because I wanted to be able to identify it again in the directory.

![Device name entered during Windows setup](evidence/01-client/01-device-name.webp)

I selected **Set up for work or school**.

![Personal and work setup choices](evidence/01-client/02-work-or-school.webp)

On the Microsoft sign-in page I opened **Sign-in options → Domain join instead**. I created `LocalAdmin` with a separate local password and completed setup.

![Domain join instead under Sign-in options](evidence/01-client/03-domain-join-instead.webp)

### 2. Establish the local identity

On CLIENT01 I opened Windows PowerShell before changing any domain settings.

```powershell
hostname
whoami
whoami /user
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name,Domain,PartOfDomain,UserName
Get-LocalUser | Select-Object Name,Enabled
```

![Workgroup membership and local users before the join](evidence/01-client/04-local-baseline.webp)

| Field | What I recorded | Why I kept it |
|---|---|---|
| Name | CLIENT01 | I could check the same device throughout the exercise. |
| Domain and PartOfDomain | WORKGROUP and False | The setup option had not enrolled the device. |
| UserName | `CLIENT01\LocalAdmin` | The workstation's local Security Accounts Manager (SAM) held this account. |
| SID ending | 1002 | I could compare the full SID after restarting. |
| Local accounts | LocalAdmin enabled, built-in Administrator disabled | My working account and the built-in Administrator were distinct. |

### 3. Configure Ethernet0

I connected both VMs to the same host-only network. On CLIENT01 I opened `ncpa.cpl`, right-clicked **Ethernet0**, opened **Properties → Internet Protocol Version 4 (TCP/IPv4) → Properties** and selected the manual address and DNS options.

| Field | Value | Reason |
|---|---|---|
| IP address | `192.168.100.21` | A separate address for the workstation |
| Subnet mask | `255.255.255.0` | Both hosts were on `192.168.100.0/24` |
| Default gateway | Blank | Traffic to .11 stayed on the local link |
| Preferred DNS | `192.168.100.11` | DC01 hosted the internal records |
| Alternate DNS | Blank | I had no second internal resolver |

![IPv4 settings on Ethernet0](evidence/01-client/05-ipv4.webp)

I confirmed both property windows. A public resolver would have no authoritative copy of my private locator records. If I needed external resolution, I would arrange that through internal DNS and provide a route out of this isolated network.


<details>
<summary>How could CLIENT01 reach DC01 with the gateway blank?</summary>

Both addresses were on the same /24 and virtual network. CLIENT01 could resolve the local destination's link-layer address and send directly. A different subnet would require a route.

</details>


<details>
<summary>Why did I choose 192.168.100.11 for DNS? Would any domain controller work?</summary>

I chose the DNS service hosting the private records. A controller without a suitable DNS service would not answer those queries simply because it runs AD DS.

</details>


<details>
<summary>Would internet access and 8.8.8.8 let me find lab.test?</summary>

A public resolver has no copy of the private zone. Internet connectivity does not supply the missing LDAP locator records.

</details>


<details>
<summary>Would a public alternate DNS server improve resilience?</summary>

If Windows consults it, private queries can fail or leave the organisation. I would add a second internal resolver that can resolve the zone and handle public lookups through the internal DNS infrastructure.

</details>

### 4. Check the host, service and controller separately

With DC01 running, I ran the following on CLIENT01.

```powershell
nslookup dc01.lab.test
nslookup -type=SRV _ldap._tcp.dc._msdcs.lab.test
nltest /dsgetdc:lab.test /force
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name,Domain,PartOfDomain
```

![Working DNS and DC Locator while CLIENT01 remains in WORKGROUP](evidence/01-client/06-discovery.webp)

I read the output from top to bottom.

1. The host record resolved to `192.168.100.11`.
2. The SRV record named `dc01.lab.test` on TCP 389, priority 0 and weight 100. That is an advertisement. A DNS reply alone does not test the port.
3. DC Locator returned `\\DC01.lab.test` and `Default-First-Site-Name`. The flags included LDAP, KDC, GC and WRITABLE.
4. The last row still said `WORKGROUP` and `False`. I could stop here and demonstrate discovery independently of membership.


<details>
<summary>Why did I run three discovery commands when the A record was correct?</summary>

The A record gives an address. The SRV record gives a service target and port. DC Locator selects a suitable controller. Even a successful ping would not establish join permissions or service availability.

</details>


<details>
<summary>What do priority 0, weight 100 and port 389 mean?</summary>

Clients prefer lower numerical priorities. Weight influences selection among equal-priority targets. The port indicates where the advertised LDAP service listens. One SRV response does not test the connection.

</details>


<details>
<summary>Did setting the address and finding DC01 create a computer object?</summary>

[Discovery and WORKGROUP appeared together](evidence/01-client/06-discovery.webp). I also saw an empty Computers container. A successful discovery alone does not provision an account.

</details>

### 5. Capture the directory before the join

On DC01 I opened **Server Manager → Tools → Active Directory Users and Computers** (`dsa.msc`). I expanded **lab.test → Computers**. The right pane was empty.

![Computers before the join](evidence/01-client/07-empty-computers.webp)

I then selected **Domain Controllers**. DC01 appeared as a computer with GC in the DC Type column. I had a working directory and an empty default workstation container at the same time.

![DC01 in the Domain Controllers OU](evidence/01-client/08-domain-controllers.webp)


<details>
<summary>Where should DC01 and a newly joined workstation appear?</summary>

I found DC01 in the Domain Controllers OU. My new workstation went into the default Computers container. Prestaging or redirecting the default location can change that result.

</details>


<details>
<summary>Did I need to create CLIENT01 manually first?</summary>

The authorised join created it in my lab. An organisation might prestage a computer in a chosen OU and arrange permissions for the join.

</details>


<details>
<summary>Why does a computer need its own account when people already have accounts?</summary>

The workstation must identify itself for machine trust and computer policy, including before a user signs in. It also lets administrators grant a computer access independently of a person.

</details>

## Stage 2. Join CLIENT01 and inspect the machine identity

### 6. Authorise the join

On CLIENT01, signed in as LocalAdmin, I opened `sysdm.cpl` and selected **Computer Name → Change → Member of → Domain**. I entered `lab.test` and left the computer name unchanged.

![Domain selected in Computer Name Changes](evidence/02-join/01-domain-selection.webp)

I selected **OK**. Windows asked for an account permitted to join the domain.

![Credential prompt before entering the authorised account](evidence/02-join/02-credential-prompt.webp)

I used `LAB\Administrator` in the isolated lab. In a managed environment I would use an account with delegated join rights for the intended location. The local administrator can change the workstation. Active Directory checks the rights of the identity presented to the directory.

![Welcome to the lab.test domain](evidence/02-join/03-welcome.webp)

I paused at the restart request so that I could check what DC01 already knew.


<details>
<summary>Why did Windows ask for another account when I was already LocalAdmin?</summary>

LocalAdmin could modify CLIENT01. Its local rights alone did not authorise writing an object in AD. I used `LAB\Administrator` for the domain operation.

</details>


<details>
<summary>Does the joining account need to be a Domain Admin?</summary>

A team can delegate the computer-account operations it needs in the target OU. Creating a new object and reusing a prestaged one can require different permissions and checks.

</details>


<details>
<summary>Did the password I entered become the machine password?</summary>

Windows manages a separate machine secret shared with the domain. The join credentials authorised the operation. [PasswordLastSet matched the creation time](evidence/02-join/08-computer-identity.webp).

</details>

### 7. Locate the new object and read its properties

I returned to **DC01 → Active Directory Users and Computers → lab.test → Computers** and pressed **F5**. I had not created a computer object manually.

![CLIENT01 in the previously empty Computers container](evidence/02-join/04-computer-created.webp)

I opened **CLIENT01 → Properties → General**. The DNS name was `CLIENT01.lab.test`. The DC Type field described a workstation or server.

![General tab with the DNS host name](evidence/02-join/05-general.webp)

On **Operating System** I found Windows 11 Pro, version 10.0 (26300).

![Operating system recorded on the object](evidence/02-join/06-operating-system.webp)

On **Member Of**, Domain Computers appeared as the primary group. The path `lab.test/Users` described the group shown in that row. The computer object itself remained in Computers.

![Domain Computers as the primary group](evidence/02-join/07-primary-group.webp)

I checked the underlying attributes in PowerShell on DC01.

```powershell
Get-ADComputer -Identity CLIENT01 -Properties PasswordLastSet,Created,OperatingSystem |
    Select-Object Name,SamAccountName,DNSHostName,SID,Enabled,OperatingSystem,
        Created,PasswordLastSet,DistinguishedName |
    Format-List
```

![Enabled machine account, SID, creation time and distinguished name](evidence/02-join/08-computer-identity.webp)

| Attribute | Result | Interpretation |
|---|---|---|
| SamAccountName | `CLIENT01$` | The machine has its own security identity. |
| DistinguishedName | `CN=CLIENT01,CN=Computers,DC=lab,DC=test` | Computers is a container here. Writing OU=Computers would address a different path. |
| Created and PasswordLastSet | 27 December 2026, 09:20:41 | Windows established a machine credential at join time. |
| SID | Domain prefix followed by 1106 | Neither the administrator's SID nor the local user's SID was assigned to the computer. |


<details>
<summary>Does the SID of CLIENT01$ start with the workstation SID?</summary>

The AD computer object has the domain SID prefix. The local SAM issues identities such as LocalAdmin using the workstation's local prefix.

</details>


<details>
<summary>Which group did CLIENT01 join without a manual group assignment?</summary>

[Domain Computers was the primary group](evidence/02-join/07-primary-group.webp). I checked the primary group explicitly because an ordinary memberOf listing can omit it.

</details>


<details>
<summary>Why did Member Of show lab.test/Users when CLIENT01 was in Computers?</summary>

The row identified the group's location. The machine's distinguished name was `CN=CLIENT01,CN=Computers,DC=lab,DC=test`. Computers is a container, so its component is CN.

</details>

### 8. Restart and test trust as LocalAdmin

I accepted the restart on CLIENT01. At **Other user** I entered `.\LocalAdmin`. The dot selected this computer as the account authority. I opened **Windows PowerShell → Run as administrator**.

```powershell
hostname
whoami /user
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name,Domain,PartOfDomain,UserName
Test-ComputerSecureChannel -Verbose
```

![LocalAdmin signed in while the computer belongs to lab.test and trust passes](evidence/02-join/09-secure-channel.webp)

LocalAdmin's complete SID matched the first capture. The membership fields now read `lab.test` and `True`. The secure channel check also returned `True`. I had demonstrated machine trust before creating the domain user for this test.


<details>
<summary>Can a domain member have a local interactive user and a healthy secure channel?</summary>

[I saw all three together](evidence/02-join/09-secure-channel.webp). The command ran in LocalAdmin's elevated session while the machine relationship belonged to CLIENT01$.

</details>


<details>
<summary>Can CLIENT01 authenticate after startup before Ahmed signs in? Whose password does it need?</summary>

With a reachable controller and healthy trust, Windows uses `LAB\CLIENT01$` and its managed secret. Ahmed's password plays no part.

</details>


<details>
<summary>If I disable Ahmed, does CLIENT01 leave the domain or lose its machine identity?</summary>

Disabling a user changes that user's account. The enabled computer account can continue authenticating while its trust remains healthy.

</details>


<details>
<summary>Could Mohamed still sign in after I disabled Ahmed?</summary>

Yes, assuming Mohamed's own account is enabled, logon is allowed and a controller is available. The two users do not share an identity.

</details>


<details>
<summary>Could a broken machine trust block a valid domain password?</summary>

Yes. A mismatch in the machine secret can break the secure channel. I would investigate the computer relationship before changing Ahmed's valid password.

</details>


<details>
<summary>Would resetting Ahmed repair the secure channel? How could support get in?</summary>

A user reset does not repair the computer secret. An enabled local administrator with sign-in rights can still use `.\LocalAdmin` to investigate the workstation.

</details>

## Stage 3. Sign in with an ordinary domain account

### 9. Create John on DC01

In **Active Directory Users and Computers** I opened **lab.test → Users → New → User**. I entered John as the name and john as the logon name. I checked the UPN suffix and the older domain-qualified sign-in name.

![John, john at lab.test and the LAB prefix](evidence/03-user/01-john.webp)

I supplied a temporary password and selected **User must change password at next logon**. I left the other three boxes clear.

![Password options for John's first sign-in](evidence/03-user/02-first-logon-option.webp)

I checked the destination and sign-in name on the summary page and selected **Finish**.

![New account summary in lab.test Users](evidence/03-user/03-user-summary.webp)


<details>
<summary>Where is John's account stored? Do I create him again in Local Users and Groups?</summary>

DC01 stores the directory object in the AD DS database, `ntds.dit`. A second local account would have a separate SID and password. A local profile folder does not mean I created a local account.

</details>


<details>
<summary>Can John and CLIENT01$ have the same RID inside lab.test?</summary>

Their domain SID prefix matches, so the RIDs must differ to make each SID unique. I recorded 1106 for the computer and 1107 for John.

</details>


<details>
<summary>Does a domain account automatically give John local administrator rights?</summary>

No. Local group membership and policy determine those rights. My ordinary session received Access denied when I opened the Security log.

</details>

### 10. Ask John to choose his password

On CLIENT01 I signed out, chose **Other user**, entered `LAB\john` and supplied the temporary password. Windows prompted me to change it. After I submitted the current password and the new value twice, Windows displayed a generic credential error.

I first reset the account password in Active Directory Users and Computers. When I kept the change requirement enabled, I reached the same error. Clearing it temporarily opened the desktop. That let me test the administrator-defined password but left the original task unfinished.

I paused here to [investigate the rejected change on DC01](password-investigation.md). If the change succeeds first time, continue directly to the identity check. There is no need to change auditing or reset a working account to reproduce an error.

| On DC01 I checked | Reason for the next step |
|---|---|
| [Event 4724](evidence/04-password/04-reset-4724.webp) showed the administrator reset succeeded. | I needed to isolate the operation John attempted. |
| [Audit settings](evidence/04-password/06-audit-settings.png) showed success only. | I enabled failure auditing and repeated the forced change. |
| [4723](evidence/04-password/13-change-failure.webp) identified John's failed operation. | I checked the account and effective policy before testing a prompted change. |
| [Error 1325](evidence/04-password/15-error-1325.webp) identified a restriction. | I chose a fresh password that excluded the account name and met the rules. |
| [PasswordExpired became False](evidence/04-password/16-password-set.webp). | A successful change through PowerShell still left the original Windows sign-in path to verify. |

For the final check I repeated the required change at the Windows sign-in screen with a compliant password. I waited for confirmation before proceeding.

![Windows confirms the password change at sign-in](evidence/03-user/05-change-confirmed.webp)

### 11. Compare John's identity with LocalAdmin

I signed in as `LAB\john` with the new password. I opened an ordinary PowerShell window as John. An elevated window opened with another account's credentials would answer a different question.

```powershell
hostname
whoami
whoami /user
whoami /upn
$env:LOGONSERVER
$env:USERPROFILE
Get-CimInstance Win32_ComputerSystem |
    Select-Object Name,Domain,PartOfDomain,UserName
```

![Online domain identity, UPN, logon server and local profile](evidence/03-user/06-online-identity.webp)

I matched the SID ending in 1107 with the account in DC01's event 4723. The UPN was `john@lab.test` and LOGONSERVER displayed `\\DC01`. I opened `C:\Users` and checked the two profile folders.

![John and LocalAdmin have separate folders alongside Public](evidence/03-user/07-profiles.webp)

A second computer could recognise John's domain SID while creating a fresh profile. A file saved under John's own Desktop stays on that workstation unless I arrange roaming, redirection or synchronisation.


<details>
<summary>What should whoami, whoami /user and whoami /upn tell me?</summary>

[My session](evidence/03-user/06-online-identity.webp) showed `LAB\john`, the same SID ending in 1107 as event 4723, and `john@lab.test`. These are three views of one identity.

</details>


<details>
<summary>What happened to the LocalAdmin profile? Would John share its desktop?</summary>

[Both folders remained](evidence/03-user/07-profiles.webp). Each user has a personal desktop. I would check Public Desktop if a shortcut appeared for everyone.

</details>


<details>
<summary>Could John use CLIENT02? Would his SID and files follow him?</summary>

If permitted, he could sign in using the same domain account and SID. He would normally receive a separate local profile. Desktop files require redirection, synchronisation or another transfer mechanism.

</details>

## Stage 4. Compare a local file with a domain share

### 12. Record the baseline and take the controller offline

I created `John-Domain-Logon-Test.txt` on John's desktop and saved a line identifying the workstation and user. I verified the file path first so that a later failure could not be explained by a misspelt filename.

```powershell
whoami
$env:LOGONSERVER
Test-Path "\\DC01\SYSVOL"
Test-Path "$env:USERPROFILE\Desktop\John-Domain-Logon-Test.txt"
```

![Both paths return True before the outage](evidence/05-cache/01-online.webp)

**Before I interrupted the network service**, I asked what would be available after a fresh start. I expected to keep my desktop because the file was on the workstation. The uncertainty was whether Windows would let me open that desktop at all.

I used **Shut down** inside the DC01 guest and waited for it to power off. I did this only on my isolated lab. I kept the adapter and DNS settings unchanged, restarted CLIENT01 and signed in again as John with his current password. Unlocking an existing session would not have tested a fresh logon.

I repeated the identity and path checks and forced a fresh controller search.

```powershell
whoami /user
$env:LOGONSERVER
$env:USERPROFILE
Get-CimInstance Win32_ComputerSystem | Select-Object Name,Domain,PartOfDomain,UserName
Test-Path "$env:USERPROFILE\Desktop\John-Domain-Logon-Test.txt"
Test-Path "\\DC01\SYSVOL"
nltest /dsgetdc:lab.test /force
```

![Local file True, SYSVOL False and DC discovery error 1355](evidence/05-cache/02-offline.webp)

The domain field stayed `lab.test`. Error 1355 meant that this search could not locate a controller. I had no reason to remove the workstation from the domain. The stale-looking server name made me check the sign-in event.


<details>
<summary>Could John sign in after a restart with DC01 off? Did his identity become local?</summary>

Windows used cached verification information from a prior successful domain sign-in. John retained his domain SID. It did not create `CLIENT01\john`.

</details>


<details>
<summary>Could Mohamed sign in offline if he had never used this workstation?</summary>

An existing domain account elsewhere provides no cached verifier on this device. A first domain sign-in would require access to a controller in this lab.

</details>


<details>
<summary>Why did John's file survive while SYSVOL failed? Was CLIENT01 still joined?</summary>

[The desktop file was local](evidence/05-cache/02-offline.webp). SYSVOL depended on the offline server. PartOfDomain remained True while DC discovery returned 1355.

</details>


<details>
<summary>What did LOGONSERVER tell me and what did it miss?</summary>

It displayed `\\DC01` both online and offline. I use DC Locator for current discovery and a path check for actual resource access.

</details>

### 13. Identify the cached session on CLIENT01

In John's session I opened **Event Viewer → Windows Logs → Security**. The message included **Access is denied (5)**.

![Security log access denied in the ordinary session](evidence/05-cache/03-access-denied.webp)

To inspect it without granting John administrator rights, open Event Viewer with **Run as administrator** and supply `.\LocalAdmin` if prompted. Leave John's ordinary PowerShell window open for the recovery test.


<details>
<summary>Why could LocalAdmin sign in or approve UAC while DC01 was down?</summary>

The local SAM can validate the account. The enabled local administrator can authorise elevation without contacting the domain.

</details>


<details>
<summary>Would running Event Viewer as LocalAdmin change John's PowerShell identity?</summary>

John's existing shell still reports `LAB\john`. A separate shell launched under the local administrator's credentials reports `CLIENT01\LocalAdmin`. Elevating one program does not replace the desktop session.

</details>


<details>
<summary>Why inspect event 4624 on CLIENT01 even when DC01 is online?</summary>

The workstation creates the interactive logon session and logs it locally. I compare the New Logon account, time and type there. The type 2 event also appeared on CLIENT01.

</details>

Under **Filter Current Log → XML → Edit query manually**, the following filter isolates the two interactive types for John. Adjust the username in a different lab.

```xml
<QueryList>
  <Query Id="0" Path="Security">
    <Select Path="Security">
      *[System[EventID=4624]]
      and *[EventData[Data[@Name='TargetUserName']='john'
      and (Data[@Name='LogonType']='2' or Data[@Name='LogonType']='11')]]
    </Select>
  </Query>
</QueryList>
```

I compared events on 27 December 2026. In both, the Subject showed SYSTEM and CLIENT01$. I read **New Logon** to find John. Copying the subject ID `0x3E7` would have associated my later ticket check with the wrong session.

![Earlier interactive logon at 10:56:03, type 2](evidence/05-cache/04-interactive.webp)

![Cached interactive logon at 11:34:14, type 11](evidence/05-cache/05-cached.webp)

| Field | Earlier sign-in | After the restart |
|---|---|---|
| New Logon | `LAB\john` | `LAB\john` |
| Logon Type | 2, Interactive | 11, CachedInteractive |
| New Logon ID | `0x693DB0` | `0x5ABB4` |
| Elevated Token | No | No |


<details>
<summary>Which ID should I compare with klist, 0x3E7 or 0x5ABB4?</summary>

I used the [New Logon ID](evidence/05-cache/05-cached.webp) for John. The SYSTEM subject had 0x3E7. A SID identifies an account, while the logon ID identifies this session on this boot.

</details>


<details>
<summary>If I disable John centrally while the laptop is offline, can he still open it?</summary>

A cached sign-in can still succeed while the device cannot learn the new account state. A fresh online authentication should reject the disabled account. Reconnecting alone does not immediately terminate an open desktop.

</details>

I opened `secpol.msc` → **Local Policies → Security Options → Interactive logon: Number of previous logons to cache (in case domain controller is not available)**. I read the value and closed the window without changing it.

To compare the registry value with the console, the following optional command reads the corresponding setting. I recorded the GUI result in this lab.

```powershell
Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name CachedLogonsCount |
    Select-Object CachedLogonsCount
```

![Cache set to ten distinct users](evidence/05-cache/06-cache-policy.webp)


<details>
<summary>Does 10 mean ten days or ten sign-ins? What if John signs in fifty times?</summary>

[The setting counts distinct users](evidence/05-cache/06-cache-policy.webp). John occupies one place. The cache has no fixed ten-day expiry and does not inherit the 42-day domain password lifetime.

</details>


<details>
<summary>What happens when an eleventh distinct user signs in?</summary>

Assuming the first user has not returned, the oldest cached entry is replaced. This removes that offline sign-in capability, not the directory account or local profile.

</details>


<details>
<summary>What would zero change for John and LocalAdmin?</summary>

With cached domain sign-in disabled, John needs a reachable controller for a new domain password logon. LocalAdmin can still use the local SAM.

</details>


<details>
<summary>Would I set zero for every travelling employee?</summary>

I would first test how they reach a controller before sign-in. A VPN available only after the desktop opens cannot help with that first step. I would balance offline work against exposure of local data.

</details>

### 14. Restore DC01 and keep the original shell open

I powered on DC01 and allowed directory and DNS services to start. I returned to John's original window on CLIENT01 and ran the checks below.

```powershell
nslookup dc01.lab.test
nltest /dsgetdc:lab.test /force
Test-Path "\\DC01\SYSVOL"
Test-Path "\\DC01\NETLOGON"
```

![DNS, DC discovery and both shares available again](evidence/06-recovery/01-services.webp)

I entered `\\DC01\SYSVOL` in File Explorer. I could see the lab.test folder.

![Contents of SYSVOL after recovery](evidence/06-recovery/02-sysvol.webp)

I ran `klist` in that same ordinary window. I looked at the logon ID before reading any ticket names.

![Current LogonId 0:0x5abb4 with primary TGT and CIFS ticket](evidence/06-recovery/03-tickets.webp)

| Entry | What I read | What I could establish |
|---|---|---|
| Header | `0:0x5abb4` and five cached tickets | The ID matched the cached session on this boot. The capture shows only the first part of the list. |
| #0 | `krbtgt/LAB.TEST` with DELEGATION | A second TGT entry was visible. I did not infer a delegation configuration from this row. |
| #1 | PRIMARY, KDC DC01.lab.test, start 12:09:37 | John's primary TGT started after the offline session was created. |
| #2 | `cifs/DC01` | The cache held a service ticket for SMB. The separate path checks established access. |


<details>
<summary>Must I rejoin or restart CLIENT01 for DNS to work after DC01 returns?</summary>

Neither was necessary here. I allowed the services to start and repeated DNS and discovery checks. A temporary outage alone does not justify rebuilding trust.

</details>


<details>
<summary>Could John access shares and obtain tickets without signing out?</summary>

[Both shares returned True](evidence/06-recovery/01-services.webp). The [primary TGT and CIFS ticket](evidence/06-recovery/03-tickets.webp) appeared in the session that began offline. The account could now use online services.

</details>


<details>
<summary>Would the type 11 event change to type 2? How would I get a new interactive event?</summary>

The old record stays as written. Sign out fully and sign in at the console with the controller available to create a fresh session. Unlocking is a different operation.

</details>


<details>
<summary>Why does klist show five tickets if the policy says ten?</summary>

The ticket cache contains Kerberos tickets for one session. The offline logon policy counts users on the workstation. The two numbers measure unrelated things.

</details>

## After the tests. Leave the lab ready for reuse

DC01 was running again. CLIENT01 remained joined with internal DNS and John could reach both shares. I left the cache policy at 10. I enabled three failure audit categories during the investigation. I have no capture of a later rollback. The desktop text file was a test marker and can be removed once the evidence is saved.

[Review the questions](quick-reference.md) · [Return to the findings](README.md)
