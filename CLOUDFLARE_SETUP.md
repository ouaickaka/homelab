# Cloudflare DNS Setup Guide

Move `example.com` from Namecheap DNS to Cloudflare. This gives you DNS-challenge SSL (no port 80 required), better DDoS protection, and proper DDNS support.

---

## Step 1 — Create a Cloudflare account

1. Go to cloudflare.com and create a free account.
2. Click **Add a Site** and enter `example.com`.
3. Select the **Free** plan.

---

## Step 2 — Import existing DNS records

Cloudflare will scan your current Namecheap DNS records and import them automatically. Review the list and confirm they look correct (your existing A records, CNAME etc.).

Make sure you have an **A record** for `@` (or `example.com`) pointing at your public IP.

Add any subdomains you use, e.g.:
| Type | Name | Content |
|------|------|---------|
| A | @ | `your-public-ip` |
| A | docs | `your-public-ip` |
| A | jellyfin | `your-public-ip` |

For services you only want accessible internally (not publicly), do **not** add a DNS record here — access them by LAN IP instead.

---

## Step 3 — Update Namecheap nameservers

Cloudflare will give you two nameservers like:
```
aria.ns.cloudflare.com
bob.ns.cloudflare.com
```

1. Log into **Namecheap** → Domain List → Manage `example.com`
2. Go to **Nameservers** → select **Custom DNS**
3. Enter the two Cloudflare nameservers
4. Save

DNS propagation takes up to 24 hours but usually completes within 30 minutes.

---

## Step 4 — Get a Cloudflare API token (for DNS challenge SSL)

This lets Nginx Proxy Manager renew SSL certs without exposing port 80.

1. Cloudflare dashboard → **My Profile** → **API Tokens**
2. Click **Create Token** → use the **Edit zone DNS** template
3. Set:
   - Permissions: Zone → DNS → Edit
   - Zone Resources: Include → Specific zone → `example.com`
4. Click **Continue to summary** → **Create Token**
5. Copy the token — you only see it once.

---

## Step 5 — Configure Nginx Proxy Manager to use DNS challenge

For each proxy host where you want SSL:

1. Open NPM at `http://SERVER_IP:81`
2. Default login: `admin@example.com` / `changeme` (change immediately)
3. Go to **SSL Certificates** → **Add SSL Certificate** → **Let's Encrypt**
4. Enter your domain (e.g. `*.example.com` for wildcard)
5. Enable **Use DNS Challenge**
6. Select **Cloudflare** as the DNS provider
7. Enter your API token
8. Request certificate

With a wildcard cert (`*.example.com`) you can secure all subdomains with a single cert and never need to open port 80 for cert renewal.

---

## Step 6 — Proxy host setup in NPM

For each service you want publicly accessible (e.g. Jellyfin at `jellyfin.example.com`):

1. **Proxy Hosts** → **Add Proxy Host**
2. Domain: `jellyfin.example.com`
3. Forward to: `jellyfin` (container name) or `SERVER_IP`, port `8096`
4. SSL: select your wildcard cert, enable **Force SSL**, **HTTP/2**
5. Save

For internal-only services (AdGuard, Portainer, Glance), do **not** add proxy hosts — access by LAN IP only.

---

## Cloudflare proxy toggle

In Cloudflare DNS, each record has an orange cloud icon (proxied) or grey cloud (DNS only):
- **Orange (proxied)**: traffic goes through Cloudflare CDN/DDoS protection — good for public services like Jellyfin
- **Grey (DNS only)**: just a DNS lookup, traffic goes directly to your IP — use this if Cloudflare proxy causes issues (some services need direct connections)

For a homelab, grey (DNS only) is usually fine and simpler.

---

---

## Step 7 — Cloudflare Tunnel (zero open ports)

Instead of forwarding ports 80/443 on your router, use a Cloudflare Tunnel. All traffic comes through Cloudflare's edge — your public IP is never exposed.

### Create the tunnel

1. Cloudflare dashboard → **Zero Trust** → **Networks** → **Tunnels**
2. **Create a tunnel** → select **Cloudflared** → name it `homelab`
3. Copy the tunnel **token** (starts with `eyJ...`)
4. Paste it into `.env` as `CLOUDFLARE_TUNNEL_TOKEN=<token>`
5. Start the container: `docker compose up -d cloudflared`

### Configure public hostnames in the tunnel

In the tunnel config → **Public Hostnames** tab, add a route for each public service:

| Subdomain | Domain | Service |
|-----------|--------|---------|
| jellyfin | example.com | `http://nginx-proxy-manager:80` |

All traffic hits NPM first, which routes by hostname to the right container. Add more rows for any other public services.

### NPM proxy host

In NPM, add a proxy host for each public service:
1. **Proxy Hosts** → **Add Proxy Host**
2. Domain: `jellyfin.example.com`
3. Forward to: `jellyfin`, port `8096`
4. SSL: use your wildcard cert, enable **Force SSL**

No ports need to be forwarded on your router. Keep WireGuard for admin access to internal services.

---

## Result

After setup:
- `jellyfin.example.com` → Cloudflare → cloudflared container → NPM → Jellyfin (HTTPS, no open ports)
- Internal services (Portainer, AdGuard, etc.) — LAN or WireGuard only
- SSL certs auto-renew via DNS challenge
- Your public IP is never exposed
