# Local Users, Groups and Permissions — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

## 1. Inspect existing local accounts and groups

On SERVER1, press Win+R, enter `lusrmgr.msc` and explore Users and Groups. Open Windows PowerShell as Administrator for the following checks.

```powershell
Get-LocalUser | Format-Table Name, Enabled, Description
Get-LocalGroup | Format-Table Name, Description
Get-LocalGroupMember -Group 'Administrators'
whoami
```

![Local accounts and groups](evidence/01-local-users.webp)

![Administrator membership and identity](evidence/02-admin-membership.webp)

Administrator was enabled; DefaultAccount, Guest and WDAGUtilityAccount were disabled. The only direct member of Administrators was SERVER1\Administrator. Leave the built-in accounts unchanged. The original group listing also requested an Enabled column, which was empty because local groups lack that property.

## 2. Create Ahmed using the GUI

1. Open `lusrmgr.msc` → Users.
2. Right-click Users → New User.
3. Enter the following settings.

| Field | Value |
|---|---|
| User name | Ahmed |
| Full name | Ahmed - Lab User |
| Description | Local standard user for testing |
| Password / confirmation | A strong unique lab password |
| User must change password at next logon | Unchecked |
| User cannot change password | Unchecked |
| Password never expires | Unchecked |
| Account is disabled | Unchecked |

These are the settings from the original creation procedure; the screenshot verifies the account state and membership, not every dialog field. Select Create, then Close. Do not add Ahmed to Administrators.

```powershell
Get-LocalUser -Name 'Ahmed' | Format-List Name, Enabled, SID
Get-LocalGroupMember -Group 'Users'
Get-LocalGroupMember -Group 'Administrators'
```

![Ahmed account verification](evidence/03-ahmed.webp)

Ahmed was enabled, with RID 1001, and belonged to Users rather than Administrators. Windows uses the SID to identify the account even if its name changes. The rename and delete/recreate experiments were intentionally skipped.

## 3. Create IT-Support using PowerShell

From the administrator session:

```powershell
New-LocalGroup -Name 'IT-Support' -Description 'Local IT Support security group'
Add-LocalGroupMember -Group 'IT-Support' -Member 'SERVER1\Ahmed'
Get-LocalGroupMember -Group 'IT-Support'
Get-LocalGroup -Name 'IT-Support' | Format-List Name, Description, SID
```

![Group creation and membership](evidence/04-it-support.webp)

The group had RID 1002 and contained Ahmed. Membership alone does not grant administrator privileges.

## 4. Configure group-based NTFS permissions

Create a dedicated empty test folder from the administrator session:

```powershell
New-Item -Path 'E:\IT-Support' -ItemType Directory
```

1. Open File Explorer → `E:\IT-Support` → Properties → Security → Advanced.
2. Select Disable inheritance → Convert inherited permissions into explicit permissions on this object.
3. Retain SYSTEM and Administrators with Full Control. Remove unnecessary general access entries, such as Users or Authenticated Users, if present. Confirm administrative access remains available.
4. Select Add → Select a principal → enter `SERVER1\IT-Support` and check the name.
5. Set Type to Allow, Applies to to This folder, subfolders and files, and Basic permissions to Modify.
6. Apply and confirm the changes.

Only modify the dedicated test folder, not the root of E: or system directories. The aim is to grant file management without granting management of the folder ACL itself.

```powershell
icacls 'E:\IT-Support'
Get-Acl 'E:\IT-Support' | Select-Object -ExpandProperty Access |
    Format-Table IdentityReference, FileSystemRights, AccessControlType, IsInherited -AutoSize
```

![NTFS permission verification](evidence/05-ntfs-acl.webp)

All three Allow entries were explicit (`IsInherited = False`). The `(OI)(CI)` flags allow propagation to files and subfolders. `(F)` means Full Control and `(M)` means Modify.

## 5. Test access as Ahmed

Start a fresh PowerShell session with Ahmed's credentials from the administrator window:

```powershell
runas /user:SERVER1\Ahmed powershell.exe
```

In the new window, confirm the identity and access token before testing permissions:

```powershell
whoami
whoami /groups
New-Item -Path 'E:\IT-Support\Ticket01.txt' -ItemType File
Set-Content 'E:\IT-Support\Ticket01.txt' 'Network issue resolved.'
Get-Content 'E:\IT-Support\Ticket01.txt'
Remove-Item 'E:\IT-Support\Ticket01.txt'
net user PrivilegeTest * /add
```

![Access token and permission tests](evidence/06-access-token-and-tests.webp)

The token contained IT-Support and Users, not Administrators, and showed Medium Mandatory Level. File creation, writing and reading succeeded. Deletion produced no error; a separate `Test-Path` check was not recorded. The sample text is test data, not a real support incident.

The final command prompts for a test password. It deliberately attempts an administrative action in the isolated lab and returned System error 5 — Access is denied. If reproducing this test, first ensure the test account name is unused. If creation unexpectedly succeeds, investigate the token and memberships and remove only the newly created test account as administrator. Close Ahmed's session.

## 6. Reset the password

This simulates a forgotten-password request. In a real support environment, verify the requester's identity and follow the organisation's password reset procedure before acting.

From the administrator session:

```powershell
$Password = Read-Host 'Enter new password for Ahmed' -AsSecureString
Set-LocalUser -Name 'Ahmed' -Password $Password
Remove-Variable Password
Get-LocalUser -Name 'Ahmed' | Format-List Name, Enabled, PasswordLastSet
runas /user:SERVER1\Ahmed powershell.exe
```

![Password reset timestamp](evidence/07-password-reset.webp)

In the new window, run `whoami`.

![Authentication after password reset](evidence/08-password-reset-authentication.webp)

The timestamp was 13 December 2026 at 10:59:56 AM. The new session authenticated successfully. The old password was not tested. Close the Ahmed session before the next exercise.

## 7. Disable the account and test authentication

This simulates temporarily withdrawing a user's access without deleting their account. From the administrator session:

```powershell
Get-LocalUser -Name 'Ahmed' | Format-Table Name, Enabled, SID
Disable-LocalUser -Name 'Ahmed'
Get-LocalUser -Name 'Ahmed' | Format-Table Name, Enabled, SID
runas /user:SERVER1\Ahmed powershell.exe
```

![Account disabled, SID unchanged](evidence/09-account-disabled.webp)

![Authentication denied](evidence/10-authentication-denied.webp)

The Enabled flag changed from True to False, the SID stayed the same and RUNAS returned error 1327 (account restrictions). Error 1327 is not exclusive to disabled accounts; the controlled disable/enable sequence establishes the context here.

## 8. Restore the account and verify

```powershell
Enable-LocalUser -Name 'Ahmed'
Get-LocalUser -Name 'Ahmed' | Format-Table Name, Enabled, SID
Get-LocalGroupMember -Group 'IT-Support'
runas /user:SERVER1\Ahmed powershell.exe
```

In Ahmed's new window, run `whoami` and close the test session after verification.

![Account restored and authentication succeeds](evidence/11-account-restored.webp)

Ahmed was enabled again with the original SID and IT-Support membership intact. The authentication succeeded. Disabling prevents new authentication but may not terminate existing sessions or invalidate existing tokens immediately. No user deletion or domain administration was performed.

## 9. SMB sharing and effective permissions extension

The original eight exercises above remain unchanged. Continue with the [SMB File Sharing and Effective Permissions practical walkthrough](smb-and-share-permissions.md), which extends the existing Ahmed account, IT-Support group and E: folder with five verified local/network access experiments, inheritance, ownership and troubleshooting evidence.
