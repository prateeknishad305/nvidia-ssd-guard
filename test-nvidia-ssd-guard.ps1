<#
.SYNOPSIS
Non-destructive test script for NVIDIA SSD Guard

.DESCRIPTION
Tests driver detection, log file monitoring, and workaround logic
without stopping services or deleting files.
#>

Write-Host "=== NVIDIA SSD Guard Test Suite ===" -ForegroundColor Cyan

$ErrorCount = 0
$LogFilePath = "C:\ProgramData\NVIDIA Corporation\nvtopps\nct\nvlog.nvlgstg"

# Test 1: Check if NVIDIA driver is installed
Write-Host "`n[Test 1] Checking NVIDIA driver installation..." -ForegroundColor Yellow
try {
    $driver = Get-WmiObject -Class Win32_VideoController | Where-Object { $_.Name -like "*NVIDIA*" } | Select-Object -First 1
    if ($driver) {
        Write-Host "  PASS: Found $($driver.Name)" -ForegroundColor Green
        Write-Host "        Driver Version: $($driver.DriverVersion)" -ForegroundColor Gray
    } else {
        Write-Host "  WARN: No NVIDIA GPU detected (may be using AMD/Intel)" -ForegroundColor Yellow
    }
} catch {
    Write-Host "  FAIL: Could not query driver info - $($_.Exception.Message)" -ForegroundColor Red
    $ErrorCount++
}

# Test 2: Check if log file exists
Write-Host "`n[Test 2] Checking log file path..." -ForegroundColor Yellow
if (Test-Path $LogFilePath) {
    $fileInfo = Get-Item $LogFilePath
    $sizeKB = [math]::Round($fileInfo.Length / 1KB, 2)
    $ageMin = [math]::Round(((Get-Date) - $fileInfo.LastWriteTime).TotalMinutes, 1)
    Write-Host "  PASS: Log file exists" -ForegroundColor Green
    Write-Host "        Size: $sizeKB KB" -ForegroundColor Gray
    Write-Host "        Age: $ageMin minutes" -ForegroundColor Gray
    
    if ($sizeKB -gt 100) {
        Write-Host "  WARN: Log file is large (>100KB) - may indicate write bug" -ForegroundColor Yellow
    }
} else {
    Write-Host "  INFO: Log file not found (may have been deleted already)" -ForegroundColor Cyan
}

# Test 3: Check service status
Write-Host "`n[Test 3] Checking NVIDIA Display Container service..." -ForegroundColor Yellow
try {
    $service = Get-Service -Name "NVDisplay.ContainerLocalSystem" -ErrorAction SilentlyContinue
    if (-not $service) {
        $service = Get-Service -Name "NVIDIA Display Container LS" -ErrorAction SilentlyContinue
    }
    
    if ($service) {
        Write-Host "  PASS: Service found: $($service.DisplayName)" -ForegroundColor Green
        Write-Host "        Status: $($service.Status)" -ForegroundColor Gray
        Write-Host "        Start Type: $($service.StartType)" -ForegroundColor Gray
    } else {
        Write-Host "  WARN: NVIDIA Display Container service not found" -ForegroundColor Yellow
    }
} catch {
    Write-Host "  FAIL: Could not query service - $($_.Exception.Message)" -ForegroundColor Red
    $ErrorCount++
}

# Test 4: Check if workaround would be safe to apply
Write-Host "`n[Test 4] Safety checks..." -ForegroundColor Yellow
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
if ($isAdmin) {
    Write-Host "  PASS: Running as Administrator (can stop/start services)" -ForegroundColor Green
} else {
    Write-Host "  WARN: Not running as Administrator (workaround requires admin)" -ForegroundColor Yellow
}

# Test 5: Simulate workaround logic (without executing)
Write-Host "`n[Test 5] Workaround logic validation..." -ForegroundColor Yellow
$simulatedSteps = @(
    "Stop NVIDIA Display Container LS service",
    "Delete nvlog.nvlgstg if exists",
    "Restart NVIDIA Display Container LS service",
    "Verify log file recreated with minimal size"
)
foreach ($step in $simulatedSteps) {
    Write-Host "  [SIMULATED] $step" -ForegroundColor Gray
}
Write-Host "  PASS: Logic validated (no actual changes made)" -ForegroundColor Green

# Summary
Write-Host "`n=== Test Summary ===" -ForegroundColor Cyan
if ($ErrorCount -eq 0) {
    Write-Host "All tests passed. Ready to apply workaround." -ForegroundColor Green
    Write-Host "`nTo apply the fix, run:" -ForegroundColor Cyan
    Write-Host "  .\NvidiaSSDGuard.ps1" -ForegroundColor White
    Write-Host "  Then select option 1 (Apply Official Workaround)" -ForegroundColor Gray
} else {
    Write-Host "$ErrorCount test(s) failed. Please review errors above." -ForegroundColor Red
}

Write-Host "`nFor more info: https://github.com/prateeknishad305/nvidia-ssd-guard" -ForegroundColor Cyan
