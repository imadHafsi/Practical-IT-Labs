# Why did John still have both Finance groups after I removed him?

[Overview](README.md) · [Practical walkthrough](practical-walkthrough.md) · [Revision guide](quick-reference.md)

I had [added John to GG-Finance](practical-walkthrough.md#6-add-john-and-check-both-tabs) on DC01. When I checked his desktop on CLIENT01, I could not see the group. I used that difference to test what happens when I change membership while someone is signed in.

**Which computer should I check?**

| If I want to know… | I check… |
|---|---|
| Is John in the group right now in Active Directory? | DC01, using `Get-ADUser` and `Get-ADGroupMember` |
| Which groups does John's open PowerShell window know about? | CLIENT01, using `whoami /groups` as John |
| Who changed the group, and when? | The Security log on DC01 |

Windows creates an access token when John signs in. It contains his identity and the security groups Windows can use when checking his access. I wanted to see how long the information in that token stayed the same.

If you already completed step 10 in the walkthrough, use the screenshots here to review your results. There is no need to remove John a second time.

## 1. CLIENT01 · Check the open session

On CLIENT01 I opened an ordinary PowerShell window as John. Running the shell under a different administrator account would have answered a different question.

```powershell
whoami
whoami /user
whoami /groups
```

The first command checked the name. The second let me match the SID against the account I had inspected on DC01. The third showed the groups in the current process token. I looked for the two SID endings I had recorded earlier, 1109 and 1113.

<details>
<summary>Evidence 19 · The existing session belongs to lab\john, RID 1107. Neither Finance SID appears.</summary>

![Old session](evidence/05-access-tokens/19-old-session.webp)

</details>

The directory already contained both membership links. I saved this result before ending the session because signing out would remove my opportunity to inspect that token.

## 2. CLIENT01 · Sign out and sign back in

I saved my work, selected **Start → account menu → Sign out**, signed back in as `LAB\john` with DC01 online and repeated the three commands.

<details>
<summary>Evidence 20 · The same user SID now appears with GG-Finance and DL-Finance-Modify enabled in the group list.</summary>

![Fresh session](evidence/05-access-tokens/20-fresh-session.webp)

</details>

| Entry | What I learned from this session |
|---|---|
| `LAB\GG-Finance` · 1109 | I had added John directly. |
| `LAB\DL-Finance-Modify` · 1113 | Windows included the nested destination even though John's directory attribute omitted it. |
| `LAB\GG-HR` and `LAB\DL-Finance-Read` | Neither appeared. My configuration connected the Read group to HR. |
| `BUILTIN\Users` | This is the workstation's built-in Users group. Its SID ends in 545. |
| Everyone, INTERACTIVE, CONSOLE LOGON and Authenticated Users | Windows included identities associated with the sign-in context. I had not created them in Groups. |
| Medium Mandatory Level | This entry describes the integrity level of the process. |

The Type column displayed `Group` for GG-Finance and `Alias` for DL-Finance-Modify. I used DC01's `GroupScope` field to establish the actual directory scopes. The local output did not list `LAB\Domain Users` by name in either capture. I confirmed the primary group through `PrimaryGroupID = 513` on DC01 and left the reason for the display difference unresolved.

## 3. DC01 · Remove John from GG-Finance

I left the new CLIENT01 session open. On DC01 I opened **ADUC → Groups → GG-Finance → Properties → Members**, selected **John → Remove → Yes → Apply** and closed the dialog. I removed the membership only. I retained John's account and the two groups.

```powershell
Get-ADUser -Identity john -Properties MemberOf,PrimaryGroupID |
    Format-List Name,PrimaryGroupID,MemberOf

Get-ADGroupMember -Identity "DL-Finance-Modify" -Recursive
```

<details>
<summary>Evidence 21 · The direct list is empty, the primary group is still 513 and the recursive check no longer lists John.</summary>

![Directory after removal](evidence/05-access-tokens/21-directory-after-removal.webp)

</details>

The first query checked the link I had edited. The second checked whether John was still reachable through the destination group. In a larger directory, another nested group or a direct assignment could leave a second path intact. An empty recursive result by itself cannot tell me whether an empty subgroup remains attached.

## 4. CLIENT01 · Try a policy update without signing out

On CLIENT01 I returned to John's original window for this sign-in.

```powershell
whoami /groups
gpupdate /force
whoami /groups
```

<details>
<summary>Evidence 22 · Both Computer Policy and User Policy completed successfully. The two Finance entries are present above and below the update.</summary>

![Policy refresh](evidence/05-access-tokens/22-policy-refresh.webp)

</details>

The first listing still contained both SIDs. I forced Group Policy processing to check whether it would also refresh the local token. The success messages covered policy processing. The second listing showed that the two entries remained enabled.

I would not diagnose a replication failure from this comparison. DC01 showed the change I had just made. John's PowerShell window still showed the groups he had when he signed in. Reopening an ordinary shell from the same desktop generally uses the existing sign-in context. Locking and unlocking also resumes that session. I tested policy refresh and a fresh sign-in here.

## 5. CLIENT01 · Sign in again after removal

I signed out of CLIENT01, signed in again with DC01 available and ran `whoami`, `whoami /user` and `whoami /groups`.

<details>
<summary>Evidence 23 · John still has RID 1107. Both 1109 and 1113 have disappeared from the new group list.</summary>

![New session after removal](evidence/05-access-tokens/23-new-session-after-removal.webp)

</details>

This completed the comparison in both directions. The desktop token had retained the earlier state after addition and again after removal. Each fresh sign-in reflected the new state.

If a local file granted Modify through a SID still enabled in the old token, a local access check could still grant it, subject to the rest of the permissions. I did not configure that file. I also did not test a remote share. For SMB I would check the server session, authentication and permissions separately.

## 6. DC01 · Add John back to GG-Finance

On DC01 I opened **Employees → Finance → John → Properties → Member Of → Add**, entered `GG-Finance` and used **Check Names → OK → Apply → OK**. This time I worked from John’s side of the same relationship. Adding him directly to DL-Finance-Modify would have changed the design.

## 7. Reconstruct the sequence on DC01

I opened **Event Viewer → Windows Logs → Security → Filter Current Log** and entered the following IDs in the event ID field.

```text
4727,4728,4729,4731,4732
```

<details>
<summary>Evidence 24 · The filter matched 56 of 36,263 records. The latest visible row is the removal at 13:48:52.</summary>

![Filtered log](evidence/06-audit-and-restoration/24-filtered-log.webp)

</details>

I did not treat 56 as a count of lab actions. The filter included earlier activity with the same IDs. The list also did not show the later addition. I used individual **General** pages to establish which operations involved my groups. If the view is stale, refresh it with **F5** and check the time range.

I read **Subject** as the account performing the operation, **Member** as the object being added or removed, and **Group** as the destination. Creation records use **New Group**. The six records below show Audit Success on `DC01.lab.test` on 30 December 2026. All show `LAB\Administrator` and subject Logon ID `0x5E282`. The session ID helps correlate records on this machine. It does not identify a person independently of the account.

| Time | ID | Change confirmed in the event details |
|---|---:|---|
| 12:14:05 | 4727 | Created GG-Finance |
| 12:26:04 | 4728 | Added John to GG-Finance |
| 12:31:01 | 4731 | Created DL-Finance-Modify |
| 12:50:19 | 4732 | Added GG-Finance to DL-Finance-Modify |
| 13:48:52 | 4729 | Removed John from GG-Finance |
| 13:59:12 | 4728 | Added John back to GG-Finance |

### What established the original relationship?

<details>
<summary>Evidence 25 · New Group identifies GG-Finance. The time matches WhenCreated exactly.</summary>

![Event 4727](evidence/06-audit-and-restoration/25-event-4727.webp)

</details>

<details>
<summary>Evidence 26 · The member DN places John under Employees/Finance. Group identifies GG-Finance at 12:26:04.</summary>

![Event 4728 first](evidence/06-audit-and-restoration/26-event-4728-first.webp)

</details>

The second time matches the earlier `WhenChanged` capture. That field may change again. The event preserves the operation and actor while the record remains in the log.

### Why did nesting produce a local group event?

<details>
<summary>Evidence 27 · The new security-enabled local group on DC01 is LAB\DL-Finance-Modify.</summary>

![Event 4731](evidence/06-audit-and-restoration/27-event-4731.webp)

</details>

<details>
<summary>Evidence 28 · The member is GG-Finance under Groups. The destination is DL-Finance-Modify.</summary>

![Event 4732](evidence/06-audit-and-restoration/28-event-4732.webp)

</details>

The destination determines the event family. Here the member was itself a Global group. The directory inventory confirms the destination was Domain Local. On a workstation the same event ID could describe a machine-local group. The server and group identity matter.

### Which addition restored John?

<details>
<summary>Evidence 29 · The 13:48:52 record names John as the removed member and GG-Finance as the changed group.</summary>

![Event 4729](evidence/06-audit-and-restoration/29-event-4729.webp)

</details>

<details>
<summary>Evidence 30 · The 13:59:12 record names the same member and destination after the removal.</summary>

![Event 4728 restored](evidence/06-audit-and-restoration/30-event-4728-restored.webp)

</details>

The gap was 10 minutes and 20 seconds. The loss of an indirect path did not require a separate removal from DL-Finance-Modify. I would expect 4733 for a direct removal from that destination. My filter excluded 4733, so this view cannot prove its absence. Refreshing policy or signing in does not add a directory member.

## 8. DC01 · Check that John is back

I finished on DC01 with the same recursive lookup used after removal.

```powershell
Get-ADGroupMember -Identity "DL-Finance-Modify" -Recursive
```

<details>
<summary>Evidence 31 · John reappears as a user in Employees/Finance, with RID 1107 and the original GUID.</summary>

![Restored recursive](evidence/06-audit-and-restoration/31-restored-recursive.png)

</details>

The result included `c72839d1-56c7-4a5b-9d1f-7edf306223a5`. The event explained which direct link was restored. The query confirmed that the path reached the same account again. The last client capture predates restoration. I left the final client token and actual file access for the next lab.

[Return to the final lab state](practical-walkthrough.md#11-what-i-kept-for-lab-07) · [Review the evidence questions](quick-reference.md)
