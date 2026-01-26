#
# Configuration processing code
#
import os
import configparser
CONFIG_FILE='/etc/argoneon.conf'

#
def setOLEDDefaults(config):
    """
    Setup the default settings for the OLED section of the config file.  Instead of
    having to write code that will process 
    """
    if not 'OLED' in config.keys():
        config['OLED'] = {}

    if not 'screenduration' in config['OLED'].keys():
        config['OLED']['screenduration'] = '40';
    if not 'screensaver' in config['OLED'].keys():
        config['OLED']['screensaver'] = '30'
    if not 'screenlist' in config['OLED'].keys():
        config['OLED']['screenlist'] = 'clock cpu storage bandwidth raid ram temp ip'
    if not 'enabled' in config['OLED'].keys():
        config['OLED']['enabled'] = 'Y'

#
def setGeneralDefaults(config):
    """
    Setup the defaults for the General section of the configuration file.
    """
    if not 'General' in config.keys():
        config['General'] = {'temperature' : 'C'}

    if not 'temperature' in  config['General'].keys():
        config['General']['temperature'] = 'C';

    if not 'debug' in config['General'].keys():
        config['General']['debug'] = 'N'

#
def setFanControlDefaults(config):
    """
    Setup the defaults for the FanControl section of the configuration file.
    This section controls Pimox/Proxmox compatibility settings for fan control.
    """
    if not 'FanControl' in config.keys():
        config['FanControl'] = {}

    # I2C bus number (1 for Raspberry Pi 4, 0 for older models)
    if not 'i2c_bus' in config['FanControl'].keys():
        config['FanControl']['i2c_bus'] = '1'

    # Fan control method: 'auto' (try i2cset first, fallback to smbus), 'i2cset', or 'smbus'
    # 'auto' is recommended for Pimox compatibility
    if not 'fan_method' in config['FanControl'].keys():
        config['FanControl']['fan_method'] = 'auto'

    # Failsafe temperature threshold (in Celsius) - emergency shutdown if exceeded
    # Set to 0 or empty to disable failsafe shutdown
    if not 'failsafe_temp' in config['FanControl'].keys():
        config['FanControl']['failsafe_temp'] = '0'

    # Minimum fan speed when active (0-100) - prevents fan from stopping completely
    # Useful for keeping some airflow even at low temps
    if not 'min_fan_speed' in config['FanControl'].keys():
        config['FanControl']['min_fan_speed'] = '0'

#
def loadConfigAndDefaults():
    """
    Load up the configuration file.  We utilize a single config file, and for everything that is
    missing we setup default values for it.  This allows for one stop shopping for setting up the
    configuration file, and if we need to we could actually write out the config if the file does 
    not exist.
    """

    try:
        config = configparser.ConfigParser()
        config.read( CONFIG_FILE )
    except Exception as e:
        # Import here to avoid circular dependency
        try:
            from argonlogging import logError
            logError( "Error processing configuration file " + CONFIG_FILE + "exception is " + str(e) )
        except:
            print( "Error processing configuration file " + CONFIG_FILE + "exception is " + str(e) )

    #
    # Setup defaults for anything that is missing
    #
    setGeneralDefaults( config )
    setOLEDDefaults( config )
    setFanControlDefaults( config )
    if not 'CPUFan' in config.keys():
        config['CPUFan'] = {'55.0':'30', '60.0':'55', '65.0':'100'}
    if not 'HDDFan' in config.keys():
        config['HDDFan'] = {'40.0':'25', '44.0':'30', '46.0':'35',
                            '48.0':'40', '50.0':'45', '50.0':'50',
                            '52.0':'55', '54.0':'60', '60.0':'100'}
 
    if not os.path.exists( CONFIG_FILE ):
        with open( CONFIG_FILE, 'w' ) as configfile:
            config.write(configfile)

    return config

#
def loadCPUFanConfig():
    """
    Load the main configuration and return just the CPUFan portion.  Instead of loading once, and
    then pulling the CPU configuration out, we load everytime there is a call, this allos us to read
    in a new file if here is a change.
    """
    return loadConfigAndDefaults()['CPUFan']

