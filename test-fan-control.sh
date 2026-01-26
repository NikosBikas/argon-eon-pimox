#!/bin/bash
# Test script to verify fan control is working

echo "=========================================="
echo "  Argon EON Fan Control Test"
echo "=========================================="
echo ""

echo "1. Current Fan Speed:"
if [ -f /tmp/fanspeed.txt ]; then
    CURRENT_SPEED=$(cat /tmp/fanspeed.txt)
    echo "   Current: ${CURRENT_SPEED}%"
else
    echo "   No fan speed recorded yet"
    CURRENT_SPEED="0"
fi

echo ""
echo "2. Current Temperatures:"
CPU_TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
if [ -n "$CPU_TEMP" ]; then
    CPU_TEMP_C=$(echo "scale=1; $CPU_TEMP/1000" | bc)
    echo "   CPU: ${CPU_TEMP_C}°C"
else
    echo "   CPU: Unable to read"
fi

# Check HDD temps
echo "   HDD temperatures:"
for dev in /dev/sd[a-z]; do
    if [ -b "$dev" ]; then
        DEV_NAME=$(basename $dev)
        HDD_TEMP=$(sudo smartctl -d sat -n standby,0 -A $dev 2>/dev/null | grep -i "Temperature_Celsius" | awk '{print $10}')
        if [ -n "$HDD_TEMP" ]; then
            echo "   ${DEV_NAME}: ${HDD_TEMP}°C"
        fi
    fi
done

echo ""
echo "3. Fan Configuration:"
if [ -f /etc/argoneon.conf ]; then
    echo "   CPU Fan Curve:"
    grep -A 10 "^\[CPUFan\]" /etc/argoneon.conf | grep -v "^\[" | grep "=" | while read line; do
        TEMP=$(echo $line | cut -d'=' -f1 | xargs)
        SPEED=$(echo $line | cut -d'=' -f2 | xargs)
        echo "     ${TEMP}°C = ${SPEED}%"
    done
    
    echo "   HDD Fan Curve:"
    grep -A 10 "^\[HDDFan\]" /etc/argoneon.conf | grep -v "^\[" | grep "=" | while read line; do
        TEMP=$(echo $line | cut -d'=' -f1 | xargs)
        SPEED=$(echo $line | cut -d'=' -f2 | xargs)
        echo "     ${TEMP}°C = ${SPEED}%"
    done
else
    echo "   Config file not found"
fi

echo ""
echo "4. Service Status:"
systemctl is-active argononed.service >/dev/null 2>&1
if [ $? -eq 0 ]; then
    echo "   ✓ Service is running"
else
    echo "   ✗ Service is NOT running"
fi

echo ""
echo "5. Fan MCU Status:"
if i2cdetect -y 1 | grep -q "1a"; then
    echo "   ✓ Fan MCU (0x1a) detected"
else
    echo "   ✗ Fan MCU (0x1a) NOT detected"
fi

echo ""
echo "=========================================="
echo "  Test Fan Control"
echo "=========================================="
echo ""
echo "Option 1: Monitor automatic control (watch for 1 minute)"
echo "  This will show if fan speed changes based on temperature"
echo ""
echo "Option 2: Manual test (set fan to specific speed)"
echo "  This will manually set the fan to test hardware"
echo ""
read -p "Choose option (1 or 2, or press Enter to skip): " choice

if [ "$choice" == "1" ]; then
    echo ""
    echo "Monitoring fan control for 60 seconds..."
    echo "Watch for fan speed changes based on temperature"
    echo ""
    for i in {1..12}; do
        echo "--- Check $i/12 (every 5 seconds) ---"
        if [ -f /tmp/fanspeed.txt ]; then
            SPEED=$(cat /tmp/fanspeed.txt)
            CPU_TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
            if [ -n "$CPU_TEMP" ]; then
                CPU_TEMP_C=$(echo "scale=1; $CPU_TEMP/1000" | bc)
                echo "  CPU: ${CPU_TEMP_C}°C | Fan: ${SPEED}%"
            else
                echo "  Fan: ${SPEED}%"
            fi
        else
            echo "  Fan: Not set yet"
        fi
        sleep 5
    done
    echo ""
    echo "Monitoring complete!"
    
elif [ "$choice" == "2" ]; then
    echo ""
    read -p "Enter fan speed (0-100): " speed
    if [[ "$speed" =~ ^[0-9]+$ ]] && [ "$speed" -ge 0 ] && [ "$speed" -le 100 ]; then
        echo "Setting fan to ${speed}%..."
        # Use direct write format (no register): i2cset -y <bus> <addr> <value>
        sudo i2cset -y 1 0x1a $speed
        sleep 2
        echo "Fan set to ${speed}%"
        echo ""
        echo "To return to automatic control, restart the service:"
        echo "  sudo systemctl restart argononed.service"
    else
        echo "Invalid speed. Must be 0-100"
    fi
fi

echo ""
echo "=========================================="
echo "  How to Verify Fan Control Works"
echo "=========================================="
echo ""
echo "1. Check current fan speed:"
echo "   cat /tmp/fanspeed.txt"
echo ""
echo "2. Monitor temperature and fan speed:"
echo "   watch -n 5 'echo \"CPU: \$(cat /sys/class/thermal/thermal_zone0/temp | awk \"{print \\\$1/1000}\")°C\" && echo \"Fan: \$(cat /tmp/fanspeed.txt)%\"'"
echo ""
echo "3. Generate CPU load to increase temperature:"
echo "   stress-ng --cpu 4 --timeout 60s"
echo "   # Watch fan speed increase as CPU temp rises"
echo ""
echo "4. Check service logs:"
echo "   sudo tail -f /var/log/argoneon.log | grep -i fan"
echo ""
echo "5. Enable debug mode for detailed logs:"
echo "   sudo nano /etc/argoneon.conf"
echo "   # Set debug = Y in [General] section"
echo "   sudo systemctl restart argononed.service"
