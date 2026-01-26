#!/bin/bash
echo "----------------------"
echo " Argon Uninstall Tool"
echo "----------------------"
echo -n "Press Y to continue:"
read -n 1 confirm
echo
if [ "$confirm" = "y" ]
then
    confirm="Y"
fi

if [ "$confirm" != "Y" ]
then
    echo "Cancelled"
    exit
elif [ "$EUID" -ne 0 ]; then
  echo "Please run as root / use sudo"
  exit
fi

find /home/ -name argonone-config.desktop -type f -delete

rm /usr/share/pixmaps/ar1config.png 2> /dev/null
rm /usr/share/pixmaps/argoneon.png 2> /dev/null

INSTALLATIONFOLDER=/etc/argon

argononefanscript=$INSTALLATIONFOLDER/argononed.py

if [ -f $argononefanscript ]; then
    systemctl stop argononed.service
    systemctl disable argononed.service

    # Turn off the fan
    /usr/bin/python3 $argononefanscript FANOFF
    # Remove files
    [ -f /lib/systemd/system/argononed.service ] && rm /lib/systemd/system/argononed.service
fi

# Remove RTC if any
argoneonrtcscript=$INSTALLATIONFOLDER/argoneond.py
if [ -f "$argoneonrtcscript" ]
then
    # Disable Services
    systemctl stop argoneond.service 2>/dev/null
    systemctl disable argoneond.service 2>/dev/null

    # Shutdown realtime clock (ignore errors if script fails)
    /usr/bin/python3 $argoneonrtcscript CLEAN 2>/dev/null || true
    /usr/bin/python3 $argoneonrtcscript SHUTDOWN 2>/dev/null || true

    # Remove files
    [ -f /lib/systemd/system/argoneond.service ] && rm /lib/systemd/system/argoneond.service
fi

# Remove symlinks (check if they exist first to avoid errors)
[ -L /usr/bin/argon-config ] && rm /usr/bin/argon-config
[ -L /usr/bin/argon-config ] || [ -f /usr/bin/argon-config ] && rm /usr/bin/argon-config

if [ -L "/usr/bin/argonone-config" ] || [ -f "/usr/bin/argonone-config" ]
then
    rm -f /usr/bin/argonone-config
    rm -f /usr/bin/argonone-uninstall      
    rm -f /usr/bin/argonone-ir
fi

if [ -L "/usr/bin/argon-status" ] || [ -f "/usr/bin/argon-status" ]
then
    rm -f /usr/bin/argon-status
fi

[ -f /lib/systemd/system-shutdown/argon-shutdown.sh ] && rm /lib/systemd/system-shutdown/argon-shutdown.sh

[ -d $INSTALLATIONFOLDER ] && rm -R -f $INSTALLATIONFOLDER

echo "Removed Argon Services."
echo "Cleanup will complete after restarting the device."