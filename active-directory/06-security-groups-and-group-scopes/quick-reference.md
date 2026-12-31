# Security groups and group scopes · Revision guide

[Overview](README.md) · [Walkthrough](practical-walkthrough.md) · [Membership experiment](membership-and-access-tokens.md)

I started with John in the Finance OU. Open each question to check your answer. The examples about other employees and file servers are practice scenarios.

## Start with John

<details>
<summary>1. Does moving John into the Finance OU add him to GG-Finance?</summary>

No. I had to add John to the group separately.

</details>

<details>
<summary>2. Where can I see who belongs to GG-Finance?</summary>

On DC01 I opened Active Directory Users and Computers, selected Groups, opened GG-Finance and selected Members.

</details>

<details>
<summary>3. Does the group name tell me what John can do with a file?</summary>

No. I need to check the permissions on the folder and, for network access, the share.

</details>

## Read the default groups

<details>
<summary>4. Why did I see Domain Controllers in two places?</summary>

The OU contains DC01. The Global security group under Users represents controller accounts. I checked the object class and distinguished name.

</details>

<details>
<summary>5. Does the folder beside Domain Computers show where CLIENT01 lives?</summary>

It shows the location of the listed group. My workstation was in Workstations while Domain Computers was in Users.

</details>

<details>
<summary>6. Would Ahmed created directly in HR normally join Domain Users?</summary>

Yes. The ordinary default primary group is independent of the chosen OU.

</details>

<details>
<summary>7. Why did John and Administrator both have 513?</summary>

Both used Domain Users as primary group. Administrator held other privileged memberships. An account's primary group is not a ranking of its privileges.

</details>

<details>
<summary>8. Does Domain Users make John a local administrator?</summary>

No. I would check the workstation's Administrators group and applicable policies separately.

</details>

<details>
<summary>9. How do I interpret an empty MemberOf and PrimaryGroupID 513?</summary>

The account still has Domain Users as its primary group. The direct memberOf attribute excludes this relationship and does not expand nesting.

</details>

<details>
<summary>10. Why did ADUC display six groups for Administrator while I expected five memberOf values?</summary>

The GUI includes the primary group. The shell display was abbreviated. Expanding the property is safer than counting comma-separated pieces of DNs.

</details>

<details>
<summary>11. Which numbers distinguish John, Administrator and their primary group?</summary>

John's RID was 1107, Administrator's was 500 and Domain Users had RID 513. Each was appended to the same domain SID.

</details>

<details>
<summary>12. Which primary groups did I find for the two computer accounts?</summary>

CLIENT01 used Domain Computers, 515. DC01 used Domain Controllers, 516. Their own account RIDs were 1106 and 1003.

</details>

<details>
<summary>13. Would FS01 moving to Servers change 515 to 516?</summary>

A member file server normally keeps 515 after a move. Promotion to a writable controller normally changes the primary group to 516. Installing a role alone does not promote the server.

</details>

## Choose a category and scope

<details>
<summary>14. Which group type suits a folder, a printer, delegated password resets or GPO security filtering?</summary>

Security. Each task needs a security principal. A GPO is linked to a site, domain or OU and its filtering can use security groups.

</details>

<details>
<summary>15. Can I send announcements immediately after creating a Distribution group?</summary>

I need a mail system and recipient configuration. A Distribution group alone does not deliver messages or grant file permissions.

</details>

<details>
<summary>16. Can John belong to both categories?</summary>

Yes. The purposes are independent. In a supported mail environment a security group can also be mail-enabled.

</details>

<details>
<summary>17. What did the new group window select by default?</summary>

In my Groups OU it selected Global and Security. A prefix such as DL does not change those controls.

</details>

<details>
<summary>18. Why was Domain local unavailable on the existing Global group?</summary>

There is no direct Global to Domain Local conversion. A conversion through Universal may be possible if membership restrictions permit it. I did not convert any groups.

</details>

## Group scope rules

I use two questions to choose a scope. Who can join the group? Where can I give the group permissions?

