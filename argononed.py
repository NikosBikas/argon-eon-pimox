#!/usr/bin/python3

#
# This script set fan speed and monitor power button events.
#
# Fan Speed is set by sending 0 to 100 to the MCU (Micro Controller Unit)
# The values will be interpreted as the percentage of fan speed, 100% being maximum
#
# Power button events are sent as a pulse signal to BCM Pin 4 (BOARD P7)
# A pulse width of 20-30ms indicates reboot request (double-tap)
# A pulse width of 40-50ms indicates shutdown request (hold and release after 3 secs)
#
# Additional comments are found in each function below
#
# Standard Deployment/Triggers:
#  * Raspbian, OSMC: Runs as service via /lib/systemd/system/argononed.service
#  * lakka, libreelec: Runs as service via /storage/.config/system.d/argononed.service
#  * recalbox: Runs as service via /etc/init.d/
#

# For Libreelec/Lakka, note that we need to add system paths
# import sys
# sys.path.append('/storage/.kodi/addons/virtual.rpi-tools/lib')
import RPi.GPIO as GPIO


from pathlib import Path
import sys
import os
import time
import subprocess

from threading import Thread
from queue import Queue

sys.path.append("/etc/argon/")
from argonsysinfo import *
from argonlogging import *
import argonconfig
from argonconfig import *
from version import *

# Explicitly import new functions to ensure they're available
# Use module.attribute access as fallback if direct import fails
try:
    getMinFanSpeed = argonconfig.getMinFanSpeed
    getFanMethod = argonconfig.getFanMethod
    getFailsafeTemp = argonconfig.getFailsafeTemp
    getI2CBus = argonconfig.getI2CBus
except AttributeError:
    # If functions don't exist, define fallback functions
    def getMinFanSpeed():
        return 0
    def getFanMethod():
        return 'auto'
    def getFailsafeTemp():
        return 0.0
    def getI2CBus():
        return 1

# Initialize I2C Bus
import smbus
import glob

# PIMOX5 COMPATIBILITY: GPIO.RPI_REVISION is deprecated and doesn't work on newer kernels
# Use config-based or auto-detection instead
def init_i2c_bus():
    """Initialize I2C bus with proper error handling."""
    # First try to get from config (but handle import errors gracefully)
    try:
        i2c_bus_num = getI2CBus()
        bus = smbus.SMBus(i2c_bus_num)
        return bus, i2c_bus_num
    except (IOError, OSError) as e:
        # I2C bus access failed, try auto-detection
        try:
            # Auto-detect I2C bus
            i2c_devices = glob.glob('/dev/i2c-*')
            if i2c_devices:
                bus_numbers = []
                for device in i2c_devices:
                    try:
                        bus_num = int(device.split('-')[1])
                        bus_numbers.append(bus_num)
                    except (ValueError, IndexError):
                        continue
                if bus_numbers:
                    # Prefer bus 1 (Pi 4), otherwise use highest available
                    if 1 in bus_numbers:
                        i2c_bus_num = 1
                    else:
                        i2c_bus_num = max(bus_numbers)
                    bus = smbus.SMBus(i2c_bus_num)
                    return bus, i2c_bus_num
        except Exception:
            pass
        
        # Fallback: try bus 1, then bus 0
        try:
            bus = smbus.SMBus(1)
            return bus, 1
        except (IOError, OSError):
            try:
                bus = smbus.SMBus(0)
                return bus, 0
            except (IOError, OSError) as e:
                # Last resort - print warning (logging may not be initialized yet)
                print(f"Warning: Failed to initialize I2C SMBus: {str(e)}. Fan control will use i2cset.")
                # Return None - will be handled by individual functions
                return None, 1
    except Exception as e:
        # Config loading failed (e.g., file doesn't exist yet) - use auto-detection
        try:
            i2c_devices = glob.glob('/dev/i2c-*')
            if i2c_devices:
                bus_numbers = []
                for device in i2c_devices:
                    try:
                        bus_num = int(device.split('-')[1])
                        bus_numbers.append(bus_num)
                    except (ValueError, IndexError):
                        continue
                if bus_numbers:
                    if 1 in bus_numbers:
                        i2c_bus_num = 1
                    else:
                        i2c_bus_num = max(bus_numbers)
                    bus = smbus.SMBus(i2c_bus_num)
                    return bus, i2c_bus_num
        except Exception:
            pass
        
        # Final fallback
        try:
            bus = smbus.SMBus(1)
            return bus, 1
        except (IOError, OSError):
            try:
                bus = smbus.SMBus(0)
                return bus, 0
            except (IOError, OSError):
                return None, 1

# Initialize I2C bus (with error handling to prevent import failures)
try:
    bus, i2c_bus_num = init_i2c_bus()
except Exception as e:
    # If initialization completely fails, set defaults
    bus = None
    i2c_bus_num = 1

CONFIG_FILE='/etc/argoneon.conf'
OLED_ENABLED=False

#
# Enable logging
#
if os.path.exists("/etc/argon/argoneonoled.py"):
    import datetime
    from argoneonoled import *
    OLED_ENABLED=True

#
# Enable debug logging if requested
#
enableLogging( loadDebugMode() )

