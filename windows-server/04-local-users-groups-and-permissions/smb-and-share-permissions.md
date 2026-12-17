# SMB File Sharing and Effective Permissions — Practical Walkthrough

[Back to the lab](README.md) · [Quick reference](quick-reference.md) · [Original walkthrough](practical-walkthrough.md)

## 1. Why I extended the lab

The original local permissions exercise demonstrated group-based NTFS access, but did not test SMB share permissions. I extended the same environment to compare local and network access, change one permission layer at a time, and verify the outcome using the existing standard user rather than an administrator.

| Component | Configuration |
|---|---|
| Server | SERVER1, Windows Server 2025 Standard Evaluation, WORKGROUP |
| Client | AERO, Windows 11 Home |
| Network | VMware VMnet1 host-only |
| Server / client IP | 192.168.100.10 / 192.168.100.1 |
| Account / group | SERVER1\Ahmed / SERVER1\IT-Support |
| Local folder | `E:\IT-Support` |
| SMB share | `\\192.168.100.10\IT-Support` |
| Protocol | SMB over TCP 445 |

## 2. Concepts

NTFS permissions are applied by the file system to local disk access and SMB file access. Share permissions apply when accessing a resource through an SMB share, including a UNC path used on the server itself. An RDP session opening a local disk path uses NTFS permissions, not share permissions. Authentication establishes an identity; authorization checks what that identity may do. Windows compares the access token (user SID, group SIDs and relevant privileges) with the resource's DACL (discretionary access control list). Each ACE is an access control entry. Group-based assignment avoids configuring each account separately.

| NTFS basic permission | Typical rights |
|---|---|
| Read | Read data and attributes |
| Write | Write data / create objects, depending on scope |
| List folder contents | List and traverse directories |
| Read & execute | Read and execute files / traverse directories |
| Modify | Read, write, execute and delete |
| Full control | Modify plus management of permissions and ownership, subject to access checks |

| Share permission | Typical rights at the share layer |
|---|---|
| Read | List and read |
| Change | Read, create, write, rename and delete |
| Full Control | Change plus permission-management rights at this layer |

For SMB access, the requested operation must be allowed at both layers. The common shorthand is the intersection of effective share rights and effective NTFS rights, not a universal numeric ranking of permissions. Within each layer, group membership, ACE scope, explicit/inherited entries, deny ACEs, ownership and privileges can affect the decision. Ownership normally gives a user the ability to read and change the DACL (subject to restrictions), not automatic permission to write file data. Full control over a folder does not make someone a local administrator.

```mermaid
flowchart TD
  A[AERO SMB client] --> B[Authentication on SERVER1]
  B --> C[Share permission check]
  C --> D[NTFS access check]
  L[Local Ahmed session on SERVER1] --> D
  D --> E[File or folder operation]
```

## 3. Baseline inspection

On SERVER1, open E:\IT-Support > Properties > Security. IT-Support had Modify, including read and write, without Full Control. Sharing showed Not Shared and password-protected sharing. SYSTEM and Administrators were present; their full control entries were verified later in Advanced Security Settings. No change was made during inspection.

![Ntfs modify](evidence/smb-and-share-permissions/baseline/01-ntfs-modify.webp)

![Not shared](evidence/smb-and-share-permissions/baseline/02-not-shared.webp)

## 4. Configure the SMB share

Open Sharing > Advanced Sharing, select Share this folder and use the name IT-Support. Advanced Sharing allows independent configuration of share permissions. The share name need not match the physical directory name. Limit simultaneous users controls connection limits; Comments describes the share; Caching controls offline file availability.

The initial permission was Everyone: Read. Everyone is a broad security principal, not a guarantee of anonymous access. Password-protected sharing and NTFS checks still apply. Add SERVER1\IT-Support with Read, add the Administrators group with Full Control, then remove Everyone. Do not use Deny merely to remove an allow entry.

Apply and close the dialogs. Sharing then showed Shared and `\\SERVER1\IT-Support`. The IP-based UNC path avoids introducing name-resolution dependencies. UNC means Universal Naming Convention.

