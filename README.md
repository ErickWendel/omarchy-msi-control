# MSI Control for Omarchy

An [Omarchy](https://omarchy.org) bar widget for MSI laptops that switches performance profiles through the [msi-ec](https://github.com/BeardOverflow/msi-ec) kernel driver, without MSI Center or MControlCenter.

<img src="screenshot.png" alt="MSI Control card" width="380" align="right">

The bar shows the current CPU + GPU power draw and an icon for the active profile. Click it for a card with:

- **Profiles:** Performance, Balanced, Silent and Battery (the same register values MSI Center writes)
- **Power draw:** CPU package from the RAPL energy counter (includes the integrated GPU), NVIDIA GPU with its current power limit, and the total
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
- Optional: `nvidia-smi` for NVIDIA GPU readings; an AMD integrated GPU for its readings. CPU package power uses RAPL (`/sys/class/powercap`, `package-0`)

Developed and tested on a Vector A16 HX A8WIG (EC firmware `15MMIMS1.103`, Ryzen 9 8940HX, RTX 5080 Laptop).

## Install

```bash
omarchy plugin add https://github.com/ErickWendel/omarchy-msi-control --enable
~/.config/omarchy/plugins/erickwendel.msi-control/helper/install.sh
```

Changing profiles and reading CPU power need root, so `helper/install.sh` installs a small helper, `/usr/local/bin/msi-ec-control`, plus a sudo rule that lets your user run only that helper without a password. The helper accepts only fixed values (`profile performance|balanced|silent|battery`, `cooler-boost on|off`, `cpu-power`) and writes only msi-ec's `shift_mode`, `fan_mode` and `cooler_boost`. `cpu-power` is read-only: it samples the RAPL package energy counter, which Linux lets only root read, over half a second. The sudo rule keeps that frequent read out of the logs; profile changes are still logged. Read the helper before installing: it is about 40 lines.

Everything else is read without root. Readings refresh every 2 seconds while the card is open; with the card closed, the bar label does a quick power-only read every 5 seconds.

Remove the helper with `helper/uninstall.sh`.

## Notes

- **Profiles set limits, not usage.** At idle the power draw is the same in every profile; the difference shows under load. Measured on the A8WIG (median over each phase):

  | Load | Balanced | Performance |
  |---|---|---|
  | CPU, all 32 threads | 61 W, ~2.0 GHz | 102 W, ~4.5 GHz |
  | NVIDIA power limit | 115 W (up to ~125 W with Dynamic Boost) | 150 W (up to ~175 W) |
  | CPU + GPU together | ~180 W total | ~193 W total, peaks of 234 W |

  Silent and Battery limit the NVIDIA GPU to 80 W.
- **Why not the `amdgpu` PPT sensor?** On the Ryzen 9 8940HX it doesn't track the CPU cores: under an all-core load in Performance it read less than at idle and occasionally dropped to single digits. RAPL is accurate.
- **Silent** holds the fans quiet and throttles the CPU hard under load.
- **A sleeping NVIDIA GPU stays asleep.** `nvidia-smi` powers the GPU up, so while the driver reports it runtime-suspended (hybrid laptops with nothing using it) the widget shows 0 W instead of calling it.
- **Fan RPM** assumes fan 1 is the CPU fan and fan 2 the GPU fan (`msi_wmi_platform` hwmon).
- On the A8WIG, switching profiles in MControlCenter made the built-in keyboard drop and repeat keys; switching through msi-ec as this widget does didn't.

## License

MIT
