[CmdletBinding()]
param(
    [ValidateSet('Diagnose', 'Measure', 'Apply')]
    [string]$Mode = 'Diagnose',

    [ValidateRange(5, 3600)]
    [int]$DurationSeconds = 60,

    [ValidateRange(0.1, 100)]
    [double]$WarningMBps = 1,

    [string]$LogPath = "$env:ProgramData\NVIDIA Corporation\nvtopps\nct\nvlog.nvlgstg"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:DisplayContainerService = 'NVDisplay.ContainerLocalSystem'
$script:ReportedAffectedVersions = @('621.14', '621.24')

function ConvertTo-NvidiaDisplayVersion {
    param([Parameter(Mandatory)][string]$WindowsVersion)

    $parts = $WindowsVersion.Split('.')
    if ($parts.Count -lt 2 -or $parts[-1] -notmatch '^\d+$') {
        throw "Unrecognized Windows driver version: $WindowsVersion"
    }

    $digits = (50000 + [uint32]$parts[-1]).ToString('D5')
    return $digits.Substring(0, $digits.Length - 2) + '.' + $digits.Substring($digits.Length - 2)
}

function Get-NvidiaDisplayDriver {
    Get-CimInstance -ClassName Win32_VideoController |
        Where-Object { $_.Name -match 'NVIDIA' } |
        Select-Object -First 1 Name, DriverVersion, PNPDeviceID
}

function Get-NvidiaLogState {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [pscustomobject]@{
            Path = $Path
            Exists = $false
            SizeBytes = [uint64]0
            LastWriteTime = $null
        }
    }

    $item = Get-Item -LiteralPath $Path
    [pscustomobject]@{
        Path = $item.FullName
        Exists = $true
        SizeBytes = [uint64]$item.Length
        LastWriteTime = $item.LastWriteTime
    }
}

function Get-DisplayContainerWriteBytes {
    $bytes = Get-CimInstance -ClassName Win32_Process -Filter "Name='NVDisplay.Container.exe'" |
        ForEach-Object {
            if ($null -eq $_.WriteTransferCount) { [uint64]0 } else { [uint64]$_.WriteTransferCount }
        } |
        Measure-Object -Sum

    if ($null -eq $bytes.Sum) { return [uint64]0 }
    return [uint64]$bytes.Sum
}

function Measure-NvidiaDisplayContainerWrites {
    param([Parameter(Mandatory)][int]$Seconds)

    $beforeBytes = Get-DisplayContainerWriteBytes
    $beforeLog = Get-NvidiaLogState -Path $LogPath
    $started = Get-Date
    Start-Sleep -Seconds $Seconds
    $elapsed = ((Get-Date) - $started).TotalSeconds
    $afterBytes = Get-DisplayContainerWriteBytes
    $afterLog = Get-NvidiaLogState -Path $LogPath

    $delta = if ($afterBytes -ge $beforeBytes) { $afterBytes - $beforeBytes } else { [uint64]0 }
    $rateMBps = if ($elapsed -gt 0) { ($delta / 1MB) / $elapsed } else { 0 }

    [pscustomobject]@{
        DurationSeconds = [math]::Round($elapsed, 1)
        ProcessWriteBytes = $delta
        ProcessWriteMBps = [math]::Round($rateMBps, 3)
        EstimatedGBPerHour = [math]::Round($rateMBps * 3.6, 3)
        LogSizeBeforeBytes = $beforeLog.SizeBytes
        LogSizeAfterBytes = $afterLog.SizeBytes
        LogLastWriteTime = $afterLog.LastWriteTime
        ExceedsWarningThreshold = ($rateMBps -ge $WarningMBps)
    }
}

function Show-NvidiaDiagnosis {
    $driver = Get-NvidiaDisplayDriver
    if ($null -eq $driver) {
        Write-Warning 'No NVIDIA display adapter was found. Nothing was changed.'
        return
    }

    $displayVersion = ConvertTo-NvidiaDisplayVersion -WindowsVersion $driver.DriverVersion
    $service = Get-Service -Name $script:DisplayContainerService -ErrorAction SilentlyContinue
    $log = Get-NvidiaLogState -Path $LogPath
    $knownAffected = $script:ReportedAffectedVersions -contains $displayVersion

    [pscustomobject]@{
        GPU = $driver.Name
        WindowsDriverVersion = $driver.DriverVersion
        NvidiaDisplayVersion = $displayVersion
        ReportedAffectedVersion = $knownAffected
        ServicePresent = ($null -ne $service)
        ServiceStatus = if ($null -ne $service) { $service.Status } else { 'Not found' }
        LogExists = $log.Exists
        LogSizeBytes = $log.SizeBytes
        LogLastWriteTime = $log.LastWriteTime
    } | Format-List

    if ($knownAffected) {
        Write-Warning 'This version is named in community reports. Measure writes before changing anything.'
    } else {
        Write-Host 'This version is not in the reported-version list. That alone does not prove the system is unaffected.'
    }
}

function Reset-NvidiaLogWithServiceRestart {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Apply mode requires an elevated (Administrator) PowerShell window.'
    }

    if ([IO.Path]::GetFileName($LogPath) -ne 'nvlog.nvlgstg') {
        throw 'Refusing to delete a file other than nvlog.nvlgstg.'
    }

    $service = Get-Service -Name $script:DisplayContainerService -ErrorAction Stop
    $confirmation = Read-Host "Type YES to restart '$($service.DisplayName)' and delete only '$LogPath'"
    if ($confirmation -cne 'YES') {
        Write-Host 'Cancelled. No changes were made.'
        return
    }

    $wasRunning = $service.Status -eq 'Running'
    try {
        if ($wasRunning) {
            Stop-Service -Name $service.Name -Force -ErrorAction Stop
            $service.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30))
        }

        if (Test-Path -LiteralPath $LogPath -PathType Leaf) {
            Remove-Item -LiteralPath $LogPath -Force -ErrorAction Stop
            Write-Host 'Deleted the reported diagnostic log file.'
        } else {
            Write-Host 'The log file did not exist; no file was deleted.'
        }
    } finally {
        if ($wasRunning) {
            Start-Service -Name $service.Name -ErrorAction Stop
            $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
        }
    }

    Write-Host 'The display container service is running again.'
    Write-Warning 'This is a temporary community workaround, not a permanent driver patch. Run Measure mode to verify the result.'
}

if ($MyInvocation.InvocationName -ne '.') {
    Write-Host 'NVIDIA SSD Guard - unofficial community diagnostic and temporary mitigation'
    Write-Host 'Not affiliated with or endorsed by NVIDIA Corporation.'

    switch ($Mode) {
        'Diagnose' { Show-NvidiaDiagnosis }
        'Measure' {
            Write-Host "Measuring NVDisplay.Container.exe process writes for $DurationSeconds seconds. Leave the PC idle."
            Measure-NvidiaDisplayContainerWrites -Seconds $DurationSeconds | Format-List
        }
        'Apply' {
            Show-NvidiaDiagnosis
            Reset-NvidiaLogWithServiceRestart
        }
    }
}
