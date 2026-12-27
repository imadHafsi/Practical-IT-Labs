# Domain join revision guide

[Overview](README.md) · [Practical walkthrough](practical-walkthrough.md) · [Password investigation](password-investigation.md)

I start with the question and decide which computer I would check. Then I expand the answer and compare it with the evidence. I used John for the practical work. Ahmed, Mohamed, CLIENT02 and the broken trust cases are worked examples.

## Find a controller before joining

<details>
<summary>1. How could CLIENT01 reach DC01 with the gateway blank?</summary>

Both addresses were on the same /24 and virtual network. CLIENT01 could resolve the local destination's link-layer address and send directly. A different subnet would require a route.

</details>


<details>
<summary>2. Why did I choose 192.168.100.11 for DNS? Would any domain controller work?</summary>

I chose the DNS service hosting the private records. A controller without a suitable DNS service would not answer those queries simply because it runs AD DS.

</details>


<details>
<summary>3. Would internet access and 8.8.8.8 let me find lab.test?</summary>

A public resolver has no copy of the private zone. Internet connectivity does not supply the missing LDAP locator records.

</details>


<details>
<summary>4. Would a public alternate DNS server improve resilience?</summary>

If Windows consults it, private queries can fail or leave the organisation. I would add a second internal resolver that can resolve the zone and handle public lookups through the internal DNS infrastructure.

</details>


<details>
<summary>5. Why did I run three discovery commands when the A record was correct?</summary>

The A record gives an address. The SRV record gives a service target and port. DC Locator selects a suitable controller. Even a successful ping would not establish join permissions or service availability.

</details>


<details>
<summary>6. What do priority 0, weight 100 and port 389 mean?</summary>

Clients prefer lower numerical priorities. Weight influences selection among equal-priority targets. The port indicates where the advertised LDAP service listens. One SRV response does not test the connection.

</details>


<details>
<summary>7. Did setting the address and finding DC01 create a computer object?</summary>

[Discovery and WORKGROUP appeared together](evidence/01-client/06-discovery.webp). I also saw an empty Computers container. A successful discovery alone does not provision an account.

</details>


<details>
<summary>8. Where should DC01 and a newly joined workstation appear?</summary>

I found DC01 in the Domain Controllers OU. My new workstation went into the default Computers container. Prestaging or redirecting the default location can change that result.

</details>


<details>
<summary>9. Did I need to create CLIENT01 manually first?</summary>

The authorised join created it in my lab. An organisation might prestage a computer in a chosen OU and arrange permissions for the join.

</details>


## Separate local rights, domain rights and computer trust

<details>
<summary>10. Why did Windows ask for another account when I was already LocalAdmin?</summary>

LocalAdmin could modify CLIENT01. Its local rights alone did not authorise writing an object in AD. I used `LAB\Administrator` for the domain operation.

</details>


<details>
<summary>11. Does the joining account need to be a Domain Admin?</summary>

A team can delegate the computer-account operations it needs in the target OU. Creating a new object and reusing a prestaged one can require different permissions and checks.

</details>


<details>
<summary>12. Did the password I entered become the machine password?</summary>

Windows manages a separate machine secret shared with the domain. The join credentials authorised the operation. [PasswordLastSet matched the creation time](evidence/02-join/08-computer-identity.webp).

</details>


<details>
<summary>13. Why does a computer need its own account when people already have accounts?</summary>

The workstation must identify itself for machine trust and computer policy, including before a user signs in. It also lets administrators grant a computer access independently of a person.

</details>


<details>
<summary>14. Can CLIENT01 authenticate after startup before Ahmed signs in? Whose password does it need?</summary>

With a reachable controller and healthy trust, Windows uses `LAB\CLIENT01$` and its managed secret. Ahmed's password plays no part.

</details>


<details>
<summary>15. If I disable Ahmed, does CLIENT01 leave the domain or lose its machine identity?</summary>

