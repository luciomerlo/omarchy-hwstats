# HW Stats

An Omarchy bar widget that shows CPU and GPU temperatures at a glance, with a popup grid for the details.

- **Bar:** only the two temperatures, CPU first, then GPU: `67° 58°`.
- **Popup (click):** three columns (CPU, iGPU, dGPU) with temperature, power and frequency, plus one shared fan-speed line.

## Features

- CPU temperature, frequency, load and package power (Intel RAPL when available).
- dGPU temperature, clocks, power and utilization via `nvidia-smi`, with a firmware-sensor fallback.
- iGPU state, temperature and frequency when the hardware exposes them.
- Fan speed from Lenovo Legion `legion_hwmon` when present; the fan maximum is only shown when it is actually known, otherwise `Unknown`.
- Every value degrades to `–` when its sensor is missing, so it runs on any machine.
- Right click opens `btop`.

## Installation

From the Omarchy plugin marketplace, or directly from git:

```bash
omarchy plugin add https://github.com/luciomerlo/omarchy-hwstats --enable
```

Or manually copy the folder to `~/.config/omarchy/plugins/luciomerlo.hwstats/` and enable it from the Omarchy menu (`omarchy plugin enable luciomerlo.hwstats`).

## Configuration

Optional settings on the widget entry in `~/.config/omarchy/shell.json`:

```json
{ "id": "luciomerlo.hwstats", "interval": 2, "maxRpm": 4400 }
```

- `interval` – refresh interval in seconds (default `2`).
- `maxRpm` – maximum fan RPM shown in the popup. When set it always wins and is displayed as-is. When unset, the value reported by hwmon is used, and `Unknown` is shown if that value is missing, zero or a placeholder.

Some drivers report a placeholder instead of a real maximum: Lenovo `legion_hwmon`, for example, returns `10000` when the firmware does not expose the fan maximum for the current power mode (it is the driver's built-in fallback). Values like that are discarded rather than shown as a real limit, so set `maxRpm` if you want a concrete number on such machines.

## Dependencies

Nothing beyond a standard Omarchy install (`bash`, Qt/Quickshell). Optional: the NVIDIA driver for dGPU stats, `lm_sensors` for CPU temperature, and LenovoLegionLinux for fan speed.

## Removal

```bash
omarchy plugin remove luciomerlo.hwstats
```

## License

MIT – see [LICENSE](LICENSE).
