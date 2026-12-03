<#
.SYNOPSIS
Deletes old files from temp folders. Supports -WhatIf: run it first to see what would be removed.

.PARAMETER Path
Folders to clean. Default on Windows: the user temp folder and C:\Windows\Temp.
Default elsewhere: the system temp folder.

.PARAMETER OlderThanDays
Only files last written more than this many days ago are removed. Default 7.

.PARAMETER IncludeRecycleBin
Also empty the Recycle Bin (Windows only).

.EXAMPLE
.\Temp-Cleanup.ps1 -WhatIf

.EXAMPLE
.\Temp-Cleanup.ps1 -OlderThanDays 14 -IncludeRecycleBin
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string[]]$Path,
    [int]$OlderThanDays = 7,
    [switch]$IncludeRecycleBin
)

Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

if ($OlderThanDays -lt 0) { throw 'OlderThanDays cannot be negative.' }

if (-not $Path) {
    if (Test-IsWindows) {
        $Path = @($env:TEMP, (Join-Path $env:windir 'Temp')) | Where-Object { $_ } | Select-Object -Unique
    }
    else {
        $Path = @([System.IO.Path]::GetTempPath())
    }
}

$candidateCount = 0
$candidateBytes = [double]0
$deletedCount = 0
$deletedBytes = [double]0
$errorCount = 0

foreach ($folder in $Path) {
    if (-not (Test-Path -LiteralPath $folder)) {
        Write-Warning "Folder not found, skipped: $folder"
        continue
    }
    foreach ($file in @(Get-ExpiredFile -Path $folder -OlderThanDays $OlderThanDays)) {
        $candidateCount++
        $candidateBytes += $file.Length
        if ($PSCmdlet.ShouldProcess($file.FullName, 'Delete file')) {
            try {
                Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                $deletedCount++
                $deletedBytes += $file.Length
            }
            catch {
                # Files in use or without permission are skipped and counted.
                $errorCount++
            }
        }
    }
}

if ($IncludeRecycleBin) {
    if (-not (Test-IsWindows)) {
        Write-Warning 'Recycle Bin cleanup only works on Windows. Skipped.'
    }
    elseif ($PSCmdlet.ShouldProcess('Recycle Bin', 'Empty')) {
        try { Clear-RecycleBin -Force -ErrorAction Stop }
        catch { Write-Warning "Could not empty the Recycle Bin: $($_.Exception.Message)" }
    }
}

$summary = "Older than $OlderThanDays days: $candidateCount files ($(Format-ByteSize $candidateBytes)). " +
    "Deleted: $deletedCount files ($(Format-ByteSize $deletedBytes)). Skipped because of errors: $errorCount."
$status = if ($errorCount -gt 0) { 'WARNING' } else { 'SUCCESS' }
if ($WhatIfPreference) { $summary = "WhatIf run, nothing deleted. $summary" }
Write-ToolkitLog -Script 'Temp-Cleanup.ps1' -Status $status -Message $summary
Write-Output $summary