Disabling a user changes that user's account. The enabled computer account can continue authenticating while its trust remains healthy.

</details>


<details>
<summary>16. Could Mohamed still sign in after I disabled Ahmed?</summary>

Yes, assuming Mohamed's own account is enabled, logon is allowed and a controller is available. The two users do not share an identity.

</details>


<details>
<summary>17. Could a broken machine trust block a valid domain password?</summary>

Yes. A mismatch in the machine secret can break the secure channel. I would investigate the computer relationship before changing Ahmed's valid password.

</details>


<details>
<summary>18. Would resetting Ahmed repair the secure channel? How could support get in?</summary>

A user reset does not repair the computer secret. An enabled local administrator with sign-in rights can still use `.\LocalAdmin` to investigate the workstation.

</details>


<details>
<summary>19. Does the SID of CLIENT01$ start with the workstation SID?</summary>

The AD computer object has the domain SID prefix. The local SAM issues identities such as LocalAdmin using the workstation's local prefix.

</details>


<details>
<summary>20. Which group did CLIENT01 join without a manual group assignment?</summary>

[Domain Computers was the primary group](evidence/02-join/07-primary-group.webp). I checked the primary group explicitly because an ordinary memberOf listing can omit it.

</details>


<details>
<summary>21. Why did Member Of show lab.test/Users when CLIENT01 was in Computers?</summary>

The row identified the group's location. The machine's distinguished name was `CN=CLIENT01,CN=Computers,DC=lab,DC=test`. Computers is a container, so its component is CN.

</details>


<details>
<summary>22. Can a domain member have a local interactive user and a healthy secure channel?</summary>

[I saw all three together](evidence/02-join/09-secure-channel.webp). The command ran in LocalAdmin's elevated session while the machine relationship belonged to CLIENT01$.

</details>


## Follow the user from the directory to the desktop

<details>
<summary>23. Where is John&#x27;s account stored? Do I create him again in Local Users and Groups?</summary>

DC01 stores the directory object in the AD DS database, `ntds.dit`. A second local account would have a separate SID and password. A local profile folder does not mean I created a local account.

</details>


<details>
<summary>24. Can John and CLIENT01$ have the same RID inside lab.test?</summary>

Their domain SID prefix matches, so the RIDs must differ to make each SID unique. I recorded 1106 for the computer and 1107 for John.

</details>


<details>
<summary>25. Does a domain account automatically give John local administrator rights?</summary>

No. Local group membership and policy determine those rights. My ordinary session received Access denied when I opened the Security log.

</details>


<details>
<summary>26. What should whoami, whoami /user and whoami /upn tell me?</summary>

[My session](evidence/03-user/06-online-identity.webp) showed `LAB\john`, the same SID ending in 1107 as event 4723, and `john@lab.test`. These are three views of one identity.

</details>


<details>
<summary>27. What did LOGONSERVER tell me and what did it miss?</summary>

It displayed `\\DC01` both online and offline. I use DC Locator for current discovery and a path check for actual resource access.

</details>


<details>
<summary>28. What happened to the LocalAdmin profile? Would John share its desktop?</summary>

[Both folders remained](evidence/03-user/07-profiles.webp). Each user has a personal desktop. I would check Public Desktop if a shortcut appeared for everyone.

</details>


<details>
<summary>29. Could John use CLIENT02? Would his SID and files follow him?</summary>

If permitted, he could sign in using the same domain account and SID. He would normally receive a separate local profile. Desktop files require redirection, synchronisation or another transfer mechanism.

</details>


## Investigate a first-logon password complaint

<details>
<summary>30. Which operation does 4724 describe and how does 4723 differ?</summary>

I saw the administrator reset John's password in 4724. In the failed 4723, John was both subject and target. I read the audit result as well as the event number.

</details>


<details>
<summary>31. Is 4776 the event for a user changing a password?</summary>

