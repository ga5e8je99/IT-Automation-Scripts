<#
.SYNOPSIS
Creates user accounts from a CSV file with the columns FirstName, LastName, Username.

.DESCRIPTION
Every row is checked first (required fields, valid username, no duplicates). Existing accounts are skipped.
New accounts get the initial password you provide and must change it at first sign-in.
Passwords are never written to the CSV, the report or the log.

Modes:
  Local  creates local Windows accounts (needs an elevated PowerShell on Windows).
  AD     creates Active Directory accounts (needs the ActiveDirectory module and rights to create users).

Use -ValidateOnly to check the CSV without touching the system (works on any OS).
Use -WhatIf to see what would be created.

.PARAMETER InitialPassword
SecureString. If you leave it out you are prompted.

.PARAMETER UpnSuffix
AD mode only. Example: corp.example.com. Used for the UserPrincipalName.

.PARAMETER OrgUnit
AD mode only. Distinguished name of the OU, for example 'OU=Staff,DC=corp,DC=example,DC=com'.

.EXAMPLE
.\New-UsersFromCsv.ps1 -CsvPath ..\Input\Users.csv -ValidateOnly

.EXAMPLE
.\New-UsersFromCsv.ps1 -CsvPath ..\Input\Users.csv -Mode Local -WhatIf

.EXAMPLE
.\New-UsersFromCsv.ps1 -CsvPath ..\Input\Users.csv -Mode AD -UpnSuffix corp.example.com -OrgUnit 'OU=Staff,DC=corp,DC=example,DC=com'
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [ValidateSet('Local', 'AD')][string]$Mode = 'Local',
    [securestring]$InitialPassword,
    [string]$UpnSuffix,
    [string]$OrgUnit,
    [switch]$ValidateOnly
)

Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

$rows = @(Import-UserCsv -Path $CsvPath)
$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param($Row, [string]$Action, [string]$Detail)
    $results.Add([pscustomobject]@{ Username = $Row.Username; FullName = "$($Row.FirstName) $($Row.LastName)"; Action = $Action; Detail = $Detail })
}

if (-not $ValidateOnly) {
    if ($Mode -eq 'Local') {
        if (-not (Test-IsWindows) -or -not (Get-Command New-LocalUser -ErrorAction SilentlyContinue)) {
            throw 'Local mode needs Windows with the Microsoft.PowerShell.LocalAccounts module. Use -ValidateOnly to only check the CSV.'
        }
    }
    else {
        if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
            throw 'AD mode needs the ActiveDirectory module (RSAT). Use -ValidateOnly to only check the CSV.'
        }
        if (-not $UpnSuffix) { throw 'AD mode needs -UpnSuffix, for example corp.example.com.' }
        Import-Module ActiveDirectory
    }
    if (-not $InitialPassword -and -not $WhatIfPreference) {
        $InitialPassword = Read-Host -Prompt 'Initial password for new users' -AsSecureString
    }
}

foreach ($row in $rows) {
    if (-not $row.Valid) {
        Add-Result $row 'SkippedInvalid' $row.Reason
        continue
    }
    if ($ValidateOnly) {
        Add-Result $row 'Valid' 'Would be processed'
        continue
    }

    $fullName = "$($row.FirstName) $($row.LastName)"
    try {
        if ($Mode -eq 'Local') {
            if (Get-LocalUser -Name $row.Username -ErrorAction SilentlyContinue) {
                Add-Result $row 'SkippedExists' 'Local user already exists'
                continue
            }
            if ($PSCmdlet.ShouldProcess($row.Username, 'Create local user')) {
                New-LocalUser -Name $row.Username -FullName $fullName -Password $InitialPassword -ErrorAction Stop | Out-Null
                & net.exe user $row.Username /logonpasswordchg:yes | Out-Null
                Add-Result $row 'Created' 'Local user created, must change password at next sign-in'
            }
            else { Add-Result $row 'WhatIf' 'Not created' }
        }
        else {
            if (Get-ADUser -Filter "SamAccountName -eq '$($row.Username)'" -ErrorAction SilentlyContinue) {
                Add-Result $row 'SkippedExists' 'AD user already exists'
                continue
            }
            if ($PSCmdlet.ShouldProcess($row.Username, 'Create AD user')) {
                $params = @{
                    Name                  = $fullName
                    GivenName             = $row.FirstName
                    Surname               = $row.LastName
                    SamAccountName        = $row.Username
                    UserPrincipalName     = "$($row.Username)@$UpnSuffix"
                    AccountPassword       = $InitialPassword
                    Enabled               = $true
                    ChangePasswordAtLogon = $true
                    ErrorAction           = 'Stop'
                }
                if ($OrgUnit) { $params['Path'] = $OrgUnit }
                New-ADUser @params
                Add-Result $row 'Created' 'AD user created, must change password at next sign-in'
            }
            else { Add-Result $row 'WhatIf' 'Not created' }
        }
    }
    catch {
        Add-Result $row 'Failed' $_.Exception.Message
    }
}

$reportPath = Join-Path (Get-ToolkitPath -Kind Reports) ("UserCreation_{0}.csv" -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
$results | Export-Csv -Path $reportPath -NoTypeInformation -Encoding UTF8 -WhatIf:$false

$failed = @($results | Where-Object { $_.Action -in 'Failed', 'SkippedInvalid' }).Count
$created = @($results | Where-Object { $_.Action -eq 'Created' }).Count
$summary = "Rows: $($rows.Count). Created: $created. Problems: $failed. Mode: $Mode$(if ($ValidateOnly) { ' (validate only)' }). Report: $reportPath"
$logStatus = if ($failed -gt 0) { 'WARNING' } else { 'SUCCESS' }
Write-ToolkitLog -Script 'New-UsersFromCsv.ps1' -Status $logStatus -Message $summary

$results | Format-Table -AutoSize | Out-String | Write-Output
Write-Output $summary
