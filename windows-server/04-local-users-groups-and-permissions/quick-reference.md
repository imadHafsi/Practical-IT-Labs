# Local Users, Groups and Permissions — Quick Reference

[Back to the main lab](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Key concepts

| Concept | Meaning |
|---|---|
| SAM | Local account database and management subsystem |
| SID | Identifier used by Windows for a security principal |
| RID | Last component of an account or group SID |
| Access token | Identity, group SIDs and privileges of a session/process |
| ACL / ACE | Access control list / individual access control entry |
| NTFS Modify | Read, write and delete; does not itself grant ACL management or ownership changes |
| Full Control | Includes permission management and taking ownership, subject to Windows access checks |
| Least privilege | Grant only the rights required for the task |
| Explicit vs inherited | Directly assigned entry vs entry inherited from a parent |
| Password reset | Authorised administrative replacement of a password |
| Disable vs delete | Disable retains identity; deletion removes the account |

## Lab configuration

| Item | Value |
|---|---|
| Standard user | SERVER1\Ahmed (RID 1001) |
| Local group | SERVER1\IT-Support (RID 1002) |
| Folder | `E:\IT-Support` |
| Group permission | Modify |
| SYSTEM / Administrators | Full Control |
| Final account state | Enabled |

## Commands

| Command | Purpose |
|---|---|
| `lusrmgr.msc` | Local identity management |
| `Get-LocalUser` | Account state and SID |
| `Get-LocalGroup` | Groups |
| `Get-LocalGroupMember -Group IT-Support` | Group membership |
| `whoami /groups` | Effective token groups |
| `icacls E:\IT-Support` | Inspect NTFS ACL |
| `Get-Acl E:\IT-Support` | Inspect access rules |
| `Set-LocalUser` | Reset password or account settings |
| `Disable-LocalUser` / `Enable-LocalUser` | Control new sign-ins |
| `runas /user:SERVER1\Ahmed powershell.exe` | Test another identity |

## Results and troubleshooting

Ahmed RID 1001; IT-Support RID 1002. Group Modify permits file management, not administrative account creation. SYSTEM and Administrators retain Full Control. Error 5 means access denied; error 1327 means account restrictions (disabled account confirmed in this test). Check identity, token, ACL and account state before changing access. Never capture passwords.


## GUI navigation

| Task | Path |
|---|---|
| Create or inspect a local user | `lusrmgr.msc` → Users |
| Inspect local groups | `lusrmgr.msc` → Groups |
| Reset local password | Users → right-click account → Set Password |
| Disable or enable a user | Users → account Properties → Account is disabled |
| Inspect folder ACL | Folder Properties → Security → Advanced |

## Read-only checks

```powershell
Get-LocalUser -Name 'Ahmed' | Format-List Name, Enabled, SID, PasswordLastSet
Get-LocalGroupMember -Group 'IT-Support'
Get-LocalGroupMember -Group 'Administrators'
whoami
whoami /groups
icacls 'E:\IT-Support'
Get-Acl 'E:\IT-Support'
```

## Configuration commands

Run in the administrator session only when needed. These commands change the system; the walkthrough shows the actual order and verification steps.

```powershell
New-LocalGroup -Name 'IT-Support' -Description 'Local IT Support security group'
Add-LocalGroupMember -Group 'IT-Support' -Member 'SERVER1\Ahmed'
$Password = Read-Host 'New password' -AsSecureString
Set-LocalUser -Name 'Ahmed' -Password $Password
Remove-Variable Password
# Account state changes — choose the appropriate operation:
Disable-LocalUser -Name 'Ahmed'
Enable-LocalUser -Name 'Ahmed'
```

## Troubleshooting checklist

| Symptom | First checks |
|---|---|
| Access denied to a folder | Confirm identity, token groups and NTFS ACL |
| New group membership not effective | Start a fresh authenticated session and check `whoami /groups` |
| System error 5 | Verify privileges and elevation requirements |
| RUNAS error 1327 | Inspect account state and applicable logon restrictions |
| Password reset appears unsuccessful | Check PasswordLastSet and test new authentication |
| Disabled account still has an open session | Existing access tokens may persist; handle session termination separately |

Never publish passwords. Resetting passwords and changing access should follow authorisation and identity-verification procedures.

## SMB sharing and effective permissions

| Concept | Meaning |
|---|---|
| SMB / TCP 445 | Network file sharing protocol / default direct-hosted port |
| UNC | Universal Naming Convention, e.g. `\\SERVER1\IT-Support` |
| LanmanServer | Provides SMB shares |
| LanmanWorkstation | SMB client connections |
| Share Read / Change / Full Control | Network share access rights |
| NTFS Read / Modify / Full Control | File system access rights, local and network |
| Effective network access | Requested action must be allowed at both layers |
| WRITE_DAC | Right to change the DACL; not part of ordinary NTFS Modify |
| Owner | Normally can manage DACL, not automatic data write access |
| Signing / encryption | Integrity and authenticity / confidentiality and integrity |
| UserName / Credential | Client context / remote authentication identity |

| Share | NTFS | Typical SMB access for tested group |
|---|---|---|
| Read | Modify | Read |
| Change | Modify | Modify |
| Change | Read | Read |
| Full Control | Modify | Modify, not folder ACL management |

Local disk access ignores share permissions. Effective rights also depend on group memberships, ACEs, ownership and privileges. See [the full SMB walkthrough](smb-and-share-permissions.md) for all five verified tests.

| Task | GUI or command |
|---|---|
| Share ACL | Folder Properties > Sharing > Advanced Sharing > Permissions |
| NTFS ACL / inheritance | Folder Properties > Security > Advanced |
| Inspect services | `services.msc` > Server / Workstation |
| Inspect inbound rules | `wf.msc` > Inbound Rules > SMB-In |
| TCP connectivity | `Test-NetConnection 192.168.100.10 -Port 445` |
| Active client connections | `Get-SmbConnection \| Format-List *` |
| Disconnect only lab share | `net use \\192.168.100.10\IT-Support /delete` |
| Recursive ACL inspection | `icacls 'E:\IT-Support' /T` |
| Identity | `whoami` / `whoami /all` |

If TCP fails, check addressing, services, listener and firewall. If TCP succeeds but authentication fails, verify credentials and session context. If authentication succeeds but file operations fail, inspect both ACLs and the access token. Avoid weakening firewall rules, SMB signing or authentication to bypass a problem. When changing share rights, close existing opens and reconnect to the intended share. Keep administrator access and verify ACLs after failed changes.
