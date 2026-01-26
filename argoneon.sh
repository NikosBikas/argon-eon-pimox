#!/bin/bash

echo "*************"
echo " Argon Setup  "
echo "*************"

# Helper variables
ARGONDOWNLOADSERVER=https://raw.githubusercontent.com/JeffCurless/argoneon/main/
INSTALLATIONFOLDER=/etc/argon

versioninfoscript=$INSTALLATIONFOLDER/argon-versioninfo.sh

uninstallscript=$INSTALLATIONFOLDER/argon-uninstall.sh
shutdownscript=/lib/systemd/system-shutdown/argon-shutdown.sh
statusscript=$INSTALLATIONFOLDER/argon-status.py
statuscmd=argon-status
configscript=$INSTALLATIONFOLDER/argon-config
unitconfigscript=$INSTALLATIONFOLDER/argon-unitconfig.sh

setupmode="Setup"

if [ -f $configscript ]
then
    setupmode="Update"
    echo "Updating files"
else
    sudo mkdir $INSTALLATIONFOLDER
    sudo chmod 755 $INSTALLATIONFOLDER
fi


argon_check_pkg() {
    if [ "$CHECKPLATFORM" = "Manjaro" ]; then
        RESULT=$(pacman -Q "$1" 2> /dev/null)
        if [ $? == 0 ]; then
            echo "OK"
        else
            echo "NG"
        fi
    else
        RESULT=$(dpkg-query -W -f='${Status}\n' "$1" 2> /dev/null | grep "installed")
        if [ "" == "$RESULT" ]; then
            echo "NG"
        else
            echo "OK"
        fi
    fi
}

CHECKPLATFORM="Others"
pretty_name=$(grep PRETTY_NAME /etc/os-release | awk -F"=" '{print $2}' | sed 's/"//g')
if $(echo ${pretty_name} | grep -q -F Ubuntu); [ $? -eq 0 ]
then
    version=$(echo ${pretty_name} | awk '{print $2}' | awk -F"." '{print $1"."$2}')
    echo ${version}
    if [ "${version}" == "21.04" ]
    then
        echo "Installing on Ubuntu 21.04"
        pkglist=(raspi-gpio python3-rpi.gpio python3-smbus i2c-tools curl smartmontools)
    elif [ "${version}" == "21.10" ]
    then
        echo "Installing on Ubuntu 21.10"
        pkglist=(python3-lgpio python3-rpi.gpio python3-smbus i2c-tools python3-psutil curl smartmontools)
    elif [ "${version}" == "22.04" ]
    then
        echo "Installing on Ubuntu version 22.04"
        pkglist=(python3-lgpio python3-rpi.gpio python3-smbus i2c-tools python3-psutil curl smartmontools)
    elif [ "${version}" == "23.04" ]
    then
	echo "Installing on Ubuntu version 23.04"
	pkglist=(python3-lgpio python3-rpi.gpio python3-smbus i2c-tools python3-psutil curl smartmontools raspi-config)
    elif [ "${version}" == "24.04" ]
    then
        echo "Installing on Ubuntu version 24.04"
	pkglist=(python3-lgpio python3-rpi.gpio python3-smbus i2c-tools python3-psutil curl smartmontools raspi-config)
    else
        echo "Unsupported Ubuntu verison: " ${pretty_name}
        exit
    fi
