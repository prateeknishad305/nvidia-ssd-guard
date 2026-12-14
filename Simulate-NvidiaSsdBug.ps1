[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidatePattern('^\d+\.\d+$')]
    [string]$DriverVersion = '621.14',

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 3600)]
    [int]$DurationSeconds = 10,

    [Parameter(Mandatory = $false)]
    [ValidateRange(0.0001, 100)]
    [double]$WriteMBps,

    [Parameter(Mandatory = $false)]
    [ValidateRange(50, 5000)]
    [int]$SampleIntervalMilliseconds = 250,

    [Parameter(Mandatory = $false)]
    [switch]$RealTime,

    [Parameter(Mandatory = $false)]
    [string]$SimulationRoot = $env:TEMP
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:DefaultWriteRates = @{
    '621.14' = 5.0
    '621.24' = 4.0
    '621.35' = 0.02
    '621.01' = 0.002
}

function Get-DefaultWriteRate {
    param([Parameter(Mandatory)][string]$Version)
    if ($script:DefaultWriteRates.ContainsKey($Version)) {
        return [double]$script:DefaultWriteRates[$Version]
    }
    # Unknown versions use a conservative illustrative baseline.
    return 0.05
}

function Test-ExcessiveIdleWriteRate {
    param([Parameter(Mandatory)][double]$RateMBps)
    # This is a heuristic for the simulation, not a universal SSD health standard.
    return ($RateMBps -ge 1.0)
}

function Invoke-NvidiaSsdBugSimulation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$Version = $DriverVersion,
        [Parameter(Mandatory = $false)][int]$Seconds = $DurationSeconds,
        [Parameter(Mandatory = $false)][double]$RateMBps = $(if ($PSBoundParameters.ContainsKey('WriteMBps')) { $WriteMBps } else { Get-DefaultWriteRate -Version $DriverVersion }),
        [Parameter(Mandatory = $false)][int]$IntervalMs = $SampleIntervalMilliseconds,
        [Parameter(Mandatory = $false)][switch]$UseRealTime = $RealTime,
        [Parameter(Mandatory = $false)][string]$Root = $SimulationRoot
    )

    if ($Seconds -lt 1) { throw 'Duration must be at least 1 second.' }
    if ($IntervalMs -lt 50) { throw 'Sample interval must be at least 50 ms.' }
    if ($RateMBps -le 0) { throw 'Write rate must be positive.' }

    $simulationId = [Guid]::NewGuid().ToString('N')
    $workDir = Join-Path $Root "NvidiaSsdGuardSimulation_$simulationId"
    $logPath = Join-Path $workDir 'nvlog.nvlgstg'
    $null = New-Item -ItemType Directory -Path $workDir -Force

    $ticks = [math]::Max(1, [math]::Ceiling(($Seconds * 1000) / $IntervalMs))
    $intervalSeconds = $IntervalMs / 1000.0
    $random = [Random]::new(42)
    $totalSimulatedBytes = [uint64]0
    $logicalLogBytes = [uint64]0
    $recreatedCount = 0
    $physicalBytesWritten = [uint64]0
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        # The physical log is intentionally tiny; all large write volumes are modeled in memory.
        Set-Content -LiteralPath $logPath -Value "NVIDIA SSD Guard simulation log`r`nDriver=$Version`r`n" -Encoding UTF8
        $recreatedCount++

        for ($tick = 0; $tick -lt $ticks; $tick++) {
            $factor = 0.75 + ($random.NextDouble() * 0.5)
            # Affected drivers occasionally burst above their nominal rate.
            if ($RateMBps -ge 1.0 -and ($tick % 8 -eq 0)) { $factor *= 1.5 }
            $bytesThisTick = [uint64]($RateMBps * 1MB * $intervalSeconds * $factor)
            $totalSimulatedBytes += $bytesThisTick
            $logicalLogBytes += $bytesThisTick

            # Model the reported ~20 MB truncation/recreation behavior.
            if ($logicalLogBytes -ge 20MB) {
                $logicalLogBytes = 0
                Set-Content -LiteralPath $logPath -Value "Log recreated at tick $tick`r`n" -Encoding UTF8
                $recreatedCount++
            } else {
                Add-Content -LiteralPath $logPath -Value "tick=$tick simulatedBytes=$bytesThisTick`r`n" -Encoding UTF8
            }

            if ($UseRealTime) { Start-Sleep -Milliseconds $IntervalMs }
        }

        $physicalBytesWritten = (Get-Item -LiteralPath $logPath).Length
        $elapsed = $stopwatch.Elapsed.TotalSeconds
        $modeledElapsed = $ticks * $intervalSeconds
        $averageMBps = if ($modeledElapsed -gt 0) { ($totalSimulatedBytes / 1MB) / $modeledElapsed } else { 0 }

        $result = [pscustomobject]@{
            DriverVersion = $Version
            SimulatedDurationSeconds = $Seconds
            SampleIntervalMilliseconds = $IntervalMs
            ConfiguredWriteMBps = [math]::Round($RateMBps, 4)
            ModeledAverageMBps = [math]::Round($averageMBps, 4)
            SimulatedTotalMB = [math]::Round($totalSimulatedBytes / 1MB, 3)
            SimulatedLogSizeMB = [math]::Round($logicalLogBytes / 1MB, 3)
            FileRecreatedCount = $recreatedCount
            PhysicalBytesWrittenToTempLog = $physicalBytesWritten
            RealTimeElapsedSeconds = [math]::Round($elapsed, 3)
            ExcessiveIdleWrites = (Test-ExcessiveIdleWriteRate -RateMBps $averageMBps)
            TempFileDeleted = $false
            TempDirectory = $workDir
            Assessment = if (Test-ExcessiveIdleWriteRate -RateMBps $averageMBps) { 'ABNORMAL: sustained high idle writes (simulation)' } else { 'BASELINE: low idle writes (simulation)' }
        }
    } finally {
        $stopwatch.Stop()
        if (Test-Path -LiteralPath $workDir) {
            Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $result.TempFileDeleted = (-not (Test-Path -LiteralPath $logPath))
    return $result
}

if ($MyInvocation.InvocationName -ne '.') {
    Write-Host 'NVIDIA SSD Guard - simulation harness (no real GPU or SSD writes)'
    Write-Host 'All large write volumes are modeled; only a small temporary log is created and deleted.'
    $simulation = Invoke-NvidiaSsdBugSimulation -Version $DriverVersion -Seconds $DurationSeconds -RateMBps $(if ($PSBoundParameters.ContainsKey('WriteMBps')) { $WriteMBps } else { Get-DefaultWriteRate -Version $DriverVersion }) -IntervalMs $SampleIntervalMilliseconds -UseRealTime:$RealTime -Root $SimulationRoot
    $simulation | Format-List
    Write-Host 'Note: File recreation alone is not evidence of a bug; sustained high idle MB/s is the signal.'
}
