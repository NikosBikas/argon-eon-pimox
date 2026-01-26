# Complete Clean Install Guide

If your fan is stuck at 100% or you want to start completely fresh, follow these steps.

## Step 1: Turn Off Fan Immediately

First, turn off the fan to stop the noise:

```bash
# Method 1: Direct I2C command (fastest)
sudo i2cset -y 1 0x1a 0x00 0x00

# Method 2: If service is still running
sudo systemctl stop argononed
sudo i2cset -y 1 0x1a 0x00 0x00
```

## Step 2: Complete Cleanup

### Option A: Use the Cleanup Script (Recommended)

```bash
# Download or copy the cleanup script
cd ~/Downloads/argon-eon-pimox
chmod +x complete-cleanup.sh
sudo ./complete-cleanup.sh
```

### Option B: Manual Cleanup

```bash
# 1. Stop services
sudo systemctl stop argononed argoneond
sudo systemctl disable argononed argoneond

# 2. Turn off fan
sudo i2cset -y 1 0x1a 0x00 0x00

# 3. Remove services
sudo rm -f /lib/systemd/system/argononed.service
sudo rm -f /lib/systemd/system/argoneond.service
sudo rm -f /lib/systemd/system-shutdown/argon-shutdown.sh

# 4. Remove all files
sudo rm -rf /etc/argon
sudo rm -f /etc/argoneon.conf
sudo rm -f /etc/argoneonrtc.conf
sudo rm -f /etc/argononed.conf

# 5. Remove symlinks
sudo rm -f /usr/bin/argon-config
sudo rm -f /usr/bin/argonone-config
sudo rm -f /usr/bin/argonone-uninstall
sudo rm -f /usr/bin/argonone-ir
sudo rm -f /usr/bin/argon-status

# 6. Clean up desktop files
find /home/ -name argonone-config.desktop -type f -delete 2>/dev/null
sudo rm -f /usr/share/pixmaps/ar1config.png
sudo rm -f /usr/share/pixmaps/argoneon.png

# 7. Reload systemd
sudo systemctl daemon-reload
```

## Step 3: Verify Cleanup

```bash
# Check services are gone
sudo systemctl status argononed
# Should show: Unit argononed.service could not be found.

# Check files are gone
ls -la /etc/argon
# Should show: No such file or directory

# Verify fan is off
sudo i2cset -y 1 0x1a 0x00 0x00
# No errors = fan is off
```

## Step 4: Fresh Installation

Now install the Pimox5-compatible version:

```bash
# 1. Navigate to repository
cd ~/Downloads/argon-eon-pimox

# 2. Make sure you have the latest version
git pull

# 3. Run installation
chmod +x argoneon.sh
sudo ./argoneon.sh
```

## Step 5: After Installation

### Copy the Fixed Files

The installation script downloads from the original repo. Replace with your fixed files:

```bash
# Copy Pimox5-compatible files
sudo cp argononed.py /etc/argon/
sudo cp argoneonoled.py /etc/argon/
sudo cp argoneond.py /etc/argon/
sudo cp argonconfig.py /etc/argon/
```

### Configure

Edit the config file:

```bash
sudo nano /etc/argoneon.conf
```

Add/verify this section:

```ini
[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 0
```

### Restart Services

```bash
sudo systemctl daemon-reload
sudo systemctl restart argononed argoneond
sudo systemctl status argononed
```

## Step 6: Verify Everything Works

```bash
# 1. Check services
sudo systemctl status argononed argoneond
# Both should show: active (running)

# 2. Check I2C devices
sudo i2cdetect -y 1
# Should show 0x1a (fan) and 0x3c (OLED)

# 3. Test fan control
sudo i2cset -y 1 0x1a 0x00 0x32  # Set to 50%
sleep 2
sudo i2cset -y 1 0x1a 0x00 0x00  # Turn off

# 4. Check logs
sudo journalctl -u argononed.service -f
# Should show fan speed changes based on temperature
```

## Troubleshooting

### Fan Still at 100%

If fan is still at 100% after cleanup:

```bash
# Force fan off
sudo i2cset -y 1 0x1a 0x00 0x00

# Check if something else is controlling it
ps aux | grep argon
# Should show nothing

# Check I2C communication
sudo i2cdetect -y 1
# Should show 0x1a
```

### Service Won't Start

```bash
# Check for errors
sudo journalctl -u argononed.service -n 50

# Check Python syntax
sudo python3 -m py_compile /etc/argon/argononed.py

# Check I2C permissions
ls -l /dev/i2c-*
# Should show read/write for i2c group
```

### Config File Issues

If config file doesn't exist or has errors:

```bash
# The service will create a default config on first run
# Or create manually:
sudo nano /etc/argoneon.conf
```

Paste this minimal config:

```ini
[General]
temperature = C
debug = N

[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 0
min_fan_speed = 0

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

## Quick Reference

**Turn off fan immediately:**
```bash
sudo i2cset -y 1 0x1a 0x00 0x00
```

**Complete cleanup:**
```bash
sudo ./complete-cleanup.sh
```

**Fresh install:**
```bash
sudo ./argoneon.sh
sudo cp argononed.py argoneonoled.py argoneond.py argonconfig.py /etc/argon/
sudo systemctl restart argononed argoneond
```
