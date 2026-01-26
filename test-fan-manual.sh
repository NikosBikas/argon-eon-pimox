#!/bin/bash
# Manual fan control test script

echo "=========================================="
echo "  Manual Fan Control Test"
echo "=========================================="
echo ""

# Check if fan MCU is available
if ! i2cdetect -y 1 | grep -q "1a"; then
    echo "✗ Fan MCU (0x1a) not detected!"
    echo "   Run: sudo i2cdetect -y 1"
    exit 1
fi

echo "✓ Fan MCU (0x1a) detected"
echo ""

echo "Testing fan control..."
echo ""

# Test different speeds
for speed in 0 20 40 60 80 100 0; do
    echo "Setting fan to ${speed}%..."
    
    # Use direct write (no register) - matches original SMBus write_byte()
    if sudo i2cset -y 1 0x1a $speed 2>/dev/null; then
        echo "  ✓ Command succeeded"
        sleep 2
        echo "  Can you hear/feel the fan? (Current speed should be ${speed}%)"
    else
        echo "  ✗ Command failed"
        echo "  Trying alternative format..."
        # Try with 0x prefix (direct write)
        if sudo i2cset -y 1 0x1a 0x$(printf "%02x" $speed) 2>/dev/null; then
            echo "  ✓ Alternative format worked"
            sleep 2
        else
            echo "  ✗ Both formats failed"
        fi
    fi
    echo ""
done

echo "Test complete!"
echo ""
echo "If fan didn't respond, check:"
echo "  1. Fan MCU is powered"
echo "  2. I2C permissions: ls -l /dev/i2c-1"
echo "  3. Try: sudo i2cget -y 1 0x1a (to read current value)"
