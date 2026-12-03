# Shared helpers for the IT Automation Toolkit.
# Dot-source this file from the scripts: . (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

Set-StrictMode -Version Latest

function Test-IsWindows {
    # $IsWindows does not exist in Windows PowerShell 5.1, so check the version first.
    return ($PSVersionTable.PSVersion.Major -lt 6) -or $IsWindows
}

function Get-ToolkitRoot {
    # Scripts/Lib -> Scripts -> repository root
    return Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
}

function Get-ToolkitPath {
    <#
    .SYNOPSIS
    Returns the Reports or Logs folder and creates it if needed.
    Set the TOOLKIT_OUTPUT_ROOT environment variable to write somewhere else (used by the tests).
    #>
    param(
        [Parameter(Mandatory)][ValidateSet('Reports', 'Logs')][string]$Kind
    )
    $root = $env:TOOLKIT_OUTPUT_ROOT
    if (-not $root) { $root = Get-ToolkitRoot }
    $path = Join-Path $root $Kind
    if (-not (Test-Path -LiteralPath $path)) {
        New-Item -ItemType Directory -Path $path -Force -WhatIf:$false | Out-Null
    }
    return $path
}

function Write-ToolkitLog {
    <#
    .SYNOPSIS
    Appends one entry to Logs/Toolkit-Log.txt in the same layout as Logs/Sample-Log.txt.
    #>
    param(
        [Parameter(Mandatory)][string]$Script,
        [Parameter(Mandatory)][ValidateSet('SUCCESS', 'WARNING', 'FAILED', 'INFO')][string]$Status,
        [Parameter(Mandatory)][string]$Message,
        [string]$LogPath
    )
    if (-not $LogPath) { $LogPath = Join-Path (Get-ToolkitPath -Kind Logs) 'Toolkit-Log.txt' }
    $lines = @(
        '==================================='
        "Timestamp: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
        "Computer: $([Environment]::MachineName)"
        "Script: $Script"
        "Status: $Status"
        "Message: $Message"
        '==================================='
        ''
    )
    Add-Content -Path $LogPath -Value $lines -Encoding UTF8 -WhatIf:$false
}

function Format-ByteSize {
    param([Parameter(Mandatory)][double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return ('{0:N0} B' -f $Bytes)
}

function Test-UsernameValid {
    # Letters, digits, dot, dash, underscore. Max 20 characters (the old SAM account name limit).
    param([string]$Username)
    if ([string]::IsNullOrWhiteSpace($Username)) { return $false }
    return $Username -match '^[A-Za-z0-9][A-Za-z0-9._-]{0,19}$'
}

function Import-UserCsv {
    <#
    .SYNOPSIS
    Reads a CSV with the columns FirstName, LastName, Username and checks every row.
    Returns one object per row with Valid and Reason. Does not touch the system.
    #>
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "CSV file not found: $Path"
    }
    $rows = @(Import-Csv -LiteralPath $Path)
    if ($rows.Count -eq 0) { throw "CSV file has no data rows: $Path" }

    $columns = @($rows[0].PSObject.Properties.Name)
    foreach ($required in 'FirstName', 'LastName', 'Username') {
        if ($columns -notcontains $required) {
            throw "CSV is missing the required column '$required'. Found: $($columns -join ', ')"
        }
    }

    $seen = @{}
    foreach ($row in $rows) {
        $first = ([string]$row.FirstName).Trim()
        $last = ([string]$row.LastName).Trim()
        $user = ([string]$row.Username).Trim()
        $reason = $null
        if (-not $first -or -not $last) {
            $reason = 'FirstName and LastName are required'
        }
        elseif (-not (Test-UsernameValid -Username $user)) {
            $reason = 'Username must be 1-20 characters: letters, digits, dot, dash, underscore'
        }
        elseif ($seen.ContainsKey($user.ToLowerInvariant())) {
            $reason = 'Duplicate username in the CSV'
        }
        if ($user) { $seen[$user.ToLowerInvariant()] = $true }

        [pscustomobject]@{
            FirstName = $first
            LastName  = $last
            Username  = $user
            Valid     = ($null -eq $reason)
            Reason    = $reason
        }
    }
}

function Get-FreeSpaceStatus {
    param(
        [Parameter(Mandatory)][double]$FreePercent,
        [int]$WarnFreePercent = 20,
        [int]$CritFreePercent = 10
    )
    if ($FreePercent -lt $CritFreePercent) { return 'CRITICAL' }
    if ($FreePercent -lt $WarnFreePercent) { return 'WARNING' }
    return 'OK'
}

function Get-DiskStatus {
    <#
    .SYNOPSIS
    Free space for every file system drive, with an OK / WARNING / CRITICAL status.
    #>
    param(
        [int]$WarnFreePercent = 20,
        [int]$CritFreePercent = 10
    )
    Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | ForEach-Object {
        if ($null -ne $_.Used -and $null -ne $_.Free) {
            $total = [double]$_.Used + [double]$_.Free
            if ($total -gt 0) {
                $pct = [math]::Round(([double]$_.Free / $total) * 100, 1)
                [pscustomobject]@{
                    Name        = $_.Name
                    TotalGB     = [math]::Round($total / 1GB, 1)
                    FreeGB      = [math]::Round([double]$_.Free / 1GB, 1)
                    FreePercent = $pct
                    Status      = Get-FreeSpaceStatus -FreePercent $pct -WarnFreePercent $WarnFreePercent -CritFreePercent $CritFreePercent
                }
            }
        }
    }
}

function Get-ExpiredFile {
    # Files under Path that were last written more than OlderThanDays days ago.
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$OlderThanDays = 7
    )
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $cutoff = (Get-Date).AddDays(-$OlderThanDays)
    Get-ChildItem -LiteralPath $Path -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff }
}

function Get-ServiceState {
    # Returns 'Running', 'Stopped', ..., 'NotFound', or 'Skipped' (not Windows).
    param([Parameter(Mandatory)][string]$Name)
    if (-not (Test-IsWindows)) { return 'Skipped' }
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $svc) { return 'NotFound' }
    return [string]$svc.Status
}

function Get-AdUserFinding {
    <#
    .SYNOPSIS
    Classifies Active Directory user objects. Pure logic: it only reads the properties
    SamAccountName, Enabled, LockedOut, PasswordNeverExpires and LastLogonDate.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$User,
        [int]$InactiveDays = 90
    )
    $cutoff = (Get-Date).AddDays(-$InactiveDays)
    foreach ($u in $User) {
        if (-not $u.Enabled) {
            [pscustomobject]@{ SamAccountName = $u.SamAccountName; Finding = 'Disabled' }
            continue
        }
        if ($u.LockedOut) {
            [pscustomobject]@{ SamAccountName = $u.SamAccountName; Finding = 'LockedOut' }
        }
        if ($u.PasswordNeverExpires) {
            [pscustomobject]@{ SamAccountName = $u.SamAccountName; Finding = 'PasswordNeverExpires' }
        }
        if ($null -eq $u.LastLogonDate) {
            [pscustomobject]@{ SamAccountName = $u.SamAccountName; Finding = 'NeverLoggedOn' }
        }
        elseif ($u.LastLogonDate -lt $cutoff) {
            [pscustomobject]@{ SamAccountName = $u.SamAccountName; Finding = "Inactive$InactiveDays" + 'Days' }
        }
    }
}