ADDR_FAN=0x1a
PIN_SHUTDOWN=4

GPIO.setwarnings(False)
GPIO.setmode(GPIO.BCM)
GPIO.setup(PIN_SHUTDOWN, GPIO.IN,  pull_up_down=GPIO.PUD_DOWN)

def map_fan_speed_to_mcu_value(speed_percent):
    """
    Map fan speed percentage (0-100) to MCU value.
    
    Based on user testing:
    - 0 = off
    - 1 = very low speed
    - 2 = much higher than 1 (HUGE difference between 1 and 2)
    - 3-100 = scales more normally after the 1->2 jump
    - 100+ = max speed (capped)
    
    The MCU appears to use a 0-100 range, but there's a significant jump
    between values 1 and 2. This function can be adjusted based on testing.
    
    Args:
        speed_percent: Integer 0-100 (fan speed percentage)
    Returns:
        Integer value to send to MCU (0-100)
    """
    # Get mapping type from config (default: linear)
    try:
        mapping_type = argonconfig.loadFanControlConfig().get('fan_speed_mapping', 'linear').lower()
    except:
        mapping_type = 'linear'
    
    if mapping_type == 'nonlinear':
        # Non-linear mapping: accounts for huge jump between 1 and 2
        if speed_percent == 0:
            return 0
        elif speed_percent == 1:
            return 1  # Very low speed
        elif speed_percent == 2:
            # This is where the huge jump happens - keep as 2
            return 2
        elif speed_percent <= 5:
            # Low speeds after the jump: use direct mapping
            return int(speed_percent)
        else:
            # Higher speeds: use linear mapping
            return int(speed_percent)
    else:
        # Linear mapping (default): direct 1:1 mapping
        # Note: This means 1% = MCU value 1, 2% = MCU value 2, etc.
        # The huge difference between 1 and 2 is a hardware characteristic
        return int(speed_percent)

def set_fan_speed_raw(speed):
    """
    Set fan speed using raw i2cset command (Pimox/Proxmox compatible).
    This bypasses Python SMBus which doesn't work on Pimox kernels.
    
    PATCHED FOR PIMOX COMPATIBILITY:
    - Original code used bus.write_byte(ADDR_FAN, speed) which fails silently on Pimox
    - This function uses subprocess to call i2cset directly, which works reliably
    - OLED display continues to use SMBus (write_byte_data/write_i2c_block_data) 
      which works fine on Pimox - only fan control needed this workaround
    
    Args:
        speed: Integer 0-100 (fan speed percentage) or 0xFF for shutdown signal
    Returns:
        True if successful, False otherwise
    """
    i2c_bus = getI2CBus()
    
    # First, verify the device exists on the bus
    try:
        scan_result = subprocess.run(
            ['i2cdetect', '-y', str(i2c_bus)],
            capture_output=True,
            timeout=2,
            text=True
        )
        if scan_result.returncode == 0 and '1a' not in scan_result.stdout:
            logError(f"Fan MCU (0x1a) not detected on I2C bus {i2c_bus}. Device may be unpowered or disconnected.")
            # Try bus 0 as fallback
            if i2c_bus == 1:
                logError("Trying I2C bus 0 as fallback...")
                i2c_bus = 0
                scan_result = subprocess.run(
                    ['i2cdetect', '-y', '0'],
                    capture_output=True,
                    timeout=2,
                    text=True
                )
                if scan_result.returncode == 0 and '1a' not in scan_result.stdout:
                    logError("Fan MCU (0x1a) not detected on bus 0 either. Hardware issue likely.")
                    return False
    except Exception as e:
        logDebug(f"Could not scan I2C bus: {str(e)}")
        # Continue anyway - device might appear after write
    
    try:
        # CRITICAL SAFETY CHECK: 255 (0xFF) is a shutdown command that can crash the system!
        # Never send values > 100 or exactly 255 during normal operation
        # Only the shutdown handler should send 0xFF
        if speed == 255:
            # This is intentional shutdown signal - allow it but log it
            logInfo("Sending shutdown signal (0xFF) to fan MCU")
        elif speed > 100:
            logError(f"CRITICAL: Attempted to set fan speed to {speed}% (max is 100). Clamping to 100.")
            speed = 100
        
        # Use i2cset -y <bus> <addr> <value> (direct write, no register)
        # The original SMBus code uses write_byte() which is a direct write, not register-based
        # -y: disable interactive mode
        # <bus>: I2C bus number (from config)
        # 0x1a: Fan MCU address (use hex format)
        # speed: Value (0-100 for speed percentage, NEVER 255/0xFF)
        # Format: i2cset -y <bus> <addr> <value> (byte mode is default)
        # Note: -b flag goes BEFORE the bus number, or we can omit it (byte is default)
        # Map speed percentage to MCU value (may need adjustment based on testing)
        mcu_value = map_fan_speed_to_mcu_value(speed)
        logDebug(f"Mapping fan speed {speed}% to MCU value {mcu_value}")
        result = subprocess.run(
            ['i2cset', '-y', str(i2c_bus), '0x1a', str(mcu_value)],
            capture_output=True,
            timeout=2
        )
        if result.returncode == 0:
            return True
        else:
            error_msg = result.stderr.decode() if result.stderr else "Unknown error"
            logError(f"i2cset failed with return code {result.returncode}: {error_msg}")
            # If write failed, try to detect if device exists
            if "Write failed" in error_msg or "No such device" in error_msg:
                logError("Fan MCU may be unpowered. Try power cycling the Argon EON case.")
            return False
    except subprocess.TimeoutExpired:
        logError("i2cset command timed out")
        return False
    except Exception as e:
        logError(f"Error setting fan speed via i2cset: {str(e)}")
        return False

