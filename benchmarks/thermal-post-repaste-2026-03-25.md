# Thermal Benchmark — Post Repaste (2026-03-25)

## Config at time of test
- CPU: Intel i3-9100T (Coffee Lake, 35W TDP)
- Cooler: Stock (fresh thermal paste applied)
- RAPL power limits: 25W sustained / 28W burst
- CPU governor: powersave
- Voltage undervolting: not applied (not supported on desktop i3-9100T)

## Idle temps
| Sensor          | Temp   |
|-----------------|--------|
| Package id 0    | +42°C  |
| Core 0          | +39°C  |
| Core 1          | +38°C  |
| Core 2          | +42°C  |
| Core 3          | +37°C  |
| PCH             | +46°C  |
| Ambient (ACPI)  | +27.8°C |

## Load temps (stress-ng --cpu 4, 60s, reading at 45s)
| Sensor          | Temp   |
|-----------------|--------|
| Package id 0    | +55°C  |
| Core 0          | +55°C  |
| Core 1          | +53°C  |
| Core 2          | +55°C  |
| Core 3          | +54°C  |
| PCH             | +46°C  |
| Ambient (ACPI)  | +27.8°C |

## Comparison vs pre-repaste
| State | Pre  | Post | Delta |
|-------|------|------|-------|
| Idle  | 42°C | 42°C | 0°C   |
| Load  | 58°C | 55°C | -3°C  |

## Notes
- 3°C improvement under load — paste may need heat cycles to fully spread
- Run again tomorrow after normal use to see if it settles lower

## Run tomorrow
```bash
stress-ng --cpu 4 --timeout 60 & sleep 45 && sensors
```
