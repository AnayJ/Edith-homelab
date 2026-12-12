
#!/bin/bash

set -Eeuo pipefail

echo "======================================"
echo "        EDITH HOMELAB INSTALLER"
echo "======================================"

# Must run as root
if [ "$EUID" -ne 0 ]; then
    echo "Please run:"
    echo "sudo ./scripts/install.sh"
    exit 1
fi

# Locate this repository
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

EDITH_DIR="/opt/edith"
DATA_DIR="$EDITH_DIR/data"

SERVICES=(
    "battery-api"
    "homepage"
    "immich"
    "nextcloud"
    "portainer"
    "uptime-kuma"
    "gitea"
    "glances"
)

echo ""
echo "Repository: $REPO_DIR"
echo "Data directory: $DATA_DIR"

# --------------------------------------
# 1. Prerequisites
# --------------------------------------

echo ""
echo "[1/7] Installing prerequisites..."

apt update

apt install -y \
    git \
    curl \
    ca-certificates \
    gnupg \
    openssh-server

systemctl enable --now ssh

# --------------------------------------
# 2. Tailscale installation and login
# --------------------------------------

echo ""
echo "[2/7] Installing Tailscale..."

if ! command -v tailscale >/dev/null 2>&1; then
    curl -fsSL https://tailscale.com/install.sh | sh
else
    echo "Tailscale is already installed."
fi

systemctl enable --now tailscaled

echo ""
echo "======================================"
echo "       TAILSCALE AUTHENTICATION"
echo "======================================"

# Initiate authentication if not already connected
if ! tailscale ip -4 >/dev/null 2>&1; then
    echo ""
    echo "Starting Tailscale login..."
    echo "Open the authentication URL shown below."
    echo ""

    tailscale up || true
fi

# Wait for authentication and IP assignment
TAILSCALE_IP=""

for attempt in $(seq 1 120); do
    TAILSCALE_IP="$(tailscale ip -4 2>/dev/null | head -n 1 || true)"

    if [ -n "$TAILSCALE_IP" ]; then
        break
    fi

    if [ "$attempt" -eq 1 ]; then
        echo "Waiting for Tailscale authentication..."
        echo "Complete the login in your browser."
    fi

    sleep 5
done

if [ -z "$TAILSCALE_IP" ]; then
    echo ""
    echo "ERROR: Tailscale authentication was not completed."
    echo "Run 'sudo tailscale up' and authenticate, then rerun this installer."
    exit 1
fi

echo ""
echo "Tailscale connected successfully."
echo "Edith Tailscale IP: $TAILSCALE_IP"

# Save the Tailscale IP for reference
mkdir -p "$EDITH_DIR"
echo "$TAILSCALE_IP" > "$EDITH_DIR/tailscale-ip"
chmod 644 "$EDITH_DIR/tailscale-ip"

# --------------------------------------
# 3. Docker
# --------------------------------------

echo ""
echo "[3/7] Installing Docker..."

if command -v docker >/dev/null 2>&1; then
    echo "Docker is already installed."
else
    curl -fsSL https://get.docker.com | sh
fi

systemctl enable docker
systemctl start docker

# --------------------------------------
# 4. Edith directories
# --------------------------------------

echo ""
echo "[4/7] Creating Edith data directories..."

mkdir -p \
    "$DATA_DIR/immich/library" \
    "$DATA_DIR/immich/postgres" \
    "$DATA_DIR/nextcloud" \
    "$DATA_DIR/uptime-kuma" \
    "$DATA_DIR/gitea"

# --------------------------------------
# 5. Docker network
# --------------------------------------

echo ""
echo "[5/7] Configuring Docker network..."

if docker network inspect homelab >/dev/null 2>&1; then
    echo "Docker network 'homelab' already exists."
else
    docker network create \
        --driver bridge \
        --subnet 172.20.0.0/16 \
        homelab
fi

# --------------------------------------
# 6. Immich configuration
# --------------------------------------

echo ""
echo "[6/7] Configuring Immich..."

IMMICH_DIR="$REPO_DIR/docker/immich"
IMMICH_ENV="$IMMICH_DIR/.env"

if [ -f "$IMMICH_ENV" ]; then
    echo "Immich .env already exists."
else
    read -rsp "Enter Immich PostgreSQL password: " DB_PASSWORD
    echo ""

    if [ -z "$DB_PASSWORD" ]; then
        echo "ERROR: Password cannot be empty."
        exit 1
    fi

    cat > "$IMMICH_ENV" <<EOF
UPLOAD_LOCATION=/opt/edith/data/immich/library
DB_DATA_LOCATION=/opt/edith/data/immich/postgres
TZ=Asia/Kolkata
IMMICH_VERSION=v3
DB_PASSWORD=$DB_PASSWORD
DB_USERNAME=postgres
DB_DATABASE_NAME=immich
EOF

    chmod 600 "$IMMICH_ENV"

    echo "Immich configuration created."
fi

# --------------------------------------
# 7. Deploy services
# --------------------------------------

echo ""
echo "[7/7] Deploying Edith services..."

# Preflight check
for SERVICE in "${SERVICES[@]}"; do
    SERVICE_DIR="$REPO_DIR/docker/$SERVICE"

    if [ ! -f "$SERVICE_DIR/docker-compose.yml" ]; then
        echo "ERROR: Missing Compose file for $SERVICE"
        echo "Expected:"
        echo "$SERVICE_DIR/docker-compose.yml"
        exit 1
    fi
done

echo "All Compose files found."

for SERVICE in "${SERVICES[@]}"; do
    SERVICE_DIR="$REPO_DIR/docker/$SERVICE"

    echo ""
    echo "--------------------------------------"
    echo "Deploying: $SERVICE"
    echo "--------------------------------------"

    docker compose \
        -f "$SERVICE_DIR/docker-compose.yml" \
        up -d --build

    echo "$SERVICE deployed."
done

# --------------------------------------
# Verification
# --------------------------------------

echo ""
echo "======================================"
echo "       EDITH INSTALLATION COMPLETE"
echo "======================================"

echo ""
echo "Docker:"
docker --version

echo ""
echo "Docker Compose:"
docker compose version

echo ""
echo "Tailscale:"
tailscale status

echo ""
echo "Edith Tailscale IP:"
echo "$TAILSCALE_IP"

echo ""
echo "Docker network:"
docker network inspect homelab \
    --format 'Name: {{.Name}} | Driver: {{.Driver}} | Subnet: {{range .IPAM.Config}}{{.Subnet}}{{end}}'

echo ""
echo "Running containers:"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "======================================"
echo "       EDITH IS READY"
echo "======================================"

echo ""
echo "Access your services using:"
echo "http://$TAILSCALE_IP:<SERVICE_PORT>"
echo ""
echo "SSH:"
echo "ssh $(logname 2>/dev/null || echo '<ubuntu-user>')@$TAILSCALE_IP"
echo ""
echo "Tailscale IP saved at: $EDITH_DIR/tailscale-ip"
echo ""
