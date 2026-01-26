# How to Check Argon Service Logs

## Why `journalctl -u argononed.service -f` Shows Nothing

The service logs to **both** a file and stdout/stderr. If you're not seeing output in journalctl, it could be:

1. **Service not running** - Check status first
2. **Logging not configured for stdout** - Update to latest version
3. **No log messages generated** - Service might be running silently

## Check Service Status

```bash
# Check if service is running
sudo systemctl status argononed.service

# Check if service is enabled
systemctl is-enabled argononed.service
```

## View Logs - Multiple Methods

### Method 1: Systemd Journal (Recommended)

```bash
# Follow logs in real-time
sudo journalctl -u argononed.service -f

# View last 50 lines
sudo journalctl -u argononed.service -n 50

# View logs since boot
sudo journalctl -u argononed.service -b

# View logs with timestamps
sudo journalctl -u argononed.service --since "1 hour ago"
```

### Method 2: Log File

```bash
# View log file
sudo tail -f /var/log/argoneon.log

# View last 50 lines
sudo tail -n 50 /var/log/argoneon.log

# View entire log
sudo cat /var/log/argoneon.log
```

### Method 3: Both Together

```bash
# Watch both journal and log file
sudo journalctl -u argononed.service -f &
sudo tail -f /var/log/argoneon.log
```

## Enable Debug Logging

To see more detailed logs, enable debug mode:

```bash
# Edit config
sudo nano /etc/argoneon.conf

# Add or change:
[General]
debug = Y

# Restart service
sudo systemctl restart argononed.service
```

## Common Issues

### Issue: No output in journalctl

**Solution:**
1. Update to latest version (logging now outputs to stdout/stderr)
2. Check if service is actually running: `sudo systemctl status argononed.service`
3. Check log file: `sudo tail -f /var/log/argoneon.log`

### Issue: Service shows as "active" but no logs

**Possible causes:**
- Service started but immediately exited
- Service is waiting/idle (normal if fan MCU not detected)
- Logging not initialized yet

**Check:**
```bash
# See if process is running
ps aux | grep argononed

# Check service status details
sudo systemctl status argononed.service -l

# Check for errors
sudo journalctl -u argononed.service -p err
```

### Issue: "Unit not found" error

**Solution:**
```bash
# Service file might be missing
ls -l /lib/systemd/system/argononed.service

# If missing, reinstall:
cd ~/Downloads/argon-eon-pimox
sudo ./argoneon.sh
```

## What to Look For in Logs

### Normal Operation
```
argononed service version X.X starting.
Fan MCU (0x1a) not detected. Fan control disabled.
```

### With Fan MCU Working
```
argononed service version X.X starting.
writing to fan port, speed 0
writing to fan port, speed 30
```

### Errors
```
Error trying to update fan speed.
i2cset failed with return code X
Fan MCU (0x1a) not detected on I2C bus
```

## Quick Diagnostic

```bash
# Full diagnostic
echo "=== Service Status ==="
sudo systemctl status argononed.service

echo "=== Recent Journal Logs ==="
sudo journalctl -u argononed.service -n 20

echo "=== Recent File Logs ==="
sudo tail -n 20 /var/log/argoneon.log

echo "=== Process Check ==="
ps aux | grep argononed

echo "=== Service File ==="
ls -l /lib/systemd/system/argononed.service
```
