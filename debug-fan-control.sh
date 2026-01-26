#!/bin/bash
# Debug script to see why fan control isn't working

echo "=========================================="
echo "  Fan Control Debug"
echo "=========================================="
echo ""

echo "1. Current Status:"
CPU_TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
CPU_TEMP_C=$(echo "scale=1; $CPU_TEMP/1000" | bc)
echo "   CPU: ${CPU_TEMP_C}°C"

HDD_TEMP_MAX=0
for dev in /dev/sd[a-z]; do
    if [ -b "$dev" ]; then
        DEV_NAME=$(basename $dev)
        HDD_TEMP=$(sudo smartctl -d sat -n standby,0 -A $dev 2>/dev/null | grep -i "Temperature_Celsius" | awk '{print $10}')
        if [ -n "$HDD_TEMP" ]; then
            echo "   HDD ${DEV_NAME}: ${HDD_TEMP}°C"
            if [ $(echo "$HDD_TEMP > $HDD_TEMP_MAX" | bc) -eq 1 ]; then
                HDD_TEMP_MAX=$HDD_TEMP
            fi
        fi
    fi
done

FAN_SPEED=$(cat /tmp/fanspeed.txt 2>/dev/null || echo "0")
echo "   Current Fan: ${FAN_SPEED}%"

echo ""
echo "2. Expected Fan Speed Calculation:"

# Read CPU fan config
echo "   CPU Fan Curve:"
CPU_FAN_SPEED=0
if [ -f /etc/argoneon.conf ]; then
    grep -A 20 "^\[CPUFan\]" /etc/argoneon.conf | grep -v "^\[" | grep "=" | while read line; do
        TEMP=$(echo $line | cut -d'=' -f1 | xargs)
        SPEED=$(echo $line | cut -d'=' -f2 | xargs)
        echo "     ${TEMP}°C = ${SPEED}%"
        if [ $(echo "$CPU_TEMP_C >= $TEMP" | bc) -eq 1 ]; then
            if [ $SPEED -gt $CPU_FAN_SPEED ]; then
                CPU_FAN_SPEED=$SPEED
            fi
        fi
    done
fi

echo "   → CPU should trigger: ${CPU_FAN_SPEED}%"

# Read HDD fan config
echo ""
echo "   HDD Fan Curve:"
HDD_FAN_SPEED=0
if [ -f /etc/argoneon.conf ] && [ -n "$HDD_TEMP_MAX" ]; then
    grep -A 20 "^\[HDDFan\]" /etc/argoneon.conf | grep -v "^\[" | grep "=" | while read line; do
        TEMP=$(echo $line | cut -d'=' -f1 | xargs)
        SPEED=$(echo $line | cut -d'=' -f2 | xargs)
        echo "     ${TEMP}°C = ${SPEED}%"
        if [ $(echo "$HDD_TEMP_MAX >= $TEMP" | bc) -eq 1 ]; then
            if [ $SPEED -gt $HDD_FAN_SPEED ]; then
                HDD_FAN_SPEED=$SPEED
            fi
        fi
    done
fi

echo "   → HDD should trigger: ${HDD_FAN_SPEED}%"

EXPECTED_SPEED=$((CPU_FAN_SPEED > HDD_FAN_SPEED ? CPU_FAN_SPEED : HDD_FAN_SPEED))
echo ""
echo "   Expected Fan Speed: ${EXPECTED_SPEED}% (max of CPU and HDD)"

echo ""
echo "3. Service Logs (last 20 lines):"
echo "   Looking for fan control activity..."
sudo tail -20 /var/log/argoneon.log | grep -E "fan|Fan|speed|Speed|temp|Temp" || echo "   No fan-related log entries found"

echo ""
echo "4. Check if temp_check thread is running:"
if ps aux | grep -q "[a]rgononed.py SERVICE"; then
    echo "   ✓ Service process is running"
    THREADS=$(ps -T -p $(pgrep -f "argononed.py SERVICE") | wc -l)
    echo "   Threads: $THREADS (should be 3-4: main, shutdown, temp_check, maybe OLED)"
else
    echo "   ✗ Service process NOT found"
fi

echo ""
echo "5. Manual Test:"
echo "   Testing if fan hardware responds..."
read -p "   Set fan to 30% for 3 seconds? (y/n): " test
if [ "$test" == "y" ]; then
    echo "   Setting fan to 30%..."
    sudo i2cset -y 1 0x1a 0x00 0x1e
    sleep 3
    echo "   Setting fan to 0%..."
    sudo i2cset -y 1 0x1a 0x00 0x00
    echo "   Did you hear/feel the fan spin up? (y/n)"
    read response
    if [ "$response" == "y" ]; then
        echo "   ✓ Fan hardware is working!"
    else
        echo "   ✗ Fan hardware may not be responding"
    fi
fi

echo ""
echo "=========================================="
echo "  Recommendations"
echo "=========================================="
echo ""

if [ "$FAN_SPEED" == "0" ] && [ "$EXPECTED_SPEED" -gt 0 ]; then
    echo "⚠️  Fan should be running but isn't!"
    echo ""
    echo "Possible causes:"
    echo "  1. temp_check() thread not running"
    echo "  2. Fan speed calculation returning 0"
    echo "  3. Fan control disabled in config"
    echo ""
    echo "Try:"
    echo "  - Enable debug mode: sudo nano /etc/argoneon.conf (set debug = Y)"
    echo "  - Restart service: sudo systemctl restart argononed.service"
    echo "  - Check logs: sudo tail -f /var/log/argoneon.log"
fi
