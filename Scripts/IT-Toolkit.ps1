<#
.SYNOPSIS
Entry point of the IT Automation Toolkit. Runs one task, or shows a menu if you give no task.

.PARAMETER Task
SystemInfo, HealthCheck, Cleanup, CreateUsers, Backup, AdReport or Monitor.

.PARAMETER Arguments
Hashtable passed to the task script, for example @{ WhatIf = $true } or @{ CsvPath = '..\Input\Users.csv'; ValidateOnly = $true }.

.EXAMPLE
.\IT-Toolkit.ps1

.EXAMPLE
.\IT-Toolkit.ps1 -Task Cleanup -Arguments @{ WhatIf = $true }

.EXAMPLE
.\IT-Toolkit.ps1 -Task CreateUsers -Arguments @{ CsvPath = '..\Input\Users.csv'; ValidateOnly = $true }
#>
[CmdletBinding()]
param(
    [ValidateSet('SystemInfo', 'HealthCheck', 'Cleanup', 'CreateUsers', 'Backup', 'AdReport', 'Monitor')]
    [string]$Task,
    [hashtable]$Arguments = @{}
)

Set-StrictMode -Version Latest

$scripts = [ordered]@{
    SystemInfo  = 'System-Info.ps1'
    HealthCheck = 'Health-Check.ps1'
    Cleanup     = 'Temp-Cleanup.ps1'
    CreateUsers = 'New-UsersFromCsv.ps1'
    Backup      = 'Backup-Folder.ps1'
    AdReport    = 'AD-Report.ps1'
    Monitor     = 'Monitor-DiskService.ps1'
}

function Invoke-ToolkitTask {
    param([string]$Name, [hashtable]$TaskArguments)
    $path = Join-Path $PSScriptRoot $scripts[$Name]
    & $path @TaskArguments
}

if ($Task) {
    Invoke-ToolkitTask -Name $Task -TaskArguments $Arguments
    return
}

$names = @($scripts.Keys)
while ($true) {
    Write-Output ''
    Write-Output 'IT Automation Toolkit'
    for ($i = 0; $i -lt $names.Count; $i++) {
        Write-Output ("  {0}. {1}" -f ($i + 1), $names[$i])
    }
    Write-Output '  Q. Quit'
    $choice = Read-Host -Prompt 'Choose'
    if ($choice -match '^[Qq]') { break }
    $index = 0
    if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $names.Count) {
        $name = $names[$index - 1]
        $taskArgs = @{}
        if ($name -eq 'Cleanup' -and (Read-Host -Prompt 'Preview only (WhatIf)? [Y/n]') -notmatch '^[Nn]') { $taskArgs['WhatIf'] = $true }
        if ($name -eq 'CreateUsers') {
            $taskArgs['CsvPath'] = Read-Host -Prompt 'CSV path (for example ..\Input\Users.csv)'
            if ((Read-Host -Prompt 'Validate only? [Y/n]') -notmatch '^[Nn]') { $taskArgs['ValidateOnly'] = $true }
        }
        if ($name -eq 'Backup') {
            $taskArgs['Source'] = Read-Host -Prompt 'Source folder'
            $taskArgs['Destination'] = Read-Host -Prompt 'Destination folder'
        }
        if ($name -eq 'Monitor') { $taskArgs['Once'] = $true }
        try { Invoke-ToolkitTask -Name $name -TaskArguments $taskArgs }
        catch { Write-Warning $_.Exception.Message }
    }
    else {
        Write-Warning 'Invalid choice.'
    }
}
