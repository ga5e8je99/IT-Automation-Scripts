<#
.SYNOPSIS
Active Directory user and group report: disabled, locked, never-expiring-password, inactive and
never-logged-on users, plus the members of privileged groups. Read-only.

.DESCRIPTION
Needs the ActiveDirectory module (RSAT) and a domain-joined machine. Writes AD-Users_<time>.csv
(one row per finding) and AD-Summary_<time>.txt to Reports/.
Note: LastLogonDate is replicated roughly every 14 days, so "inactive" is an approximation.

.PARAMETER InactiveDays
Enabled users who have not signed in for this many days are listed. Default 90.

.EXAMPLE
.\AD-Report.ps1 -InactiveDays 60
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3650)][int]$InactiveDays = 90,
    [string[]]$PrivilegedGroups = @('Domain Admins', 'Enterprise Admins', 'Schema Admins', 'Administrators')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

try {
    if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
        throw 'The ActiveDirectory module is not installed (install RSAT: Active Directory tools).'
    }
    Import-Module ActiveDirectory

    $users = @(Get-ADUser -Filter * -Properties Enabled, LockedOut, PasswordNeverExpires, LastLogonDate)
    $findings = @(Get-AdUserFinding -User $users -InactiveDays $InactiveDays)

    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $reports = Get-ToolkitPath -Kind Reports
    $csvPath = Join-Path $reports "AD-Users_$stamp.csv"
    $txtPath = Join-Path $reports "AD-Summary_$stamp.txt"
    $findings | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("Active Directory report, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $lines.Add("Domain: $((Get-ADDomain).DNSRoot)")
    $lines.Add("Users in total: $($users.Count)")
    $lines.Add('')
    $lines.Add('Findings by type:')
    foreach ($g in ($findings | Group-Object -Property Finding | Sort-Object -Property Name)) {
        $lines.Add("  $($g.Name): $($g.Count)")
    }
    if ($findings.Count -eq 0) { $lines.Add('  none') }
    $lines.Add('')
    $lines.Add('Privileged group members:')
    foreach ($groupName in $PrivilegedGroups) {
        try {
            $members = @(Get-ADGroupMember -Identity $groupName -Recursive | Select-Object -ExpandProperty SamAccountName)
            $lines.Add("  ${groupName}: $($members.Count) ($($members -join ', '))")
        }
        catch {
            $lines.Add("  ${groupName}: could not be read ($($_.Exception.Message))")
        }
    }
    $lines | Out-File -FilePath $txtPath -Encoding utf8

    Write-ToolkitLog -Script 'AD-Report.ps1' -Status SUCCESS -Message "Report saved: $txtPath and $csvPath"
    $lines | ForEach-Object { Write-Output $_ }
    Write-Output "Saved: $txtPath"
    Write-Output "Saved: $csvPath"
}
catch {
    Write-ToolkitLog -Script 'AD-Report.ps1' -Status FAILED -Message $_.Exception.Message
    throw
}