def set_fan_speed_smbus(speed):
    """
    Set fan speed using SMBus (original method, works on Raspberry Pi OS).
    Falls back to i2cset if SMBus fails.
    
    Args:
        speed: Integer 0-100 (fan speed percentage) or 0xFF for shutdown signal
    Returns:
        True if successful, False otherwise
    """
    global bus
    if bus is None:
        # SMBus not initialized, use i2cset instead
        return set_fan_speed_raw(speed)
    try:
        bus.write_byte(ADDR_FAN, speed)
        return True
    except IOError as e:
        logDebug(f"SMBus write failed: {str(e)}, falling back to i2cset")
        return set_fan_speed_raw(speed)
    except Exception as e:
        logError(f"Error setting fan speed via SMBus: {str(e)}")
        return False

# This function is the thread that monitors activity in our shutdown pin
# The pulse width is measured, and the corresponding shell command will be issued

def shutdown_check(writeq):
    while True:
        pulsetime = 1
        GPIO.wait_for_edge(PIN_SHUTDOWN, GPIO.RISING)
        time.sleep(0.01)
        while GPIO.input(PIN_SHUTDOWN) == GPIO.HIGH:
            time.sleep(0.01)
            pulsetime += 1
        if pulsetime >=2 and pulsetime <=3:
            # Testing
            #writeq.put("OLEDSWITCH")
            writeq.put("OLEDSTOP")
            os.system("reboot")
        elif pulsetime >=4 and pulsetime <=5:
            writeq.put("OLEDSTOP")
            os.system("shutdown now -h")
        elif pulsetime >=6 and pulsetime <=7:
            writeq.put("OLEDSWITCH")

#
#
#
def get_fanspeed(tempval, configlist):
    """
    This function converts the corresponding fanspeed for the given temperature the
    configutation data is a list of strings in the form "<temperature>:<speed>"
    """
    retval = 0
    if len(configlist) > 0:
        for k in configlist.keys():
            if tempval >= float(k):
                retval=int(configlist[k])
                logDebug( "Temperature (" + str(tempval) + ") >= " + str(k) + " suggesting fanspeed of " + str(retval) )
    logDebug( "Returning fanspeed of " + str(retval))
    return retval


# This function is the thread that monitors temperature and sets the fan speed
# The value is fed to get_fanspeed to get the new fan speed
# To prevent unnecessary fluctuations, lowering fan speed is delayed by 30 seconds
#
# Location of config file varies based on OS
#

def setFanOff ():
    setFanSpeed (overrideSpeed = 0)

def setFanFlatOut ():
    setFanSpeed (overrideSpeed = 100)

