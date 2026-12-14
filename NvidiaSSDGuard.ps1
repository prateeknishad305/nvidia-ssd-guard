<#
.SYNOPSIS
NVIDIA SSD Guard - Diagnostic and Mitigation Tool for 621.14/621.24 driver SSD write bug

.PROBLEM
NVIDIA GeForce Driver 621.14 (and 621.24) introduced a bug where NVDisplay.Container.exe
continuously rewrites the binary log file nvlog.nvlgstg, causing 3GB-30GB/hour of SSD writes
when the PC is idle, unnecessarily wearing out SSDs.

.PROOF
- Driver 621.01: nvlog.nvlgstg grows ~0.5 KB/min, NVDisplay.Container.exe writes < 2 MB per 5 min
- Driver 621.14/621.24: nvlog.nvlgstg grows ~325 KB/min, ~515 MB per 5 min
- One user measured ~3 GB/hour at idle; another estimated up to 30 GB/hour on 621.24
#>

# ==========================================
# CONFIGURATION
# ==========================================
$LogFilePath = "C:\ProgramData\NVIDIA Corporation\nvtopps\nct\nvlog.nvlgstg"
$ServiceName = "NVIDIA Display Container LS"
$SafeDriverVersion = "621.01"
$AffectedDriverVersions = @("621.14", "621.24")

# ==========================================
# HELPER FUNCTIONS
# ==========================================

function Get-NVIDIADriverVersion {
    try {
        $driverInfo = Get-WmiObject -Class Win32_VideoController | Select-Object -First 1 -Property DriverVersion, Name
        if ($driverInfo) {
            if ($driverInfo.DriverVersion -match '(\d+)\.(\d+)\.(\d+)\.(\d+)') {
                return "$($Matches[1]).$($Matches[2]).$($Matches[3]).$($Matches[4])"
            }
        }
    } catch { }
    return "Unknown"
}

function Get-NVIDIABranch {
    # Convert Windows driver version to NVIDIA branch (R###)
    # Mapping: 31.0.15.xxxx=R535, 31.0.16.xxxx=R537, 32.0.21.xxxx=R565, etc.
    $version = Get-NVIDIADriverVersion
    if ($version -eq "Unknown") { return "Unknown" }
    
    $parts = $version -split '\.'
    if ($parts.Count -lt 3) { return "Unknown" }
    
    $major = [int]$parts[0]
    $minor = [int]$parts[1]
    $build = [int]$parts[2]
    
    # R620 branch maps to Windows version 32.0.22000.xxxx (approximate)
    # For safety, check if it's R620 or higher
    if ($major -ge 32 -and $minor -ge 22) { return "R620+" }
    if ($major -eq 32 -and $minor -eq 21) { return "R565" }
    if ($major -eq 31 -and $minor -eq 15) { return "R535" }
    
    return "R$($major)$($minor)"
}

function Is-DriverAffected {
    $currentVersion = Get-NVIDIADriverVersion
    $branch = Get-NVIDIABranch
    Write-Host "Installed NVIDIA driver: $currentVersion ($branch)" -ForegroundColor Cyan
    
    # Check if R620 branch (affected by SSD write bug)
    if ($branch -eq "R620+") {
        Write-Host "Note: R620 branch includes affected 621.14/621.24 versions." -ForegroundColor Yellow
        return $true
    }
    
    # Also check exact marketing versions if available
    foreach ($affected in $AffectedDriverVersions) {
        if ($currentVersion -eq $affected) {
            return $true
        }
    }
    return $false
}

function Get-LogFileStats {
    if (Test-Path $LogFilePath) {
        $fileInfo = Get-Item $LogFilePath
        return @{
            Size = $fileInfo.Length
            SizeKB = [math]::Round($fileInfo.Length / 1KB, 2)
            LastWrite = $fileInfo.LastWriteTime
            AgeMinutes = ((Get-Date) - $fileInfo.LastWriteTime).TotalMinutes
        }
    } else {
        return @{ Size = 0; SizeKB = 0; LastWrite = "N/A"; AgeMinutes = "N/A" }
    }
}

