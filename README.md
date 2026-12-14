# NVIDIA SSD Guard

**Windows diagnostics and risk-reduction tooling for excessive NVIDIA Display Container disk writes.**

> **Unofficial community project. Not affiliated with, endorsed by, or supported by NVIDIA Corporation.**
>
> **Important:** This repository does **not** contain a modified GPU driver or a guaranteed permanent fix. It measures the reported behavior, opens a path to vendor remediation, and can optionally perform a **temporary** log reset. Driver updates or a clean rollback must be obtained from NVIDIA.

## Why this tool exists

Reports for GeForce drivers **621.14 and 621.24** describe `NVDisplay.Container.exe` repeatedly writing:

```text
C:\ProgramData\NVIDIA Corporation\nvtopps\nct\nvlog.nvlgstg
```

Reported idle write rates vary significantly between machines. Some systems show no abnormal activity. XDA measured several MB/s and observed the log growing again minutes after a cleanup. NVIDIA subsequently published a **621.35 hotfix** for excessive idle writes, but every system should still be measured after updating.

This project helps answer three questions without guessing:

1. Is an NVIDIA display driver installed, and which version is it?
2. Is `NVDisplay.Container.exe` producing unusual write I/O on this PC?
3. Did an update, rollback, or temporary log reset actually change the rate?

## Features

- Filters display adapters to **NVIDIA only** instead of assuming the first GPU is NVIDIA.
- Converts common Windows NVIDIA driver versions to NVIDIA display versions.
- Measures aggregate `NVDisplay.Container.exe` write-byte counters over a selectable interval.
- Reports estimated GB/hour and log size before/after the sample.
- Clearly distinguishes reported affected versions from measured evidence.
- Optional service-restart/log-reset workflow with an explicit confirmation prompt.
- Restarts the display container service in a `finally` block if it was originally running.
- Refuses to delete any file not named `nvlog.nvlgstg`.
- No NVIDIA binaries, kernel drivers, registry hacks, scheduled tasks, or automatic downloads.

## What this tool does not do

- It does not repair SSD wear that has already occurred.
- It does not prove physical NAND writes by itself; Windows process I/O is not identical to SSD SMART writes.
- It does not promise that deleting the log is permanent. Reports say the file and writes can return within minutes.
- It does not assert that every 621.14/621.24 installation is affected or every other version is safe.
- It does not bypass driver signing or redistribute NVIDIA software.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7+
- Administrator rights **only** for `-Mode Apply`
- An affected PC for meaningful hardware validation

## Quick start

Download and extract the release ZIP, then open PowerShell in the extracted folder.

### 1. Read-only diagnosis

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Diagnose
```

### 2. Measure for 60 seconds while leaving the PC idle

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Measure -DurationSeconds 60
```

Also confirm the **specific file** in Resource Monitor: press `Win+R`, enter `resmon`, open **Disk**, select `NVDisplay.Container.exe`, and inspect activity for `nvlog.nvlgstg`.

### 3. Apply vendor remediation

1. Review NVIDIA's **621.35 hotfix** announcement and supported products.
2. Install only an NVIDIA package appropriate for the GPU and Windows version.
3. Reboot and repeat the measurement.
4. If excessive writes persist, use NVIDIA Advanced Driver Search to obtain **621.01**, choose **Custom installation → Perform a clean installation**, and hold further driver updates until a newer build is verified on the affected PC.

Links:

