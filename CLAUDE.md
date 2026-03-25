# Homelab — Claude Context

## The Server
- **Machine**: Dell OptiPlex (migrated from 192.168.0.10 → new OptiPlex at 192.168.0.10)
- **OS**: Ubuntu 24.04 LTS
- **RAM**: 16GB
- **Storage**: 2x 240GB SATA SSD (LVM extended, ~444GB total on `/`)
- **User**: `kaka`
- **Domain**: `example.com` (Cloudflare DNS + tunnel)
- **Public IP**: `your.public.ip`
- **LAN subnet**: `192.168.0.0/24`

## Docker Stack
- **Compose file**: `~/homelab/docker-compose.yml`
- **Env file**: `~/homelab/.env`
- **All data lives in**: `/opt/docker/`
- **Media**: `/mnt/media/{movies,tvshows,youtube}`
- **Downloads**: `/mnt/downloads`

### Running Services
| Service | URL | Port |
|---------|-----|------|
| Jellyfin | jellyfin.example.com | 8096 |
| qBittorrent | qbittorrent.example.com | 9091 |
| Sonarr | sonarr.example.com | 8989 |
| Radarr | radarr.example.com | 7878 |
| Prowlarr | prowlarr.example.com | 9696 |
| Bazarr | bazarr.example.com | 6767 |
| Youtarr | youtarr.example.com | 3087 |
| SearXNG | searxng.example.com | 4000 |
| Nginx Proxy Manager | nginx.example.com | 81 (admin) |
| AdGuard Home | adguard.example.com | 8053 |
| WireGuard | wireguard.example.com | 51821 |
| Glance dashboard | 192.168.0.10:3001 | 3001 |
| Portainer | portainer.example.com | 9000 |
| MCSManager | mcsmanager.example.com | 23333 |
| Gluetun VPN | — | 8000 (API) |

### VPN Routing
- Gluetun container IP: `172.20.0.5` (NordVPN, United Kingdom)
- All *arr containers + qBittorrent + Bazarr route through Gluetun
- Use `172.20.0.5:<port>` to reach VPN-routed services internally
- Sonarr/Radarr/Prowlarr share Gluetun's network namespace — use `localhost:<port>` between them

## Minecraft Server (ATM9 Lite)
- **Instance UUID**: `e0aed630-8469-4d7f-bce0-cc51789bb578`
- **Instance path**: `/opt/docker/mcsmanager/daemon/data/InstanceData/e0aed630-8469-4d7f-bce0-cc51789bb578/`
- **Modpack**: All The Mods 9 Lite (ATM9 Lite)
- **Loader**: Forge 47.4.0
- **MC version**: 1.20.1
- **Java**: 17 (must be installed manually in daemon container — see below)
- **Port**: 25565
- **Max players**: 3
- **RAM**: -Xms4G -Xmx6G (Aikar's flags)
- **Mods added**: Chunky, TreeHarvester, Collective, OreHarvester

### Java in daemon container
Java 21 is baked into the custom `mcsmanager-daemon-java` image via `mcsmanager-daemon.Dockerfile`.
No manual install needed after restarts. To rebuild after base image updates:
```bash
docker compose build mcsmanager-daemon && docker compose up -d --force-recreate mcsmanager-daemon
```

### Other MCSManager Instances
- `11e002648bc444f8908e32cb4e467fdd` — old/unused instance
- `7248a00894bf46048a46fc2f186c8dc4` — old/unused instance
- `ac690e32-8501-41f9-a54f-f674623f3da1` — old/unused instance

## Install Script
`~/homelab/install.sh` — idempotent, sets up:
- System packages: fastfetch, lazydocker, micro editor, btop, ripgrep, etc.
- Login banner (fastfetch + Docker status on SSH login)
- Docker with log rotation + address pool config
- UFW firewall (SSH, HTTP, HTTPS, WireGuard, Minecraft open; LAN open)
- Unattended security upgrades
- Swap tuning (swappiness=10)
- iGPU permissions for Jellyfin hardware transcoding
- Writes `.env` and starts Docker stack

Run it after a fresh clone:
```bash
cd ~/homelab && bash install.sh
```
Saved config is at `~/homelab/.install.conf` — press Enter to reuse all values.

## Key Facts & Gotchas
- **mem_limit for mcsmanager-daemon**: 8g (Java 6GB heap + Node.js overhead, tuned for 16GB machine)
- **qBittorrent port**: 9091 (not 8080)
- **SESSION.LOCK**: If Minecraft won't start, check for orphaned session.lock: `rm -f .../world/session.lock`
- **Docker daemon.json**: Sets DNS to 1.1.1.1/8.8.8.8, log rotation 10MB x3, address pool 172.20.0.0/12
- **Cloudflare tunnel**: Connects outbound — no port forwarding needed for tunnelled services
- **AdGuard**: Binds to SERVER_IP:53 — update .env if IP changes

## User
- Name: Kaka
- Email: ouaickaka@gmail.com
- Playing ATM9 Lite with missus and a friend (3 players, casual)
- Likes: tech/progression mods, simple setups, not 1000s of items
- Missus: prefers pretty/vanilla
- Friend: vanilla QoL
