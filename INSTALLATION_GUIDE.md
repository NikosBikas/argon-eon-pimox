# Installation Guide

> **Quick Install:** See [Quick Installation](#quick-installation) section below for fast setup steps.
> 
> **Clean Install:** If you need to start fresh, see [Complete Clean Install](#complete-clean-install) section. for Pimox5-Compatible Argon EON

This guide covers installing the Pimox5-compatible version of Argon EON scripts.

## Prerequisites

- Pimox5 (Proxmox VE for Raspberry Pi) running on Raspberry Pi 4
- Kernel: 6.12.47+rpt-rpi-v8 or compatible
- I2C enabled (see verification steps below)
- Internet connection for package installation
- Root/sudo access

## Verify I2C is Enabled

Before installation, ensure I2C is enabled:

```bash
# Check if I2C devices exist
ls -l /dev/i2c-*

# If no devices found, enable I2C:
sudo raspi-config nonint do_i2c 0
sudo reboot

# After reboot, verify I2C devices are present
ls -l /dev/i2c-*
# Should show: /dev/i2c-1 (and possibly /dev/i2c-0)
```

## Installation Options

### Option A: Clean Installation (Recommended for First Time)

This removes the old installation completely and installs fresh.

#### Step 1: Uninstall Old Version

```bash
# If you have the uninstall script
sudo /etc/argon/argon-uninstall.sh

# OR manually uninstall:
sudo systemctl stop argononed.service argoneond.service
sudo systemctl disable argononed.service argoneond.service
sudo rm -rf /etc/argon
sudo rm /lib/systemd/system/argononed.service
sudo rm /lib/systemd/system/argoneond.service
sudo rm /lib/systemd/system-shutdown/argon-shutdown.sh
sudo rm /usr/bin/argon-status /usr/bin/argonone-config /usr/bin/argonone-uninstall /usr/bin/argonone-ir
sudo systemctl daemon-reload
```

#### Step 2: Install New Version

**Method 1: Install from Your GitHub Repository (Recommended)**

```bash
# Clone or download the repository
cd /tmp
git clone https://github.com/NikosBikas/argon-eon-pimox.git
cd argon-eon-pimox

# Make installation script executable
chmod +x argoneon.sh

# Run installation (it will detect Pimox5 automatically)
sudo ./argoneon.sh
```

**Method 2: Install from Local Files**

If you've already downloaded the files to your Pimox server:

```bash
# Navigate to the directory containing argoneon.sh
cd /path/to/argon-eon-pimox

# Make executable
chmod +x argoneon.sh

# Run installation
sudo ./argoneon.sh
```

**Method 3: Manual Installation (Advanced)**

If you prefer to install manually:

```bash
# 1. Create installation directory
sudo mkdir -p /etc/argon/oled
sudo chmod 755 /etc/argon

# 2. Copy all Python scripts
sudo cp *.py /etc/argon/
sudo chmod 755 /etc/argon/*.py

# 3. Copy OLED assets
sudo cp oled/*.bin /etc/argon/oled/

# 4. Copy service files
sudo cp *.service /lib/systemd/system/

# 5. Copy shell scripts
sudo cp *.sh /etc/argon/
sudo chmod 755 /etc/argon/*.sh

# 6. Install dependencies
sudo apt-get update
sudo apt-get install -y python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools

# 7. Enable and start services
sudo systemctl daemon-reload
sudo systemctl enable argononed.service argoneond.service
sudo systemctl start argononed.service argoneond.service
```

### Option B: Update In Place (Keeps Existing Config)

If you want to keep your existing configuration:

#### Step 1: Backup Your Config

```bash
# Backup existing configuration
sudo cp /etc/argoneon.conf /etc/argoneon.conf.backup
sudo cp /etc/argoneonrtc.conf /etc/argoneonrtc.conf.backup 2>/dev/null || true
```

#### Step 2: Update Scripts

```bash
# Navigate to repository
cd /path/to/argon-eon-pimox

# Stop services
sudo systemctl stop argononed.service argoneond.service

# Backup old scripts
sudo cp /etc/argon/argononed.py /etc/argon/argononed.py.backup
sudo cp /etc/argon/argoneonoled.py /etc/argon/argoneonoled.py.backup
sudo cp /etc/argon/argoneond.py /etc/argon/argoneond.py.backup
sudo cp /etc/argon/argonconfig.py /etc/argon/argonconfig.py.backup

# Copy new scripts
sudo cp argononed.py argoneonoled.py argoneond.py argonconfig.py /etc/argon/
sudo chmod 755 /etc/argon/*.py

# Restart services
sudo systemctl daemon-reload
sudo systemctl start argononed.service argoneond.service
```

#### Step 3: Update Configuration

The new version adds a `[FanControl]` section. Your existing config will work, but you can add the new section:

```bash
sudo nano /etc/argoneon.conf
```

Add this section (if not present):

```ini
[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 0
```

## Post-Installation Verification

### 1. Check Services Status

```bash
sudo systemctl status argononed.service
sudo systemctl status argoneond.service
```

Both should show `active (running)`.

### 2. Verify I2C Communication

```bash
# Scan I2C bus
sudo i2cdetect -y 1

# Should show:
#     0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f
# 00:                         -- -- -- -- -- -- -- --
# 10: -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 1a: 1a -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 20: -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 30: -- -- -- -- -- -- -- -- -- -- -- -- -- 3c -- --
# ...
# 50: -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
# 51: 51 -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
```

- `0x1a` = Fan MCU
- `0x3c` = OLED display
- `0x51` = RTC (if present)

### 3. Test Fan Control

```bash
# Test fan control manually
sudo i2cset -y 1 0x1a 0x00 0x32  # Set to 50%
sleep 2
sudo i2cset -y 1 0x1a 0x00 0x00  # Turn off

# Check service logs
sudo journalctl -u argononed.service -f
```

### 4. Check Configuration

```bash
# View current configuration
sudo cat /etc/argoneon.conf

# Check if I2C bus was auto-detected
sudo journalctl -u argononed.service | grep -i "i2c\|bus"
```

## Configuration

### Initial Configuration

After installation, configure the system:

```bash
# Run configuration tool (if available)
sudo argonone-config

# OR edit config directly
sudo nano /etc/argoneon.conf
```

### Recommended Pimox5 Settings

```ini
[General]
temperature = C
debug = N

[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 15

[CPUFan]
55.0 = 30
60.0 = 55
65.0 = 100

[HDDFan]
40.0 = 25
44.0 = 30
46.0 = 35
48.0 = 40
50.0 = 45
52.0 = 55
54.0 = 60
60.0 = 100

[OLED]
enabled = Y
screenduration = 40
screensaver = 30
screenlist = clock cpu storage bandwidth raid ram temp ip
```

## Troubleshooting

### Service Won't Start

```bash
# Check service status
sudo systemctl status argononed.service

# Check logs for errors
sudo journalctl -u argononed.service -n 50

# Common issues:
# - I2C not enabled: Enable with raspi-config
# - Missing dependencies: Run apt-get install
# - Permission issues: Check file permissions
```

### Fan Not Working

```bash
# 1. Verify I2C bus
ls -l /dev/i2c-*

# 2. Test manually
sudo i2cset -y 1 0x1a 0x00 0x32

# 3. Check config
grep -A 5 "\[FanControl\]" /etc/argoneon.conf

# 4. Check logs
sudo journalctl -u argononed.service | grep -i fan
```

### OLED Not Displaying

```bash
# 1. Check if OLED is detected
sudo i2cdetect -y 1 | grep 3c

# 2. Check OLED config
grep -A 5 "\[OLED\]" /etc/argoneon.conf

# 3. Check service logs
sudo journalctl -u argononed.service | grep -i oled
```

### I2C Bus Detection Issues

If auto-detection fails:

```bash
# Manually set I2C bus in config
sudo nano /etc/argoneon.conf

# Add or modify:
[FanControl]
i2c_bus = 1  # or 0, depending on your system
```

## Uninstallation

To completely remove the installation:

```bash
# Use uninstall script
sudo /etc/argon/argon-uninstall.sh

# OR manually:
sudo systemctl stop argononed.service argoneond.service
sudo systemctl disable argononed.service argoneond.service
sudo rm -rf /etc/argon
sudo rm /lib/systemd/system/argononed.service
sudo rm /lib/systemd/system/argoneond.service
sudo rm /lib/systemd/system-shutdown/argon-shutdown.sh
sudo rm /usr/bin/argon-status /usr/bin/argonone-config /usr/bin/argonone-uninstall /usr/bin/argonone-ir
sudo systemctl daemon-reload
```

## Next Steps

1. **Configure fan curves** for your workload (see `FAN_CONFIG_GUIDE.md`)
2. **Set up failsafe temperature** if desired
3. **Customize OLED display** screens
4. **Test power button** functionality

## Support

- Check logs: `sudo journalctl -u argononed.service -f`
- Review configuration: `sudo cat /etc/argoneon.conf`
- See `PIMOX5_COMPATIBILITY.md` for technical details
- See `FAN_CONFIG_GUIDE.md` for fan configuration
