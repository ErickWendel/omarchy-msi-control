# MSI Control for Omarchy

An [Omarchy](https://omarchy.org) bar widget for MSI laptops that switches performance profiles through the [msi-ec](https://github.com/BeardOverflow/msi-ec) kernel driver, without MSI Center or MControlCenter.

<img src="screenshot.png" alt="MSI Control card" width="380" align="right">

The bar shows the current CPU + GPU power draw and an icon for the active profile. Click it for a card with:

- **Profiles:** Performance, Balanced, Silent and Battery (the same register values MSI Center writes)
- **Power draw:** CPU package (includes the integrated GPU), NVIDIA GPU with its current power limit, and the total
- **Gauges:** CPU usage, each GPU's clock, usage and memory, system memory, swap, disk and battery
- **Fans:** CPU and GPU fan RPM, duty and fan mode
- **Top processes** by live CPU usage
- **Cooler Boost** switch

| Profile | `shift_mode` | `fan_mode` |
|---|---|---|
| Performance | turbo | auto |
| Balanced | comfort | auto |
| Silent | comfort | silent |
| Battery | eco | auto |

## Requirements

- An MSI laptop supported by `msi-ec` (`/sys/devices/platform/msi-ec` must exist)
- Omarchy with the Quickshell bar
- Optional: `nvidia-smi` for NVIDIA GPU readings; an AMD APU for the CPU package power (`amdgpu` PPT sensor) and integrated GPU readings

Developed and tested on a Vector A16 HX A8WIG (EC firmware `15MMIMS1.103`, Ryzen 9 8940HX, RTX 5080 Laptop).

## Install

```bash
omarchy plugin add https://github.com/ErickWendel/omarchy-msi-control --enable
~/.config/omarchy/plugins/erickwendel.msi-control/helper/install.sh
```

Changing profiles needs root, so `helper/install.sh` installs a small helper, `/usr/local/bin/msi-ec-control`, plus a sudo rule that lets your user run only that helper without a password. The helper accepts only fixed values (`profile performance|balanced|silent|battery`, `cooler-boost on|off`) and writes only msi-ec's `shift_mode`, `fan_mode` and `cooler_boost`. Read it before installing: it is about 25 lines.

Readings need no root. Everything refreshes every 2 seconds while the card is open; with the card closed, the bar label does a quick power-only read every 5 seconds.

Remove the helper with `helper/uninstall.sh`.

## Notes

- **Profiles set limits, not usage.** At idle the power draw is the same in every profile; the difference shows under load. On the A8WIG the NVIDIA power limit is 150 W in Performance, 115 W in Balanced and 80 W in Silent and Battery.
- **Silent** holds the fans quiet and throttles the CPU hard under load.
- **Fan RPM** assumes fan 1 is the CPU fan and fan 2 the GPU fan (`msi_wmi_platform` hwmon).
- On the A8WIG, switching profiles in MControlCenter made the built-in keyboard drop and repeat keys; switching through msi-ec as this widget does didn't.

## License

MIT
