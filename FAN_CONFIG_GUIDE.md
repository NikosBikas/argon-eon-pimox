# Argon EON Fan Control Configuration Guide

## Overview

The Argon EON fan control has been enhanced with Pimox/Proxmox compatibility and additional configuration options. The configuration file is located at `/etc/argoneon.conf`.

## New FanControl Section

A new `[FanControl]` section has been added to support Pimox compatibility and advanced fan settings.

### Configuration File Location
```
/etc/argoneon.conf
```

### Example Configuration

```ini
[General]
temperature = C
debug = N

[FanControl]
# I2C bus number (1 for Raspberry Pi 4, 0 for older models)
i2c_bus = 1

# Fan control method: 'auto', 'i2cset', or 'smbus'
# 'auto' = try i2cset first, fallback to smbus (recommended for Pimox)
# 'i2cset' = always use raw i2cset commands (Pimox/Proxmox compatible)
# 'smbus' = use Python SMBus (works on Raspberry Pi OS)
fan_method = auto

# Failsafe temperature threshold in Celsius (0 = disabled)
# If CPU or HDD temperature exceeds this, system will emergency shutdown
failsafe_temp = 85

# Minimum fan speed when active (0-100)
# Prevents fan from stopping completely, useful for maintaining airflow
min_fan_speed = 0

[CPUFan]
55.0 = 30
60.0 = 55
65.0 = 100

[HDDFan]
40.0 = 25
44.0 = 30
46.0 = 35
48.0 = 40
50.0 = 45
52.0 = 55
54.0 = 60
60.0 = 100

[OLED]
enabled = Y
screenduration = 40
screensaver = 30
screenlist = clock cpu storage bandwidth raid ram temp ip
```

## Configuration Options

### `i2c_bus`
- **Type**: Integer (as string)
- **Default**: `1`
- **Description**: I2C bus number for fan control
  - `1` for Raspberry Pi 4 (recommended)
  - `0` for older Raspberry Pi models

### `fan_method`
- **Type**: String (`auto`, `i2cset`, or `smbus`)
- **Default**: `auto`
- **Description**: Fan control method selection
  - **`auto`** (Recommended): Automatically tries `i2cset` first, falls back to `smbus` if it fails. Best for Pimox compatibility.
  - **`i2cset`**: Always uses raw `i2cset` commands. Required for Pimox/Proxmox kernels where Python SMBus doesn't work.
  - **`smbus`**: Uses Python SMBus library. Works on standard Raspberry Pi OS.

### `failsafe_temp`
- **Type**: Float (as string, in Celsius)
- **Default**: `0` (disabled)
- **Description**: Emergency shutdown temperature threshold
  - Set to `0` to disable failsafe shutdown
  - If CPU or HDD temperature exceeds this value, the system will:
    1. Log an error
    2. Set fan to maximum speed
    3. Wait 2 seconds
    4. Trigger emergency shutdown
  - **Recommended values**:
    - `85` for general use
    - `90` for high-performance workloads
    - `0` to disable (not recommended for production)

### `min_fan_speed`
- **Type**: Integer (as string, 0-100)
- **Default**: `0`
- **Description**: Minimum fan speed when fan is active
  - Prevents fan from stopping completely even at low temperatures
  - Useful for maintaining airflow in NAS/server environments
  - Only applies when calculated fan speed > 0
  - **Recommended values**:
    - `0` for quiet operation (fan stops at idle)
    - `10-20` for minimal airflow at idle
    - `25-30` for server/NAS workloads

## Pimox/Proxmox Setup

For Pimox users, the following configuration is recommended:

```ini
[FanControl]
i2c_bus = 1
fan_method = i2cset
failsafe_temp = 85
min_fan_speed = 15
```

This ensures:
- Fan control uses raw I²C commands (compatible with Pimox kernel)
- Emergency shutdown if temperature exceeds 85°C
- Minimum 15% fan speed for continuous airflow

## Fan Curve Configuration

Fan curves are configured in the `[CPUFan]` and `[HDDFan]` sections using the format:
```
<temperature> = <fan_speed>
```

Where:
- `temperature` is in Celsius (e.g., `55.0`)
- `fan_speed` is a percentage 0-100 (e.g., `30` = 30%)

The system uses the highest speed required by either CPU or HDD temperature.

### Example Fan Curves

**Quiet Profile** (for desktop use):
```ini
[CPUFan]
60.0 = 30
65.0 = 50
70.0 = 75
75.0 = 100

[HDDFan]
45.0 = 25
50.0 = 40
55.0 = 60
60.0 = 100
```

**Performance Profile** (for NAS/server):
```ini
[CPUFan]
50.0 = 25
55.0 = 40
60.0 = 60
65.0 = 100

[HDDFan]
40.0 = 20
45.0 = 35
50.0 = 50
55.0 = 75
60.0 = 100
```

## Verifying Configuration

After editing `/etc/argoneon.conf`, restart the service:
```bash
sudo systemctl restart argononed.service
```

Check the logs to verify configuration:
```bash
sudo journalctl -u argononed.service -f
```

You should see debug messages indicating:
- I2C bus number in use
- Fan control method selected
- Failsafe temperature (if enabled)
- Minimum fan speed (if set)

## Troubleshooting

### Fan stuck at full speed
- Check `fan_method` setting - use `i2cset` for Pimox
- Verify I²C is enabled: `sudo i2cdetect -y 1`
- Check logs: `sudo journalctl -u argononed.service`

### Fan not responding
- Verify I²C bus number is correct (`i2c_bus`)
- Test manually: `sudo i2cset -y 1 0x1a 0x00 0x32` (sets to 50%)
- Check permissions: ensure user has I²C access

### Failsafe triggering unexpectedly
- Check temperature sensors: `sensors` or `vcgencmd measure_temp`
- Adjust `failsafe_temp` if needed
- Verify HDD temperature readings are accurate

## Notes

- Configuration is reloaded on each fan speed update (no restart needed for fan curve changes)
- Fan control method (`fan_method`) requires service restart to take effect
- OLED display continues to use SMBus (works fine on Pimox)
- Power button functionality is unaffected by these changes

