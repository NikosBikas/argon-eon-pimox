#!/bin/bash
# Script to troubleshoot and fix fan MCU detection

echo "=========================================="
echo "  Argon EON Fan MCU Troubleshooting"
echo "=========================================="
echo ""

# Check I2C devices
echo "1. Checking I2C devices..."
ls -l /dev/i2c-* 2>/dev/null || echo "   No I2C devices found!"

echo ""
echo "2. Scanning I2C bus 1..."
sudo i2cdetect -y 1

echo ""
echo "3. Scanning I2C bus 0 (if exists)..."
if [ -e /dev/i2c-0 ]; then
    sudo i2cdetect -y 0
else
    echo "   Bus 0 not available"
fi

echo ""
echo "4. Attempting to wake/reset fan MCU..."

# Try different wake-up sequences
echo "   Trying wake sequence 1..."
sudo i2cset -y 1 0x1a 0x00 0x00 2>/dev/null && echo "   ✓ Write succeeded" || echo "   ✗ Write failed"

echo "   Trying wake sequence 2 (with different register)..."
sudo i2cset -y 1 0x1a 0x01 0x00 2>/dev/null && echo "   ✓ Write succeeded" || echo "   ✗ Write failed"

echo "   Trying to read from MCU..."
sudo i2cget -y 1 0x1a 0x00 2>/dev/null && echo "   ✓ Read succeeded" || echo "   ✗ Read failed"

echo ""
echo "5. Checking for running Argon services..."
systemctl is-active argononed.service 2>/dev/null && echo "   argononed.service is running" || echo "   argononed.service is not running"
systemctl is-active argoneond.service 2>/dev/null && echo "   argoneond.service is running" || echo "   argoneond.service is not running"

echo ""
echo "6. Checking I2C kernel messages..."
sudo dmesg | grep -i "i2c\|1a" | tail -10

echo ""
echo "=========================================="
echo "  Recommendations:"
echo "=========================================="
echo ""
if ! sudo i2cdetect -y 1 | grep -q "1a"; then
    echo "❌ Fan MCU (0x1a) NOT detected!"
    echo ""
    echo "Possible solutions:"
    echo "  1. Power cycle the Argon EON case"
    echo "  2. Check physical connections"
    echo "  3. Verify case power supply"
    echo "  4. Try rebooting the system"
    echo "  5. Check if fan MCU needs firmware update"
    echo ""
    echo "If OLED (0x3c) and RTC (0x51) are detected but fan (0x1a) is not,"
    echo "this suggests a hardware issue with the fan MCU specifically."
else
    echo "✓ Fan MCU (0x1a) detected!"
    echo ""
    echo "Try controlling fan:"
    echo "  sudo i2cset -y 1 0x1a 0x00 0x00  # Turn off"
    echo "  sudo i2cset -y 1 0x1a 0x00 0x32  # 50% speed"
fi