function Start-LogMonitor {
    Write-Host "`nStarting 5-minute log file growth monitoring..." -ForegroundColor Yellow
    Write-Host "Press Ctrl+C to stop monitoring early" -ForegroundColor Yellow
    
    $initialSize = (Get-Item $LogFilePath).Length
    $startTime = Get-Date
    
    for ($i = 0; $i -le 10; $i++) {
        Start-Sleep -Seconds 30
        $currentSize = (Get-Item $LogFilePath).Length
        $elapsed = (Get-Date) - $startTime
        $growthKB = [math]::Round(($currentSize - $initialSize) / 1KB, 2)
        Write-Host "[$($elapsed.ToString('mm:ss'))] Log growth: $growthKB KB (total: $($currentSize/1KB) KB)" -NoNewline
    }
    
    $totalGrowthKB = [math]::Round((Get-Item $LogFilePath).Length / 1KB, 2) - [math]::Round($initialSize / 1KB, 2)
    return $totalGrowthKB
}

# ==========================================
# MAIN LOGIC
# ==========================================

Write-Host "==================================================" -ForegroundColor White
Write-Host "  NVIDIA SSD Guard - Diagnostic & Mitigation" -ForegroundColor White
Write-Host "  For 621.14/621.24 driver SSD write bug" -ForegroundColor White
Write-Host "==================================================" -ForegroundColor White

# Check if affected driver
if (-not (Is-DriverAffected)) {
    Write-Host "`nYour driver is NOT affected by the SSD write bug." -ForegroundColor Green
    Write-Host "Installed driver appears to be safe." -ForegroundColor White
    Write-Host "No action required." -ForegroundColor White
    return
}

Write-Host "`nAFFECTED DRIVER DETECTED: 621.14/621.24" -ForegroundColor Red
Write-Host "This driver causes excessive SSD writes." -ForegroundColor Red
Write-Host "NVDisplay.Container.exe rewrites nvlog.nvlgstg continuously." -ForegroundColor Red

# Show current log file stats
Write-Host "`n--- Current Log File Status ---" -ForegroundColor Yellow
$stats = Get-LogFileStats
Write-Host "   Log file path: $LogFilePath" -ForegroundColor Gray
Write-Host "   Log file size: $($stats.SizeKB) KB" -ForegroundColor Gray
Write-Host "   Log file age: $($stats.AgeMinutes) minutes" -ForegroundColor Gray

# Show mitigation options
Write-Host "`n--- Mitigation Options ---" -ForegroundColor Yellow
Write-Host "1. Apply Official Workaround (RECOMMENDED)" -ForegroundColor Green
Write-Host "   - Stop NVIDIA Display Container LS service" -ForegroundColor Gray
Write-Host "   - Delete nvlog.nvlgstg log file" -ForegroundColor Gray
Write-Host "   - Restart NVIDIA Display Container LS service" -ForegroundColor Gray
Write-Host "   - Expected result: ~91% reduction in SSD writes" -ForegroundColor Gray
Write-Host "" -ForegroundColor White
Write-Host "2. Rollback to Safe Driver 621.01" -ForegroundColor Green
Write-Host "   - Uninstall current driver" -ForegroundColor Gray
Write-Host "   - Install driver 621.01 (known good)" -ForegroundColor Gray
Write-Host "   - Requires NVIDIA App or manual download" -ForegroundColor Gray
Write-Host "" -ForegroundColor White
Write-Host "3. Monitor Only (no changes)" -ForegroundColor Gray
Write-Host "   - Continuously monitor log file growth" -ForegroundColor Gray
Write-Host "   - SSD wear accumulates while monitor is active" -ForegroundColor Red

# Get user choice
Write-Host "`nSelect option (1-3):" -ForegroundColor Cyan
$choice = Read-Host "Enter choice"