def setFanSpeed (overrideSpeed : int = None, instantaneous : bool = True):
    """
    Set the fanspeed.  Support override (overrideSpeed) with a specific value, and 
    an instantaneous change.  Some hardware does not like the sudden change, it wants the
    speed set to 100% THEN changed to the new value.  Not really sure why this is.
    """
    prevspeed    = argonsysinfo_getCurrentFanSpeed()
    if not prevspeed:
        prevspeed = 0
        argonsysinfo_recordCurrentFanSpeed( prevspeed )
    
    if overrideSpeed is not None:
        newspeed = overrideSpeed
        logDebug(f"Fan speed override: {newspeed}%")
    else:
        cpu_temp = argonsysinfo_getcputemp()
        hdd_temp = argonsysinfo_getmaxhddtemp()
        cpu_speed = get_fanspeed(cpu_temp, loadCPUFanConfig())
        hdd_speed = get_fanspeed(hdd_temp, loadHDDFanConfig())
        newspeed = max([cpu_speed, hdd_speed])
        logDebug(f"Fan speed calculation: CPU {cpu_temp}°C → {cpu_speed}%, HDD {hdd_temp}°C → {hdd_speed}%, Final: {newspeed}%")
        if newspeed < prevspeed and not instantaneous:
            # Pause 30s before speed reduction to prevent fluctuations
            logDebug(f"Speed reduction detected ({newspeed}% < {prevspeed}%), pausing 30s...")
            time.sleep(30)

    # Apply minimum fan speed from config (if fan is active)
    min_speed = getMinFanSpeed()
    if newspeed > 0 and newspeed < min_speed:
        logDebug(f"Applying minimum fan speed: {newspeed}% -> {min_speed}%")
        newspeed = min_speed
    
    # Make sure the value is in 0-100 range
    # CRITICAL: Values > 100 or 255 (0xFF) may trigger system shutdown or crash
    # The fan MCU uses 0xFF (255) as a special shutdown command
    newspeed = max([min([100,newspeed]),0])
    if newspeed > 100:
        logError(f"CRITICAL: Fan speed value {newspeed} exceeds 100! Clamping to 100 to prevent system crash.")
        newspeed = 100
    if newspeed == 255:
        logError(f"CRITICAL: Fan speed value 255 (0xFF) detected! This is a shutdown command. Clamping to 100.")
        newspeed = 100
    logDebug(f"After clamping: newspeed={newspeed}%")
    
    # Always log the calculated speed, even if it doesn't change
    if overrideSpeed is None:
        # Log at INFO level so it always appears
        logInfo(f"Fan speed calculated: {newspeed}% (previous: {prevspeed}%)")
        logDebug(f"Calculated fan speed: {newspeed}% (previous: {prevspeed}%)")
    
    # Always update if override, or if speed changed, or if this is first run (prevspeed is None/0 and we calculated > 0)
    # Force update if prevspeed is 0 and we calculated a non-zero speed (first run or after manual change)
    should_update = overrideSpeed is not None or (prevspeed != newspeed) or (prevspeed == 0 and newspeed > 0)
    if loadDebugMode():
        logDebug(f"Update decision: overrideSpeed={overrideSpeed}, prevspeed={prevspeed}, newspeed={newspeed}, should_update={should_update}")
    
    # If we're not updating but speeds differ, log why
    if not should_update and prevspeed != newspeed:
        logDebug(f"WARNING: Speeds differ ({prevspeed}% vs {newspeed}%) but update condition is False!")
    
    if should_update:
        logInfo(f"Updating fan speed from {prevspeed}% to {newspeed}%")
        logDebug(f"Updating fan speed from {prevspeed}% to {newspeed}%")
        try:
            # Check failsafe temperature threshold
            failsafe_temp = getFailsafeTemp()
            if failsafe_temp > 0:
                cpu_temp = argonsysinfo_getcputemp()
                hdd_temp = argonsysinfo_getmaxhddtemp()
                max_temp = max(cpu_temp, hdd_temp) if hdd_temp else cpu_temp
                if max_temp >= failsafe_temp:
                    logError(f"Failsafe temperature threshold exceeded: {max_temp}°C >= {failsafe_temp}°C")
                    logError("Emergency shutdown triggered!")
                    # Set fan to max before shutdown
                    set_fan_speed_raw(100)
                    time.sleep(2)
                    os.system("shutdown now -h")
                    return 100
            
            # Determine which fan control method to use
            fan_method = getFanMethod()
            use_i2cset = (fan_method == 'i2cset') or (fan_method == 'auto')
            
            if newspeed > 0:
                # Spin up to prevent issues on older units
                if use_i2cset:
                    set_fan_speed_raw(100)
                else:
                    set_fan_speed_smbus(100)
                time.sleep(1)
            
            # Set the target fan speed
            logDebug(f"Setting fan speed to {newspeed}% using method: {'i2cset' if use_i2cset else 'smbus'}")
            success = False
            if use_i2cset:
                success = set_fan_speed_raw(int(newspeed))
                logDebug(f"set_fan_speed_raw({newspeed}) returned: {success}")
            else:
                success = set_fan_speed_smbus(int(newspeed))
                logDebug(f"set_fan_speed_smbus({newspeed}) returned: {success}")
            
            if success:
                cpu_temp = argonsysinfo_getcputemp()
                hdd_temp = argonsysinfo_getmaxhddtemp()
                temp_info = f"CPU: {cpu_temp}°C"
                if hdd_temp:
                    temp_info += f", HDD: {hdd_temp}°C"
                logInfo(f"Fan speed: {newspeed}% ({temp_info})")
                logDebug( "writing to fan port, speed " + str(newspeed))
                argonsysinfo_recordCurrentFanSpeed( newspeed )
            else:
                logError( "Error trying to update fan speed.")
                return prevspeed
        except Exception as e:
            logError( f"Error trying to update fan speed: {str(e)}")
            return prevspeed
    return newspeed

def temp_check():
    """
    Main thread for processing the temperature check functonality.  We just try and set the fan speed once
    a minute.  However we do want to start with the fan *OFF*.
    """
    # Check if fan MCU is available before starting
    if not check_fan_mcu_available():
        logError("Fan MCU (0x1a) not detected. Fan control disabled. Check hardware connections.")
        # Don't start fan control loop if MCU is not available
        return
    
    logInfo("Temperature monitoring thread started. Fan control active.")
    
    # Don't start with fan off - let it calculate based on current temps
    # setFanOff()  # Commented out - let first calculation set the speed
    
    loop_count = 0
    while True:
        loop_count += 1
        # Re-check MCU availability periodically (in case it comes back)
        if not check_fan_mcu_available():
            logError("Fan MCU (0x1a) no longer available. Fan control paused.")
            time.sleep(300)  # Wait 5 minutes before checking again
            continue
        
        # Log temperature check (every loop in debug mode, every 5th otherwise)
        cpu_temp = argonsysinfo_getcputemp()
        hdd_temp = argonsysinfo_getmaxhddtemp()
        current_speed = argonsysinfo_getCurrentFanSpeed() or 0
        
        if loadDebugMode() or loop_count % 5 == 0:
            logDebug(f"Temperature check #{loop_count}: CPU={cpu_temp}°C, HDD={hdd_temp}°C, Current fan={current_speed}%")
        
        # Calculate and set fan speed - always log this call
        if loadDebugMode():
            logDebug(f"Calling setFanSpeed(instantaneous=False) for temperature check #{loop_count}")
        try:
            result = setFanSpeed (instantaneous = False)
            logDebug(f"setFanSpeed returned: {result}")
        except Exception as e:
            logError(f"Exception in setFanSpeed during temperature check: {str(e)}")
            import traceback
            logError(traceback.format_exc())
        time.sleep(60)