It records NTLM credential validation. I look for 4723 for the change itself and correlate any relevant 4776 or Kerberos 4771 by account and time.

</details>


<details>
<summary>32. Why check DC01 when the error appeared on CLIENT01?</summary>

The domain controller processed the domain account change. I use CLIENT01 to establish what desktop session was created and DC01 to inspect the directory request.

</details>


<details>
<summary>33. Did opening the desktop after clearing the requirement validate the replacement password?</summary>

John used the administrator-defined password. The proposed replacement had not been tested by that successful sign-in.

</details>


<details>
<summary>34. Would Success-only auditing show a failed 4723? Can enabling it later recover old failures?</summary>

Failure collection must be active when the event occurs. I enabled it and repeated the test. An empty failure search alone cannot demonstrate that every attempt succeeded.

</details>


<details>
<summary>35. Why would success-only auditing matter to a security analyst?</summary>

A successful reset could appear normal while repeated rejected changes remain invisible. I would check effective auditing, the time range and the matching account before interpreting a gap.

</details>


<details>
<summary>36. Did Kerberos result 0x17 prove that John mistyped the password?</summary>

It indicated an expired key, consistent with the forced change. A later successful request preceded the failed change. Error 1325 gave more detail about the proposed password.

</details>


<details>
<summary>37. If the minimum is seven, is a twelve-character password always acceptable?</summary>

Length is one condition. A long candidate containing the account name John still fails the built-in name check, even with mixed case. I also check complexity categories and history.

</details>


<details>
<summary>38. Can John reuse an administrator&#x27;s password? What about a rejected attempt?</summary>

History applies to John's own previous passwords. A rejected candidate never became his password. Reusing privileged credentials across accounts is unsafe even when the policy permits it.

</details>


<details>
<summary>39. What would CannotChangePassword True and a required change mean together?</summary>

If both restrictions were effective the user would have to complete an operation they could not perform. I would check the account and permissions. John showed False for CannotChangePassword.

</details>


<details>
<summary>40. What does pwdLastSet zero mean? Does a one-day minimum force a wait here?</summary>

With expiry enabled, zero signals a required change. The forced change can occur immediately. After success I saw a non-zero raw value and PasswordExpired False.

</details>


<details>
<summary>41. Which detail closed the incident?</summary>

The restriction error narrowed the cause. The account timestamp confirmed an accepted password. [The successful change on the original screen](evidence/03-user/05-change-confirmed.webp) verified the workflow that had failed.

</details>


## Work through an offline sign-in

<details>
<summary>42. Could John sign in after a restart with DC01 off? Did his identity become local?</summary>

Windows used cached verification information from a prior successful domain sign-in. John retained his domain SID. It did not create `CLIENT01\john`.

</details>


<details>
<summary>43. Could Mohamed sign in offline if he had never used this workstation?</summary>

An existing domain account elsewhere provides no cached verifier on this device. A first domain sign-in would require access to a controller in this lab.

</details>


<details>
<summary>44. Why did John&#x27;s file survive while SYSVOL failed? Was CLIENT01 still joined?</summary>

[The desktop file was local](evidence/05-cache/02-offline.webp). SYSVOL depended on the offline server. PartOfDomain remained True while DC discovery returned 1355.

</details>


<details>
<summary>45. Why could LocalAdmin sign in or approve UAC while DC01 was down?</summary>

The local SAM can validate the account. The enabled local administrator can authorise elevation without contacting the domain.

</details>


<details>
<summary>46. Would running Event Viewer as LocalAdmin change John&#x27;s PowerShell identity?</summary>

John's existing shell still reports `LAB\john`. A separate shell launched under the local administrator's credentials reports `CLIENT01\LocalAdmin`. Elevating one program does not replace the desktop session.

</details>


<details>
<summary>47. Why inspect event 4624 on CLIENT01 even when DC01 is online?</summary>

The workstation creates the interactive logon session and logs it locally. I compare the New Logon account, time and type there. The type 2 event also appeared on CLIENT01.