elif $(echo ${pretty_name} | grep -q -F -e 'Debian' -e 'Raspbian' -e 'Proxmox' /etc/os-release &> /dev/null); [ $? -eq 0 ]
then
    # Check for Proxmox/Pimox (Debian-based but with Proxmox branding)
    if $(echo ${pretty_name} | grep -q -i -F 'Proxmox' /etc/os-release &> /dev/null); [ $? -eq 0 ]
    then
        # Proxmox/Pimox detection - check for bookworm
        if $(echo ${pretty_name} | grep -q -F -e 'bookworm' /etc/os-release &> /dev/null); [ $? -eq 0 ]
        then
            echo "Installing on Proxmox/Pimox (Debian Bookworm based)"
            pkglist=(python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        else
            echo "Installing on Proxmox/Pimox (assuming Debian Bookworm compatibility)"
            pkglist=(python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        fi
        CHECKPLATFORM="Raspbian"
    elif $(echo ${pretty_name} | grep -q -F -e 'bullseye' /etc/os-release &> /dev/null); [ $? -eq 0 ]
    then
        echo "Installing on Debian/RaspberryPI OS Bullseye"
        pkglist=(raspi-gpio python3-rpi.gpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        CHECKPLATFORM="Raspbian"
    elif $(echo ${pretty_name} | grep -q -F -e 'bookworm' /etc/os-release &> /dev/null); [ $? -eq 0 ]
    then
        echo "Installing on Debian/RaspberryPI OS Bookworm"
        pkglist=(raspi-gpio python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        CHECKPLATFORM="Raspbian"
    elif $(echo ${pretty_name} | grep -q -F -e 'trixie' /etc/os-release &> /dev/null); [ $? -eq 0 ]
    then
        echo 'Installing on Debian/RaspberryPI OS Trixie'
        pkglist=(python3-rpi.gpio python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        CHECKPLATFORM="Raspbian"
    else
        # Unknown Debian version - try bookworm packages as fallback
        echo "Unknown Debian version, using Bookworm-compatible packages: " ${pretty_name}
        pkglist=(python3-rpi-lgpio python3-smbus i2c-tools python3-psutil curl smartmontools)
        CHECKPLATFORM="Raspbian"
    fi
elif $(echo ${pretty_name} | grep 'Manjaro' &>/dev/null); [ $? -eq 0 ]
then
        pacman_pkglist=(i2c-tools python-pip base-devel yay smartmontools)
        aur_pkglist="raspi-gpio-git"
        python_pkglist="smbus rpi-gpio psutil"
        CHECKPLATFORM="Manjaro"
fi

if [ "$CHECKPLATFORM" = "Manjaro" ]
then
    for curpkg in ${pacman_pkglist[@]}; do
        sudo pacman -S --needed --noconfirm $curpkg
        RESULT=$(argon_check_pkg "$curpkg")
        if [ "NG" == "$RESULT" ]
        then
            echo "********************************************************************"
            echo "Please also connect device to the internet and restart installation."
            echo "********************************************************************"
            exit 1
        fi
    done
    sudo python3 -m pip install $python_pkglist
    yay -S --noconfirm $aur_pkglist
else
    for curpkg in ${pkglist[@]}; do
        sudo apt-get install -y $curpkg
        RESULT=$(argon_check_pkg "$curpkg")
        if [ "NG" == "$RESULT" ]
        then
            echo "********************************************************************"
            echo "Please also connect device to the internet and restart installation."
            echo "********************************************************************"
            exit
        fi
    done
fi

# Ubuntu Mate for RPi has raspi-config too
command -v raspi-config &> /dev/null
if [ $? -eq 0 ]
then
    # Enable i2c and serial
    sudo raspi-config nonint do_i2c 0
    if [ "$CHECKPLATFORM" = "Manjaro" ]
    then
        sudo raspi-config nonint do_serial 2
    fi
fi

# Fan Setup
basename="argonone"
daemonname=$basename"d"
irconfigscript=$INSTALLATIONFOLDER/${basename}-ir.sh
powerbuttonscript=$INSTALLATIONFOLDER/$daemonname.py
argoneonconfig=$INSTALLATIONFOLDER/argoneon.conf
daemonconfigfile=/etc/$daemonname.conf
daemonfanservice=/lib/systemd/system/$daemonname.service

# Fan Daemon/Service Files
sudo curl -L $ARGONDOWNLOADSERVER/argononed.py -o $powerbuttonscript --silent
sudo chmod 644 $powerbuttonscript
sudo curl -L $ARGONDOWNLOADSERVER/argononed.service -o $daemonfanservice --silent
sudo chmod 644 $daemonfanservice

# IR Files
sudo curl -L $ARGONDOWNLOADSERVER/argonone-ir.sh -o $irconfigscript --silent
sudo chmod 755 $irconfigscript

# Other utility scripts
sudo curl -L $ARGONDOWNLOADSERVER/argon-versioninfo.sh -o $versioninfoscript --silent
sudo chmod 755 $versioninfoscript

sudo curl -L $ARGONDOWNLOADSERVER/argonsysinfo.py -o $INSTALLATIONFOLDER/argonsysinfo.py --silent
sudo chmod 755 $INSTALLATIONFOLDER/argonsysinfo.py
sudo curl -L $ARGONDOWNLOADSERVER/argonconfig.py -o $INSTALLATIONFOLDER/argonconfig.py --silent
sudo chmod 755 $INSTALLATIONFOLDER/argonconfig.py
sudo curl -L $ARGONDOWNLOADSERVER/argonlogging.py -o $INSTALLATIONFOLDER/argonlogging.py --silent
sudo chmod 755 $INSTALLATIONFOLDER/argonlogging.py
sudo curl -L $ARGONDOWNLOADSERVER/version.py -o $INSTALLATIONFOLDER/version.py --silent
sudo chmod 755 $INSTALLATIONFOLDER/version.py

# RTC Setup
basename="argoneon"
daemonname=$basename"d"

rtcconfigfile=/etc/argoneonrtc.conf
rtcconfigscript=$INSTALLATIONFOLDER/${basename}-rtcconfig.sh
daemonrtcservice=/lib/systemd/system/$daemonname.service
rtcdaemonscript=$INSTALLATIONFOLDER/$daemonname.py

oledlibscript=$INSTALLATIONFOLDER/${basename}oled.py
oledconfigfile=/etc/argoneonoled.conf

# Generate default RTC config file if non-existent
if [ ! -f $rtcconfigfile ]; then
    sudo touch $rtcconfigfile
    sudo chmod 666 $rtcconfigfile

    echo '#' >> $rtcconfigfile
    echo '# Argon RTC Configuration' >> $rtcconfigfile
    echo '#' >> $rtcconfigfile
fi

# RTC Config Script
sudo curl -L $ARGONDOWNLOADSERVER/argoneon-rtcconfig.sh -o $rtcconfigscript --silent
sudo chmod 755 $rtcconfigscript

# RTC Daemon/Service Files
sudo curl -L $ARGONDOWNLOADSERVER/argoneond.py -o $rtcdaemonscript --silent
sudo chmod 644 $rtcdaemonscript 
sudo curl -L $ARGONDOWNLOADSERVER/argoneond.service -o $daemonrtcservice --silent
sudo chmod 644 $daemonrtcservice
sudo curl -L $ARGONDOWNLOADSERVER/argoneonoled.py -o $oledlibscript --silent
sudo chmod 755 $oledlibscript

if [ ! -d $INSTALLATIONFOLDER/oled ]
then
    sudo mkdir $INSTALLATIONFOLDER/oled
fi

for binfile in font8x6 font16x12 font32x24 font64x48 font16x8 font24x16 font48x32 bgdefault bgram bgip bgtemp bgcpu bgraid bgstorage bgtime
do
    sudo curl -L $ARGONDOWNLOADSERVER/oled/${binfile}.bin -o $INSTALLATIONFOLDER/oled/${binfile}.bin --silent 
done



# Argon Uninstall Script
sudo  curl -L $ARGONDOWNLOADSERVER/argon-uninstall.sh -o $uninstallscript --silent
sudo chmod 755 $uninstallscript

# Argon Shutdown script
sudo curl -L $ARGONDOWNLOADSERVER/argon-shutdown.sh -o $shutdownscript --silent
sudo chmod 755 $shutdownscript

# Argon Status script
sudo curl -L $ARGONDOWNLOADSERVER/argon-status.py -o $statusscript --silent
sudo chmod 755 $statusscript
if [ -f /usr/bin/$statuscmd ]
then
    sudo rm /usr/bin/$statuscmd
fi
sudo ln -s $statusscript /usr/bin/$statuscmd

# Argon Config Script
if [ -f $configscript ]; then
    sudo rm $configscript
fi
sudo touch $configscript

# To ensure we can write the following lines
sudo chmod 666 $configscript

echo '#!/bin/bash' >> $configscript

echo 'echo "--------------------------"' >> $configscript
echo 'echo "Argon Configuration Tool"' >> $configscript
echo "$versioninfoscript simple" >> $configscript
echo 'echo "--------------------------"' >> $configscript

echo 'get_number () {' >> $configscript
echo '    read curnumber' >> $configscript
echo '    if [ -z "$curnumber" ]' >> $configscript
echo '    then' >> $configscript
echo '        echo "-2"' >> $configscript
echo '        return' >> $configscript
echo '    elif [[ $curnumber =~ ^[+-]?[0-9]+$ ]]' >> $configscript
echo '    then' >> $configscript
echo '        if [ $curnumber -lt 0 ]' >> $configscript
echo '        then' >> $configscript
echo '            echo "-1"' >> $configscript
echo '            return' >> $configscript
echo '        elif [ $curnumber -gt 100 ]' >> $configscript
echo '        then' >> $configscript
echo '            echo "-1"' >> $configscript
echo '            return' >> $configscript
echo '        fi    ' >> $configscript
echo '        echo $curnumber' >> $configscript
echo '        return' >> $configscript
echo '    fi' >> $configscript
echo '    echo "-1"' >> $configscript
echo '    return' >> $configscript
echo '}' >> $configscript
echo '' >> $configscript

echo 'mainloopflag=1' >> $configscript
echo 'while [ $mainloopflag -eq 1 ]' >> $configscript
echo 'do' >> $configscript
echo '    clear' >> $configscript
echo '    echo "╔══════════════════════════════════════════════════════════╗"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "║              ╔═══╗╔═╗ ╔╗╔╗╔╗╔╗╔═══╗╔╗ ╔╗╔═══╗            ║"' >> $configscript
echo '    echo "║              ║╔═╗║║║╚╗║║║║║║║║║╔═╗║║║ ║║║╔═╗║            ║"' >> $configscript
echo '    echo "║              ║╚══╗║╔╗╚╝║║║║║║║║║ ║║║║ ║║║╚═╝║            ║"' >> $configscript
echo '    echo "║              ╚══╗║║║╚╗║║║║║║║║║║ ║║║║ ║║║╔╗╔╝            ║"' >> $configscript
echo '    echo "║              ║╚═╝║║║ ║║║╚╝╚╝║║║╚═╝║║╚═╝║║║║║             ║"' >> $configscript
echo '    echo "║              ╚═══╝╚╝ ╚═╝╚═╝╚═╝╚═══╝╚═══╝╚╝╚╝             ║"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "║                    Configuration Menu                    ║"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "║                 Pimox5 Compatible Version                ║"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "╚══════════════════════════════════════════════════════════╝"' >> $configscript
echo '    echo' >> $configscript
echo '    echo "╔══════════════════════════════════════════════════════════╗"' >> $configscript
echo '    echo "║                    Available Options                     ║"' >> $configscript
echo '    echo "╠══════════════════════════════════════════════════════════╣"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "║  [1]  Configure IR Remote Control                        ║"' >> $configscript
echo '    echo "║  [2]  Configure RTC and/or Schedule                      ║"' >> $configscript
echo '    echo "║  [3]  Configure Fan Curves                               ║"' >> $configscript
echo '    echo "║  [4]  Configure OLED/LCD Display                         ║"' >> $configscript
echo '    echo "║  [5]  View System Status                                 ║"' >> $configscript
echo '    echo "║  [6]  Uninstall                                          ║"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "╠══════════════════════════════════════════════════════════╣"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "║  [0]  Exit                                               ║"' >> $configscript
echo '    echo "║                                                          ║"' >> $configscript
echo '    echo "╚══════════════════════════════════════════════════════════╝"' >> $configscript
echo '    echo' >> $configscript
echo '    echo -n "  Enter your choice [0-6]: "' >> $configscript
echo '    newmode=$( get_number )' >> $configscript


echo '    if [ $newmode -eq 0 ]' >> $configscript
echo '    then' >> $configscript
echo '        clear' >> $configscript
echo '        echo "╔══════════════════════════════════════════════════════════╗"' >> $configscript
echo '        echo "║                                                          ║"' >> $configscript
echo '        echo "║                  Thank you for using                     ║"' >> $configscript
echo '        echo "║               Argon EON Pimox5 Compatible                ║"' >> $configscript
echo '        echo "║                                                          ║"' >> $configscript
echo '        echo "║               Developed by: Nikolaos Bikas               ║"' >> $configscript
echo '        echo "║                                                          ║"' >> $configscript
echo '        echo "╚══════════════════════════════════════════════════════════╝"' >> $configscript
echo '        echo' >> $configscript
echo '        mainloopflag=0' >> $configscript

echo '    elif [ $newmode -eq 1 ]' >> $configscript
echo '    then' >> $configscript
echo "        $irconfigscript" >> $configscript
echo '        mainloopflag=0' >> $configscript

echo '    elif [ $newmode -eq 2 ]' >> $configscript
echo '    then' >> $configscript
echo "        $rtcconfigscript" >> $configscript
echo '        mainloopflag=0' >> $configscript

echo '    elif [ $newmode -eq 3 ]' >> $configscript
echo '    then' >> $configscript
echo '        echo' >> $configscript
echo '        echo "Fan Configuration"' >> $configscript
echo '        echo "================="' >> $configscript
echo '        echo "The fan configuration is stored in /etc/argoneon.conf"' >> $configscript
echo '        echo "You can edit it with: sudo nano /etc/argoneon.conf"' >> $configscript
echo '        echo ""' >> $configscript
echo '        if [ -f /etc/argoneon.conf ]; then' >> $configscript
echo '            echo "Current configuration:"' >> $configscript
echo '            echo ""' >> $configscript
echo '            if grep -q "^\[CPUFan\]" /etc/argoneon.conf; then' >> $configscript
echo '                echo "CPU Fan Curve:"' >> $configscript
echo '                # Use awk to get lines between [CPUFan] and next [ section, remove duplicates' >> $configscript
echo '                awk "/^\[CPUFan\]/,/^\[/{if(/^\[/ && !/^\[CPUFan\]/) exit; if(/=/ && !/^\[/) print}" /etc/argoneon.conf | sort -u | while read line; do' >> $configscript
echo '                    TEMP=$(echo $line | cut -d"=" -f1 | xargs)' >> $configscript
echo '                    SPEED=$(echo $line | cut -d"=" -f2 | xargs)' >> $configscript
echo '                    if [ -n "$TEMP" ] && [ -n "$SPEED" ]; then' >> $configscript
echo '                        echo "  ${TEMP}°C = ${SPEED}%"' >> $configscript
echo '                    fi' >> $configscript
echo '                done' >> $configscript
echo '            fi' >> $configscript
echo '            echo ""' >> $configscript
echo '            if grep -q "^\[HDDFan\]" /etc/argoneon.conf; then' >> $configscript
echo '                echo "HDD Fan Curve:"' >> $configscript
echo '                # Use awk to get lines between [HDDFan] and next [ section, remove duplicates' >> $configscript
echo '                awk "/^\[HDDFan\]/,/^\[/{if(/^\[/ && !/^\[HDDFan\]/) exit; if(/=/ && !/^\[/) print}" /etc/argoneon.conf | sort -u | while read line; do' >> $configscript
echo '                    TEMP=$(echo $line | cut -d"=" -f1 | xargs)' >> $configscript
echo '                    SPEED=$(echo $line | cut -d"=" -f2 | xargs)' >> $configscript
echo '                    if [ -n "$TEMP" ] && [ -n "$SPEED" ]; then' >> $configscript
echo '                        echo "  ${TEMP}°C = ${SPEED}%"' >> $configscript
echo '                    fi' >> $configscript
echo '                done' >> $configscript
echo '            fi' >> $configscript
echo '            echo ""' >> $configscript
echo '            read -p "Edit configuration now? (y/n): " editnow' >> $configscript
echo '            if [ "$editnow" = "y" ] || [ "$editnow" = "Y" ]; then' >> $configscript
echo '                sudo nano /etc/argoneon.conf' >> $configscript
echo '                echo ""' >> $configscript
echo '                read -p "Restart argononed service now to apply changes? (y/n): " restartnow' >> $configscript
echo '                if [ "$restartnow" = "y" ] || [ "$restartnow" = "Y" ]; then' >> $configscript
echo '                    echo "Restarting service..."' >> $configscript
echo '                    sudo systemctl restart argononed.service' >> $configscript
echo '                    echo "Service restarted."' >> $configscript
echo '                else' >> $configscript
echo '                    echo "Configuration updated. Restart service manually:"' >> $configscript
echo '                    echo "  sudo systemctl restart argononed.service"' >> $configscript
echo '                fi' >> $configscript
echo '            fi' >> $configscript
echo '        else' >> $configscript
echo '            echo "Configuration file not found. It will be created on service start."' >> $configscript
echo '        fi' >> $configscript
echo '        echo ""' >> $configscript
echo '        read -p "Press Enter to return to menu..."' >> $configscript

echo '    elif [ $newmode -eq 4 ]' >> $configscript
echo '    then' >> $configscript
echo '        echo' >> $configscript
echo '        echo "OLED/LCD Display Configuration"' >> $configscript
echo '        echo "=============================="' >> $configscript
echo '        echo "The OLED configuration is stored in /etc/argoneon.conf"' >> $configscript
echo '        echo "You can edit it with: sudo nano /etc/argoneon.conf"' >> $configscript
echo '        echo ""' >> $configscript
echo '        if [ -f /etc/argoneon.conf ]; then' >> $configscript
echo '            echo "Current OLED configuration:"' >> $configscript
echo '            echo ""' >> $configscript
echo '            if grep -q "^\[OLED\]" /etc/argoneon.conf; then' >> $configscript
echo '                enabled=$(grep "^enabled=" /etc/argoneon.conf | grep "\[OLED\]" -A 10 | grep "^enabled=" | cut -d"=" -f2 | xargs)' >> $configscript
echo '                screenduration=$(grep "^screenduration=" /etc/argoneon.conf | grep "\[OLED\]" -A 10 | grep "^screenduration=" | cut -d"=" -f2 | xargs)' >> $configscript
echo '                screensaver=$(grep "^screensaver=" /etc/argoneon.conf | grep "\[OLED\]" -A 10 | grep "^screensaver=" | cut -d"=" -f2 | xargs)' >> $configscript
echo '                screenlist=$(grep "^screenlist=" /etc/argoneon.conf | grep "\[OLED\]" -A 10 | grep "^screenlist=" | cut -d"=" -f2 | xargs)' >> $configscript
echo '                echo "  Enabled: ${enabled:-Y}"' >> $configscript
echo '                echo "  Screen Duration: ${screenduration:-40} seconds"' >> $configscript
echo '                echo "  Screensaver: ${screensaver:-30} seconds"' >> $configscript
echo '                echo "  Screen List: ${screenlist:-clock cpu storage bandwidth raid ram temp ip}"' >> $configscript
echo '                echo ""' >> $configscript
echo '                echo "Available screens: clock, cpu, storage, bandwidth, raid, ram, temp, ip"' >> $configscript
echo '            else' >> $configscript
echo '                echo "  [OLED] section not found. Defaults will be used."' >> $configscript
echo '            fi' >> $configscript
echo '            echo ""' >> $configscript
echo '            read -p "Edit OLED configuration now? (y/n): " editnow' >> $configscript
echo '            if [ "$editnow" = "y" ] || [ "$editnow" = "Y" ]; then' >> $configscript
echo '                sudo nano /etc/argoneon.conf' >> $configscript
echo '                echo ""' >> $configscript
echo '                read -p "Restart argononed service now to apply changes? (y/n): " restartnow' >> $configscript
echo '                if [ "$restartnow" = "y" ] || [ "$restartnow" = "Y" ]; then' >> $configscript
echo '                    echo "Restarting service..."' >> $configscript
echo '                    sudo systemctl restart argononed.service' >> $configscript
echo '                    echo "Service restarted."' >> $configscript
echo '                else' >> $configscript
echo '                    echo "Configuration updated. Restart service manually:"' >> $configscript
echo '                    echo "  sudo systemctl restart argononed.service"' >> $configscript
echo '                fi' >> $configscript
echo '            fi' >> $configscript
echo '        else' >> $configscript
echo '            echo "Configuration file not found. It will be created on service start."' >> $configscript
echo '        fi' >> $configscript
echo '        echo ""' >> $configscript
echo '        read -p "Press Enter to return to menu..."' >> $configscript

echo '    elif [ $newmode -eq 5 ]' >> $configscript
echo '    then' >> $configscript
echo '        echo' >> $configscript
echo '        echo "System Status"' >> $configscript
echo '        echo "============="' >> $configscript
echo "        $statuscmd --all" >> $configscript
echo '        echo ""' >> $configscript
echo '        read -p "Press Enter to return to menu..."' >> $configscript

echo '    elif [ $newmode -eq 6 ]' >> $configscript
echo '    then' >> $configscript
echo "        $uninstallscript" >> $configscript
echo '        mainloopflag=0' >> $configscript
echo '    fi' >> $configscript
echo 'done' >> $configscript

sudo chmod 755 $configscript

# Desktop Icon
currentuser=$(whoami)
shortcutfile="/home/${currentuser}/Desktop/argonone-config.desktop"
if [ "$CHECKPLATFORM" = "Raspbian" ] && [ -d "/home/${currentuser}/Desktop" ]
then
    terminalcmd="lxterminal --working-directory=/home/pi/ -t"
    if  [ -f "/home/pi/.twisteros.twid" ]
    then
        terminalcmd="xfce4-terminal --default-working-directory=/home/pi/ -T"
    fi
    imagefile=argoneon.png
    sudo curl -L $ARGONDOWNLOADSERVER/$imagefile -o /usr/share/pixmaps/$imagefile --silent
    if [ -f $shortcutfile ]; then
        sudo rm $shortcutfile
    fi

    # Create Shortcuts
    echo "[Desktop Entry]" > $shortcutfile
    echo "Name=Argon Configuration" >> $shortcutfile
    echo "Comment=Argon Configuration" >> $shortcutfile
    echo "Icon=/usr/share/pixmaps/$imagefile" >> $shortcutfile
    echo 'Exec='$terminalcmd' "Argon Configuration" -e '$configscript >> $shortcutfile
    echo "Type=Application" >> $shortcutfile
    echo "Encoding=UTF-8" >> $shortcutfile
    echo "Terminal=false" >> $shortcutfile
    echo "Categories=None;" >> $shortcutfile
    chmod 755 $shortcutfile
fi

configcmd="$(basename -- $configscript)"

if [ "$setupmode" = "Setup" ]
then
    if [ -f "/usr/bin/$configcmd" ]
    then
        sudo rm /usr/bin/$configcmd
    fi
    sudo ln -s $configscript /usr/bin/$configcmd

    sudo ln -s $configscript /usr/bin/argonone-config
    sudo ln -s $uninstallscript /usr/bin/argonone-uninstall
    sudo ln -s $irconfigscript /usr/bin/argonone-ir


    # Enable and Start Service(s)
    sudo systemctl daemon-reload
    sudo systemctl enable argononed.service
    sudo systemctl start argononed.service
    sudo systemctl enable argoneond.service
    sudo systemctl start argoneond.service
else
    sudo systemctl daemon-reload
    sudo systemctl restart argononed.service
    sudo systemctl restart argoneond.service
fi

echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║                                                          ║"
echo "║              ╔═══╗╔═╗ ╔╗╔╗╔╗╔╗╔═══╗╔╗ ╔╗╔═══╗            ║"
echo "║              ║╔═╗║║║╚╗║║║║║║║║║╔═╗║║║ ║║║╔═╗║            ║"
echo "║              ║╚══╗║╔╗╚╝║║║║║║║║║ ║║║║ ║║║╚═╝║            ║"
echo "║              ╚══╗║║║╚╗║║║║║║║║║║ ║║║║ ║║║╔╗╔╝            ║"
echo "║              ║╚═╝║║║ ║║║╚╝╚╝║║║╚═╝║║╚═╝║║║║║             ║"
echo "║              ╚═══╝╚╝ ╚═╝╚═╝╚═╝╚═══╝╚═══╝╚╝╚╝             ║"
echo "║                                                          ║"
echo "║                 $setupmode Completed                      ║"
echo "║                                                          ║"
echo "║                 Pimox5 Compatible Version                ║"
echo "║                                                          ║"
if [ -f $INSTALLATIONFOLDER/version.py ]; then
    VERSION=$(grep "ARGON_VERSION" $INSTALLATIONFOLDER/version.py | cut -d'"' -f2)
    echo "║                    Version: $VERSION                        ║"
else
    echo "║                    Version: 2024.10.09                      ║"
fi
echo "║                                                          ║"
echo "║               Developed by: Nikolaos Bikas               ║"
echo "║                                                          ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║                    Next Steps                            ║"
echo "╠══════════════════════════════════════════════════════════╣"
echo "║                                                          ║"
echo "║  • Use '$configcmd' to configure your device              ║"
echo "║                                                          ║"
echo "║  • Make sure I2C bus is enabled:                        ║"
echo "║    sudo raspi-config                                    ║"
echo "║    → Interface Options → I2C → Enable                   ║"
echo "║                                                          ║"
echo "║  • Check service status:                                ║"
echo "║    sudo systemctl status argononed.service             ║"
echo "║                                                          ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""
