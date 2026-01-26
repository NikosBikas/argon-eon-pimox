# Troubleshooting Guide

## Checking Service Logs

If `journalctl -u argononed.service -f` shows nothing, check:

1. **Service Status:**
   ```bash
   sudo systemctl status argononed.service
   systemctl is-enabled argononed.service
   ```

2. **Log File:**
   ```bash
   sudo tail -f /var/log/argoneon.log
   ```

3. **Enable Debug Mode:**
   ```bash
   sudo nano /etc/argoneon.conf
   # Set debug = Y in [General] section
   sudo systemctl restart argononed.service
   ```

The service logs to both `/var/log/argoneon.log` and stdout/stderr for journalctl.

---

## I2C Write Failed Error

If you get `Error: Write failed` when using `i2cset`, follow these steps:

### Step 1: Check I2C Devices

```bash
# Check if I2C devices exist
ls -l /dev/i2c-*

# Should show something like:
# /dev/i2c-0
# /dev/i2c-1
```

If no devices found, I2C is not enabled. Enable it:
```bash
sudo raspi-config nonint do_i2c 0
sudo reboot
```

### Step 2: Check I2C Permissions

```bash
# Check current user groups
groups

# Check I2C device permissions
ls -l /dev/i2c-*

# Should show 'i2c' group
```

If you're not in the i2c group:
```bash
sudo usermod -aG i2c $USER
# Log out and log back in, or:
newgrp i2c
```

### Step 3: Scan I2C Bus

```bash
# Scan bus 1 (Raspberry Pi 4 default)
sudo i2cdetect -y 1

# Should show devices like:
#      0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f
# 00:                         -- -- -- -- -- -- -- --
# 10: -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 1a: 1a -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 20: -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 30: -- -- -- -- -- -- -- -- -- -- -- -- -- 3c -- --
```

If you don't see `1a` (fan MCU), try bus 0:
```bash
sudo i2cdetect -y 0
```

### Step 4: Try Different I2C Bus

If bus 1 doesn't work, try bus 0:

```bash
# Try bus 0
sudo i2cset -y 0 0x1a 0x00 0x00

# Or check what buses are available
ls /dev/i2c-*
```

### Step 5: Check I2C Kernel Module

```bash
# Check if I2C modules are loaded
lsmod | grep i2c

# Should show:
# i2c_dev
# i2c_bcm2835 (or similar)
```

If not loaded:
```bash
sudo modprobe i2c-dev
sudo modprobe i2c-bcm2835  # For Raspberry Pi
```

### Step 6: Check dmesg for Errors

```bash
# Check for I2C errors
sudo dmesg | grep -i i2c

# Look for errors or warnings
```

### Step 7: Verify Hardware Connection

If I2C scan shows no devices:
- Check physical connections
- Verify Argon EON case is properly connected
- Check if case power is on

### Step 8: Alternative: Use SMBus Python (if available)

If i2cset doesn't work, try Python SMBus:

```bash
python3 << EOF
import smbus
bus = smbus.SMBus(1)
bus.write_byte(0x1a, 0x00)
print("Fan set to 0%")
EOF
```

## Common Issues and Solutions

### Issue: "Permission denied"
**Solution:**
```bash
sudo usermod -aG i2c $USER
newgrp i2c
# Or use sudo
```

### Issue: "No such file or directory" for /dev/i2c-1
**Solution:**
```bash
# Enable I2C
sudo raspi-config nonint do_i2c 0
sudo reboot
```

### Issue: Device not found in i2cdetect
**Solution:**
- Check physical connections
- Verify case is powered
- Try different I2C bus (0 instead of 1)
- Check if device address is correct (0x1a for fan)

### Issue: Write succeeds but fan doesn't change
**Solution:**
- Fan might be controlled by service - stop it first:
  ```bash
  sudo systemctl stop argononed
  sudo i2cset -y 1 0x1a 0x00 0x00
  ```
- Check if another process is controlling fan
- Verify fan hardware is working

## Quick Diagnostic Commands

```bash
# Full diagnostic
echo "=== I2C Devices ==="
ls -l /dev/i2c-*

echo "=== I2C Bus 1 Scan ==="
sudo i2cdetect -y 1

echo "=== I2C Bus 0 Scan ==="
sudo i2cdetect -y 0

echo "=== I2C Modules ==="
lsmod | grep i2c

echo "=== Current User Groups ==="
groups

echo "=== I2C Errors ==="
sudo dmesg | grep -i i2c | tail -20
```

## Emergency Fan Control

If nothing works, try these emergency methods:

### Method 1: Direct Hardware Reset
- Power cycle the Argon EON case
- Unplug and replug the case power

### Method 2: Disable Service
```bash
# Stop service completely
sudo systemctl stop argononed
sudo systemctl disable argononed

# Remove service file
sudo rm /lib/systemd/system/argononed.service
sudo systemctl daemon-reload
```

### Method 3: Check for Stuck Process
```bash
# Find processes using I2C
sudo lsof | grep i2c

# Kill any stuck processes
sudo pkill -f argononed
```
