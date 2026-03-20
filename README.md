# Homelab

Ubuntu Server 24.04 LTS on **OptiPlex 3070 Micro** (i3-9100, 16GB RAM, NVMe M.2 2230).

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
| CraftyControl | 8443 | Minecraft server manager |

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
    User kaka
    IdentityFile ~/.ssh/id_ed25519
    # Uncomment to auto-tunnel service UIs on connect
    # LocalForward 9000 localhost:9000   # Portainer
    # LocalForward 8096 localhost:8096   # Jellyfin
    # LocalForward 81   localhost:81     # Nginx Proxy Manager
    # LocalForward 8053 localhost:8053   # AdGuard Home
    # LocalForward 9091 localhost:9091   # qBittorrent
```

Then from anywhere:

```bash
ssh homelab
```

With tunnels uncommented, `http://localhost:9000` on your MacBook opens Portainer on the server — no ports exposed to the internet except SSH.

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

- **NVMe**: M.2 2230 slot (not 2280). Recommended: WD SN740 or Sabrent Rocket Nano 512GB/1TB
- **Media storage**: USB 3.0 external drive (2-4TB), mount via `/etc/fstab` to `/mnt/media`
- **iGPU**: Intel UHD 630 with Quick Sync for Jellyfin hardware transcoding (near-zero CPU usage)
- **Memory**: 16GB is sufficient for all 17 containers with the configured limits

---

## Cloudflare DNS + SSL

See [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md) for migrating from Namecheap DNS to Cloudflare and configuring NPM with DNS challenge SSL.

---

## Previous Setup

The old CachyOS/Podman stack (61 services including AI/LLM) is available in git history before this commit.