![Default everyone read](evidence/smb-and-share-permissions/sharing/01-default-everyone-read.webp)

![Administrators group full](evidence/smb-and-share-permissions/sharing/02-administrators-group-full.webp)

![It support read](evidence/smb-and-share-permissions/sharing/03-it-support-read.webp)

![Share active](evidence/smb-and-share-permissions/sharing/04-share-active.webp)

## 5. SMB services, firewall and connectivity

On SERVER1 and AERO, inspect Services (`services.msc`). Server (LanmanServer) provides file, print and named-pipe sharing; Workstation (LanmanWorkstation) creates client SMB connections. Both were Running / Automatic. The server executable was `svchost.exe -k smbsvcs`; the client executable was `svchost.exe -k NetworkService -p`. These identify service host groups, not proof of the service logon identity.

![Server service](evidence/smb-and-share-permissions/connectivity/01-server-service.webp)

![Workstation service](evidence/smb-and-share-permissions/connectivity/02-workstation-service.webp)

On SERVER1 inspect `wf.msc` > Inbound Rules. The screenshot showed File and Printer Sharing (Restrictive) (SMB-In), Public enabled/Allow and a Domain-related rule disabled; some profile and port columns were truncated. I left server rules unchanged. 

![Server restrictive rules](evidence/smb-and-share-permissions/connectivity/03-server-restrictive-rules.webp)

From AERO:

```powershell
Test-NetConnection 192.168.100.10 -Port 445
```

TcpTestSucceeded was True, source 192.168.100.1, interface VMware Network Adapter VMnet1. TCP success does not prove SMB authentication or access authorization. SMB normally uses TCP 445; never expose it unnecessarily to untrusted networks.

![Tcp 445](evidence/smb-and-share-permissions/connectivity/04-tcp-445.webp)

## 6. Authenticate and inspect the connection

On AERO use Win+R and enter `\\192.168.100.10\IT-Support`. At the credential prompt use SERVER1\Ahmed and the existing password, without saving it. The share opened and was initially empty. AERO did not need a local Ahmed account. On the client run:

```powershell
Get-SmbConnection | Format-List *
```

| Property | Actual result |
|---|---|
| ServerName / ShareName | 192.168.100.10 / IT-Support |
| UserName | AERO\imadh |
| Credential | SERVER1\Ahmed |
| Dialect | 3.1.1 |
| Signed / Encrypted | True / False |
| NumOpens | 3 |
| ContinuouslyAvailable / Redirected | False / False |
| SmbInstance | Default |

UserName identifies the client context; Credential identifies the account used to authenticate to the server. Dialect is the negotiated SMB version. SMB 1 is legacy and insecure; SMB 2 improved efficiency, SMB 3 added encryption and multichannel capabilities, and SMB 3.1.1 adds pre-authentication integrity. Signing protects message integrity and authenticity; encryption additionally protects confidentiality. This connection was signed but not SMB-encrypted; this does not establish that passwords were sent in clear text. NTLM is expected with this workgroup/IP connection, but the negotiated authentication mechanism was not independently inspected. NumOpens counts opens, not necessarily distinct files. Continuous Availability relates to resilient shares, and Redirected indicates redirection state.

![Share open](evidence/smb-and-share-permissions/authentication/01-share-open.webp)

![Smb connection](evidence/smb-and-share-permissions/authentication/02-smb-connection.webp)

## 7. Test 01 — Local access with NTFS Modify and Share Read

On SERVER1, start a fresh session with `runas /user:SERVER1\Ahmed powershell.exe`. In that window:

```powershell
whoami
New-Item -Path 'E:\IT-Support\Permission-Test.txt' -ItemType File
Set-Content 'E:\IT-Support\Permission-Test.txt' 'Created locally by Ahmed.'
Get-Content 'E:\IT-Support\Permission-Test.txt'
```

The identity was server1\ahmed. File creation, writing and reading succeeded. The file appeared on AERO with 27 bytes. Share Read did not restrict local disk operations.