| Scope | Who can join within one forest? | Where can I grant permissions? |
|---|---|---|
| Global | Accounts and Global groups from the group's own domain | Any domain in the forest |
| Domain Local | Accounts, Global groups and Universal groups from any domain, plus Domain Local groups from its own domain | Only the group's own domain |
| Universal | Accounts, Global groups and Universal groups from any domain in the forest | Any domain in the forest |

For practice, imagine Ireland and France are two domains in one forest. John and FS01 are in Ireland. Mohamed and FS02 are in France.

<details>
<summary>19. Can a Global group in Ireland accept John from Ireland and Mohamed from France?</summary>

Only John directly. The rule applies to the account's domain. A French Global group also cannot join that Irish Global group.

</details>

<details>
<summary>20. Could that Irish Global group receive Read on a French resource?</summary>

Yes within the example forest. Where members come from and where permissions can be assigned are separate questions.

</details>

<details>
<summary>21. Can an Irish Domain Local group receive both employees?</summary>

Yes. Its membership includes eligible accounts from its own domain and other domains. The word local limits where I can assign permissions.

</details>

<details>
<summary>22. Could GG-Finance-France join DL-Finance-Modify in Ireland?</summary>

Yes. The French group gathers French accounts and can itself join the Irish Domain Local group.

</details>

<details>
<summary>23. Could I grant the Irish Domain Local group Modify on FS02 in France?</summary>

No. I would create a resource group in the domain of FS02 and put the appropriate role groups in it.

</details>

<details>
<summary>24. Can a Domain Local group receive another Domain Local group?</summary>

Yes if they are in the same domain and the membership is otherwise valid. It cannot receive a Domain Local group from another domain.

</details>

<details>
<summary>25. Can a Universal group receive accounts and Global groups from several domains?</summary>

Yes within the same forest. It can also contain other Universal groups there. Its permissions can span those domains.

</details>

<details>
<summary>26. Can a Universal group receive an Irish Domain Local group if both are in Ireland?</summary>

No. The reverse direction is valid. The scope of the member matters as well as its domain.

</details>

<details>
<summary>27. When would I introduce a Universal group?</summary>

I could collect national Finance Global groups into a shared role used across several domains. My single-domain exercise did not need that layer.

</details>

<details>
<summary>28. Do two offices automatically require Universal groups?</summary>

No. Sites and domains describe different things. Users in two offices can belong to one domain and share a Global group.

</details>

## Build and trace the path

<details>
<summary>29. What existed before GG-Finance had any members?</summary>

The object already had a GUID and a SID ending in 1109. Its DN was `CN=GG-Finance,OU=Groups,DC=lab,DC=test`.

</details>

<details>
<summary>30. What changed when I added John?</summary>

The group's Members and WhenChanged values changed. John's backlink showed GG-Finance. The group's GUID, SID and creation time stayed fixed. John remained in Finance with primary group 513.

</details>

<details>
<summary>31. Why did John have two entries in ADUC but only one in memberOf?</summary>

Domain Users was primary. GG-Finance was the additional direct entry.

</details>

<details>
<summary>32. What is the difference between Members and Member Of on GG-Finance?</summary>

Members contained John. Member Of showed the destination group DL-Finance-Modify after nesting.

</details>

<details>
<summary>33. Can I make the same link from either side?</summary>

Yes. Add the member through the destination's Members tab or add the destination through the member's Member Of tab.

</details>

<details>
<summary>34. How did I check just the group OU?</summary>

I used `-Filter *` to match groups and `-SearchBase` to start at the Groups OU. The default subtree search also includes any children.

</details>

<details>
<summary>35. Which group receives GG-HR and why?</summary>

DL-Finance-Read. Finance identifies the folder and Read describes the intended permission. HR identifies the people.

</details>

<details>
<summary>36. Could I reverse GG-Finance and DL-Finance-Modify?</summary>

No. Global scope does not accept Domain Local groups. The role group belongs inside the resource group.

</details>

<details>
<summary>37. What did the direct lookup return?</summary>

