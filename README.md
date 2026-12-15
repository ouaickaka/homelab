> **Retired:** this homelab is no longer running. The repository is kept as a reference for the setup and the installer.

# Homelab

Ubuntu Server 24.04 LTS.

17 Docker containers: media automation, VPN-protected downloads, reverse proxy, DNS ad-blocking, Minecraft, and more.

---

## Quick Start

```bash
git clone git@github.com:ouaickaka/homelab.git
cd homelab
chmod +x install.sh
sudo ./install.sh
```

That's it. The script handles everything: packages, Docker, SSH, firewall, configs, and starts the stack.

---

## Services

### VPN-Protected (Behind Gluetun)

All traffic routes through NordVPN. If the VPN drops, internet access cuts off (kill switch).

| Service | Port | Purpose |
|---------|------|---------|
| qBittorrent | 9091 | Torrent client |
| Prowlarr | 9696 | Indexer manager |
| Sonarr | 8989 | TV show automation |
| Radarr | 7878 | Movie automation |
| Bazarr | 6767 | Subtitle automation |
| Youtarr | 3087 | YouTube downloader |
| FlareSolverr | 8191 | Cloudflare bypass (internal) |

### Media

| Service | Port | Purpose |
|---------|------|---------|
| Jellyfin | 8096 / 8920 | Media streaming (Intel Quick Sync HW transcode) |

### Search

| Service | Port | Purpose |
|---------|------|---------|
| SearXNG | 4000 | Self-hosted search engine |

### Infrastructure

| Service | Port | Purpose |
|---------|------|---------|
| Nginx Proxy Manager | 80/443 (public), 81 (admin) | Reverse proxy + SSL |
| AdGuard Home | 8053 (UI), 53 (DNS) | Network-wide ad blocker |
| WireGuard (wg-easy) | 51820/udp, 51821 (UI) | Remote access VPN |
| Glance | 3001 | Dashboard |
| Portainer | 9000 | Container management |
| Watchtower | — | Auto-updates at 4am daily |

### Game

| Service | Port | Purpose |
|---------|------|---------|
| Minecraft (Fabric) | 25565 | Modded Java Edition server |

---

## What install.sh Does

| Step | Action |
|------|--------|
| 1 | System packages (btop, htop, ripgrep, duf, fail2ban, etc.) + fastfetch + lazydocker + micro editor + Claude Code |
| 2 | Login banner (ASCII art + fastfetch + Docker status on every SSH login) |
| 3 | Docker + daemon config (log rotation 10MB x 3, address pools) |
| 4 | WireGuard bcrypt password hash generation |
| 5 | SSH key auth, password auth disabled |
| 6 | Directory structure under /opt/docker, /mnt/media, /mnt/downloads |
| 7 | Service configs (SearXNG settings.yml, Glance dashboard) |
| 8 | UFW firewall (LAN open, WAN restricted to SSH/HTTP/HTTPS/WG/MC) |
| 9 | Unattended security upgrades |
| 10 | Swap tuning (swappiness=10) |
| 11 | Intel iGPU permissions for Jellyfin Quick Sync |
| 12 | Write .env, pull images, start stack |

---

## Post-Install Setup

### Nginx Proxy Manager
Default login: `admin@example.com` / `changeme`. Change immediately.

### AdGuard Home
Setup wizard runs on first boot at port 3000.

### Portainer
Create an admin account within 5 minutes of first start or it locks out.

### Jellyfin Libraries
- Movies: `/media/movies`
- TV Shows: `/media/tvshows`
- YouTube: `/media/youtube`

### Prowlarr -> Sonarr/Radarr
1. Prowlarr -> Settings -> Apps
2. Add Sonarr: host `gluetun`, port `8989` + API key from Sonarr -> Settings -> General
3. Add Radarr: host `gluetun`, port `7878` + API key from Radarr -> Settings -> General

### Sonarr/Radarr Download Client
- Add qBittorrent: host `gluetun`, port `9091`
- Root folders: `/tv` (Sonarr), `/movies` (Radarr)

### Bazarr
- Sonarr URL: `http://gluetun:8989`
- Radarr URL: `http://gluetun:7878`

