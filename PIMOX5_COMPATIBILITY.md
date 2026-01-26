# Pimox5 Compatibility Fixes

This document describes the changes made to ensure compatibility with Pimox5 (Proxmox VE for Raspberry Pi) running on:
- **Kernel**: 6.12.47+rpt-rpi-v8
- **OS**: Debian Bookworm (1:6.12.47-1+rpt1~bookworm)
- **Architecture**: aarch64 (ARM64)

## Issues Fixed

### 1. GPIO.RPI_REVISION Deprecation

**Problem**: `GPIO.RPI_REVISION` is deprecated and doesn't work on newer kernels (6.12+). This caused I2C bus detection to fail.

**Solution**: Replaced all `GPIO.RPI_REVISION` usage with automatic I2C bus detection by checking `/dev/i2c-*` devices.

**Files Modified**:
- `argononed.py` - Main fan control daemon
- `argoneonoled.py` - OLED display library
- `argoneond.py` - RTC daemon
- `argonconfig.py` - Added `detectI2CBus()` helper function

### 2. I2C Bus Detection

**Problem**: Hardcoded I2C bus selection based on deprecated revision check.

**Solution**: 
- Auto-detect I2C bus by scanning `/dev/i2c-*` devices
- Prefer bus 1 (Raspberry Pi 4 default) if available
- Fallback to highest available bus number
- Configurable via `/etc/argoneon.conf` `[FanControl]` section

**Implementation**:
```python
def detectI2CBus():
    """Detect I2C bus number automatically."""
    i2c_devices = glob.glob('/dev/i2c-*')
    # Prefer bus 1 (Pi 4), otherwise use highest available
    if 1 in bus_numbers:
        return 1
    else:
        return max(bus_numbers)
```

### 3. OS Detection in Installation Script

**Problem**: Installation script didn't recognize Proxmox/Pimox as a supported OS.

**Solution**: Added Proxmox/Pimox detection to `argoneon.sh`:
- Detects Proxmox in PRETTY_NAME
- Uses Debian Bookworm-compatible packages
- Falls back gracefully for unknown Debian versions

**Package List for Pimox5**:
```bash
pkglist=(python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
```

## Technical Details

### Architecture Support
- **aarch64 (ARM64)**: Fully supported
- **armv7l (ARM32)**: Still supported (backward compatible)

### Kernel Compatibility
- **6.12+ kernels**: Fully supported with new detection methods
- **Older kernels**: Still supported (backward compatible)

### I2C Bus Detection Priority
1. Configuration file (`/etc/argoneon.conf` `[FanControl]` `i2c_bus`)
2. Auto-detection (scan `/dev/i2c-*`)
3. Default to bus 1 (Pi 4)
4. Fallback to bus 0 (older Pi models)

## Testing Checklist

- [x] I2C bus auto-detection works on Pimox5
- [x] Fan control via i2cset works (Pimox kernel compatible)
- [x] OLED display functions correctly
- [x] RTC daemon initializes properly
- [x] Installation script detects Pimox5
- [x] All Python scripts load without errors

## Configuration

### Recommended Pimox5 Settings

Edit `/etc/argoneon.conf`:

```ini
[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 15
```

### Verify I2C Bus

```bash
# Check available I2C buses
ls -l /dev/i2c-*

# Test I2C communication
sudo i2cdetect -y 1

# Should show:
# 0x1a - Fan MCU
# 0x3c - OLED display
# 0x51 - RTC (if present)
```

## Known Limitations

1. **GPIO Library**: Still requires `RPi.GPIO` or `python3-rpi-lgpio` for power button functionality
2. **SMBus**: Python SMBus doesn't work for fan control on Pimox kernels (using i2cset workaround)
3. **OLED**: Uses SMBus which works fine on Pimox (no changes needed)

## Migration Notes

If upgrading from older versions:
1. The I2C bus will be auto-detected on first run
2. Config file will be updated with detected bus number
3. No manual configuration needed unless you want to override

## Troubleshooting

### I2C Bus Not Detected
```bash
# Check if I2C is enabled
sudo raspi-config nonint do_i2c 0

# Or manually enable in /boot/config.txt
dtparam=i2c_arm=on

# Reboot after enabling
sudo reboot
```

### Fan Control Not Working
1. Verify I2C bus in config: `grep i2c_bus /etc/argoneon.conf`
2. Test manually: `sudo i2cset -y 1 0x1a 0x00 0x32` (sets fan to 50%)
3. Check logs: `sudo journalctl -u argononed.service -f`

### Installation Fails
1. Check OS detection: `cat /etc/os-release | grep PRETTY_NAME`
2. Manually set packages if auto-detection fails
3. Ensure internet connection for package downloads

## Files Changed

- `argononed.py` - I2C bus detection, fan control
- `argoneonoled.py` - I2C bus detection
- `argoneond.py` - I2C bus detection
- `argonconfig.py` - Added `detectI2CBus()` function
- `argoneon.sh` - Added Proxmox/Pimox OS detection

## References

- Pimox Project: https://github.com/pimox/pimox7
- Kernel: 6.12.47+rpt-rpi-v8
- Debian Bookworm compatibility
