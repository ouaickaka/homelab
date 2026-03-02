#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CURRENT_STEP=0
TOTAL_STEPS=12

# ─── Loguru-style logging ────────────────────────────────────────────────────
log_info()    { echo -e "$(date +%H:%M:%S) | \033[0;36mINFO\033[0m     | $*"; }
log_success() { echo -e "$(date +%H:%M:%S) | \033[0;32mSUCCESS\033[0m  | $*"; }
log_warn()    { echo -e "$(date +%H:%M:%S) | \033[1;33mWARNING\033[0m  | $*"; }
log_error()   { echo -e "$(date +%H:%M:%S) | \033[0;31mERROR\033[0m    | $*"; }
log_step()    {
  CURRENT_STEP=$1
  echo ""
  echo -e "$(date +%H:%M:%S) | \033[1;35mSTEP\033[0m     | [$1/$TOTAL_STEPS] $2"
  echo -e "$(date +%H:%M:%S) | \033[1;35m────\033[0m     | $(printf '─%.0s' $(seq 1 50))"
}

# ─── Error trap ──────────────────────────────────────────────────────────────
cleanup() {
  if [ $? -ne 0 ]; then
    echo ""
    log_error "Install failed at step $CURRENT_STEP/$TOTAL_STEPS"
    log_error "Check the output above for details"
    log_info  "You can safely re-run this script — it's idempotent"
  fi
}
trap cleanup EXIT

