$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'NvidiaSSDGuard.ps1'
. $scriptPath

Describe 'ConvertTo-NvidiaDisplayVersion' {
    It 'converts a reported affected Windows version to 621.14' {
        ConvertTo-NvidiaDisplayVersion -WindowsVersion '32.0.15.12114' | Should Be '621.14'
    }

    It 'converts a reported affected Windows version to 621.24' {
        ConvertTo-NvidiaDisplayVersion -WindowsVersion '32.0.15.12124' | Should Be '621.24'
    }

    It 'pads shorter Windows revision components before conversion' {
        ConvertTo-NvidiaDisplayVersion -WindowsVersion '32.0.15.6099' | Should Be '560.99'
    }

    It 'rejects malformed driver versions' {
        { ConvertTo-NvidiaDisplayVersion -WindowsVersion 'not-a-version' } | Should Throw
    }
}

Describe 'Get-NvidiaLogState' {
    It 'reports a missing log without creating it' {
        $path = Join-Path $TestDrive 'nvlog.nvlgstg'
        $state = Get-NvidiaLogState -Path $path

        $state.Exists | Should Be $false
        $state.SizeBytes | Should Be 0
        Test-Path -LiteralPath $path | Should Be $false
    }

    It 'reports the exact size and timestamp of an existing log' {
        $path = Join-Path $TestDrive 'nvlog.nvlgstg'
        [IO.File]::WriteAllBytes($path, (New-Object byte[] 2048))
        $expectedTime = (Get-Item -LiteralPath $path).LastWriteTime

        $state = Get-NvidiaLogState -Path $path

        $state.Exists | Should Be $true
        $state.SizeBytes | Should Be 2048
        $state.LastWriteTime | Should Be $expectedTime
    }
}

Describe 'Reported affected versions' {
    It 'tracks 621.14 and 621.24 without treating other versions as proven safe' {
        $script:ReportedAffectedVersions -contains '621.14' | Should Be $true
        $script:ReportedAffectedVersions -contains '621.24' | Should Be $true
        $script:ReportedAffectedVersions -contains '621.35' | Should Be $false
    }
}
