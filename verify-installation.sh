#!/bin/bash
# Script to verify installation and check what version is running

echo "=========================================="
echo "  Argon EON Installation Verification"
echo "=========================================="
echo ""

echo "1. Checking installed files..."
if [ -f /etc/argon/argononed.py ]; then
    echo "   ✓ argononed.py exists"
    echo "   Location: /etc/argon/argononed.py"
    echo "   Size: $(ls -lh /etc/argon/argononed.py | awk '{print $5}')"
    echo "   Modified: $(stat -c %y /etc/argon/argononed.py | cut -d'.' -f1)"
else
    echo "   ✗ argononed.py NOT FOUND"
fi

echo ""
echo "2. Checking for fan MCU detection code..."
if grep -q "check_fan_mcu_available" /etc/argon/argononed.py 2>/dev/null; then
    echo "   ✓ Updated code with fan MCU detection found"
else
    echo "   ✗ Old version detected - needs update"
    echo "   Run: sudo cp ~/Downloads/argon-eon-pimox/argononed.py /etc/argon/"
fi

echo ""
echo "3. Checking logging configuration..."
if grep -q "StreamHandler" /etc/argon/argonlogging.py 2>/dev/null; then
    echo "   ✓ Updated logging (journalctl compatible) found"
else
    echo "   ✗ Old logging version - needs update"
    echo "   Run: sudo cp ~/Downloads/argon-eon-pimox/argonlogging.py /etc/argon/"
fi

echo ""
echo "4. Checking service status..."
systemctl is-active argononed.service >/dev/null 2>&1
if [ $? -eq 0 ]; then
    echo "   ✓ Service is running"
    systemctl status argononed.service --no-pager -l | head -10
else
    echo "   ✗ Service is NOT running"
fi

echo ""
echo "5. Checking for fan MCU on I2C..."
if i2cdetect -y 1 | grep -q "1a"; then
    echo "   ✓ Fan MCU (0x1a) detected on bus 1"
elif i2cdetect -y 0 2>/dev/null | grep -q "1a"; then
    echo "   ✓ Fan MCU (0x1a) detected on bus 0"
else
    echo "   ✗ Fan MCU (0x1a) NOT detected"
    echo "   This is a hardware issue - MCU not responding"
fi

echo ""
echo "6. Recent log entries..."
echo "   From /var/log/argoneon.log:"
tail -5 /var/log/argoneon.log 2>/dev/null || echo "   No log file found"

echo ""
echo "7. Recent journal entries..."
echo "   From systemd journal:"
journalctl -u argononed.service -n 5 --no-pager 2>/dev/null || echo "   No journal entries (update logging.py to enable)"

echo ""
echo "=========================================="
echo "  Recommendations"
echo "=========================================="
echo ""

# Check if updates are needed
if ! grep -q "check_fan_mcu_available" /etc/argon/argononed.py 2>/dev/null; then
    echo "⚠️  Update needed:"
    echo "   cd ~/Downloads/argon-eon-pimox"
    echo "   git pull"
    echo "   sudo cp argononed.py argonlogging.py /etc/argon/"
    echo "   sudo systemctl restart argononed.service"
    echo ""
fi

# Check fan MCU
if ! i2cdetect -y 1 | grep -q "1a" && ! i2cdetect -y 0 2>/dev/null | grep -q "1a"; then
    echo "⚠️  Fan MCU hardware issue:"
    echo "   - Fan MCU (0x1a) not detected on I2C"
    echo "   - Try power cycling the Argon EON case"
    echo "   - Check physical connections"
    echo "   - Contact Argon40 support if issue persists"
    echo ""
fi

echo "To view logs:"
echo "   sudo journalctl -u argononed.service -f"
echo "   OR"
echo "   sudo tail -f /var/log/argoneon.log"
