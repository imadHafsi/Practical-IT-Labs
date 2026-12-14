# Windows Services — Practical Walkthrough

[Back to the main lab](README.md) · [Quick reference](quick-reference.md)

The practical exercise uses the GUI on an isolated test server. Use an administrator account. Do not stop critical dependencies or interrupt production printing. Record the original configuration before changing anything.

## 1. Open Services and inspect Print Spooler

1. Press Win + R, enter `services.msc` and press Enter.
2. Locate Print Spooler and double-click it.
3. In General, inspect the service name, display name, executable path, startup type and current status.

My baseline was Automatic and Running.

![Initial Automatic and Running state](evidence/01-initial-general.webp)

*Initial Automatic and Running state.*

## 2. Inspect service identity, recovery and dependencies

Open Log On and identify the account. My service used Local System. Leave the account and desktop-interaction setting unchanged.

![Local System service account](evidence/02-log-on.webp)

*Local System service account.*

Open Recovery. Record the first, second and subsequent failure actions and the delay. Do not change the settings or force a crash.

![Failure recovery configuration](evidence/03-recovery.webp)

*Failure recovery configuration.*

Open Dependencies. Expand RPC and examine both the required components and the list of dependent services. Do not stop RPC or HTTP as part of this test.

![Direct and indirect dependencies](evidence/04-dependencies.webp)

*Direct and indirect dependencies.*

## 3. Stop and start the service

1. Return to General and click Stop.
2. Confirm Stopped while startup type remains Automatic.

![Automatic startup with Stopped state](evidence/05-stopped.webp)

*Automatic startup with Stopped state.*

3. Click Start and confirm Running. Automatic has not changed.

![Service running again after manual start](evidence/06-restarted.webp)

*Service running again after manual start.*

## 4. Test Disabled and Manual startup

1. Stop Print Spooler again.
2. Select Disabled from Startup type and click Apply.
3. Observe that Start is unavailable when the service is disabled and stopped.

![Disabled startup and unavailable Start button](evidence/07-disabled.webp)

*Disabled startup and unavailable Start button.*

4. Change Startup type to Manual and click Apply.
5. Observe that Start is available, but the service is still stopped.

![Manual startup with service stopped](evidence/08-manual.webp)

*Manual startup with service stopped.*

These steps reproduce the observed configuration sequence; screenshots do not record every individual GUI click.

## 5. Restore and verify

1. Change Startup type back to Automatic and apply the change.
2. Click Start if the service is stopped.
3. Verify Automatic and Running in General.

![Original Automatic and Running baseline restored](evidence/09-restored.webp)

*Original Automatic and Running baseline restored.*

This confirms restoration of the service baseline, not successful physical printing.

## 6. Optional PowerShell reference

The practical changes above were performed using the GUI. These read-only commands are equivalent inspection tools for future troubleshooting, not additional recorded experiments.

```powershell
Get-Service -Name Spooler | Format-List Name, DisplayName, Status, StartType
Get-Service -Name Spooler -RequiredServices
Get-Service -Name Spooler -DependentServices
Get-CimInstance Win32_Service -Filter "Name='Spooler'" |
    Select-Object Name, State, StartMode, StartName, PathName, ProcessId
```

Do not repeat the changes simply to reproduce evidence.