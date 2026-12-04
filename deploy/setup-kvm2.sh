#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/panchayagnam"
REPO_URL="https://github.com/sanjeevreddyneelam8-code/panchayagnam-trading.git"
DOMAIN="${1:-api.panchayagnam.com}"
EMAIL="customersupport@panchayagnam.com"

echo "==> [1/6] Installing required packages (git, nginx, certbot, curl, ufw)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y git curl ca-certificates gnupg lsb-release nginx certbot python3-certbot-nginx ufw openssl dnsutils

if ! command -v docker >/dev/null 2>&1; then
  echo "==> Installing Docker Engine & Compose plugin..."
  curl -fsSL https://get.docker.com | sh
fi
systemctl enable --now docker

echo "==> [2/6] Configuring firewall (SSH 22, HTTP 80, HTTPS 443)..."
ufw allow 22/tcp >/dev/null 2>&1 || true
ufw allow 80/tcp >/dev/null 2>&1 || true
ufw allow 443/tcp >/dev/null 2>&1 || true
ufw --force enable >/dev/null 2>&1 || true

echo "==> [3/6] Fetching latest Panchayagnam repository..."
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch origin
  git -C "$APP_DIR" reset --hard origin/main
else
  rm -rf "$APP_DIR"
  git clone --depth 1 "$REPO_URL" "$APP_DIR"
fi

SERVER_IP="$(curl -4 -fsS https://api.ipify.org || hostname -I | awk '{print $1}')"
echo "==> Detected server public IPv4: $SERVER_IP"

ENV_FILE="$APP_DIR/.env"
if [ ! -f "$ENV_FILE" ]; then
  echo "==> [4/6] Generating secure production .env at $ENV_FILE..."
  DB_ROOT_PW="$(openssl rand -hex 20)"
  DB_PW="$(openssl rand -hex 20)"
  JWT_HEX="$(openssl rand -hex 48)"
  ENC_B64="$(openssl rand -base64 32)"
  cat > "$ENV_FILE" <<EOF
DB_NAME=panchayagnam
DB_USER=py_user
DB_ROOT_PASSWORD=$DB_ROOT_PW
DB_PASSWORD=$DB_PW
JWT_SECRET=$JWT_HEX
JWT_EXPIRATION_MS=86400000
BROKER_ENCRYPTION_KEY=$ENC_B64
ALLOW_LEGACY_PLAINTEXT=true
PAPER_TRADING_ENABLED=false
LIVE_TRADING_ENABLED=true
TRADING_STATIC_IP=$SERVER_IP
TWOFACTOR_ENABLED=false
TWOFACTOR_API_KEY=
FAST2SMS_ENABLED=false
FAST2SMS_API_KEY=
TWILIO_ENABLED=false
SPRING_MAIL_USERNAME=customersupport@panchayagnam.com
SPRING_MAIL_PASSWORD=
ADMIN_SETUP_SECRET=
CORS_ALLOWED_ORIGINS=https://www.panchayagnam.com,https://panchayagnam.com,https://sanjeevreddyneelam8-code.github.io,http://localhost:*,http://127.0.0.1:*
EOF
  chmod 600 "$ENV_FILE"
else
  echo "==> [4/6] Keeping existing $ENV_FILE (updating TRADING_STATIC_IP=$SERVER_IP)."
  sed -i "s|^TRADING_STATIC_IP=.*|TRADING_STATIC_IP=$SERVER_IP|" "$ENV_FILE"
  CUR_ENC="$(grep '^BROKER_ENCRYPTION_KEY=' "$ENV_FILE" | cut -d= -f2- || true)"
  if echo "$CUR_ENC" | grep -Eq '^[0-9a-fA-F]{64}$'; then
    NEW_B64="$(openssl rand -base64 32)"
    sed -i "s|^BROKER_ENCRYPTION_KEY=.*|BROKER_ENCRYPTION_KEY=$NEW_B64|" "$ENV_FILE"
    echo "==> Upgraded BROKER_ENCRYPTION_KEY to valid 32-byte Base64."
  fi
fi

echo "==> [5/6] Building & starting MySQL 8.0 + Spring Boot backend..."
docker compose -f "$APP_DIR/deploy/docker-compose.kvm2.yml" --env-file "$ENV_FILE" up -d --build

echo "==> Waiting for Spring Boot on 127.0.0.1:8083..."
BACKEND_UP=0
for i in $(seq 1 40); do
  if curl -fsS http://127.0.0.1:8083/api/v1/market/mode >/dev/null 2>&1; then
    echo ""
    echo "==> Backend UP! /api/v1/market/mode:"
    curl -fsS http://127.0.0.1:8083/api/v1/market/mode
    echo ""
    BACKEND_UP=1
    break
  fi
  printf "."
  sleep 3
done
if [ "$BACKEND_UP" -ne 1 ]; then
  echo ""
  echo "==> Backend did not respond yet; recent container logs:"
  docker logs --tail 40 panchayagnam-core || true
fi

echo "==> [6/6] Configuring Nginx reverse proxy for $DOMAIN..."
cat > "/etc/nginx/sites-available/$DOMAIN" <<EOF
server {
    listen 80;
    server_name $DOMAIN;

    client_max_body_size 20M;

    location / {
        proxy_pass http://127.0.0.1:8083;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 120s;
        proxy_connect_timeout 30s;
    }
}
EOF

ln -sf "/etc/nginx/sites-available/$DOMAIN" "/etc/nginx/sites-enabled/$DOMAIN"
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx

RESOLVED_IP="$(dig +short A "$DOMAIN" @1.1.1.1 | tail -n1 || true)"
if [ "$RESOLVED_IP" = "$SERVER_IP" ]; then
  echo "==> DNS $DOMAIN resolves to $SERVER_IP! Provisioning free HTTPS SSL..."
  certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos -m "$EMAIL" --redirect || true
  echo "==> DONE! Backend HTTPS URL: https://$DOMAIN"
else
  echo ""
  echo "==> IMPORTANT NEXT STEP:"
  echo "    In GoDaddy DNS, point A record '$DOMAIN' -> '$SERVER_IP' (currently resolves to: '${RESOLVED_IP:-none}')."
  echo "    Once GoDaddy DNS updates (~2-5 mins), run this 1 command to enable HTTPS SSL:"
  echo "    certbot --nginx -d $DOMAIN --non-interactive --agree-tos -m $EMAIL --redirect"
fi
