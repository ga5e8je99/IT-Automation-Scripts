<#
.SYNOPSIS
Collects basic system information and saves it as a text report in Reports/.

.EXAMPLE
.\System-Info.ps1
#>
[CmdletBinding()]
param(
    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')

try {
    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('===== SYSTEM REPORT =====')
    $null = $sb.AppendLine("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $null = $sb.AppendLine("Computer Name: $([Environment]::MachineName)")
    $null = $sb.AppendLine('')

    if (Test-IsWindows) {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem
        $cpu = @(Get-CimInstance -ClassName Win32_Processor)
        $null = $sb.AppendLine('Operating System:')
        $null = $sb.AppendLine("  $($os.Caption) $($os.Version)")
        $null = $sb.AppendLine("  Last boot: $($os.LastBootUpTime)")
        $null = $sb.AppendLine('')
        $null = $sb.AppendLine('Processor:')
        foreach ($c in $cpu) {
            $null = $sb.AppendLine("  $($c.Name.Trim()) ($($c.NumberOfCores) cores, $($c.NumberOfLogicalProcessors) logical)")
        }
        $null = $sb.AppendLine('')
        $totalKb = [double]$os.TotalVisibleMemorySize
        $freeKb = [double]$os.FreePhysicalMemory
        $null = $sb.AppendLine('Memory:')
        $null = $sb.AppendLine("  Total: $(Format-ByteSize ($totalKb * 1KB))")
        $null = $sb.AppendLine("  Free:  $(Format-ByteSize ($freeKb * 1KB))")
    }
    else {
        $null = $sb.AppendLine('Operating System:')
        $null = $sb.AppendLine("  $([System.Runtime.InteropServices.RuntimeInformation]::OSDescription)")
        $null = $sb.AppendLine('')
        $null = $sb.AppendLine('Processor:')
        $null = $sb.AppendLine("  $([Environment]::ProcessorCount) logical processors (model name not collected on this OS)")
        $null = $sb.AppendLine('')
        $null = $sb.AppendLine('Memory: not collected on this OS')
    }
    $null = $sb.AppendLine('')

    $null = $sb.AppendLine('Disk Usage:')
    $null = $sb.AppendLine((Get-DiskStatus | Format-Table -AutoSize | Out-String).TrimEnd())
    $null = $sb.AppendLine('')

    $null = $sb.AppendLine('Top 5 processes by CPU time:')
    $top = Get-Process | Sort-Object -Property CPU -Descending | Select-Object -First 5 -Property `
        Name, Id,
        @{ Name = 'CPU_s'; Expression = { [math]::Round([double]$_.CPU, 1) } },
        @{ Name = 'Memory_MB'; Expression = { [math]::Round($_.WorkingSet64 / 1MB, 1) } }
    $null = $sb.AppendLine(($top | Format-Table -AutoSize | Out-String).TrimEnd())

    if (-not $OutputPath) {
        $OutputPath = Join-Path (Get-ToolkitPath -Kind Reports) ("SystemReport_{0}.txt" -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
    }
    $sb.ToString() | Out-File -FilePath $OutputPath -Encoding utf8
    Write-ToolkitLog -Script 'System-Info.ps1' -Status SUCCESS -Message "Report saved to $OutputPath"
    Write-Output $sb.ToString()
    Write-Output "Report saved: $OutputPath"
}
catch {
    Write-ToolkitLog -Script 'System-Info.ps1' -Status FAILED -Message $_.Exception.Message
    throw
}
