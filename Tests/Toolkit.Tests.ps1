# Pester tests. Run from the repository root:  Invoke-Pester ./Tests
# They only use temporary folders and never touch real temp, user or AD data.

BeforeAll {
    $script:ScriptsDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'Scripts'
    . (Join-Path $script:ScriptsDir 'Lib/Toolkit.Common.ps1')
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) ("toolkit-tests-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null
    $env:TOOLKIT_OUTPUT_ROOT = Join-Path $script:Work 'out'
}

AfterAll {
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:\TOOLKIT_OUTPUT_ROOT -ErrorAction SilentlyContinue
}

Describe 'Test-UsernameValid' {
    It 'accepts normal names' { Test-UsernameValid 'aali' | Should -BeTrue; Test-UsernameValid 'a.b-c_9' | Should -BeTrue }
    It 'rejects empty, spaces, symbols and long names' {
        Test-UsernameValid '' | Should -BeFalse
        Test-UsernameValid 'a b' | Should -BeFalse
        Test-UsernameValid 'a;b' | Should -BeFalse
        Test-UsernameValid ('a' * 21) | Should -BeFalse
    }
}

Describe 'Import-UserCsv' {
    It 'reads the sample CSV from the repository' {
        $rows = @(Import-UserCsv -Path (Join-Path (Split-Path -Parent $script:ScriptsDir) 'Input/Users.csv'))
        $rows.Count | Should -Be 3
        @($rows | Where-Object { -not $_.Valid }).Count | Should -Be 0
    }
    It 'flags missing names, bad usernames and duplicates' {
        $p = Join-Path $script:Work 'bad.csv'
        @('FirstName,LastName,Username', 'A,B,ab', 'C,,cc', 'D,E,bad name', 'F,G,AB') | Set-Content -Path $p
        $rows = @(Import-UserCsv -Path $p)
        $rows[0].Valid | Should -BeTrue
        $rows[1].Valid | Should -BeFalse
        $rows[2].Valid | Should -BeFalse
        $rows[3].Reason | Should -Match 'Duplicate'
    }
    It 'throws on a missing column or file' {
        $p = Join-Path $script:Work 'nocol.csv'
        @('FirstName,Username', 'A,ab') | Set-Content -Path $p
        { Import-UserCsv -Path $p } | Should -Throw '*LastName*'
        { Import-UserCsv -Path (Join-Path $script:Work 'nope.csv') } | Should -Throw '*not found*'
    }
}

Describe 'Get-FreeSpaceStatus / Get-DiskStatus' {
    It 'applies the thresholds' {
        Get-FreeSpaceStatus -FreePercent 50 | Should -Be 'OK'
        Get-FreeSpaceStatus -FreePercent 15 | Should -Be 'WARNING'
        Get-FreeSpaceStatus -FreePercent 5 | Should -Be 'CRITICAL'
        Get-FreeSpaceStatus -FreePercent 25 -WarnFreePercent 30 | Should -Be 'WARNING'
    }
    It 'returns at least one drive with sane numbers' {
        $d = @(Get-DiskStatus)
        $d.Count | Should -BeGreaterThan 0
        $d[0].FreePercent | Should -BeGreaterOrEqual 0
        $d[0].FreePercent | Should -BeLessOrEqual 100
    }
}

