# IT Help Desk Automation Toolkit

PowerShell scripts for common help desk and system administration tasks. Written for Windows PowerShell 5.1 and PowerShell 7.

Everything below describes what the code in this repository does. See "Testing" for what has and has not been run.

## Scripts

All scripts are in `Scripts/`. `IT-Toolkit.ps1` starts any of them, or shows a menu.

| Script | What it does |
| --- | --- |
| `System-Info.ps1` | Writes a text report: computer name, OS, CPU, memory, disk free space, top 5 processes by CPU time. |
| `Health-Check.ps1` | Pings a host, resolves a DNS name, checks that chosen Windows services are running, checks disk free space. Prints PASS / WARN / FAIL, saves a report, exits with code 1 if a check failed. |
| `Temp-Cleanup.ps1` | Deletes files older than N days (default 7) from the temp folders. Supports `-WhatIf`. `-IncludeRecycleBin` also empties the Recycle Bin. |
| `New-UsersFromCsv.ps1` | Creates local Windows or Active Directory users from a CSV (`FirstName,LastName,Username`). Validates every row, skips existing users, forces a password change at first sign-in. Supports `-WhatIf` and `-ValidateOnly`. |
| `Backup-Folder.ps1` | Zips a folder, checks the file count inside the zip, writes a SHA-256 file, and keeps only the newest N backups. Supports `-WhatIf`. |
| `AD-Report.ps1` | Read-only Active Directory report: disabled, locked out, never-expiring password, inactive and never-logged-on users, and members of privileged groups. Writes a CSV and a summary. |
| `Monitor-DiskService.ps1` | Checks disk free space and selected services, logs problems, exits with code 1 on a CRITICAL result. Run once (`-Once`) or in a loop. |

Shared code is in `Scripts/Lib/Toolkit.Common.ps1` (logging, CSV validation, disk status, AD finding rules).

## Usage

Open PowerShell (as Administrator for cleanup of `C:\Windows\Temp` and for creating users):

```powershell
cd Scripts
.\IT-Toolkit.ps1                                   # menu
.\IT-Toolkit.ps1 -Task SystemInfo
.\IT-Toolkit.ps1 -Task Cleanup -Arguments @{ WhatIf = $true }

.\Temp-Cleanup.ps1 -WhatIf                         # preview first
.\New-UsersFromCsv.ps1 -CsvPath ..\Input\Users.csv -ValidateOnly
.\New-UsersFromCsv.ps1 -CsvPath ..\Input\Users.csv -Mode Local -WhatIf
.\Backup-Folder.ps1 -Source C:\Shares\Finance -Destination D:\Backups -KeepLast 7
.\AD-Report.ps1 -InactiveDays 90
.\Monitor-DiskService.ps1 -Once -Services 'Spooler','W32Time'
```

If scripts are blocked, allow local scripts for your user: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

## Output

- `Reports/` holds the generated reports (text and CSV). User reports never contain passwords.
- `Logs/Toolkit-Log.txt` gets one entry per run (timestamp, computer, script, status, message).
- `Input/Users.csv` is a sample input with three example users.

## Safety notes

- Run `-WhatIf` before `Temp-Cleanup.ps1`, `Backup-Folder.ps1` and `New-UsersFromCsv.ps1` on a real machine.
- `New-UsersFromCsv.ps1` takes the initial password as a SecureString or asks for it. It is never saved to a file or log.
- `AD-Report.ps1` only reads from Active Directory.
- `Monitor-DiskService.ps1` does not send email or alerts. It writes to the log and sets the exit code. You can schedule it with Task Scheduler.
- `LastLogonDate` in Active Directory is replicated about every 14 days, so "inactive" results are approximate.

## Testing

Tests are in `Tests/` (Pester). Run from the repository root: `Invoke-Pester ./Tests`.

What was run: PSScriptAnalyzer (no warnings or errors) and the 21 Pester tests, on PowerShell 7.4 on Linux. The tests cover CSV validation, username rules, disk status thresholds, AD finding rules (with fake user objects), logging, `Temp-Cleanup.ps1` (including `-WhatIf`), `Backup-Folder.ps1` (zip, hash, retention, destination check, `-WhatIf`), `New-UsersFromCsv.ps1 -ValidateOnly`, `System-Info.ps1` and one `Monitor-DiskService.ps1` run.

What was NOT run, because it needs Windows or a domain:
- Creating local users and AD users (`New-LocalUser`, `New-ADUser`), including the forced password change.
- `AD-Report.ps1` against a real domain.
- Windows service checks, CPU and memory details from CIM, and Recycle Bin cleanup.
- `Health-Check.ps1` ping check (the sandbox had no ICMP, so it correctly reported FAIL).
- Windows PowerShell 5.1. The code avoids PowerShell 7 only features, but it was not run on 5.1.

Please run `-WhatIf` and `-ValidateOnly` first on a test machine or lab domain, for example the one in the home-lab repository.

## Project structure

```
IT-Automation-Scripts/
├── Scripts/    scripts and Lib/Toolkit.Common.ps1
├── Tests/      Pester tests
├── Input/      sample Users.csv
├── Reports/    generated reports (two old sample reports are kept)
├── Logs/       generated log (a sample log is kept)
└── README.md
```
