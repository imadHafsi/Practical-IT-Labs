# Windows Server template | Quick reference

[Overview](README.md) · [Walkthrough](practical-walkthrough.md)

## Which machine should I start?

| Goal | VM | What I check first |
|---|---|---|
| Repeat the original SMB lab | `SERVER1` | Select the original VM. Its MAC ended in `9E-42-28`. |
| Create another standalone server | `WS-Template` | Keep it powered off. Clone the generalised state into a separate directory. |
| Continue towards Active Directory | `DC01` | Start the deployed copy. At handoff its Windows name was `WIN-08VFA730V94`. |

## What each check tells me

| Question | Check | Interpretation |
|---|---|---|
| Which guest am I changing? | VMware tab and `Get-NetAdapter` | A clone can share the original Windows hostname. |
| Does the test account still exist? | `Get-LocalUser` | The account listing and the profile listing are independent. |
| Is the profile still registered? | `Get-CimInstance Win32_UserProfile` | `Loaded = False` means unloaded. A matching row still represents a profile. |
| Did the machine SID change? | Compare `AccountDomainSid.Value` before and after first boot. | Compare the whole prefix. RID 500 is expected for the built-in Administrator. |
| Did the old static address carry over? | `Get-NetIPAddress -AddressFamily IPv4` | Check the actual interface. A link-local address gives no proof of working lab connectivity. |
| Is the server domain-joined? | `PartOfDomain` | A VMware label cannot establish domain membership or DC status. |

## Read-only checks on a standalone server

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
Get-NetAdapter | Select-Object Name, Status, MacAddress
Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, IPAddress, PrefixLength
$admin = Get-LocalUser | Where-Object { $_.SID.Value -match '-500$' }
$admin | Select-Object Name, SID
$admin.SID.AccountDomainSid.Value
Get-Service -Name VMTools | Select-Object Status, StartType
```

## If the result is unexpected

- **Old SID still present.** Keep the VM isolated. Check the source state and Sysprep logs before starting another clone.
- **Template started by accident.** Stop creating copies from the changed state. Use a known, powered-off post-generalisation capture if one exists.
- **An old share has disappeared.** Check the folder separately before assuming the data is gone.
- **A new VM reaches the desktop.** Verify its identity and adapter settings before connecting it to the same network as the source.

I verified one clone through first boot. I still need to test any future deployment individually.