- [NVIDIA 621.35 hotfix announcement](https://nvidia.custhelp.com/app/answers/detail/a_id/5940)
- [NVIDIA Advanced Driver Search](https://www.nvidia.com/en-us/drivers/advanced-search/)
- [NVIDIA driver downloads](https://www.nvidia.com/en-us/drivers/)

A rollback is a **persistent workaround**, not a repair of the newer driver. Re-measure after every driver change.

### 4. Optional temporary log reset

Run this only when immediate, temporary reduction is needed and a driver change is not yet possible:

```powershell
# Open PowerShell as Administrator first.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Apply
```

Type uppercase `YES` only after reading the prompt. The tool stops the display container service, deletes only the named log file if present, and restarts the service. NVIDIA Control Panel/App functionality may be briefly interrupted.

**Measure again immediately, after several minutes, and after reboot.** Do not interpret an initial reduction as a permanent fix.

For a detailed walkthrough, see [the usage guide](docs/USAGE.md).

## Permanent Fix Strategy (Vendor Update)

A **permanent fix** means applying a vendor-signed driver that no longer exhibits the abnormal write rate, then verifying that the rate stays normal after reboot and normal use. This is **not** a source-code patch; it is a driver-level remediation.

### Step-by-step

1. **Download the hotfix**  
   Get **GeForce Hotfix 621.35** (or a newer verified driver) from NVIDIA’s official site:  
   <https://nvidia.custhelp.com/app/answers/detail/a_id/5940>

2. **Clean install**  
   Run the installer, choose **Custom (Advanced)**, and tick **Perform a clean installation**. Reboot when prompted.

3. **Re-measure idle writes**  
   After reboot, run:
   ```powershell
   .\NvidiaSSDGuard.ps1 -Mode Measure -DurationSeconds 60
   ```
   Also open Resource Monitor (`resmon`) → **Disk** → select `NVDisplay.Container.exe` and confirm that `nvlog.nvlgstg` is no longer being hammered.

4. **If writes are still abnormal**  
   Perform a **clean rollback to 621.01**:
   - Download 621.01 from [NVIDIA Advanced Driver Search](https://www.nvidia.com/en-us/drivers/advanced-search/).
   - Choose **Custom → Perform a clean installation**.
   - Reboot, then **hold further driver updates** until a newer build is verified on your PC.
   - Re-measure to confirm the rate stays low.

5. **Verify persistence**  
   Repeat the measurement after several minutes of idle time and after a second reboot. A permanent fix means the abnormal rate **does not return**.

> **Note:** Simply deleting `nvlog.nvlgstg` is **not** a permanent fix; the file is recreated within minutes. The permanent fix is the driver change (hotfix or rollback) that stops the excessive writes.

## Simulation Harness

The repository now includes `Simulate-NvidiaSsdBug.ps1`, a **simulation-only** harness that models `NVDisplay.Container.exe` write behavior for any driver version. It does **not** touch real hardware; all large write volumes are modeled in memory and only a tiny temporary log is created (and deleted) during the run.

### Usage

```powershell
# Simulate the 621.35 hotfix (baseline)
.\Simulate-NvidiaSsdBug.ps1 -DriverVersion 621.35 -DurationSeconds 5

# Simulate the 621.01 rollback (baseline)
.\Simulate-NvidiaSsdBug.ps1 -DriverVersion 621.01 -DurationSeconds 5

# Simulate an affected driver (high write rate)
.\Simulate-NvidiaSsdBug.ps1 -DriverVersion 621.14 -DurationSeconds 5 -WriteMBps 5

# Custom rate (e.g., 2.5 MB/s) for any version
.\Simulate-NvidiaSsdBug.ps1 -DriverVersion 621.24 -DurationSeconds 10 -WriteMBps 2.5
```

### What the harness shows

- `ModeledAverageMBps` – average simulated write rate.
- `SimulatedTotalMB` – total simulated megabytes written.
- `SimulatedLogSizeMB` – logical log size after truncation/recreation.
- `FileRecreatedCount` – how many times the log was recreated (recreation alone is **not** a bug).
- `ExcessiveIdleWrites` – `True` when the simulated rate exceeds 1 MB/s (heuristic).
- `PhysicalBytesWrittenToTempLog` – actual bytes written to the temporary log (tiny).
- `TempFileDeleted` – confirms the temporary file was removed.

### Interpretation

- **Baseline** (e.g., 621.35 or 621.01) shows low MB/s and `ExcessiveIdleWrites = False`.
- **Affected** (e.g., 621.14 with 5 MB/s) shows high MB/s and `ExcessiveIdleWrites = True`.
- The harness demonstrates that **file recreation ≠ bug**; only sustained high MB/s indicates the issue.

## Command reference

| Command | Changes the system? | Purpose |
|---|---:|---|
| `-Mode Diagnose` | No | Shows GPU, converted driver version, service and log state |
| `-Mode Measure` | No | Samples display-container process write counters |
| `-Mode Apply` | **Yes** | Performs the confirmed temporary service/log reset |
| `-DurationSeconds 300` | No | Uses a five-minute measurement when combined with `Measure` |
| `-WarningMBps 1` | No | Sets the reporting threshold; it is not a universal health standard |
| `-LogPath <path>` | Potentially, in Apply | Overrides the log path for testing; Apply still requires the exact filename |

## Interpreting output

- `ReportedAffectedVersion=True` means the version appears in public reports, **not** that this PC is proven affected.
- `ProcessWriteMBps` is the aggregate write rate for all matching display-container processes, not a file-specific or physical-SSD measurement.
- `EstimatedGBPerHour` is an extrapolation of the sample, not a measured hourly total.
- `ExceedsWarningThreshold` is only a prompt to investigate further.
- A decreasing log size can indicate truncation/reset, so file growth alone must not be used to infer total writes.

Use Resource Monitor for file attribution and the SSD vendor's SMART utility for drive-level written data.

## Validation

Run syntax and unit checks with:

```powershell
Invoke-Pester -Script .\tests\NvidiaSSDGuard.Tests.ps1
```

The unit tests cover Windows-to-NVIDIA version conversion and log-state handling without modifying NVIDIA services. **Hardware-level efficacy cannot be certified without an affected NVIDIA system.** The development host used for repository preparation did not expose an NVIDIA display adapter, so no claim of hardware-verified permanent repair is made.

## Repository contents

```text
NvidiaSSDGuard.ps1                 Main diagnostic/mitigation script
Simulate-NvidiaSsdBug.ps1         Simulation-only harness (no real GPU/SSD writes)
tests/NvidiaSSDGuard.Tests.ps1     Non-destructive unit tests
docs/USAGE.md                     Detailed usage and recovery guide
LICENSE                           MIT license for original project files
```

## Sources and further reading

- [NVIDIA: GeForce Hotfix 621.35](https://nvidia.custhelp.com/app/answers/detail/a_id/5940)
- [NVIDIA community report: continuous SSD writes](https://www.nvidia.com/en-us/geforce/forums/game-ready-drivers/13/592907/continuous-writing-of-gigabytes-to-ssd-to-nvtopps-/)
- [XDA: measurements, Resource Monitor and rollback behavior](https://www.xda-developers.com/nvidias-newest-driver-has-been-quietly-writing-gigabytes-to-my-ssd-and-one-fix-stops-it/)
- [ShiftDelete: recurrence after cleanup and 621.35 hotfix update](https://shiftdelete.net/en/nvidia-driver-ssd-writes-bug)
- [Tom's Hardware: initial 621.14/621.24 reports](https://www.tomshardware.com/pc-components/gpu-drivers/nvidia-geforce-driver-bug-reportedly-hammers-ssds-with-up-to-30gb-of-writes-per-hour-users-trace-massive-idle-wear-to-background-service-newer-driver-reportedly-still-affected)

Public reports are evidence to investigate, not a substitute for measurements on the target machine.

## License and trademark notice

Original scripts and documentation are available under the [MIT License](LICENSE). This license does not grant rights to NVIDIA software, which is not included. NVIDIA, GeForce, and related marks belong to their respective owners.
