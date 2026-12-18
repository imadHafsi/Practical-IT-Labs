# Step 20: Final Review & Troubleshooting

## Overview

This final review brings together seven troubleshooting scenarios based on the Windows Server fundamentals covered in the previous lessons. The aim is to identify the likely cause of a problem, verify it before making changes, apply the least disruptive solution and test the result.

The scenarios use SERVER1 and Aero as the server and client. They are review exercises, not records of seven actual incidents or newly executed lab tests.

## Troubleshooting approach

1. Understand the symptoms and identify what is affected.
2. Check the relevant network, service, configuration or access layer.
3. Collect evidence using commands, logs or packet analysis.
4. Identify and confirm the cause before making changes.
5. Apply the smallest appropriate fix, following least privilege.
6. Retest the original operation and document the outcome.

## 1. Network connectivity: Ping failure

**Scenario:** Aero cannot ping SERVER1.

**Answer:** First verify that both devices have the expected IP addresses and subnet masks. Then check their network adapters, virtual network connections and switch ports. If the addresses are on the same subnet, the devices should communicate directly without a default gateway.

**Troubleshooting steps:**

1. Run `ipconfig /all` on both devices and confirm their IPv4 settings.
2. Check whether both devices are connected to the expected virtual network and whether their interfaces are up.
3. Test another reachable device on the same network, or the default gateway if one is configured and relevant to the network design.
4. Check the ARP cache using `arp -a`. On the same subnet, use Wireshark to investigate ARP requests and replies as well as ICMP Echo Requests and Replies.
5. Check whether Windows Defender Firewall on SERVER1 permits inbound ICMP Echo Requests for the active network profile. If necessary and authorized, enable the relevant ICMP rule with an appropriate scope rather than disabling the firewall.

**Useful tools:**

```powershell
ipconfig /all
ping SERVER1
arp -a
Get-NetAdapter
Get-NetConnectionProfile
```

If the name fails but the IP address works, investigate name resolution. In Wireshark, the display filter `arp or icmp` helps isolate the relevant traffic. A missing reply at one capture point does not, by itself, prove that the firewall dropped it.

**Verification:** Repeat the ping using the server IP address and, when name resolution is expected, its hostname. Confirm the relevant traffic or replies.

## 2. Windows Services: Print Spooler fails to start

**Scenario:** The Print Spooler service is stopped. Starting it fails with Error 1068, indicating that a dependency service or group failed to start.

**Answer:** Investigate the services on which Print Spooler depends and identify the reason the dependency failed. Check Event Viewer rather than repeatedly restarting the service.

**Troubleshooting steps:**

1. Open Services (`services.msc`) and inspect Print Spooler on the Dependencies tab.
2. Check the status and startup configuration of its required services.
3. Open Event Viewer → Windows Logs → System and inspect Service Control Manager events around the failed start.
4. Resolve the identified dependency issue, subject to the intended service configuration.
5. Start Print Spooler again.

```powershell
Get-Service -Name Spooler
Get-Service -Name Spooler -RequiredServices
Get-WinEvent -FilterHashtable @{
    LogName = 'System'
    ProviderName = 'Service Control Manager'
} -MaxEvents 20
```

**Verification:** Confirm that Print Spooler is running and perform a test print when a suitable printer or test queue is available.

## 3. SMB and NTFS permissions: User cannot modify shared files

**Scenario:** Ahmed belongs to IT-Support. The group has Read permission on the SMB share and Modify permission on the NTFS folder. Ahmed can read documents over the network but cannot edit them.

**Answer:** Access through SMB must be permitted by both the share permissions and the effective NTFS permissions. In this example, the share's Read permission restricts network access, despite the NTFS Modify permission.

| Access method | Share permission | NTFS permission | Effective access in this scenario |
| --- | --- | --- | --- |
| SMB (before fix) | Read | Modify | Read |
| Local access on SERVER1 | Not applied | Modify | Modify |
| SMB (after fix) | Change | Modify | Read and modify, including deletion |

The local result assumes Ahmed can sign in locally and no other applicable permission restricts access. Effective rights must also account for other group memberships, inherited permissions and applicable deny entries.

**Troubleshooting steps:**

1. Confirm Ahmed's identity and membership of IT-Support.
2. Inspect the share permissions in Advanced Sharing or with `Get-SmbShareAccess`.
3. Inspect NTFS permissions on the underlying folder using the Security tab, including Effective Access.
4. If IT-Support is authorized to modify the shared files, grant the group **Change** at the share level. Retain the existing NTFS Modify permission. Do not grant Full Control or administrator privileges simply to solve an editing problem.

```powershell
Get-SmbShare
Get-SmbShareAccess -Name '<ShareName>'
Get-Acl -Path 'D:\<SharedFolder>' | Format-List
```

Replace the placeholders with the actual share name and folder path.

**Verification:** Connect to the share as Ahmed and test reading, creating and editing a disposable test file. Test deletion only if it is an intended permission and the file is safe to remove.

## 4. Task Scheduler: Scheduled task runs but fails

**Scenario:** The Daily-System-Report task is scheduled for 08:00 and uses PowerShell to execute `C:\Scripts\SystemReport.ps1`. Its last run time is correct, but Last Run Result is `0x1` and the expected report `C:\Reports\SystemReport.txt` is missing.

**Answer:** The task appears to have been triggered at the expected time. Focus on the action, script and execution account rather than assuming the scheduling service itself is broken. The result code alone does not establish the root cause.

**Troubleshooting steps:**

1. Check the task's History and Last Run Result.
2. Inspect the executable, arguments and Start in directory. Confirm all paths exist.
3. Check the task's execution account, its access to the script and its write access to the report directory.
4. Test the script independently, using the same account and comparable execution context where possible. Capture any error output.
5. Investigate Task Scheduler events under Event Viewer → Applications and Services Logs → Microsoft → Windows → TaskScheduler → Operational.
6. Correct the specific configuration or script error. Avoid requesting elevated privileges unless the task genuinely requires them.

