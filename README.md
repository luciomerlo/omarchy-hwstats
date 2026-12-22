# HW Stats

Bar widget for the [Omarchy](https://omarchy.org) shell: CPU and GPU temperatures
in the bar, and a popup with a grid of temperatures, power, clocks and usage for
CPU, iGPU and dGPU, plus fan speed.

```
CPU 61° GPU 55°        ← bar
```

Click the widget for the popup, right click to open `btop`.

Works on any brand (Lenovo, Dell, HP, ASUS, Acer, MSI, Framework, desktops…):
everything is read from the kernel's `hwmon`, RAPL and DRM interfaces, with
`nvidia-smi` used for NVIDIA GPUs when it is installed.

## Popup

|      | CPU | iGPU | dGPU |
| ---- | --- | ---- | ---- |
| Temp | °C  | °C   | °C   |
| Watt | W   | W    | W    |
| Freq | GHz | MHz  | MHz  |
| Use  | %   | %    | %    |

Plus a fan line: current RPM and the maximum RPM the firmware reports (or the
`maxRpm` setting).

## Requirements

- Omarchy (Quickshell shell) with the `qs.Commons` and `qs.Ui` modules.
- CPU temperature: `coretemp` (Intel), `k10temp`/`zenpower` (AMD) or
  `cpu_thermal` (ARM).
- CPU power: the package RAPL counter (Intel and AMD through `powercap`), with
  `amd_energy` as fallback. On systems that restrict the energy counter to
  root this row shows `–`.
- GPU data from the kernel drivers (`amdgpu`, `i915`/`xe`, `nouveau`) and, for
  NVIDIA, from `nvidia-smi` (used only while the GPU is awake, so it does not
  keep it powered).
- Fans from whatever `hwmon` driver the vendor ships (`legion_hwmon`, Dell,
  HP, ASUS, MSI, Framework EC drivers, …); a missing sensor simply shows `–`.

No root is needed to read temperatures, clocks or fans. iGPU/dGPU utilization
comes from `gpu_busy_percent` on AMD; on Intel it is approximated from RC6
residency (how much the GPU was *not* in deep sleep), not an exact render
utilization.

## Install

Copy the folder to your plugins directory and add it to the bar:

```bash
cp -r luciomerlo.hwstats ~/.config/omarchy/plugins/
omarchy bar put luciomerlo.hwstats --section right
```

## Settings

Set them in the widget's entry in `shell.json` (or through your bar settings
UI):

| Setting    | Default | Meaning                                              |
| ---------- | ------- | ---------------------------------------------------- |
| `interval` | `2`     | Seconds between samples.                             |
| `maxRpm`   | auto    | Fan maximum RPM, when the firmware does not report one. |

## Notes

- The popup shows one integrated and one discrete GPU (the first of each on
  machines with more than one).
- Strings are translated through `i18n/` (English and Spanish shipped).

## License

MIT
