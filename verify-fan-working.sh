#!/bin/bash
# Verify that automatic fan control is working

echo "=========================================="
echo "  Verify Automatic Fan Control"
echo "=========================================="
echo ""

echo "1. Update code (if needed):"
echo "   cd ~/Downloads/argon-eon-pimox"
echo "   git pull"
echo "   sudo cp argononed.py /etc/argon/"
echo "   sudo systemctl restart argononed.service"
echo ""

read -p "Have you updated the code? (y/n): " updated
if [ "$updated" != "y" ]; then
    echo "Please update the code first, then run this script again."
    exit 1
fi

echo ""
echo "2. Current Status:"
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
echo "3. Monitoring fan control for 2 minutes..."
echo "   Watch for fan speed changes based on temperature"
echo "   (Fan should adjust every 60 seconds)"
echo ""

INITIAL_SPEED=$FAN_SPEED
for i in {1..24}; do
    CURRENT_SPEED=$(cat /tmp/fanspeed.txt 2>/dev/null || echo "0")
    CPU_TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
    CPU_TEMP_C=$(echo "scale=1; $CPU_TEMP/1000" | bc)
    
    if [ "$CURRENT_SPEED" != "$INITIAL_SPEED" ]; then
        echo "   ✓ Fan speed changed: ${INITIAL_SPEED}% → ${CURRENT_SPEED}% (CPU: ${CPU_TEMP_C}°C)"
        INITIAL_SPEED=$CURRENT_SPEED
    fi
    
    if [ $((i % 12)) -eq 0 ]; then
        echo "   Check $((i/12))/2: CPU ${CPU_TEMP_C}°C, Fan ${CURRENT_SPEED}%"
    fi
    
    sleep 5
done

echo ""
echo "4. Check recent logs:"
echo "   Recent fan control activity:"
sudo tail -10 /var/log/argoneon.log | grep -i "fan speed" || echo "   No fan speed logs found (enable debug mode?)"

echo ""
echo "=========================================="
echo "  Summary"
echo "=========================================="
echo ""
echo "If fan speed changed during monitoring:"
echo "  ✓ Automatic fan control is working!"
echo ""
echo "If fan stayed at 0%:"
echo "  - Check temperatures are above fan curve thresholds"
echo "  - Enable debug mode: sudo nano /etc/argoneon.conf (set debug = Y)"
echo "  - Check logs: sudo tail -f /var/log/argoneon.log"
echo ""
echo "To generate CPU load and test fan response:"
echo "  sudo apt-get install stress-ng"
echo "  stress-ng --cpu 4 --timeout 60s"
echo "  # Watch fan speed increase as CPU temp rises"