GG-Finance, class group, RID 1109. It was the direct member of DL-Finance-Modify.

</details>

<details>
<summary>38. Why did the recursive lookup return John alone?</summary>

It followed the intermediate group and returned the user at the end of this path. I needed the direct results to explain the route.

</details>

<details>
<summary>39. If I add Ahmed to GG-Finance, should I also add him directly to the Modify group?</summary>

No. He already gains the nested path. A second grant could survive removal from the role group.

</details>

<details>
<summary>40. If I remove John, does the outer group become empty?</summary>

Its direct member GG-Finance remains. With no remaining end users in that path, the recursive query returned no John.

</details>

<details>
<summary>41. Which part of AGDLP remains untested?</summary>

The P. I still need to assign share and NTFS permissions and test operations on FS01. Naming a group Modify changes no file ACL.

</details>

## Interpret the session

<details>
<summary>42. How can John have the same SID but different groups after signing in?</summary>

The SID identifies the account. Windows creates a new security context at sign-in using the memberships available then.

</details>

<details>
<summary>43. Why did DL-Finance-Modify appear in whoami but not in John&#x27;s memberOf?</summary>

The new token included the nested security group. The directory attribute showed only the direct additional group.

</details>

<details>
<summary>44. Why were GG-HR and DL-Finance-Read absent?</summary>

I established no membership path from John to those groups. Naming both destination groups Finance does not connect them.

</details>

<details>
<summary>45. Are all rows in whoami groups I created?</summary>

No. Built-in groups, special identities and an integrity label appeared alongside my domain groups.

</details>

<details>
<summary>46. Did the absence of a Domain Users row prove that John lost his primary group?</summary>

No. DC01 reported 513. I left the missing display entry unexplained.

</details>

<details>
<summary>47. Why did I use John&#x27;s ordinary shell?</summary>

I needed the security context of the affected user. Running under alternate credentials would test the other account.

</details>

<details>
<summary>48. Did the old token change immediately after removal?</summary>

Both Finance SIDs remained enabled while DC01 no longer returned John. This was consistent with a session established earlier.

</details>

<details>
<summary>49. Did gpupdate fail?</summary>

Both policy updates reported success. The two Finance entries remained. Policy processing and creating a fresh sign-in token are separate operations.

</details>

<details>
<summary>50. Would opening another ordinary shell or unlocking the screen provide the same comparison?</summary>

Those actions generally continue the same sign-in context. I signed out completely and signed in with the controller available.

</details>

<details>
<summary>51. Could a local file still be editable after removal?</summary>

Potentially, if the existing token and applicable permissions still allow the operation. This was a design question. I did not test a file here.

</details>

<details>
<summary>52. Does this prove a remote share remains accessible?</summary>

No. Check the actual server session, authentication, share permissions and NTFS permissions. Test the requested operation.

</details>

<details>
<summary>53. Should I troubleshoot replication immediately?</summary>

This lab has one controller. I first compare what each tool queried and when the session began. In a larger environment I would also identify the controller used.

</details>

## Read the Security log

<details>
<summary>54. Where did I look for a domain group change?</summary>

On DC01, the controller that processed the change. CLIENT01 was useful for inspecting the user's current token.

</details>

<details>
<summary>55. What do Subject, Member and Group identify?</summary>

The caller, the object added or removed, and the destination group. In the first addition these were Administrator, John and GG-Finance.

</details>

<details>
<summary>56. Which IDs distinguished the two group creations?</summary>

4727 identified the Global group. 4731 identified the Domain Local group on DC01.

</details>

<details>
<summary>57. Why did nesting generate 4732 when the added group was Global?</summary>

The destination was Domain Local. Its direct membership changed. A user added to the same destination would also use 4732.

</details>

<details>
<summary>58. Why would removing John generate 4729 without requiring 4733?</summary>

I removed the user from a Global group. The outer group's direct membership remained intact. The filter excluded 4733, so the list alone cannot establish its absence.

</details>

