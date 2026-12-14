# NVIDIA SSD Guard

> **Unofficial, community-made mitigation for NVIDIA GeForce driver SSD write bug**  
> **Not affiliated with or endorsed by NVIDIA Corporation**

## ⚠️ Problem

NVIDIA GeForce Driver **621.14** (released November 4, 2026) and **621.24** introduced a bug where:

- `NVDisplay.Container.exe` continuously rewrites the binary log file `nvlog.nvlgstg`
- **3GB–30GB/hour** of SSD writes at idle
- Unnecessary SSD wear (~5% endurance/year on typical 1TB SSD)
- AMD drivers have similar issues (Radeon Adrenalin bug)

**Source:** [Tom's Hardware - Nov 18, 2026](https://www.tomshardware.com/pc-components/gpu-drivers/nvidia-geforce-driver-bug-reportedly-hammers-ssds-with-up-to-30gb-of-writes-per-hour-users-trace-massive-idle-wear-to-background-service-newer-driver-reportedly-still-affected)

## 🔧 Solution

This PowerShell script provides:
1. **Driver detection** - identifies affected 621.14/621.24 versions
2. **Log file monitoring** - tracks `nvlog.nvlgstg` growth
3. **Official workaround** - applies the community-verified fix:
   - Stop NVIDIA Display Container LS service
   - Delete `nvlog.nvlgstg` log file
   - Restart service (~91% reduction in writes)
4. **Rollback option** - revert to safe driver 621.01
5. **Monitor mode** - non-invasive tracking

## 📋 Requirements

- Windows 10/11
- NVIDIA GeForce GPU with affected driver (621.14/621.24)
- Administrator privileges
- PowerShell 5.1+ (Windows built-in)

## 🚀 Quick Start

```powershell
# Download and run as Administrator
& '.\NvidiaSSDGuard.ps1'
```

### Options:
- **1** - Apply official workaround (recommended)
- **2** - Rollback to safe driver 621.01
- **3** - Monitor only (no changes)

## 🔍 Verification

After applying the workaround:
- Log file `nvlog.nvlgstg` deleted
- SSD writes reduced by ~91%
- Monitor with Resource Monitor → Disk activity

## 📁 Files

```
NvidiaSSDGuard.ps1          # Main mitigation script
README.md                   # This file
LICENSE                     # MIT License
test-nvidia-ssd-guard.ps1   # Non-destructive test script
```

## 🛡️ Safety & Disclaimer

- **No binary modification** - uses official NVIDIA workaround
- **Reversible** - service can be restarted
- **Community-verified** - based on NVIDIA forum reports
- **Not a driver update** - mitigation only, not a patch

## 📚 References

- [NVIDIA Forum: GeForce GRD 621.14 Feedback Thread](https://www.nvidia.com/en-us/geforce/forums/game-ready-drivers/13/592433/geforce-grd-62114-feedback-thread-released-11426/)
- [Tom's Hardware Article](https://www.tomshardware.com/pc-components/gpu-drivers/nvidia-geforce-driver-bug-reportedly-hammers-ssds-with-up-to-30gb-of-writes-per-hour-users-trace-massive-idle-wear-to-background-service-newer-driver-reportedly-still-affected)
- [NVIDIA Driver License Agreement](https://www.nvidia.com/en-us/drivers/nvidia-license/)

## 🤝 Contributing

This is a community project. Issues and PRs welcome for:
- Additional driver version detection
- Alternative mitigation methods
- Documentation improvements
- Testing on different GPU models

## 📄 License

MIT License - see [LICENSE](LICENSE) file.

**This is not an official NVIDIA product.** NVIDIA and GeForce are trademarks of NVIDIA Corporation. This tool is provided as-is without warranty.