![Local create write read](evidence/smb-and-share-permissions/permissions/01-local-create-write-read.webp)

![Remote file visible](evidence/smb-and-share-permissions/permissions/02-remote-file-visible.webp)

## 8. Test 02 — SMB with Share Read and NTFS Modify

Using the existing authenticated File Explorer connection on AERO, I attempted to rename Permission-Test.txt and received File Access Denied. Creating a new file resulted in Destination Folder Access Denied. Opening the existing file in Notepad displayed the original text. This verified reading and denial of rename/create; direct content writing and deletion were not separately tested in this configuration.

![Share read rename denied](evidence/smb-and-share-permissions/permissions/03-share-read-rename-denied.webp)

![Share read create denied](evidence/smb-and-share-permissions/permissions/04-share-read-create-denied.webp)

![Share read content](evidence/smb-and-share-permissions/permissions/05-share-read-content.webp)

## 9. Test 03 — SMB with Share Change and NTFS Modify

On SERVER1 change only the IT-Support share permission to Change (Read is included). Keep NTFS Modify. Close the client's Explorer windows and files, then use an ordinary Command Prompt on AERO:

```cmd
net use \\192.168.100.10\IT-Support /delete
```

The command reported successful deletion of the connection, not deletion of server files. Reopen the UNC share using Ahmed if prompted. Reconnecting avoids relying on the previous tree connection's permissions. Do not delete unrelated mappings.

Rename Permission-Test.txt to Permission-Test-Aero.txt, create Remote-Test.txt, write sample text and save. Explorer showed the renamed file and Remote-Test.txt (11 bytes); exact contents were not captured. Delete Remote-Test.txt only; the next listing confirmed its absence. The same operations previously denied were now allowed, supporting Share Read as the earlier limiting layer.

![Share change](evidence/smb-and-share-permissions/permissions/06-share-change.webp)

![Disconnect share](evidence/smb-and-share-permissions/permissions/07-disconnect-share.png)

![Change create rename](evidence/smb-and-share-permissions/permissions/08-change-create-rename.webp)

![Change delete](evidence/smb-and-share-permissions/permissions/09-change-delete.webp)

## 10. Test 04 — Share Change and NTFS Read (network and local)

On SERVER1, keep Share Change and change IT-Support NTFS permissions using Security > Edit. Remove Modify, Write and Read & Execute; retain Read and List folder contents. Do not add Deny or modify SYSTEM/Administrators. Advanced Security Settings for the parent showed explicit Allow entries: SYSTEM and Administrators Full control (folder, subfolders and files), IT-Support List folder contents (folder and subfolders), and IT-Support Read (folder, subfolders and files). Owner was Administrators. Parent inheritance from E: was disabled; propagation to children remained enabled.

Inspect Permission-Test-Aero.txt > Security > Advanced. The owner was Ahmed, and all three ACEs were inherited from E:\IT-Support: SYSTEM Full control, Administrators Full control, IT-Support Read. List folder contents did not propagate as a separate file ACE. Do not enable parent inheritance or select Replace all child object permission entries merely to test propagation; replacement can remove explicit child entries.

![Ntfs read](evidence/smb-and-share-permissions/permissions/10-ntfs-read.webp)

![Parent acl](evidence/smb-and-share-permissions/permissions/11-parent-acl.png)

![Child acl owner](evidence/smb-and-share-permissions/permissions/12-child-acl-owner.webp)

On AERO, close the file and reopen it. Reading succeeded, renaming and creating a file were denied. No direct network content-writing test was captured in this configuration.

![Ntfs read rename denied](evidence/smb-and-share-permissions/permissions/13-ntfs-read-rename-denied.webp)

![Ntfs read content](evidence/smb-and-share-permissions/permissions/14-ntfs-read-content.webp)

![Ntfs read create denied](evidence/smb-and-share-permissions/permissions/15-ntfs-read-create-denied.webp)

On SERVER1 in a fresh Ahmed PowerShell session:

