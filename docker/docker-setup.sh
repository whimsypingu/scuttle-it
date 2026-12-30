
#!/usr/bin/env bash
set -euo pipefail

REPO="whimsypingu/scuttle-it"
BRANCH="main"

INSTALL_DIR="${HOME}/stacks/scuttle"

echo "Setting up Scuttle..."

# 1. Create installation directory
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# 2. Download Docker Compose configuration from the indicated branch
COMPOSE_URL="https://raw.githubusercontent.com/${REPO}/${BRANCH}/docker/docker-compose.yml"
TEMP_FILE="${INSTALL_DIR}/docker-compose.yml.tmp"

if ! curl -fsSL --retry 3 "$COMPOSE_URL" -o "$TEMP_FILE"; then
    rm -f "$TEMP_FILE"
    echo "Error: Failed to download Docker Compose configuration." >&2
    echo "Please check your internet connection and try again." >&2
    exit 1
fi

mv "$TEMP_FILE" docker-compose.yml

# 3. Detect current user and group IDs
PUID="$(id -u)"
PGID="$(id -g)"

# 4. Generate .env if it doesn't already exist
if [[ ! -f .env ]]; then
    cat > .env <<EOF
PUID=${PUID}
PGID=${PGID}
HOST_DATA_DIR=./data
TUNNEL_TOKEN=
EOF
    echo "Created .env"
else
    echo "Existing .env found; preserving it."
fi

# 5. Load configured data directory and IDs
set -a
source .env
set +a

HOST_DATA_DIR="${HOST_DATA_DIR:-./data}"
PUID="${PUID:-10001}"
PGID="${PGID:-10001}"

# 6. Create persistent data directory
mkdir -p "$HOST_DATA_DIR"

# 7. Set ownership
echo "Setting permissions on '$HOST_DATA_DIR' so Scuttle can save its data..."
sudo chown -R "${PUID}:${PGID}" "$HOST_DATA_DIR"

echo ""
echo "Scuttle setup complete!"
echo "Installation directory: $INSTALL_DIR"
echo "Data directory: $HOST_DATA_DIR"
echo ""
echo "========================================"
echo "Getting started"
echo "========================================"
echo ""
echo "1. Navigate to your Scuttle installation:"
echo "   cd \"$INSTALL_DIR\""
echo ""
echo "2. Start Scuttle:"
echo "   docker compose pull"
echo "   docker compose up -d"
echo ""
echo "3. Open Scuttle in your browser:"
echo "   http://localhost:8000"
echo ""
echo "Cloudflare Tunnel (optional):"
echo "   1. Add your Cloudflare Tunnel token to .env:"
echo "      nano .env"
echo "   2. Start Scuttle with the tunnel enabled:"
echo "      docker compose --profile tunnel up -d"
echo ""
echo "Useful commands:"
echo "   docker compose ps                  # Check service status"
echo "   docker compose logs -f              # View logs"
echo "   docker compose down                 # Stop Scuttle"
echo "   docker compose pull && docker compose up -d  # Update Scuttle"
echo ""
echo "========================================"
