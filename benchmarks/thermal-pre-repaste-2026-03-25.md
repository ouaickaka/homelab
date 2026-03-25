# Thermal Benchmark — Pre Repaste (2026-03-25)

## Config at time of test
- CPU: Intel i3-9100T (Coffee Lake, 35W TDP)
- Cooler: Stock (original thermal paste)
- RAPL power limits: 25W sustained / 28W burst
- CPU governor: powersave
- Voltage undervolting: not applied (not supported on desktop i3-9100T)

## Idle temps
| Sensor          | Temp   |
|-----------------|--------|
| Package id 0    | +42°C  |
| Core 0          | +38°C  |
| Core 1          | +36°C  |
| Core 2          | +37°C  |
| Core 3          | +36°C  |
| PCH             | +52°C  |
| Ambient (ACPI)  | +27.8°C |

## Load temps (stress-ng --cpu 4, 60s, reading at 45s)
| Sensor          | Temp   |
|-----------------|--------|
| Package id 0    | +58°C  |
| Core 0          | +58°C  |
| Core 1          | +57°C  |
| Core 2          | +57°C  |
| Core 3          | +58°C  |
| PCH             | +52°C  |
| Ambient (ACPI)  | +27.8°C |

## Notes
- Load delta: +16°C over idle (42 → 58°C package)
- Well within safe limits (crit = 82°C), but repaste expected to drop load temps by 5-10°C
- After repaste, rerun: stress-ng --cpu 4 --timeout 60 && sensors