# ─── Prompt helpers ──────────────────────────────────────────────────────────
prompt() {
  local prompt_text="$1" default="${2:-}"
  local input
  if [ -n "$default" ]; then
    read -rp "$(echo -e "  \033[0;36m$prompt_text\033[0m [$default]: ")" input
    printf '%s' "${input:-$default}"
  else
    while true; do
      read -rp "$(echo -e "  \033[0;36m$prompt_text\033[0m: ")" input
      [ -n "$input" ] && break
      log_warn "Required — please enter a value."
    done
    printf '%s' "$input"
  fi
}

prompt_secret() {
  local prompt_text="$1"
  local input
  while true; do
    read -rsp "$(echo -e "  \033[0;36m$prompt_text\033[0m: ")" input
    echo ""
    [ -n "$input" ] && break
    log_warn "Required — please enter a value."
  done
  printf '%s' "$input"
}

# ─── Banner ──────────────────────────────────────────────────────────────────
echo -e "\033[1;36m"
cat << 'BANNER'
 __   __  _______  __   __  _______  ___      _______  _______
|  | |  ||       ||  |_|  ||       ||   |    |   _   ||  _    |
|  |_|  ||   _   ||       ||    ___||   |    |  |_|  || |_|   |
|       ||  | |  ||       ||   |___ |   |    |       ||       |
|       ||  |_|  ||       ||    ___||   |___ |       ||  _   |
|   _   ||       || ||_|| ||   |___ |       ||   _   || |_|   |
|__| |__||_______||_|   |_||_______||_______||__| |__||_______|
BANNER
echo -e "\033[0m"
log_info "OptiPlex Homelab Installer"
log_info "This will install Docker, configure SSH, set up firewall,"
log_info "create directories, and start the full homelab stack."
echo ""

# ─── Connectivity check ─────────────────────────────────────────────────────
log_info "Checking internet connectivity..."
if ! curl -s --max-time 5 ifconfig.me > /dev/null 2>&1; then
  log_error "No internet connection detected. Cannot proceed."
  exit 1
fi
log_success "Internet OK"

# ─── Auto-detect values ─────────────────────────────────────────────────────
_detected_ip="$(hostname -I | awk '{print $1}')"
_detected_public_ip="$(curl -s --max-time 5 ifconfig.me 2>/dev/null || echo 'unknown')"
_detected_tz="$(timedatectl show --property=Timezone --value 2>/dev/null || cat /etc/timezone 2>/dev/null || echo 'Europe/London')"
_detected_subnet="$(ip route | awk '/src/ && !/127/ {print $1; exit}')"

echo ""
log_info "Detected values (press Enter to accept defaults):"
echo ""

TZ="$(prompt "Timezone" "$_detected_tz")"
SERVER_IP="$(prompt "Server LAN IP" "$_detected_ip")"
PUBLIC_IP="$(prompt "Public IP" "$_detected_public_ip")"
LAN_SUBNET="$(prompt "LAN subnet (for WireGuard)" "$_detected_subnet")"

echo ""
log_info "NordVPN credentials (from NordVPN dashboard → Manual Setup → OpenVPN):"
OPENVPN_USER="$(prompt "NordVPN service username" "")"
OPENVPN_PASSWORD="$(prompt_secret "NordVPN service password")"
SERVER_REGIONS="$(prompt "VPN server region" "United Kingdom")"

echo ""
log_info "WireGuard UI password:"
_wg_pass="$(prompt_secret "WireGuard web UI password")"

echo ""
log_info "Youtarr credentials:"
YOUTARR_AUTH_USERNAME="$(prompt "Youtarr username" "admin")"
YOUTARR_AUTH_PASSWORD="$(prompt_secret "Youtarr password")"

echo ""
log_info "SSH public key:"
echo "  Paste your public key (from ~/.ssh/id_*.pub on your Mac/PC):"
SSH_PUBLIC_KEY="$(prompt "SSH public key" "")"

echo ""
log_info "Claude Code (Anthropic API key):"
echo "  Get your key from: https://console.anthropic.com/settings/keys"
ANTHROPIC_API_KEY="$(prompt_secret "Anthropic API key")"
echo ""

# ─── Auto-generate secrets ───────────────────────────────────────────────────
YOUTARR_DB_PASSWORD="$(openssl rand -hex 16)"
SEARXNG_SECRET_KEY="$(openssl rand -hex 32)"
PUID="$(id -u)"
PGID="$(id -g)"
VPN_SERVICE_PROVIDER="nordvpn"
COMPOSE_DIR="/opt/docker"
MEDIA_PATH="/mnt/media"
DOWNLOADS_PATH="/mnt/downloads"
CACHE_PATH="/tmp/jellyfin-cache"

# ─── Step 1: System packages ────────────────────────────────────────────────
log_step 1 "Installing system utilities"

sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
  screen tmux btop htop iotop ncdu \
  curl wget git jq tree \
  net-tools dnsutils iperf3 nmap \
  lm-sensors smartmontools \
  openssl ca-certificates \
  rsync unzip zip \
  fail2ban \
  bat fd-find ripgrep \
  duf \
  python3-pip \
  > /dev/null 2>&1

log_success "Core packages installed"
log_info "  Editor:      micro (Ctrl+S save, Ctrl+Q quit — like a normal editor)"
log_info "  Monitoring:  btop, htop, iotop, ncdu, lm-sensors, smartmontools"
log_info "  Network:     nmap, dnsutils, iperf3, net-tools"
log_info "  Search:      ripgrep (rg), fd-find (fdfind), bat (batcat)"
log_info "  Storage:     duf (modern df)"
log_info "  Misc:        screen, tmux, jq, tree, rsync, fail2ban"

# fastfetch (modern neofetch replacement)
if ! command -v fastfetch &>/dev/null; then
  log_info "Installing fastfetch..."
  sudo add-apt-repository -y ppa:zhangsongcui3371/fastfetch > /dev/null 2>&1 || true
  sudo apt-get update -qq
  sudo apt-get install -y fastfetch > /dev/null 2>&1
fi
log_success "fastfetch installed"

# lazydocker (terminal UI for Docker management)
if ! command -v lazydocker &>/dev/null; then
  log_info "Installing lazydocker..."
  LAZYDOCKER_VERSION="$(curl -s https://api.github.com/repos/jesseduffield/lazydocker/releases/latest | jq -r '.tag_name' | tr -d 'v')"
  curl -sL "https://github.com/jesseduffield/lazydocker/releases/download/v${LAZYDOCKER_VERSION}/lazydocker_${LAZYDOCKER_VERSION}_Linux_x86_64.tar.gz" | sudo tar xz -C /usr/local/bin lazydocker
fi
log_success "lazydocker installed"

# micro (modern terminal editor — Ctrl+S save, Ctrl+Q quit, Ctrl+C/V copy/paste)
if ! command -v micro &>/dev/null; then
  log_info "Installing micro editor..."
  curl -fsSL https://getmic.ro | bash > /dev/null 2>&1
  sudo mv micro /usr/local/bin/
fi
log_success "micro editor installed"

# Claude Code (native installer — no Node.js required)
if ! command -v claude &>/dev/null; then
  log_info "Installing Claude Code..."
  curl -fsSL https://claude.ai/install.sh | bash > /dev/null 2>&1
fi
log_success "Claude Code installed"

# Set shell profile: API key + default editor
PROFILE="$HOME/.bash_profile"
[ -f "$HOME/.profile" ] && [ ! -f "$HOME/.bash_profile" ] && PROFILE="$HOME/.profile"

# Default editor → micro (works like a normal text editor)
if ! grep -q 'EDITOR=micro' "$PROFILE" 2>/dev/null; then
  printf '\n# Default editor (micro: Ctrl+S save, Ctrl+Q quit)\nexport EDITOR=micro\nexport VISUAL=micro\n' >> "$PROFILE"
fi
export EDITOR=micro VISUAL=micro
log_success "Default editor set to micro"

# Anthropic API key for Claude Code
if [ -n "$ANTHROPIC_API_KEY" ]; then
  if ! grep -q 'ANTHROPIC_API_KEY' "$PROFILE" 2>/dev/null; then
    printf '\n# Claude Code API key\nexport ANTHROPIC_API_KEY="%s"\n' "$ANTHROPIC_API_KEY" >> "$PROFILE"
  else
    sed -i "s|^export ANTHROPIC_API_KEY=.*|export ANTHROPIC_API_KEY=\"${ANTHROPIC_API_KEY}\"|" "$PROFILE"
  fi
  export ANTHROPIC_API_KEY
  log_success "Anthropic API key written to $PROFILE"
fi

# ─── Step 2: Login banner (fastfetch + Docker status) ───────────────────────
log_step 2 "Configuring login banner"

sudo tee /etc/profile.d/homelab-motd.sh > /dev/null <<'MOTD'
#!/usr/bin/env bash
# Only show on interactive login shells
[ -z "$PS1" ] && return

echo -e "\033[1;36m"
cat << 'BANNER'
 __   __  _______  __   __  _______  ___      _______  _______
|  | |  ||       ||  |_|  ||       ||   |    |   _   ||  _    |
|  |_|  ||   _   ||       ||    ___||   |    |  |_|  || |_|   |
|       ||  | |  ||       ||   |___ |   |    |       ||       |
|       ||  |_|  ||       ||    ___||   |___ |       ||  _   |
|   _   ||       || ||_|| ||   |___ |       ||   _   || |_|   |
|__| |__||_______||_|   |_||_______||_______||__| |__||_______|
BANNER
echo -e "\033[0m"

# fastfetch system overview
if command -v fastfetch &>/dev/null; then
  fastfetch --logo none --structure Title:Separator:OS:Host:Kernel:Uptime:CPU:GPU:Memory:Swap:Disk:LocalIP
fi

# Docker container summary
if command -v docker &>/dev/null && docker info &>/dev/null 2>&1; then
  _running="$(docker ps -q 2>/dev/null | wc -l)"
  _total="$(docker ps -aq 2>/dev/null | wc -l)"
  _stopped=$(( _total - _running ))

  echo ""
  echo -e "\033[1;36m── Docker ──────────────────────────────\033[0m"
  echo -e "  Containers: \033[0;32m${_running} running\033[0m / ${_total} total"
  if [ "$_stopped" -gt 0 ]; then
    echo -e "  Stopped:    \033[0;31m${_stopped}\033[0m"
    docker ps -a --filter "status=exited" --format "              {{.Names}} (exited {{.Status}})" 2>/dev/null
  fi

  # Unhealthy containers
  _unhealthy="$(docker ps --filter "health=unhealthy" --format "{{.Names}}" 2>/dev/null)"
  if [ -n "$_unhealthy" ]; then
    echo -e "  \033[0;31mUnhealthy:\033[0m"
    echo "$_unhealthy" | while read -r c; do echo "              $c"; done
  fi

  echo -e "\033[1;36m────────────────────────────────────────\033[0m"
  echo ""
fi
MOTD
sudo chmod +x /etc/profile.d/homelab-motd.sh

# Disable default Ubuntu MOTD noise (ads, update nags)
sudo chmod -x /etc/update-motd.d/* 2>/dev/null || true

log_success "Login banner configured (fastfetch + Docker status on SSH login)"

# ─── Step 3: Docker ─────────────────────────────────────────────────────────
log_step 3 "Installing Docker"

if ! command -v docker &>/dev/null; then
  log_info "Docker not found, installing..."
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker "$USER"
  log_success "Docker installed"
else
  log_success "Docker already installed"
fi

# Docker daemon config — log rotation + default address pool
sudo mkdir -p /etc/docker
sudo tee /etc/docker/daemon.json > /dev/null <<'DAEMON'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "default-address-pools": [
    { "base": "172.20.0.0/12", "size": 24 }
  ]
}
DAEMON
sudo systemctl restart docker 2>/dev/null || true
log_success "Docker log rotation configured (10MB x 3 per container)"

# ─── Step 4: WireGuard password hash ────────────────────────────────────────
log_step 4 "Generating WireGuard password hash"

WG_PASSWORD_HASH="$(sudo docker run --rm ghcr.io/wg-easy/wg-easy wgpw "$_wg_pass" 2>/dev/null | grep -o "'[^']*'" | tr -d "'" || true)"
if [ -z "$WG_PASSWORD_HASH" ]; then
  log_warn "Docker method failed, falling back to Python bcrypt..."
  sudo apt-get install -y python3-bcrypt 2>/dev/null || sudo pip3 install bcrypt 2>/dev/null
  WG_PASSWORD_HASH="$(python3 -c "import bcrypt, sys; print(bcrypt.hashpw(sys.stdin.buffer.read().strip(), bcrypt.gensalt(12)).decode())" <<< "$_wg_pass")"
fi
log_success "WireGuard hash generated"

# ─── Step 5: SSH ─────────────────────────────────────────────────────────────
log_step 5 "Configuring SSH"

if ! dpkg -s openssh-server &>/dev/null 2>&1; then
  log_info "Installing openssh-server..."
  sudo apt-get install -y openssh-server > /dev/null 2>&1
fi

mkdir -p ~/.ssh
chmod 700 ~/.ssh
# Avoid duplicate keys
if ! grep -qF "$SSH_PUBLIC_KEY" ~/.ssh/authorized_keys 2>/dev/null; then
  echo "$SSH_PUBLIC_KEY" >> ~/.ssh/authorized_keys
  log_info "SSH key added to authorized_keys"
fi
chmod 600 ~/.ssh/authorized_keys

sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
sudo systemctl restart ssh
log_success "SSH configured — password auth disabled, key auth only"

# ─── Step 6: Directories ────────────────────────────────────────────────────
log_step 6 "Creating directories"

sudo mkdir -p \
  "$COMPOSE_DIR"/{gluetun,qbittorrent,prowlarr,sonarr,radarr,bazarr} \
  "$COMPOSE_DIR"/{youtarr/images,youtarr/config,youtarr/jobs,youtarr/database} \
  "$COMPOSE_DIR"/{jellyfin,searxng,nginx,letsencrypt} \
  "$COMPOSE_DIR"/{adguard/work,adguard/conf} \
  "$COMPOSE_DIR"/{wireguard,glance,portainer} \
  "$COMPOSE_DIR"/{crafty/backups,crafty/logs,crafty/servers,crafty/config,crafty/import} \
  "$MEDIA_PATH"/{movies,tvshows,youtube} \
  "$DOWNLOADS_PATH"

sudo chown -R "$USER":"$USER" "$COMPOSE_DIR" "$MEDIA_PATH" "$DOWNLOADS_PATH"
log_success "Directories created under $COMPOSE_DIR, $MEDIA_PATH, $DOWNLOADS_PATH"

# ─── Step 7: Service configs ────────────────────────────────────────────────
log_step 7 "Writing service configs"

# SearXNG
if [ ! -f "$COMPOSE_DIR/searxng/settings.yml" ]; then
  cat > "$COMPOSE_DIR/searxng/settings.yml" <<'SEARXNG'
use_default_settings: true
server:
  limiter: false
  image_proxy: true
ui:
  default_locale: "en"
  query_in_title: true
search:
  safe_search: 0
  autocomplete: "google"
SEARXNG
  log_info "SearXNG settings.yml written"
else
  log_info "SearXNG settings.yml already exists, skipping"
fi

# Glance dashboard
if [ ! -f "$COMPOSE_DIR/glance/glance.yml" ]; then
  mkdir -p "$COMPOSE_DIR/glance"
  cat > "$COMPOSE_DIR/glance/glance.yml" <<GLANCE
theme:
  background-color: 225 14 15
  primary-color: 157 47 65
  contrast-multiplier: 1.1

pages:
  - name: Homelab
    columns:
      - size: small
        widgets:
          - type: group
            widgets:
              - type: clock
                hour-format: 24h
                timezones:
                  - timezone: ${TZ}
                    label: Local
              - type: weather
                location: Wolverhampton, United Kingdom
                units: metric
                hour-format: 24h
                hide-location: false
              - type: calendar

          - type: markets
            markets:
              - symbol: BTC-GBP
                name: Bitcoin
              - symbol: XRP-GBP
                name: XRP
              - symbol: PHGP.L
                name: Gold (GBP)
              - symbol: PHSP.L
                name: Silver (GBP)

          - type: rss
            limit: 10
            collapse-after: 5
            cache: 1h
            feeds:
              - url: https://github.com/glanceapp/glance/releases.atom
                title: Glance Releases
              - url: https://github.com/qdm12/gluetun/releases.atom
                title: Gluetun Releases

      - size: full
        widgets:
          - type: bookmarks
            groups:
              - title: Media Services
                color: 10 70 50
                links:
                  - title: Jellyfin
                    url: http://${SERVER_IP}:8096

              - title: Download Management
                color: 245 60 50
                links:
                  - title: qBittorrent
                    url: http://${SERVER_IP}:9091
                  - title: Prowlarr
                    url: http://${SERVER_IP}:9696
                  - title: Sonarr
                    url: http://${SERVER_IP}:8989
                  - title: Radarr
                    url: http://${SERVER_IP}:7878
                  - title: Bazarr
                    url: http://${SERVER_IP}:6767
                  - title: Youtarr
                    url: http://${SERVER_IP}:3087

              - title: Search
                color: 270 60 50
                links:
                  - title: SearXNG
                    url: http://${SERVER_IP}:4000

              - title: Infrastructure
                color: 200 60 50
                links:
                  - title: AdGuard Home
                    url: http://${SERVER_IP}:8053
                  - title: Portainer
                    url: http://${SERVER_IP}:9000
                  - title: Nginx Proxy
                    url: http://${SERVER_IP}:81
                  - title: WireGuard
                    url: http://${SERVER_IP}:51821
                  - title: Gluetun
                    url: http://${SERVER_IP}:8000

              - title: Game
                color: 120 60 50
                links:
                  - title: CraftyControl
                    url: https://${SERVER_IP}:8443

          - type: docker-containers
            limit: 20
            collapse-after: 10

          - type: videos
            channels:
              - UCxQKHvKbmSzGMvUrVtJYnUA  # Learn Linux TV
              - UCbiGcwDWZjz05njNPrJU7jA  # Techno Tim
              - UCZDfnUn74N0WeAPvMqTOrtA  # TechHut
              - UCOk-gHyjcWZNj3Br4oxwh0A  # Craft Computing
            limit: 15
            collapse-after: 5
GLANCE
  log_info "Glance dashboard config written"
else
  log_info "Glance config already exists, skipping"
fi

log_success "Service configs ready"

# ─── Step 8: UFW Firewall ───────────────────────────────────────────────────
log_step 8 "Configuring firewall"

sudo apt-get install -y ufw > /dev/null 2>&1
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp comment "SSH"
sudo ufw allow 80/tcp comment "HTTP"
sudo ufw allow 443/tcp comment "HTTPS"
sudo ufw allow 51820/udp comment "WireGuard"
sudo ufw allow 25500:25600/tcp comment "Minecraft"
sudo ufw allow from "${LAN_SUBNET}" comment "LAN"
echo "y" | sudo ufw enable
log_success "Firewall enabled — LAN open, WAN restricted to SSH/HTTP/HTTPS/WG/MC"

# ─── Step 9: Unattended upgrades ────────────────────────────────────────────
log_step 9 "Configuring automatic security updates"

sudo apt-get install -y unattended-upgrades > /dev/null 2>&1
sudo tee /etc/apt/apt.conf.d/20auto-upgrades > /dev/null <<'AUTOUPGRADE'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
AUTOUPGRADE
log_success "Unattended security upgrades enabled"

# ─── Step 10: Swap tuning ───────────────────────────────────────────────────
log_step 10 "Tuning swap"

if ! grep -q 'vm.swappiness' /etc/sysctl.d/99-homelab.conf 2>/dev/null; then
  sudo tee /etc/sysctl.d/99-homelab.conf > /dev/null <<'SYSCTL'
vm.swappiness=10
vm.vfs_cache_pressure=50
SYSCTL
  sudo sysctl --system > /dev/null 2>&1
fi
log_success "Swap tuned (swappiness=10, vfs_cache_pressure=50)"

# ─── Step 11: Intel iGPU permissions ────────────────────────────────────────
log_step 11 "Configuring iGPU access for Jellyfin"

if [ -d /dev/dri ]; then
  sudo usermod -aG render "$USER" 2>/dev/null || true
  sudo usermod -aG video "$USER" 2>/dev/null || true
  log_success "iGPU access configured (/dev/dri available — Intel Quick Sync ready)"
else
  log_warn "No /dev/dri found — Jellyfin will use software transcoding"
fi

# ─── Step 12: Write .env + Start stack ───────────────────────────────────────
log_step 12 "Writing .env and starting stack"

# Escape $ in bcrypt hashes for Docker Compose .env format
_wg_hash_escaped="${WG_PASSWORD_HASH//\$/\$\$}"
_openvpn_pass_escaped="${OPENVPN_PASSWORD//\$/\$\$}"
{
  printf 'TZ=%s\n' "$TZ"
  printf 'PUID=%s\n' "$PUID"
  printf 'PGID=%s\n' "$PGID"
  printf 'SERVER_IP=%s\n' "$SERVER_IP"
  printf 'PUBLIC_IP=%s\n' "$PUBLIC_IP"
  printf 'LAN_SUBNET=%s\n' "$LAN_SUBNET"
  printf 'COMPOSE_DIR=%s\n' "$COMPOSE_DIR"
  printf 'MEDIA_PATH=%s\n' "$MEDIA_PATH"
  printf 'DOWNLOADS_PATH=%s\n' "$DOWNLOADS_PATH"
  printf 'CACHE_PATH=%s\n' "$CACHE_PATH"
  printf 'VPN_SERVICE_PROVIDER=%s\n' "$VPN_SERVICE_PROVIDER"
  printf 'OPENVPN_USER=%s\n' "$OPENVPN_USER"
  printf 'OPENVPN_PASSWORD=%s\n' "$_openvpn_pass_escaped"
  printf 'SERVER_REGIONS=%s\n' "$SERVER_REGIONS"
  printf 'WG_PASSWORD_HASH=%s\n' "$_wg_hash_escaped"
  printf 'YOUTARR_DB_PASSWORD=%s\n' "$YOUTARR_DB_PASSWORD"
  printf 'YOUTARR_AUTH_USERNAME=%s\n' "$YOUTARR_AUTH_USERNAME"
  printf 'YOUTARR_AUTH_PASSWORD=%s\n' "$YOUTARR_AUTH_PASSWORD"
  printf 'SEARXNG_SECRET_KEY=%s\n' "$SEARXNG_SECRET_KEY"
} > "$SCRIPT_DIR/.env"
log_success ".env written"

# Pull all images first for cleaner startup
log_info "Pulling Docker images (this may take a while on first run)..."
sudo docker compose -f "$SCRIPT_DIR/docker-compose.yml" --env-file "$SCRIPT_DIR/.env" pull 2>&1 | tail -1
log_success "Images pulled"

log_info "Starting stack..."
sudo docker compose -f "$SCRIPT_DIR/docker-compose.yml" --env-file "$SCRIPT_DIR/.env" up -d

# ─── Done ────────────────────────────────────────────────────────────────────
echo ""
echo -e "\033[1;32m"
cat << 'DONE'
 __   __  _______  __   __  _______  ___      _______  _______
|  | |  ||       ||  |_|  ||       ||   |    |   _   ||  _    |
|  |_|  ||   _   ||       ||    ___||   |    |  |_|  || |_|   |
|       ||  | |  ||       ||   |___ |   |    |       ||       |
|       ||  |_|  ||       ||    ___||   |___ |       ||  _   |
|   _   ||       || ||_|| ||   |___ |       ||   _   || |_|   |
|__| |__||_______||_|   |_||_______||_______||__| |__||_______|
DONE
echo -e "\033[0m"
log_success "Install complete!"
echo ""
log_info "Services:"
echo "  Jellyfin         http://${SERVER_IP}:8096"
echo "  qBittorrent      http://${SERVER_IP}:9091"
echo "  Sonarr           http://${SERVER_IP}:8989"
echo "  Radarr           http://${SERVER_IP}:7878"
echo "  Prowlarr         http://${SERVER_IP}:9696"
echo "  Bazarr           http://${SERVER_IP}:6767"
echo "  Youtarr          http://${SERVER_IP}:3087"
echo "  SearXNG          http://${SERVER_IP}:4000"
echo "  Nginx Proxy Mgr  http://${SERVER_IP}:81    (admin@example.com / changeme)"
echo "  AdGuard Home     http://${SERVER_IP}:8053  (setup wizard on first boot)"
echo "  WireGuard        http://${SERVER_IP}:51821"
echo "  Glance           http://${SERVER_IP}:3001"
echo "  Portainer        http://${SERVER_IP}:9000  (create admin within 5 min)"
echo "  CraftyControl    https://${SERVER_IP}:8443"
echo ""
log_info "SSH: ssh $(whoami)@${SERVER_IP}"
log_info "Claude Code: claude"
log_info "Lazy Docker: lazydocker"
log_info "System info: fastfetch"
echo ""
