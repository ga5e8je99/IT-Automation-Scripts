<#
.SYNOPSIS
Runs a basic PC health check: network, DNS, selected services and disk space.
Prints PASS / WARN / FAIL per check, saves a report, and exits with code 1 if any check failed.

.PARAMETER PingTarget
Host or IP to ping. Default 1.1.1.1.

.PARAMETER DnsName
Name to resolve. Default microsoft.com.

.PARAMETER Services
Windows service names that should be running. Default: Spooler, W32Time, Dnscache, EventLog.
Skipped on non-Windows systems.

.EXAMPLE
.\Health-Check.ps1 -Services 'Spooler','W32Time'
#>
[CmdletBinding()]
param(
    [string]$PingTarget = '1.1.1.1',
    [string]$DnsName = 'microsoft.com',
    [string[]]$Services = @('Spooler', 'W32Time', 'Dnscache', 'EventLog'),
    [int]$WarnFreePercent = 20,
    [int]$CritFreePercent = 10
)

Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

function Get-CheckResult {
    param([string]$Check, [string]$Status, [string]$Detail)
    [pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail }
}

$results = New-Object System.Collections.Generic.List[object]

# Network
try {
    $ok = Test-Connection -ComputerName $PingTarget -Count 2 -Quiet -ErrorAction Stop
    if ($ok) { $results.Add((Get-CheckResult "Ping $PingTarget" 'PASS' 'Reply received')) }
    else { $results.Add((Get-CheckResult "Ping $PingTarget" 'FAIL' 'No reply')) }
}
catch {
    $results.Add((Get-CheckResult "Ping $PingTarget" 'FAIL' $_.Exception.Message))
}

# DNS (works on every OS)
try {
    $addr = [System.Net.Dns]::GetHostAddresses($DnsName)
    $results.Add((Get-CheckResult "DNS $DnsName" 'PASS' "Resolved to $($addr[0])"))
}
catch {
    $results.Add((Get-CheckResult "DNS $DnsName" 'FAIL' $_.Exception.Message))
}

# Services
foreach ($name in $Services) {
    $state = Get-ServiceState -Name $name
    switch ($state) {
        'Running' { $results.Add((Get-CheckResult "Service $name" 'PASS' 'Running')) }
        'Skipped' { $results.Add((Get-CheckResult "Service $name" 'SKIP' 'Service checks only run on Windows')) }
        'NotFound' { $results.Add((Get-CheckResult "Service $name" 'WARN' 'Service not found on this machine')) }
        default { $results.Add((Get-CheckResult "Service $name" 'FAIL' "State: $state")) }
    }
}

# Disks
foreach ($d in Get-DiskStatus -WarnFreePercent $WarnFreePercent -CritFreePercent $CritFreePercent) {
    $status = switch ($d.Status) { 'OK' { 'PASS' } 'WARNING' { 'WARN' } default { 'FAIL' } }
    $results.Add((Get-CheckResult "Disk $($d.Name)" $status "$($d.FreePercent)% free ($($d.FreeGB) of $($d.TotalGB) GB)"))
}

$text = ($results | Format-Table -AutoSize -Wrap | Out-String).TrimEnd()
$failed = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
$warned = @($results | Where-Object { $_.Status -eq 'WARN' }).Count

$reportPath = Join-Path (Get-ToolkitPath -Kind Reports) ("HealthCheck_{0}.txt" -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
@("Health check on $([Environment]::MachineName) at $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')", '', $text, '', "Failed: $failed  Warnings: $warned") |
    Out-File -FilePath $reportPath -Encoding utf8

$logStatus = if ($failed -gt 0) { 'FAILED' } elseif ($warned -gt 0) { 'WARNING' } else { 'SUCCESS' }
Write-ToolkitLog -Script 'Health-Check.ps1' -Status $logStatus -Message "Failed: $failed, warnings: $warned. Report: $reportPath"

Write-Output $text
Write-Output ''
Write-Output "Failed: $failed  Warnings: $warned  Report: $reportPath"
if ($failed -gt 0) { exit 1 }