<details>
<summary>59. Can gpupdate or signing in explain the second 4728?</summary>

Neither action adds a member. The later record explicitly identifies John being added back to GG-Finance.

</details>

<details>
<summary>60. Which time proves restoration?</summary>

13:59:12 follows the removal at 13:48:52. The 12:26:04 addition predates it. The final recursive lookup confirmed current directory membership.

</details>

<details>
<summary>61. What would I check for a new Domain Admins member?</summary>

Look for 4728 and verify the destination is Domain Admins, then inspect Subject, Member, time and authorisation. An ID alone does not identify the group.

</details>

<details>
<summary>62. What remains to verify before testing Finance access?</summary>

Start a fresh John session after restoration, inspect both Finance entries and test actual file operations once the server permissions exist.

</details>

## What if John changes departments?

Imagine a future Finance folder where members of `GG-Finance` can edit files through `DL-Finance-Modify`. For this exercise, members of `GG-HR` can read a separate HR folder. Assume there are no other ways to access either folder.

<details>
<summary>63. Can Ahmed in the Finance OU read Finance files if he belongs only to GG-HR?</summary>

Under the exercise permissions, no. His OU helps determine management and policy scope. It does not place his SID on a folder's permission list.

</details>

<details>
<summary>64. Can Mohamed in HR modify Finance files through GG-Finance?</summary>

Yes, assuming the Finance path grants Modify and the relevant security context includes that membership. The parent OU alone does not decide access.

</details>

<details>
<summary>65. Does Read on HR allow Ahmed to edit a document?</summary>

Read permits opening the file. Saving edits requires suitable write permissions through the applicable access checks.

</details>

<details>
<summary>66. What should I review when John transfers to HR?</summary>

Review the OU, Department and other employee details, remove unneeded Finance access and grant the approved HR memberships. Check applicable policies, existing sessions and any alternate grants.

</details>

<details>
<summary>67. Should Sarah leave IT Support to read one HR report?</summary>

She can retain her existing role. Review whether the intended group grants more than that report. A narrower read group may be appropriate.

</details>

<details>
<summary>68. Can one user have several OUs and several groups?</summary>

An object has one direct parent. Its path may include ancestor OUs. It can belong to many groups simultaneously.

</details>

<details>
<summary>69. Why can a security group receive permissions while an OU can be managed through permissions?</summary>

A group SID can identify the principal receiving a grant. An OU can be the protected object on which an administrator delegates rights.

</details>

<details>
<summary>70. What survives a group rename or move inside the domain?</summary>

The same group keeps its SID, GUID and memberships. Its DN changes and directory links resolve to the new path. Scripts with hard-coded DNs need review.

</details>

<details>
<summary>71. Would recreating GG-Finance repair permissions pointing to its deleted predecessor?</summary>

A new group receives a different SID. Reusing the name and membership list cannot reconnect an old ACL entry. Verify the intended grant before replacing an unresolved SID.

</details>

## Read-only command reminders

| Question | Command | Computer |
|---|---|---|
| Which primary and direct relationships are recorded? | `Get-ADUser john -Properties PrimaryGroupID,MemberOf` | DC01 |
| Which groups sit on either side of the role? | `Get-ADGroup GG-Finance -Properties Members,MemberOf` | DC01 |
| Which group is directly inside the destination? | `Get-ADGroupMember DL-Finance-Modify` | DC01 |
| Which account did the nested path reach? | `Get-ADGroupMember DL-Finance-Modify -Recursive` | DC01 |
| Which user and groups are in my process context? | `whoami /user` and `whoami /groups` | CLIENT01 |

## Microsoft references

[Group scopes and default groups](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/understand-security-groups) · [Primary group ID](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-ada3/e12954a4-6865-4432-94e6-00c310ca87c0) · [Get-ADGroupMember](https://learn.microsoft.com/en-us/powershell/module/activedirectory/get-adgroupmember) · [whoami](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/whoami) · [gpupdate](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/gpupdate) · [Security group auditing](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/audit-security-group-management)

[Return to the lab](README.md)