Describe 'Get-AdUserFinding' {
    It 'classifies fake user objects' {
        $now = Get-Date
        $users = @(
            [pscustomobject]@{ SamAccountName = 'off'; Enabled = $false; LockedOut = $false; PasswordNeverExpires = $false; LastLogonDate = $now }
            [pscustomobject]@{ SamAccountName = 'locked'; Enabled = $true; LockedOut = $true; PasswordNeverExpires = $false; LastLogonDate = $now }
            [pscustomobject]@{ SamAccountName = 'neverexp'; Enabled = $true; LockedOut = $false; PasswordNeverExpires = $true; LastLogonDate = $now }
            [pscustomobject]@{ SamAccountName = 'old'; Enabled = $true; LockedOut = $false; PasswordNeverExpires = $false; LastLogonDate = $now.AddDays(-200) }
            [pscustomobject]@{ SamAccountName = 'never'; Enabled = $true; LockedOut = $false; PasswordNeverExpires = $false; LastLogonDate = $null }
            [pscustomobject]@{ SamAccountName = 'fine'; Enabled = $true; LockedOut = $false; PasswordNeverExpires = $false; LastLogonDate = $now.AddDays(-1) }
        )
        $f = @(Get-AdUserFinding -User $users -InactiveDays 90)
        ($f | Where-Object SamAccountName -eq 'off').Finding | Should -Be 'Disabled'
        ($f | Where-Object SamAccountName -eq 'locked').Finding | Should -Be 'LockedOut'
        ($f | Where-Object SamAccountName -eq 'neverexp').Finding | Should -Be 'PasswordNeverExpires'
        ($f | Where-Object SamAccountName -eq 'old').Finding | Should -Be 'Inactive90Days'
        ($f | Where-Object SamAccountName -eq 'never').Finding | Should -Be 'NeverLoggedOn'
        ($f | Where-Object SamAccountName -eq 'fine') | Should -BeNullOrEmpty
    }
    It 'handles an empty list' {
        @(Get-AdUserFinding -User @()).Count | Should -Be 0
    }
}

Describe 'Write-ToolkitLog' {
    It 'appends an entry in the sample layout' {
        $p = Join-Path $script:Work 'log.txt'
        Write-ToolkitLog -Script 'x.ps1' -Status SUCCESS -Message 'hello' -LogPath $p
        $t = Get-Content -LiteralPath $p -Raw
        $t | Should -Match 'Script: x.ps1'
        $t | Should -Match 'Status: SUCCESS'
        $t | Should -Match 'Message: hello'
    }
}