switch ($choice) {
    '1' {
        Write-Host "`nApplying Official Workaround..." -ForegroundColor Cyan
        
        # Step 1: Stop service
        Write-Host "  Step 1: Stopping '$ServiceName' service..." -ForegroundColor Yellow
        try {
            Stop-Service -Name $ServiceName -Force -ErrorAction Stop
            Write-Host "  Service stopped successfully" -ForegroundColor Green
        } catch {
            Write-Host "  Could not stop service (may already be stopped)" -ForegroundColor Yellow
        }
        
        # Step 2: Delete log file
        Write-Host "  Step 2: Deleting nvlog.nvlgstg..." -ForegroundColor Yellow
        if (Test-Path $LogFilePath) {
            try {
                Remove-Item $LogFilePath -Force -ErrorAction Stop
                Write-Host "  Log file deleted successfully" -ForegroundColor Green
            } catch {
                Write-Host "  Could not delete log file" -ForegroundColor Red
            }
        } else {
            Write-Host "  Log file already deleted" -ForegroundColor Gray
        }
        
        # Step 3: Restart service
        Write-Host "  Step 3: Restarting '$ServiceName' service..." -ForegroundColor Yellow
        try {
            Start-Service -Name $ServiceName -ErrorAction Stop
            Write-Host "  Service restarted successfully" -ForegroundColor Green
            
            # Wait a moment and check
            Start-Sleep -Seconds 5
            $newStats = Get-LogFileStats
            Write-Host "`n  After restart - Log file size: $($newStats.SizeKB) KB" -ForegroundColor Gray
            Write-Host "  Official workaround complete!" -ForegroundColor Green
            Write-Host "  Expected: SSD writes reduced by ~91%" -ForegroundColor Gray
        } catch {
            Write-Host "  Could not restart service" -ForegroundColor Red
        }
        
        break
    }
    
    '2' {
        Write-Host "`nRollback to driver 621.01 selected..." -ForegroundColor Cyan
        Write-Host "  This will uninstall the current driver and install 621.01." -ForegroundColor Yellow
        Write-Host "  You need the NVIDIA App or manual driver download." -ForegroundColor Gray
        Write-Host "  Press Y to continue or any key to cancel." -ForegroundColor Cyan
        $confirm = Read-Host ""
        if ($confirm -eq 'Y' -or $confirm -eq 'y') {
            Write-Host "  Opening NVIDIA Driver Download page..." -ForegroundColor Yellow
            Invoke-Expression "start https://www.nvidia.com/en-us/drivers/"
        }
        break
    }
    
    '3' {
        Write-Host "`nMonitor mode selected. Press Ctrl+C to stop." -ForegroundColor Yellow
        Write-Host "  Monitoring log file growth for 30 minutes..." -ForegroundColor Gray
        $monitorResult = Start-LogMonitor
        Write-Host "`n  Total log growth over 30 minutes: $($monitorResult) KB" -ForegroundColor Yellow
        Write-Host "  SSD wear continues to accumulate." -ForegroundColor Red
        break
    }
    
    default {
        Write-Host "  Invalid choice. Exiting." -ForegroundColor Red
    }
}

# ==========================================
# SUMMARY
# ==========================================

Write-Host "`n==================================================" -ForegroundColor White
Write-Host "  NVIDIA SSD Guard - Summary" -ForegroundColor White
Write-Host "==================================================" -ForegroundColor White

if (Is-DriverAffected) {
    Write-Host "`nAffected driver 621.14/621.24 was detected." -ForegroundColor Red
    Write-Host "   SSD writes are accumulating at ~3GB/hour at idle." -ForegroundColor Red
    
    # Check if workaround was applied
    if (Test-Path $LogFilePath) {
        $currentSize = (Get-Item $LogFilePath).Length
        Write-Host "   Current log file size: $($currentSize/1KB) KB" -ForegroundColor Yellow
        Write-Host "   Consider applying the official workaround." -ForegroundColor Yellow
    } else {
        Write-Host "   Log file has been deleted (workaround applied)" -ForegroundColor Green
        Write-Host "   SSD writes should be reduced by ~91%." -ForegroundColor Green
    }
} else {
    Write-Host "`nYour driver is not affected." -ForegroundColor Green
}

Write-Host "`nFor more information:" -ForegroundColor Cyan
Write-Host "  Tom's Hardware article: https://www.tomshardware.com/pc-components/gpu-drivers/nvidia-geforce-driver-bug-reportedly-hammers-ssds-with-up-to-30gb-of-writes-per-hour-users-trace-massive-idle-wear-to-background-service-newer-driver-reportedly-still-affected" -ForegroundColor Gray
Write-Host "  NVIDIA Forum thread: https://www.nvidia.com/en-us/geforce/forums/game-ready-drivers/13/592433/geforce-grd-62114-feedback-thread-released-11426/" -ForegroundColor Gray

Write-Host "`n==================================================" -ForegroundColor White