```powershell
whoami
Get-Content 'E:\IT-Support\Permission-Test-Aero.txt'
Add-Content 'E:\IT-Support\Permission-Test-Aero.txt' 'Local modification test.'
New-Item -Path 'E:\IT-Support\Local-Test.txt' -ItemType File
```

Reading succeeded; Add-Content and New-Item returned PermissionDenied / UnauthorizedAccessException. Even as file owner, Ahmed did not automatically have data-writing access. Unlike share permissions, NTFS restricted both local and network operations.

![Local read write denied](evidence/smb-and-share-permissions/permissions/16-local-read-write-denied.png)

## 11. Test 05 — Share Full Control and NTFS Modify

On SERVER1 restore IT-Support NTFS Modify and grant Share Full Control temporarily. Leave the other principals unchanged. Close client open files and reconnect to the share as Ahmed (the earlier disconnection command is the procedure; a separate reconnect output was not supplied for this test). Create FullControl-Test.txt and write sample data. The file appeared at 16 bytes.

On AERO open the shared folder's Security > Edit and attempt to grant IT-Support NTFS Full Control. This test targets the Administrators-owned folder, not the Ahmed-owned file, to avoid the owner’s usual WRITE_DAC rights. Windows reported failure to enumerate objects in the container and then inability to save permission changes: Access is denied. NTFS Modify does not grant WRITE_DAC on this folder; the share-layer Full Control cannot override the NTFS check. Do not retry with administrator credentials or change ownership. Cancel the dialogs. This test does not establish the ability or inability to change every child object's ACL or take ownership; those operations were not tested independently.

![Ntfs modify restored](evidence/smb-and-share-permissions/permissions/17-ntfs-modify-restored.webp)

![Share full control](evidence/smb-and-share-permissions/permissions/18-share-full-control.webp)

![Full control file created](evidence/smb-and-share-permissions/permissions/21-full-control-file-created.webp)

![Acl enumeration denied](evidence/smb-and-share-permissions/permissions/19-acl-enumeration-denied.webp)

![Acl save denied](evidence/smb-and-share-permissions/permissions/20-acl-save-denied.webp)

On SERVER1 as Administrator, verify the actual ACLs after the failed operation rather than assuming no partial changes:

```powershell
icacls 'E:\IT-Support' /T
```

The folder showed SYSTEM and BUILTIN\Administrators `(OI)(CI)(F)` and SERVER1\IT-Support `(OI)(CI)(M)`. Both files showed corresponding inherited `(I)(F)` and `(I)(M)` entries. Three objects processed successfully, zero failures. `(OI)` means object inherit (files), `(CI)` container inherit (folders), `(I)` inherited, `(F)` Full control and `(M)` Modify. `/T` recursively inspects the folder and children when no modification switch is used. This confirms no unexpected Full Control ACE remained on these objects.

![Final acl](evidence/smb-and-share-permissions/permissions/22-final-acl.webp)

## 12. Results

| Test | Access | Share | NTFS | Observed outcome |
|---|---|---|---|---|
| 01 | Local | Read (not applied) | Modify | Create, write, read succeeded |
| 02 | SMB | Read | Modify | Read succeeded; create/rename denied |
| 03 | SMB | Change | Modify | Create, rename, delete succeeded; data present |
| 04 | SMB and local | Change | Read + list folders | SMB read succeeded, rename/create denied; local read succeeded, write/create denied |
| 05 | SMB | Full Control | Modify | File created with data; folder ACL change denied; ACL verified afterward |

The five tests demonstrate that SMB access needs permission at both layers, while local disk access uses NTFS. The results are specific to the tested account, objects, ACLs and operations. For routine file management, Share Change and NTFS Modify are sufficient in this configuration; Full Control is unnecessary. The file owner can have separate ACL-management rights, so ownership must be considered when investigating access.

## 13. Restore the original configuration

After the final ACL verification, close the files and Explorer on AERO, disconnect only the lab share using `net use \\192.168.100.10\IT-Support /delete`, then on SERVER1 clear Share this folder in Advanced Sharing and delete only FullControl-Test.txt and Permission-Test-Aero.txt. Retain the folder, group and Ahmed account.
