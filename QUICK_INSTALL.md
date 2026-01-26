# Quick Installation Guide

## Fast Installation Steps

### 1. Uninstall Old Version (if exists)

```bash
sudo /etc/argon/argon-uninstall.sh
# OR
sudo systemctl stop argononed argoneond
sudo systemctl disable argononed argoneond
sudo rm -rf /etc/argon
sudo systemctl daemon-reload
```

### 2. Install New Version

```bash
# Clone repository
cd /tmp
git clone https://github.com/NikosBikas/argon-eon-pimox.git
cd argon-eon-pimox

# Install
chmod +x argoneon.sh
sudo ./argoneon.sh
```

**Note**: The installation script currently downloads from the original repository. To use your local files, you can either:

**Option A**: Modify the script before running:
```bash
# Edit the download URL
nano argoneon.sh
# Change line 8 from:
# ARGONDOWNLOADSERVER=https://raw.githubusercontent.com/JeffCurless/argoneon/main/
# To your repository or use local files
```

**Option B**: Copy files manually after installation:
```bash
# After running argoneon.sh, replace the downloaded files:
sudo cp argononed.py /etc/argon/
sudo cp argoneonoled.py /etc/argon/
sudo cp argoneond.py /etc/argon/
sudo cp argonconfig.py /etc/argon/
sudo systemctl restart argononed argoneond
```

### 3. Verify Installation

```bash
# Check services
sudo systemctl status argononed argoneond

# Test I2C
sudo i2cdetect -y 1

# Check logs
sudo journalctl -u argononed.service -f
```

### 4. Configure (Optional)

```bash
sudo nano /etc/argoneon.conf
```

Add/verify `[FanControl]` section:
```ini
[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 15
```

## That's It!

Your Pimox5-compatible Argon EON is now installed and running.