Describe 'Temp-Cleanup.ps1' {
    BeforeEach {
        $script:Tmp = Join-Path $script:Work ('clean-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:Tmp 'sub') -Force | Out-Null
        $script:OldFile = Join-Path $script:Tmp 'sub/old.tmp'
        $script:NewFile = Join-Path $script:Tmp 'new.tmp'
        'old' | Set-Content $script:OldFile
        'new' | Set-Content $script:NewFile
        (Get-Item $script:OldFile).LastWriteTime = (Get-Date).AddDays(-30)
    }
    It 'with -WhatIf deletes nothing' {
        & (Join-Path $script:ScriptsDir 'Temp-Cleanup.ps1') -Path $script:Tmp -OlderThanDays 7 -WhatIf | Out-Null
        Test-Path $script:OldFile | Should -BeTrue
        Test-Path $script:NewFile | Should -BeTrue
    }
    It 'deletes only files older than the limit' {
        $out = & (Join-Path $script:ScriptsDir 'Temp-Cleanup.ps1') -Path $script:Tmp -OlderThanDays 7
        Test-Path $script:OldFile | Should -BeFalse
        Test-Path $script:NewFile | Should -BeTrue
        ($out -join ' ') | Should -Match 'Deleted: 1 files'
    }
}

Describe 'Backup-Folder.ps1' {
    BeforeEach {
        $script:Src = Join-Path $script:Work ('src-' + [guid]::NewGuid().ToString('N'))
        $script:Dst = Join-Path $script:Work ('dst-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:Src 'deep') -Force | Out-Null
        'a' | Set-Content (Join-Path $script:Src 'a.txt')
        'b' | Set-Content (Join-Path $script:Src 'deep/b.txt')
    }
    It 'creates a verified zip with a hash file' {
        & (Join-Path $script:ScriptsDir 'Backup-Folder.ps1') -Source $script:Src -Destination $script:Dst | Out-Null
        $zip = @(Get-ChildItem $script:Dst -Filter '*.zip')
        $zip.Count | Should -Be 1
        Test-Path ($zip[0].FullName + '.sha256') | Should -BeTrue
        $expected = (Get-Content ($zip[0].FullName + '.sha256') -Raw).Split(' ')[0].Trim()
        (Get-FileHash $zip[0].FullName -Algorithm SHA256).Hash | Should -Be $expected
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $z = [System.IO.Compression.ZipFile]::OpenRead($zip[0].FullName)
        try { @($z.Entries | Where-Object Name).Count | Should -Be 2 } finally { $z.Dispose() }
    }
    It 'keeps only the newest backups' {
        New-Item -ItemType Directory -Path $script:Dst -Force | Out-Null
        1..4 | ForEach-Object {
            $f = Join-Path $script:Dst ("Backup_$(Split-Path -Leaf $script:Src)_2020-01-0${_}_00-00-00.zip")
            'x' | Set-Content $f
            (Get-Item $f).LastWriteTime = (Get-Date).AddDays(-100 + $_)
        }
        & (Join-Path $script:ScriptsDir 'Backup-Folder.ps1') -Source $script:Src -Destination $script:Dst -KeepLast 2 | Out-Null
        @(Get-ChildItem $script:Dst -Filter '*.zip').Count | Should -Be 2
    }
    It 'refuses a destination inside the source' {
        { & (Join-Path $script:ScriptsDir 'Backup-Folder.ps1') -Source $script:Src -Destination (Join-Path $script:Src 'bk') } | Should -Throw '*inside*'
    }
    It 'with -WhatIf writes nothing' {
        & (Join-Path $script:ScriptsDir 'Backup-Folder.ps1') -Source $script:Src -Destination $script:Dst -WhatIf | Out-Null
        @(Get-ChildItem $script:Dst -Filter '*.zip' -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
}

Describe 'New-UsersFromCsv.ps1 -ValidateOnly' {
    It 'validates the sample CSV without creating anything' {
        $csv = Join-Path (Split-Path -Parent $script:ScriptsDir) 'Input/Users.csv'
        $out = & (Join-Path $script:ScriptsDir 'New-UsersFromCsv.ps1') -CsvPath $csv -ValidateOnly
        ($out -join ' ') | Should -Match 'Rows: 3'
        ($out -join ' ') | Should -Match 'Problems: 0'
    }
    It 'reports invalid rows' {
        $p = Join-Path $script:Work 'u.csv'
        @('FirstName,LastName,Username', 'A,B,ok1', 'C,D,bad name') | Set-Content $p
        $out = & (Join-Path $script:ScriptsDir 'New-UsersFromCsv.ps1') -CsvPath $p -ValidateOnly
        ($out -join ' ') | Should -Match 'Problems: 1'
    }
    It 'refuses to create accounts on a non-Windows system' -Skip:($PSVersionTable.PSVersion.Major -ge 6 -and $IsWindows) {
        $csv = Join-Path (Split-Path -Parent $script:ScriptsDir) 'Input/Users.csv'
        { & (Join-Path $script:ScriptsDir 'New-UsersFromCsv.ps1') -CsvPath $csv -Mode Local -WhatIf } | Should -Throw '*Windows*'
    }
}

Describe 'System-Info.ps1' {
    It 'writes a report file' {
        $p = Join-Path $script:Work 'sys.txt'
        & (Join-Path $script:ScriptsDir 'System-Info.ps1') -OutputPath $p | Out-Null
        (Get-Content -LiteralPath $p -Raw) | Should -Match 'SYSTEM REPORT'
    }
}

Describe 'Monitor-DiskService.ps1' {
    It 'runs once and prints disk lines' {
        $out = & (Join-Path $script:ScriptsDir 'Monitor-DiskService.ps1') -Once -Services @() -WarnFreePercent 0 -CritFreePercent 0
        ($out -join ' ') | Should -Match 'Disk'
    }
}