def check_fan_mcu_available():
    """
    Check if fan MCU is available on I2C bus.
    Returns True if MCU is detected, False otherwise.
    """
    try:
        # Check bus 1 first (most common for Pi 4)
        result = subprocess.run(
            ['i2cdetect', '-y', '1'],
            capture_output=True,
            timeout=3,
            text=True
        )
        if result.returncode == 0:
            # Check for '1a' in the output - look for hex address pattern
            # i2cdetect output format: "10: -- -- -- -- -- -- -- -- -- -- 1a -- -- -- -- --"
            output = result.stdout
            # Look for '1a' as a standalone hex address (not part of '1a0' or similar)
            import re
            # Pattern matches '1a' as a hex address (preceded by space or colon, followed by space or end)
            if re.search(r'[:\s]1a[\s-]', output, re.IGNORECASE):
                logDebug("Fan MCU (0x1a) detected on bus 1")
                return True
        
        # Try bus 0 as fallback
        try:
            result = subprocess.run(
                ['i2cdetect', '-y', '0'],
                capture_output=True,
                timeout=3,
                text=True
            )
            if result.returncode == 0:
                output = result.stdout
                import re
                if re.search(r'[:\s]1a[\s-]', output, re.IGNORECASE):
                    logDebug("Fan MCU (0x1a) detected on bus 0")
                    return True
        except:
            pass
        
        # Also try the configured bus if different
        try:
            i2c_bus = getI2CBus()
            if i2c_bus != 1 and i2c_bus != 0:
                result = subprocess.run(
                    ['i2cdetect', '-y', str(i2c_bus)],
                    capture_output=True,
                    timeout=3,
                    text=True
                )
                if result.returncode == 0:
                    output = result.stdout
                    import re
                    if re.search(r'[:\s]1a[\s-]', output, re.IGNORECASE):
                        logDebug(f"Fan MCU (0x1a) detected on bus {i2c_bus}")
                        return True
        except:
            pass
        
        logDebug("Fan MCU (0x1a) not found on any I2C bus")
        return False
    except Exception as e:
        logDebug(f"Error checking fan MCU availability: {str(e)}")
        return False
