<#
.SYNOPSIS
Checks disk free space and selected services, logs problems, and exits with code 1 when something is CRITICAL.

.DESCRIPTION
Run it once (-Once, good for Task Scheduler) or keep it running in a loop with -IntervalSeconds.
Only problems are written to Logs/Toolkit-Log.txt. It does not send email or alerts; read the log or
the exit code. Service checks only run on Windows.

.EXAMPLE
.\Monitor-DiskService.ps1 -Once -Services 'Spooler','W32Time'

.EXAMPLE
.\Monitor-DiskService.ps1 -IntervalSeconds 300 -MaxRuns 12
#>
[CmdletBinding()]
param(
    [string[]]$Services = @('Spooler', 'W32Time', 'Dnscache'),
    [int]$WarnFreePercent = 20,
    [int]$CritFreePercent = 10,
    [ValidateRange(5, 86400)][int]$IntervalSeconds = 300,
    [int]$MaxRuns = 0,
    [switch]$Once
)

Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

function Invoke-MonitorCycle {
    param([string[]]$ServiceList, [int]$Warn, [int]$Crit)
    # Output lines go to the pipeline; the number of critical findings is kept in $script:CriticalCount.
    $script:CriticalCount = 0
    foreach ($d in Get-DiskStatus -WarnFreePercent $Warn -CritFreePercent $Crit) {
        $line = "$(Get-Date -Format 'HH:mm:ss') Disk $($d.Name): $($d.FreePercent)% free [$($d.Status)]"
        Write-Output $line
        if ($d.Status -eq 'CRITICAL') { $script:CriticalCount++; Write-ToolkitLog -Script 'Monitor-DiskService.ps1' -Status FAILED -Message $line }
        elseif ($d.Status -eq 'WARNING') { Write-ToolkitLog -Script 'Monitor-DiskService.ps1' -Status WARNING -Message $line }
    }
    foreach ($name in $ServiceList) {
        $state = Get-ServiceState -Name $name
        $line = "$(Get-Date -Format 'HH:mm:ss') Service ${name}: $state"
        Write-Output $line
        if ($state -eq 'NotFound') { Write-ToolkitLog -Script 'Monitor-DiskService.ps1' -Status WARNING -Message $line }
        elseif ($state -notin 'Running', 'Skipped') { $script:CriticalCount++; Write-ToolkitLog -Script 'Monitor-DiskService.ps1' -Status FAILED -Message $line }
    }
}

$run = 0
$anyCritical = $false
do {
    $run++
    Invoke-MonitorCycle -ServiceList $Services -Warn $WarnFreePercent -Crit $CritFreePercent
    if ($script:CriticalCount -gt 0) { $anyCritical = $true }
    $more = (-not $Once) -and ($MaxRuns -eq 0 -or $run -lt $MaxRuns)
    if ($more) { Start-Sleep -Seconds $IntervalSeconds }
} while ($more)

if ($anyCritical) { exit 1 }