An example action configuration, assuming these paths are correct:

| Setting | Value |
| --- | --- |
| Program/script | `powershell.exe` |
| Add arguments | `-NoProfile -File "C:\Scripts\SystemReport.ps1"` |
| Start in | `C:\Scripts` |

```powershell
Get-ScheduledTask -TaskName 'Daily-System-Report'
Get-ScheduledTaskInfo -TaskName 'Daily-System-Report'
Get-WinEvent -LogName 'Microsoft-Windows-TaskScheduler/Operational' -MaxEvents 30
```

**Verification:** Run the task again and check its result, the report's timestamp and content. Confirm the next scheduled run if schedule reliability is part of the test.

## 5. IIS: Website works locally but not remotely

**Scenario:** The IIS website works using `http://localhost` on SERVER1. W3SVC is running, the website is started and ping from Aero succeeds, but HTTP from Aero times out.

**Answer:** Check the network path to TCP port 80, the HTTP listener, IIS bindings and Windows Firewall. Successful ICMP traffic does not prove that TCP port 80 is reachable.

**Troubleshooting steps:**

1. On Aero, test connectivity to SERVER1's IP address on TCP port 80.
2. On SERVER1, check whether port 80 is listening.
3. Inspect the website's bindings in IIS Manager. Confirm the expected IP address, port and host name, if configured. A website restricted to loopback or a different address may not be remotely accessible as intended.
4. Inspect the inbound HTTP rule (commonly World Wide Web Services (HTTP Traffic-In)), its action, enabled state, network profile and remote address scope.
5. Apply the smallest appropriate correction, such as allowing TCP port 80 from the intended client network if the firewall is confirmed as the cause.

On Aero:

```powershell
Test-NetConnection SERVER1 -Port 80
```

On SERVER1:

```powershell
Get-Service W3SVC
Get-NetTCPConnection -LocalPort 80 -State Listen
Get-NetConnectionProfile
```

Use the server IP address for the connectivity test if name resolution is uncertain.

**Verification:** Repeat the TCP test and open the intended website from Aero. A successful TCP connection alone does not verify that IIS returns the correct HTTP response.

## 6. RDP: User is not authorized for remote login

**Scenario:** Ping and TCP port 3389 succeed, Remote Desktop is enabled, and an administrator can log in. Ahmed receives an error stating that his account is not authorized for remote login.

**Answer:** Investigate authorization rather than basic network connectivity. If Ahmed is authorized by the access policy to use RDP, add him to the Remote Desktop Users group instead of making him an administrator.

**Troubleshooting steps:**

1. Confirm the account being used and its existing group memberships.
2. Inspect the local Remote Desktop Users group on SERVER1.
3. Check Local Security Policy → Local Policies → User Rights Assignment:
   - Allow log on through Remote Desktop Services.
   - Deny log on through Remote Desktop Services.
4. Remember that an applicable deny logon right takes precedence over an allow right.
5. Grant only the approved remote login access.

On SERVER1, for an authorized local account named Ahmed:

```powershell
Get-LocalGroupMember -Group 'Remote Desktop Users'
Add-LocalGroupMember -Group 'Remote Desktop Users' -Member 'Ahmed'
```

**Verification:** Establish a new RDP session as Ahmed and confirm that his account retains its intended non-administrative privileges.

## 7. PowerShell Remoting: WinRM authentication in a workgroup

**Scenario:** Aero and SERVER1 are in a workgroup. Ping and TCP port 5985 succeed, WinRM is running and an HTTP listener is configured. An administrative account works through RDP, but `Enter-PSSession` fails with an error referring to authentication and TrustedHosts.

**Answer:** A reachable WinRM listener does not prove that remoting authentication and authorization will succeed. In this workgroup scenario, Kerberos authentication is not available in the usual domain-based way. An explicit credential and a limited TrustedHosts entry on the initiating client can be used for the HTTP remoting exercise.

**Troubleshooting steps:**

1. Confirm TCP port 5985 connectivity from Aero and check the WinRM listener on SERVER1.
2. On Aero, inspect the existing WinRM client TrustedHosts value in an elevated PowerShell session.
3. If the specific server is not already listed and the change is authorized for the isolated lab, add only that server's IP address, preserving existing entries. Do not use the wildcard `*`.
4. Connect with explicit credentials for an account authorized for the PowerShell remoting endpoint on SERVER1.
5. If the session is still denied, investigate account identity, endpoint permissions and applicable local-account restrictions separately.

On Aero (example IP address; substitute the actual server IP):

```powershell
Test-NetConnection 192.168.56.10 -Port 5985
Get-Item WSMan:\localhost\Client\TrustedHosts

Set-Item WSMan:\localhost\Client\TrustedHosts -Value '192.168.56.10' -Concatenate

$cred = Get-Credential
Enter-PSSession -ComputerName 192.168.56.10 -Credential $cred
```

TrustedHosts is a client-side configuration, not a server permission or a guarantee of server identity. It is not a substitute for authenticated server identity using Kerberos or HTTPS with a validated certificate. Restrict its use to the intended hosts and restore the previous client configuration after a temporary lab change.

**Verification:** In the remote session, check the computer and account identity, then exit.

```powershell
hostname
whoami
Exit-PSSession
```

## Final takeaway

These seven scenarios cover network connectivity, service dependencies, file access, scheduled automation, web services, remote desktop access and command-line remote administration. The shared approach is to separate connectivity, service availability, authentication, authorization and application configuration, then verify the suspected cause and retest after the fix.