#
# This function is the thread that updates OLED
#
def display_loop(readq):
    weekdaynamelist = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    monthlist = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    oledscreenwidth = oled_getmaxX()

    fontwdSml = 6    # Maps to 6x8
    fontwdReg = 8    # Maps to 8x16
    stdleftoffset = 54

    temperature="C"
    temperature = loadTempConfig()

    print( "Temperature config is " + temperature )
    screensavermode = False
    screensaversec = 120
    screensaverctr = 0

    screenenabled = ["clock", "ip"]
    prevscreen = ""
    curscreen = ""
    screenid = 0
    screenjogtime = 0
    screenjogflag = 0  # start with screenid 0
    cpuusagelist = []
    curlist = []

    tmpconfig=loadOLEDConfig()  

    if "screensaver" in tmpconfig:
        screensaversec = int(tmpconfig["screensaver"])
    if "screenduration" in tmpconfig:
        screenjogtime = int(tmpconfig["screenduration"])
    if "screenlist" in tmpconfig:
        screenenabled = tmpconfig["screenlist"].replace("\"","").split(" ")

    if "enabled" in tmpconfig:
        if tmpconfig["enabled"] == "N":
            screenenabled = []

    #
    # Setup some variables to help calculate bandwidth
    #
    timespan = 1
    prevData = argonsysinfo_diskusage()
    prevTime = time.clock_gettime_ns(time.CLOCK_MONOTONIC)

    while len(screenenabled) > 0:
        if len(curlist) == 0 and screenjogflag == 1:
            # Reset Screen Saver
            screensavermode = False
            screensaverctr = 0

            # Update screen info
            screenid = screenid + screenjogflag
            if screenid >= len(screenenabled):
                screenid = 0
        prevscreen = curscreen
        curscreen = screenenabled[screenid]

        if screenjogtime == 0:
            # Resets jogflag (if switched manually)
            screenjogflag = 0
        else:
            screenjogflag = 1

        needsUpdate = False
        if curscreen == "cpu":
            # CPU Usage
            if len(curlist) == 0:
                try:
                    if len(cpuusagelist) == 0:
                        cpuusagelist = argonsysinfo_listcpuusage()
                    curlist = cpuusagelist
                except:
                    logError( "Error processing information for CPU display")
                    curlist = []
            if len(curlist) > 0:
                oled_loadbg("bgcpu")

                # Display List
                yoffset = 0
                tmpmax = 4
                while tmpmax > 0 and len(curlist) > 0:
                    curline = ""
                    tmpitem = curlist.pop(0)
                    curline = tmpitem["title"]+": "+str(tmpitem["value"])+"%"
                    oled_writetext(curline, stdleftoffset, yoffset, fontwdSml)
                    oled_drawfilledrectangle(stdleftoffset, yoffset+12, int((oledscreenwidth-stdleftoffset-4)*tmpitem["value"]/100), 2)
                    tmpmax = tmpmax - 1
                    yoffset = yoffset + 16

                needsUpdate = True
            else:
                # Next page due to error/no data
                screenjogflag = 1
        elif curscreen == "storage":
            # Storage Info
            if len(curlist) == 0:
                try:
                    tmpobj = argonsysinfo_listhddusage()
                    for curdev in tmpobj:
                        curlist.append({"title": curdev, "value": argonsysinfo_kbstr(tmpobj[curdev]['total']), "usage": int(tmpobj[curdev]['percent']) })
                    #curlist = argonsysinfo_liststoragetotal()
                except:
                    logError( "Error processing information for STORAGE display")
                    curlist = []
            if len(curlist) > 0:
                oled_loadbg("bgstorage")

                yoffset = 16
                tmpmax = 3
                while tmpmax > 0 and len(curlist) > 0:
                    tmpitem = curlist.pop(0)
                    # Right column first, safer to overwrite white space
                    oled_writetextaligned(tmpitem["value"], 77, yoffset, oledscreenwidth-77, 2, fontwdSml)
                    oled_writetextaligned(str(tmpitem["usage"])+"%", 50, yoffset, 74-50, 2, fontwdSml)
                    tmpname = tmpitem["title"]
                    if len(tmpname) > 8:
                        tmpname = tmpname[0:8]
                    oled_writetext(tmpname, 0, yoffset, fontwdSml)

                    tmpmax = tmpmax - 1
                    yoffset = yoffset + 16
                needsUpdate = True
            else:
                # Next page due to error/no data
                screenjogflag = 1

        elif curscreen == "bandwidth":
            # Bandwidth info
            if len(curlist) == 0:
                try:
                    diskdata = argonsysinfo_diskusage()
                    for istop in diskdata:
                        for istart in prevData:
                            if istop['disk'] == istart['disk']:
                                istart['readsector']  = istop['readsector'] - istart['readsector']
                                istart['writesector'] = istop['writesector'] - istart['writesector']
                    curlist   = prevData
                    prevData  = diskdata
                    stoptime  = time.clock_gettime_ns(time.CLOCK_MONOTONIC)
                    timespan = (stoptime - prevTime)/1000000000
                    prevTime  = stoptime
                except:
                    logError( "Error processing data for BANDWIDTH display")
                    curlist = []
            if len(curlist) > 0:

                oled_clearbuffer()
                oled_writetextaligned( "BANDWIDTH", 0, 0, oledscreenwidth, 1, fontwdSml)
                oled_writetextaligned( "Write", 77, 16, oledscreenwidth-77, 2, fontwdSml)
                oled_writetextaligned( "Read",  50, 16, 74-50,              2, fontwdSml)
                oled_writetext( "Device", 0, 16, fontwdSml )

                itemcount = 2
                yoffset   = 32
                while itemcount > 0 and len(curlist) >0:
                    item = curlist.pop(0)
                    bandwidth = int((item['writesector']/2)/timespan)
                    oled_writetextaligned( argonsysinfo_kbstr(bandwidth), 77, yoffset, oledscreenwidth-77, 2, fontwdSml )
                    bandwidth = int((item['readsector']/2)/timespan)
                    oled_writetextaligned( argonsysinfo_kbstr(bandwidth), 50, yoffset, 74-50, 2, fontwdSml )
                    oled_writetext( item['disk'], 0, yoffset, fontwdSml )
                    itemcount = itemcount - 1
                    yoffset   = yoffset + 16

                needsUpdate = True
            else:
                # Next Page due to error/no data
                screenjogFlag = 1

        elif curscreen == "raid":
            # Raid Info
            if len(curlist) == 0:
                try:
                    tmpobj = argonsysinfo_listraid()
                    curlist = tmpobj['raidlist']
                except:
                    logError( "Error processing display of RAID information.")
                    curlist = []
            if len(curlist) > 0:
                oled_loadbg("bgraid")
                tmpitem = curlist.pop(0)
                oled_writetextaligned(tmpitem["title"], 0, 0, stdleftoffset, 1, fontwdSml)
                oled_writetextaligned(tmpitem["value"], 0, 8, stdleftoffset, 1, fontwdSml)
                oled_writetextaligned(argonsysinfo_kbstr(tmpitem["info"]["size"]), 0, 56, stdleftoffset, 1, fontwdSml)
                rebuild = tmpitem['info']['resync']
                statusList = tmpitem['info']['state'].split(", ")
                if len(statusList) == 1:
                    status = statusList[0]
                if len(statusList) == 2:
                    status = statusList[1]
                if len(statusList) >=3:
                    status = statusList[2]
                status = status.capitalize()
                oled_writetext( status, stdleftoffset, 8, fontwdSml )
                if len(rebuild) > 0:
                    percent = rebuild.split( " " )
                    if status.lower() == "checking":
                        label = "Progess: "
                    else:
                        label = "Rebuild: "
                    oled_writetext(label + percent[0], stdleftoffset, 16, fontwdSml)
                oled_writetext("Active:"+str(int(tmpitem["info"]["active"]))+"/"+str(int(tmpitem["info"]["devices"])), stdleftoffset, 32, fontwdSml)
                oled_writetext("Working:"+str(int(tmpitem["info"]["working"]))+"/"+str(int(tmpitem["info"]["devices"])), stdleftoffset, 40, fontwdSml)
                oled_writetext("Failed:"+str(int(tmpitem["info"]["failed"]))+"/"+str(int(tmpitem["info"]["devices"])), stdleftoffset, 48, fontwdSml)
                needsUpdate = True
            else:
                # Next page due to error/no data
                screenjogflag = 1

        elif curscreen == "ram":
            # RAM
            try:
                oled_loadbg("bgram")
                tmpraminfo = argonsysinfo_getram()
                oled_writetextaligned(tmpraminfo["percent"]+"%", stdleftoffset, 8, oledscreenwidth-stdleftoffset, 1, fontwdReg)
                oled_writetextaligned("of", stdleftoffset, 24, oledscreenwidth-stdleftoffset, 1, fontwdReg)
                oled_writetextaligned(tmpraminfo["gb"]+"GB", stdleftoffset, 40, oledscreenwidth-stdleftoffset, 1, fontwdReg)
                needsUpdate = True
            except:
                logError( "Error processing information for RAM display")
                needsUpdate = False
                # Next page due to error/no data
                screenjogflag = 1
        elif curscreen == "temp":
            # Temp
            try:
                oled_loadbg("bgtemp")
                hddtempctr = 0
                maxcval = 0
                mincval = 200


                # Get min/max of hdd temp
                hddtempobj = argonsysinfo_gethddtemp()
                for curdev in hddtempobj:
                    if hddtempobj[curdev] < mincval:
                        mincval = hddtempobj[curdev]
                    if hddtempobj[curdev] > maxcval:
                        maxcval = hddtempobj[curdev]
                    hddtempctr = hddtempctr + 1

                cpucval = argonsysinfo_getcputemp()
                if hddtempctr > 0:
                    alltempobj = {"cpu": cpucval,"hdd min": mincval, "hdd max": maxcval}
                    # Update max C val to CPU Temp if necessary
                    if maxcval < cpucval:
                        maxcval = cpucval

                    displayrowht = 8
                    displayrow = 8
                    for curdev in alltempobj:
                        if temperature == "C":
                            # Celsius
                            tmpstr = str(alltempobj[curdev])
                            if len(tmpstr) > 4:
                                tmpstr = tmpstr[0:4]
                        else:
                            # Fahrenheit
                            tmpstr = str(32+9*(alltempobj[curdev])/5)
                            if len(tmpstr) > 5:
                                tmpstr = tmpstr[0:5]
                        if len(curdev) <= 3:
                            oled_writetext(curdev.upper()+": "+ tmpstr+ chr(167) +temperature, stdleftoffset, displayrow, fontwdSml)

                        else:
                            oled_writetext(curdev.upper()+":", stdleftoffset, displayrow, fontwdSml)

                            oled_writetext("     "+ tmpstr+ chr(167) +temperature, stdleftoffset, displayrow+displayrowht, fontwdSml)
                        displayrow = displayrow + displayrowht*2
                else:
                    maxcval = cpucval
                    if temperature == "C":
                        # Celsius
                        tmpstr = str(cpucval)
                        if len(tmpstr) > 4:
                            tmpstr = tmpstr[0:4]
                    else:
                        # Fahrenheit
                        tmpstr = str(32+9*(cpucval)/5)
                        if len(tmpstr) > 5:
                            tmpstr = tmpstr[0:5]

                    oled_writetextaligned(tmpstr+ chr(167) +temperature, stdleftoffset, 24, oledscreenwidth-stdleftoffset, 1, fontwdReg)

                # Temperature Bar: 40C is min, 80C is max
                maxht = 21
                barht = int(maxht*(maxcval-40)/40)
                if barht > maxht:
                    barht = maxht
                elif barht < 1:
                    barht = 1
                oled_drawfilledrectangle(24, 20+(maxht-barht), 3, barht, 2)

                needsUpdate = True
            except:
                logError( "Error processing temerature information for TEMP display" )
                needsUpdate = False
                # Next page due to error/no data
                screenjogflag = 1
        elif curscreen == "ip":
            # IP Address
            try:
                if len(curlist) == 0:
                    curlist = argonsysinfo_getipList()
            except:
                logError( "Error processing information for IP display")
                curlist = []

            if len(curlist) > 0:
                item = curlist.pop(0)
                oled_loadbg("bgip")
                oled_writetextaligned(item[0], 0, 0, oledscreenwidth, 1, fontwdReg)
                oled_writetextaligned(item[1], 0,16, oledscreenwidth, 1, fontwdReg)
                needsUpdate = True
            else:
                needsUpdate = False
                # Next page due to error/no data
                screenjogflag = 1
        else:
            try:
                oled_loadbg("bgtime")
                # Date and Time HH:MM
                curtime = datetime.datetime.now()

                # Month/Day
                outstr = str(curtime.day).strip()
                if len(outstr) < 2:
                    outstr = " "+outstr
                outstr = monthlist[curtime.month-1]+outstr
                oled_writetextaligned(outstr, stdleftoffset, 8, oledscreenwidth-stdleftoffset, 1, fontwdReg)

                # Day of Week
                oled_writetextaligned(weekdaynamelist[curtime.weekday()], stdleftoffset, 24, oledscreenwidth-stdleftoffset, 1, fontwdReg)

                # Time
                outstr = str(curtime.minute).strip()
                if len(outstr) < 2:
                    outstr = "0"+outstr
                outstr = str(curtime.hour)+":"+outstr
                if len(outstr) < 5:
                    outstr = "0"+outstr
                oled_writetextaligned(outstr, stdleftoffset, 40, oledscreenwidth-stdleftoffset, 1, fontwdReg)

                needsUpdate = True
            except:
                logError( "Error processing information of TIME display" )
                needsUpdate = False
                # Next page due to error/no data
                screenjogflag = 1

        if needsUpdate == True:
            if screensavermode == False:
                # Update screen if not screen saver mode
                oled_power(True)
                oled_flushimage(prevscreen != curscreen)
                oled_reset()

            timeoutcounter = 0
            while timeoutcounter<screenjogtime or screenjogtime == 0:
                qdata = ""
                if readq.empty() == False:
                    qdata = readq.get()

                if qdata == "OLEDSWITCH":
                    # Trigger screen switch
                    screenjogflag = 1
                    # Reset Screen Saver
                    screensavermode = False
                    screensaverctr = 0

                    break
                elif qdata == "OLEDSTOP":
                    # End OLED Thread
                    display_defaultimg()
                    return
                else:
                    screensaverctr = screensaverctr + 1
                    if screensaversec <= screensaverctr and screensavermode == False:
                        screensavermode = True
                        oled_fill(0)
                        oled_reset()
                        oled_power(False)

                    if timeoutcounter == 0:
                        # Use 1 sec sleep get CPU usage
                        cpuusagelist = argonsysinfo_listcpuusage(1)
                    else:
                        time.sleep(1)

                    timeoutcounter = timeoutcounter + 1
                    if timeoutcounter >= 60 and screensavermode == False:
                        # Refresh data every minute, unless screensaver got triggered
                        screenjogflag = 0
                        break
    display_defaultimg()

