#!/bin/bash
# Complete cleanup script for Argon EON
# This removes ALL Argon-related files and services

echo "=========================================="
echo "  Argon EON Complete Cleanup"
echo "=========================================="
echo ""
echo "This will remove:"
echo "  - All Argon services"
echo "  - All Argon scripts and configs"
echo "  - All systemd service files"
echo "  - All symlinks"
echo ""
echo -n "Type 'YES' to continue: "
read confirm

if [ "$confirm" != "YES" ]; then
    echo "Cancelled."
    exit 1
fi

if [ "$EUID" -ne 0 ]; then
    echo "Please run as root / use sudo"
    exit 1
fi

echo ""
echo "Stopping services..."

# Stop and disable services
systemctl stop argononed.service 2>/dev/null
systemctl stop argoneond.service 2>/dev/null
systemctl disable argononed.service 2>/dev/null
systemctl disable argoneond.service 2>/dev/null

# Turn off fan immediately (if MCU is available)
if [ -f /etc/argon/argononed.py ]; then
    echo "Attempting to turn off fan..."
    /usr/bin/python3 /etc/argon/argononed.py FANOFF 2>/dev/null || true
fi

# Try direct i2cset (will fail silently if MCU not present)
echo "Checking if fan MCU is available..."
if i2cdetect -y 1 | grep -q "1a"; then
    echo "Fan MCU detected, turning off..."
    i2cset -y 1 0x1a 0x00 0x00 2>/dev/null && echo "Fan turned off" || echo "Failed to turn off fan"
else
    echo "Fan MCU (0x1a) not detected - may already be off or hardware issue"
fi

echo "Removing services..."

# Remove systemd service files
rm -f /lib/systemd/system/argononed.service
rm -f /lib/systemd/system/argoneond.service
rm -f /lib/systemd/system-shutdown/argon-shutdown.sh

echo "Removing scripts and configs..."

# Remove installation directory
rm -rf /etc/argon

# Remove config files
rm -f /etc/argoneon.conf
rm -f /etc/argoneonrtc.conf
rm -f /etc/argononed.conf

# Remove symlinks
rm -f /usr/bin/argon-config
rm -f /usr/bin/argonone-config
rm -f /usr/bin/argonone-uninstall
rm -f /usr/bin/argonone-ir
rm -f /usr/bin/argon-status

# Remove desktop files
find /home/ -name argonone-config.desktop -type f -delete 2>/dev/null

# Remove pixmaps
rm -f /usr/share/pixmaps/ar1config.png
rm -f /usr/share/pixmaps/argoneon.png

# Reload systemd
systemctl daemon-reload

echo ""
echo "=========================================="
echo "  Cleanup Complete!"
echo "=========================================="
echo ""
echo "All Argon files and services have been removed."
echo ""
echo "To verify fan is off, run:"
echo "  sudo i2cset -y 1 0x1a 0x00 0x00"
echo ""
echo "To reinstall, follow the installation guide."