</details>


<details>
<summary>48. Which ID should I compare with klist, 0x3E7 or 0x5ABB4?</summary>

I used the [New Logon ID](evidence/05-cache/05-cached.webp) for John. The SYSTEM subject had 0x3E7. A SID identifies an account, while the logon ID identifies this session on this boot.

</details>


<details>
<summary>49. If I disable John centrally while the laptop is offline, can he still open it?</summary>

A cached sign-in can still succeed while the device cannot learn the new account state. A fresh online authentication should reject the disabled account. Reconnecting alone does not immediately terminate an open desktop.

</details>


<details>
<summary>50. Does 10 mean ten days or ten sign-ins? What if John signs in fifty times?</summary>

[The setting counts distinct users](evidence/05-cache/06-cache-policy.webp). John occupies one place. The cache has no fixed ten-day expiry and does not inherit the 42-day domain password lifetime.

</details>


<details>
<summary>51. What happens when an eleventh distinct user signs in?</summary>

Assuming the first user has not returned, the oldest cached entry is replaced. This removes that offline sign-in capability, not the directory account or local profile.

</details>


<details>
<summary>52. What would zero change for John and LocalAdmin?</summary>

With cached domain sign-in disabled, John needs a reachable controller for a new domain password logon. LocalAdmin can still use the local SAM.

</details>


<details>
<summary>53. Would I set zero for every travelling employee?</summary>

I would first test how they reach a controller before sign-in. A VPN available only after the desktop opens cannot help with that first step. I would balance offline work against exposure of local data.

</details>


## Follow the same session through recovery

<details>
<summary>54. Must I rejoin or restart CLIENT01 for DNS to work after DC01 returns?</summary>

Neither was necessary here. I allowed the services to start and repeated DNS and discovery checks. A temporary outage alone does not justify rebuilding trust.

</details>


<details>
<summary>55. Could John access shares and obtain tickets without signing out?</summary>

[Both shares returned True](evidence/06-recovery/01-services.webp). The [primary TGT and CIFS ticket](evidence/06-recovery/03-tickets.webp) appeared in the session that began offline. The account could now use online services.

</details>


<details>
<summary>56. Would the type 11 event change to type 2? How would I get a new interactive event?</summary>

The old record stays as written. Sign out fully and sign in at the console with the controller available to create a fresh session. Unlocking is a different operation.

</details>


<details>
<summary>57. Why does klist show five tickets if the policy says ten?</summary>

The ticket cache contains Kerberos tickets for one session. The offline logon policy counts users on the workstation. The two numbers measure unrelated things.

</details>


## Read-only command reminders

| Question | Where I run it | Command |
|---|---|---|
| Which controller can I find now? | CLIENT01 | `nltest /dsgetdc:lab.test /force` |
| Which account owns this process? | Original user shell | `whoami /user` |
| Is the machine joined? | CLIENT01 | `(Get-CimInstance Win32_ComputerSystem).PartOfDomain` |
| Is machine trust healthy? | Elevated on CLIENT01 with DC01 available | `Test-ComputerSecureChannel -Verbose` |
| Which policy applies? | DC01 | `Get-ADUserResultantPasswordPolicy john` and `Get-ADDefaultDomainPasswordPolicy` |
| Can the user open SYSVOL? | John's shell | `Test-Path "\\DC01\SYSVOL"` |
| Which tickets belong to this session? | Same shell | `klist` |

## Microsoft references

[Successful logon and logon types](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4624) · [Cached domain logon](https://learn.microsoft.com/en-us/troubleshoot/windows-server/user-profiles-and-logon/cached-domain-logon-information) · [Cache size and replacement](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/interactive-logon-number-of-previous-logons-to-cache-in-case-domain-controller-is-not-available) · [User profiles](https://learn.microsoft.com/en-us/windows/win32/shell/about-user-profiles) · [klist](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/klist)