def display_defaultimg():
    # Load default image
    #oled_power(True)
    #oled_loadbg("bgdefault")
    #oled_flushimage()
    oled_fill(0)
    oled_reset()

if len(sys.argv) > 1:
    cmd = sys.argv[1].upper()
    if cmd == "SHUTDOWN":
        # Signal poweroff
        logInfo( "SHUTDOWN requested via shutdown of command of argononed service")
        setFanOff()
        # Send shutdown signal to MCU (0xFF)
        fan_method = getFanMethod()
        if fan_method == 'smbus':
            set_fan_speed_smbus(0xFF)
        else:
            set_fan_speed_raw(0xFF)
        
    elif cmd == "FANOFF":
        # Turn off fan
        setFanOff()
        logInfo( "FANOFF requested via fanoff command of the argononed service")
        if OLED_ENABLED == True:
            display_defaultimg()

    elif cmd == "SERVICE":
        # Starts the power button and temperature monitor threads
        try:
            logInfo( "argononed service version " + ARGON_VERSION + " starting.")
            
            # Check fan MCU availability and log status
            if check_fan_mcu_available():
                logInfo("Fan MCU (0x1a) detected. Fan control enabled.")
            else:
                logError("Fan MCU (0x1a) not detected. Fan control disabled. Check hardware connections.")
            
            ipcq = Queue()
            threads = []
            
            # Start shutdown check thread (always needed for power button)
            t1 = Thread(target = shutdown_check, args =(ipcq, ), daemon=False)
            t1.start()
            threads.append(t1)

            # Start temperature/fan control thread
            t2 = Thread(target = temp_check, daemon=False)
            t2.start()
            threads.append(t2)
            
            # Start OLED display thread if enabled
            if OLED_ENABLED == True:
                t3 = Thread(target = display_loop, args =(ipcq, ), daemon=False)
                t3.start()
                threads.append(t3)

            logInfo("All service threads started. Service running.")
            
            # Keep main thread alive by waiting for threads
            # Use a loop to periodically check thread status
            try:
                while True:
                    # Check if any thread died unexpectedly
                    alive_threads = [t for t in threads if t.is_alive()]
                    if len(alive_threads) == 0:
                        logError("All service threads have exited. Service shutting down.")
                        break
                    
                    # Sleep and check again
                    time.sleep(5)
                    
            except KeyboardInterrupt:
                logInfo("Service interrupted, shutting down...")
            except Exception as e:
                logError(f"Service main loop error: {str(e)}")
                import traceback
                logError(traceback.format_exc())
            finally:
                logInfo("Service shutting down...")
                GPIO.cleanup()
                
        except Exception as e:
            logError(f"Service startup error: {str(e)}")
            import traceback
            logError(traceback.format_exc())
            GPIO.cleanup()
            raise

    elif cmd == "VERSION":
        print( "Version: " + ARGON_VERSION )