#
def loadHDDFanConfig():
    """
    Load the main configuration and reutrn just the HDDFan portion.  Instead of loading once, and
    then pulling the HDD configuraiton out, we can load everytime there is a call.  This will allow us
    to read in changes if they user does so.
    """
    return loadConfigAndDefaults()['HDDFan']

#
def loadOLEDConfig():
    """
    Obtain the OLED configuration info, and return it.
    """
    config = loadConfigAndDefaults()['OLED']
    return config;

#
def loadTempConfig():
    """
    Return the value we are supposed to be using for temperature, either Celcius, or Fahrenheit.
    """
    return loadConfigAndDefaults()['General']['temperature']

#
def loadDebugMode():
    """
    Return the value of the debugging setting.  'Y' is used to enable debug, Anything else is
    no debugging
    """
    if loadConfigAndDefaults()['General']['debug'] == 'Y':
        return True
    return False

#
def loadFanControlConfig():
    """
    Load the FanControl configuration section. Returns a dictionary with:
    - i2c_bus: I2C bus number (string, convert to int when using)
    - fan_method: 'auto', 'i2cset', or 'smbus' (string)
    - failsafe_temp: Failsafe temperature threshold in Celsius (string, convert to float when using, 0 = disabled)
    - min_fan_speed: Minimum fan speed when active (string, convert to int when using)
    """
    return loadConfigAndDefaults()['FanControl']

#
def detectI2CBus():
    """
    Detect the I2C bus number automatically by checking available /dev/i2c-* devices.
    Works on all Raspberry Pi models and Pimox/Proxmox systems.
    
    Returns:
        Integer: I2C bus number (typically 1 for Pi 4, 0 for older models)
    """
    import os
    import glob
    
    # Check for available I2C buses
    i2c_devices = glob.glob('/dev/i2c-*')
    if not i2c_devices:
        # No I2C devices found, default to 1 (Pi 4)
        return 1
    
    # Extract bus numbers and find the highest (usually the main bus)
    bus_numbers = []
    for device in i2c_devices:
        try:
            bus_num = int(device.split('-')[1])
            bus_numbers.append(bus_num)
        except (ValueError, IndexError):
            continue
    
    if not bus_numbers:
        return 1  # Default to bus 1
    
    # For Raspberry Pi 4 and newer, bus 1 is primary
    # For older models, bus 0 is primary
    # Prefer bus 1 if available, otherwise use the highest available
    if 1 in bus_numbers:
        return 1
    else:
        return max(bus_numbers)

#
def getI2CBus():
    """
    Get the I2C bus number as an integer.
    First tries to read from config, then auto-detects if not set.
    """
    try:
        bus = int(loadFanControlConfig()['i2c_bus'])
        # Validate that the bus exists
        if os.path.exists(f'/dev/i2c-{bus}'):
            return bus
        else:
            # Config value invalid, auto-detect
            return detectI2CBus()
    except (ValueError, KeyError):
        # No config value, auto-detect
        return detectI2CBus()

#
def getFanMethod():
    """
    Get the fan control method: 'auto', 'i2cset', or 'smbus'.
    """
    try:
        method = loadFanControlConfig()['fan_method'].lower()
        if method in ['auto', 'i2cset', 'smbus']:
            return method
        return 'auto'
    except KeyError:
        return 'auto'

#
def getFailsafeTemp():
    """
    Get the failsafe temperature threshold in Celsius as a float.
    Returns 0.0 if disabled or invalid.
    """
    try:
        temp = float(loadFanControlConfig()['failsafe_temp'])
        return max(0.0, temp)  # Ensure non-negative
    except (ValueError, KeyError):
        return 0.0  # Disabled by default

#
def getMinFanSpeed():
    """
    Get the minimum fan speed (0-100) as an integer.
    """
    try:
        speed = int(loadFanControlConfig()['min_fan_speed'])
        return max(0, min(100, speed))  # Clamp to 0-100 range
    except (ValueError, KeyError):
        return 0
