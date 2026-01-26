#!/bin/bash
# Continuous monitoring of fan control

echo "Monitoring fan control (CPU temp, HDD temp, fan speed)"
echo "Press Ctrl+C to stop"
echo ""

while true; do
    clear
    echo "=========================================="
    echo "  Fan Control Monitor"
    echo "  $(date '+%Y-%m-%d %H:%M:%S')"
    echo "=========================================="
    echo ""
    
    # CPU Temperature
    if [ -f /sys/class/thermal/thermal_zone0/temp ]; then
        CPU_TEMP_RAW=$(cat /sys/class/thermal/thermal_zone0/temp)
        CPU_TEMP_C=$(echo "scale=1; $CPU_TEMP_RAW/1000" | bc)
        echo "CPU Temperature: ${CPU_TEMP_C}°C"
    else
        echo "CPU Temperature: Unable to read"
    fi
    
    # HDD Temperatures
    echo ""
    echo "HDD Temperatures:"
    HDD_FOUND=0
    for dev in /dev/sd[a-z]; do
        if [ -b "$dev" ]; then
            DEV_NAME=$(basename $dev)
            HDD_TEMP=$(sudo smartctl -d sat -n standby,0 -A $dev 2>/dev/null | grep -i "Temperature_Celsius" | awk '{print $10}')
            if [ -n "$HDD_TEMP" ]; then
                echo "  ${DEV_NAME}: ${HDD_TEMP}°C"
                HDD_FOUND=1
            fi
        fi
    done
    if [ $HDD_FOUND -eq 0 ]; then
        echo "  No HDD temperatures available"
    fi
    
    # Current Fan Speed
    echo ""
    if [ -f /tmp/fanspeed.txt ]; then
        FAN_SPEED=$(cat /tmp/fanspeed.txt)
        echo "Current Fan Speed: ${FAN_SPEED}%"
        
        # Visual bar
        BAR_LENGTH=$((FAN_SPEED / 2))
        BAR=""
        for i in $(seq 1 $BAR_LENGTH); do
            BAR="${BAR}█"
        done
        for i in $(seq $((BAR_LENGTH + 1)) 50); do
            BAR="${BAR}░"
        done
        echo "  [${BAR}]"
    else
        echo "Current Fan Speed: Not set"
    fi
    
    # Expected fan speed based on config
    echo ""
    echo "Expected Fan Speed (from config):"
    if [ -f /etc/argoneon.conf ]; then
        # This is a simplified check - actual calculation is done in Python
        echo "  (Check logs for actual calculation)"
    fi
    
    # Recent log entries
    echo ""
    echo "Recent Fan Control Activity:"
    tail -3 /var/log/argoneon.log 2>/dev/null | grep -i -E "fan|temp|speed" | tail -3 || echo "  No recent activity"
    
    echo ""
    echo "Press Ctrl+C to stop monitoring"
    sleep 5
done
