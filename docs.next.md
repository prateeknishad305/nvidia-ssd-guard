# NVIDIA SSD Guard — Usage Guide

This guide uses a **measure → remediate → reboot → re-measure** workflow. Do not begin with registry edits, file-permission tricks, or an unsigned driver.

## 1. Before making changes

Back up important data as part of normal system maintenance. Close games and GPU-heavy applications so the idle-write sample is easier to interpret. No backup can reverse SSD wear, but backups reduce the impact of unrelated drive failure.

Open PowerShell in the extracted release folder. Diagnose and Measure modes do not require elevation.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Diagnose
```

Check:

- **GPU** should name the NVIDIA adapter. `No NVIDIA display adapter was found` means this script cannot validate the target driver in the current Windows installation.
- **NvidiaDisplayVersion** should match NVIDIA's display driver version when the common Windows version mapping applies.
- **ReportedAffectedVersion** only identifies versions named in public reports.
- **ServicePresent** and **LogExists** describe the current installation; absence is not automatically an error on every configuration.

## 2. Confirm abnormal writes

Run a five-minute idle sample:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Measure -DurationSeconds 300
```

Leave the desktop idle. Record `ProcessWriteMBps`, `ProcessWriteBytes`, and log timestamps.

For file-specific confirmation:

1. Press `Win+R`, type `resmon`, and press Enter.
2. Open **Disk**.
3. Under **Processes with Disk Activity**, select `NVDisplay.Container.exe`.
4. Under **Disk Activity**, locate `nvlog.nvlgstg`.
5. Observe whether writes continue while idle.

Windows process counters can include buffered or later-coalesced writes. To assess physical wear, compare the SSD vendor utility's **Total Host Writes / Data Units Written** over a controlled interval. Do not compare unlike units.

## 3. Preferred remediation: vendor driver

### Option A — Evaluate NVIDIA's hotfix

NVIDIA's published hotfix for this issue is **621.35**:

<https://nvidia.custhelp.com/app/answers/detail/a_id/5940>

Read supported products and NVIDIA's hotfix limitations. Hotfix drivers may receive abbreviated QA. Use only the installer intended for the GPU and OS. Reboot and repeat Step 2.

**If writes persist on 621.35 or a newer release, do not call it fixed.** Capture the exact display version, measurement output, and Resource Monitor evidence.

### Option B — Persistent rollback workaround

Community reports identify **621.01** as unaffected on their test systems:

1. Download 621.01 only through [NVIDIA Advanced Driver Search](https://www.nvidia.com/en-us/drivers/advanced-search/).
2. Confirm the GPU family, operating system, and download signature.
3. Disconnect from the internet if the NVIDIA App might immediately replace the selected driver.
4. Run NVIDIA's installer and select **Custom (Advanced)**.
5. Select **Perform a clean installation**.
6. Reboot.
7. Hold driver updates temporarily; do not disable Windows security updates or driver signature enforcement.
8. Repeat the measurement after reboot and again after normal use.

This prevents recurrence only while the known-good driver remains installed and the diagnosis applies to that machine. It does not patch 621.14/621.24, and it cannot restore lost SSD endurance.

## 4. Temporary log reset (optional)

Use this only to reduce writes temporarily while arranging driver remediation:

1. Open **PowerShell as Administrator**.
2. Change to the extracted release directory.
3. Run:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\NvidiaSSDGuard.ps1 -Mode Apply
   ```

4. Read the exact service name and file path.
5. Type uppercase `YES` to continue. Anything else cancels without changes.

The workflow:

- records whether the display container was running;
- stops it when necessary;
- deletes only `nvlog.nvlgstg` if it exists;
- restarts the service in a `finally` block when it was originally running.

The NVIDIA Control Panel or App may be briefly unavailable. Do not use this mode during a driver installation or GPU workload.

### Why the result may not last

Reports describe the file being recreated within minutes and write volume increasing as it grows. A smaller file immediately after reset proves deletion/recreation, not elimination of the underlying defect. Measure immediately, after several minutes, and after reboot.

## 5. Verification checklist

After each update, rollback, or reset:

- [ ] Record the exact NVIDIA display version.
- [ ] Reboot if the driver changed.
- [ ] Run a five-minute idle measurement.
- [ ] Check file-specific activity in Resource Monitor.
- [ ] Check again after at least 15–30 minutes.
- [ ] Compare SSD vendor SMART written-data counters when wear is the concern.
- [ ] Save the results before reporting a regression to NVIDIA.

There is no universal safe `ProcessWriteMBps` threshold for every workload. Compare idle behavior against a known-good driver on the same PC.

## 6. Troubleshooting

### No NVIDIA adapter is reported

The script filters adapter names for NVIDIA. If the GPU is using Microsoft Basic Display Adapter, disabled, passed through to a VM, or not installed in this Windows instance, diagnosis cannot establish the real NVIDIA driver state. Check Device Manager rather than bypassing the filter.

### Access denied in Apply mode

Close the current window and open PowerShell with **Run as administrator**. Diagnose and Measure remain available without elevation.

### Service or log is absent

Do not create replacement services or files. Installation layouts can differ. Use Resource Monitor and NVIDIA's installer logs to establish the actual configuration.

### Apply fails after stopping the service

The script attempts to restart a service that was originally running. To inspect or start it manually from elevated PowerShell:

```powershell
Get-Service -Name NVDisplay.ContainerLocalSystem
Start-Service -Name NVDisplay.ContainerLocalSystem
```

If it does not start, use NVIDIA's installer repair/clean-install workflow and reboot.

### High process writes but not the reported log

Another component or workload may be responsible. Do not apply the log reset based solely on total process I/O. Identify the exact file in Resource Monitor first.

### Execution policy blocks the script

The documented commands apply `-ExecutionPolicy Bypass` only to the launched PowerShell process. They do not change the machine-wide execution policy. Review the source before running any downloaded script.

## 7. Removal and recovery

The tool creates no scheduled task, service, startup entry, registry setting, or driver. Remove the extracted folder to uninstall it.

If the temporary reset was used, the NVIDIA service is intended to remain running. Deleting the tool does not roll back a display driver; driver changes must be managed through NVIDIA/Windows.

## 8. Reporting a useful issue

Include:

- GPU model and Windows build
- Windows driver version and NVIDIA display version
- Whether installation was clean or an upgrade
- Measurement duration and raw output
- Resource Monitor filename and write rate
- Behavior immediately after remediation, 15–30 minutes later, and after reboot

Redact usernames, device identifiers, serial numbers, and any personal paths before posting logs publicly.