### Minecraft (Fabric)
Connect from the Minecraft launcher: `<SERVER_IP>:25565`

**Adding mods:**
```bash
# Drop .jar files into the mods folder and restart
cp my-mod.jar /opt/docker/minecraft/data/mods/
docker restart minecraft
docker logs -f minecraft   # watch it load
```

**Updating Minecraft or Fabric loader version:**
Edit `docker-compose.yml` and change `VERSION` / `FABRIC_LOADER_VERSION`, then:
```bash
docker compose up -d minecraft
```

**World / config files:** `/opt/docker/minecraft/data/`

---

## Remote Access

Access the server from anywhere with `ssh homelab`.

### 1. DNS Record

Add an A record for your domain pointing to your public IP:

```
homelab.example.com → your.public.ip
```

### 2. Router Port Forward

Forward port 22 on your TP-Link router to the server's LAN IP (`192.168.0.x:22`).

### 3. SSH Config (on your MacBook)

Add to `~/.ssh/config`:

```
Host homelab
    HostName homelab.example.com
    User youruser
    IdentityFile ~/.ssh/id_ed25519
    # Services bound to SERVER_IP (LAN only)
    LocalForward 81    192.168.0.10:81      # Nginx Proxy Manager (admin)
    LocalForward 3000  192.168.0.10:3000    # AdGuard (setup wizard)
    LocalForward 8053  192.168.0.10:8053    # AdGuard (UI)
    LocalForward 9000  192.168.0.10:9000    # Portainer
    LocalForward 3001  192.168.0.10:3001    # Glance dashboard
    LocalForward 51821 192.168.0.10:51821   # WireGuard UI
    LocalForward 4000  192.168.0.10:4000    # SearXNG
    # Services bound to all interfaces
    LocalForward 8096  localhost:8096        # Jellyfin
    LocalForward 9091  localhost:9091        # qBittorrent
    LocalForward 9696  localhost:9696        # Prowlarr
    LocalForward 8989  localhost:8989        # Sonarr
    LocalForward 7878  localhost:7878        # Radarr
    LocalForward 6767  localhost:6767        # Bazarr
    LocalForward 3087  localhost:3087        # Youtarr
```

Then from anywhere:

```bash
ssh homelab
```

All services are then available at `http://localhost:<port>` on your Mac — no ports exposed to the internet except SSH.

---

## Maintenance

```bash
# All containers
docker compose ps
docker compose logs -f

# Single service
docker compose logs -f sonarr
docker restart sonarr

# Update all images manually (Watchtower does this daily at 4am)
docker compose pull && docker compose up -d

# Terminal Docker UI
lazydocker

# Edit files (Ctrl+S save, Ctrl+Q quit)
micro /path/to/file

# AI assistant
claude

# System overview
fastfetch

# Disk usage (modern df)
duf
```

---

## Troubleshooting

**VPN not connecting (TLS handshake failure)**
```bash
docker logs gluetun --tail 20
rm /opt/docker/gluetun/servers.json
docker restart gluetun
```

**Services behind Gluetun unreachable**
- From browser: `http://<SERVER_IP>:<port>`
- Container-to-container: use `gluetun` as hostname, e.g. `http://gluetun:8989`

**Youtarr can't reach database**
- `youtarr-db` has static IP `172.20.1.10` to bypass Gluetun's DNS
- If you recreate the network, verify this IP hasn't changed

**Firewall blocking containers**
```bash
sudo ufw allow in on docker0 from 172.20.0.0/16 comment "Docker containers"
sudo ufw reload
```

---

## Hardware Notes

- **Media storage**: External drive (2-4TB recommended), mount via `/etc/fstab` to `/mnt/media`
- **iGPU**: Intel Quick Sync supported for Jellyfin hardware transcoding if available
- **Memory**: 16GB+ recommended to run all containers with configured limits

---

## Cloudflare DNS + SSL

See [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md) for migrating from Namecheap DNS to Cloudflare and configuring NPM with DNS challenge SSL.

---

## Previous Setup

The old CachyOS/Podman stack (61 services including AI/LLM) is available in git history before this commit.
