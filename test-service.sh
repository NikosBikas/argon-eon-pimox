#!/bin/bash
# Quick test script to verify service is working

echo "=== Service Status ==="
sudo systemctl status argononed.service --no-pager | head -15

echo ""
echo "=== Recent Log File Entries ==="
sudo tail -10 /var/log/argoneon.log 2>/dev/null || echo "No log file"

echo ""
echo "=== Recent Journal Entries (last 10) ==="
sudo journalctl -u argononed.service -n 10 --no-pager

echo ""
echo "=== Process Check ==="
ps aux | grep "[a]rgononed" || echo "No process found"

echo ""
echo "=== Check if Updated Code is Running ==="
if sudo grep -q "All service threads started" /etc/argon/argononed.py; then
    echo "✓ Updated code is installed"
    echo "Checking if it's actually running..."
    # Check process start time vs file modification time
    PROC_START=$(ps -o lstart= -p $(pgrep -f "argononed.py SERVICE" | head -1) 2>/dev/null)
    FILE_MOD=$(stat -c %y /etc/argon/argononed.py | cut -d'.' -f1)
    echo "Process started: $PROC_START"
    echo "File modified: $FILE_MOD"
else
    echo "✗ Old code detected - needs update"
fi

echo ""
echo "=== Live Logs (will show new entries, press Ctrl+C to exit) ==="
echo "Waiting for new log entries..."
timeout 5 sudo journalctl -u argononed.service -f --since "now" 2>/dev/null || echo "No new entries in last 5 seconds"
