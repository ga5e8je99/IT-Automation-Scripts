<#
.SYNOPSIS
Zips a folder into the destination, checks the zip, writes a SHA-256 file, and keeps only the newest backups.

.DESCRIPTION
Creates Backup_<foldername>_<yyyy-MM-dd_HH-mm-ss>.zip in the destination. After zipping it opens the archive
and compares the number of files with the source. It then writes a .sha256 file next to the zip.
Old backups of the same folder beyond -KeepLast are deleted (together with their .sha256 file).
The destination cannot be inside the source folder. Supports -WhatIf.

.EXAMPLE
.\Backup-Folder.ps1 -Source C:\Shares\Finance -Destination D:\Backups -KeepLast 7
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Destination,
    [ValidateRange(1, 1000)][int]$KeepLast = 7
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Lib/Toolkit.Common.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem

try {
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Source folder not found: $Source" }
    $sourceFull = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd('\', '/')
    if (-not (Test-Path -LiteralPath $Destination)) {
        if ($PSCmdlet.ShouldProcess($Destination, 'Create destination folder')) {
            New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        }
    }
    $destFull = if (Test-Path -LiteralPath $Destination) { (Resolve-Path -LiteralPath $Destination).ProviderPath.TrimEnd('\', '/') } else { [System.IO.Path]::GetFullPath($Destination).TrimEnd('\', '/') }

    $comparison = if (Test-IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    if ($destFull.Equals($sourceFull, $comparison) -or
        $destFull.StartsWith($sourceFull + [System.IO.Path]::DirectorySeparatorChar, $comparison)) {
        throw 'The destination cannot be the source folder or inside it.'
    }

    $sourceFiles = @(Get-ChildItem -LiteralPath $sourceFull -Recurse -File -Force)
    if ($sourceFiles.Count -eq 0) { throw 'The source folder has no files to back up.' }

    $name = Split-Path -Leaf $sourceFull
    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $zipPath = Join-Path $destFull "Backup_${name}_$stamp.zip"
    $created = $false

    if ($PSCmdlet.ShouldProcess($zipPath, "Back up $($sourceFiles.Count) files from $sourceFull")) {
        [System.IO.Compression.ZipFile]::CreateFromDirectory($sourceFull, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
        $created = $true

        # Verify: same number of files inside the archive
        $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
        try { $entryCount = @($zip.Entries | Where-Object { $_.Name }).Count } finally { $zip.Dispose() }
        if ($entryCount -ne $sourceFiles.Count) {
            throw "Verification failed: source has $($sourceFiles.Count) files, archive has $entryCount."
        }

        $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
        "$hash  $(Split-Path -Leaf $zipPath)" | Out-File -FilePath "$zipPath.sha256" -Encoding ascii
    }

    # Retention
    $removed = 0
    if (Test-Path -LiteralPath $destFull) {
        $old = @(Get-ChildItem -LiteralPath $destFull -Filter "Backup_${name}_*.zip" -File |
                Sort-Object -Property LastWriteTime -Descending | Select-Object -Skip $KeepLast)
        foreach ($f in $old) {
            if ($PSCmdlet.ShouldProcess($f.FullName, 'Delete old backup')) {
                Remove-Item -LiteralPath $f.FullName -Force
                if (Test-Path -LiteralPath "$($f.FullName).sha256") { Remove-Item -LiteralPath "$($f.FullName).sha256" -Force }
                $removed++
            }
        }
    }

    if ($created) {
        $msg = "Backup OK: $zipPath ($($sourceFiles.Count) files, $(Format-ByteSize (Get-Item -LiteralPath $zipPath).Length)). Old backups removed: $removed."
    }
    else {
        $msg = "WhatIf run, no backup written. Would back up $($sourceFiles.Count) files from $sourceFull."
    }
    Write-ToolkitLog -Script 'Backup-Folder.ps1' -Status SUCCESS -Message $msg
    Write-Output $msg
}
catch {
    Write-ToolkitLog -Script 'Backup-Folder.ps1' -Status FAILED -Message $_.Exception.Message
    throw
}
