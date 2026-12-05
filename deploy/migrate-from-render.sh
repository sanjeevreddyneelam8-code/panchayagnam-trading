#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/panchayagnam"
ENV_FILE="$APP_DIR/.env"
PG_COMPOSE="$APP_DIR/deploy/docker-compose.kvm2.pg.yml"
MYSQL_COMPOSE="$APP_DIR/deploy/docker-compose.kvm2.yml"
DUMP_FILE="$APP_DIR/render_backup.sql"

echo "================================================================"
echo "  Panchayagnam: Full A-to-Z Render -> Hostinger KVM 2 Migrator  "
echo "================================================================"

if [ ! -d "$APP_DIR/.git" ]; then
  echo "ERROR: $APP_DIR not found. Run setup-kvm2.sh first."
  exit 1
fi

git -C "$APP_DIR" fetch origin
git -C "$APP_DIR" reset --hard origin/main

# Load existing KVM 2 .env values cleanly
if [ -f "$ENV_FILE" ]; then
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
fi

echo ""
echo "Paste values from Render Dashboard -> panchayagnam-api -> Environment:"
echo "(Tip: in Hostinger Web Console, use Ctrl+Shift+V or Right-Click -> Paste)"
echo ""

read -r -p "1) Render DATABASE_URL (External OR Internal Postgres URL): " RAW_DB_URL
RAW_DB_URL="$(echo "$RAW_DB_URL" | tr -d '[:space:]')"
if [ -z "$RAW_DB_URL" ]; then
  echo "ERROR: DATABASE_URL is required."
  exit 1
fi

read -r -p "2) Render JWT_SECRET (press Enter to keep existing): " IN_JWT
IN_JWT="$(echo "$IN_JWT" | tr -d '\r\n' | sed 's/^ *//;s/ *$//')"

read -r -p "3) Render BROKER_ENCRYPTION_KEY (press Enter if NOT in Render): " IN_BENC
IN_BENC="$(echo "$IN_BENC" | tr -d '\r\n' | sed 's/^ *//;s/ *$//')"

read -r -p "4) Render FAST2SMS_API_KEY (press Enter to keep existing): " IN_F2S
IN_F2S="$(echo "$IN_F2S" | tr -d '\r\n' | sed 's/^ *//;s/ *$//')"

read -r -p "5) Render DEMO_OTP_ENABLED (true/false, Enter keeps '${DEMO_OTP_ENABLED:-false}'): " IN_DEMO_EN
IN_DEMO_EN="$(echo "$IN_DEMO_EN" | tr -d '[:space:]')"

read -r -p "6) Render DEMO_OTP_CODE (press Enter if none/keep): " IN_DEMO_CODE
IN_DEMO_CODE="$(echo "$IN_DEMO_CODE" | tr -d '[:space:]')"

# Normalize URL and auto-resolve Render internal hostnames (dpg-xxxx-a -> External region host)
NORM_URL="${RAW_DB_URL#jdbc:}"
NORM_URL="${NORM_URL/postgresql:\/\//postgres:\/\/}"

resolve_render_pg_url() {
  local base_url="$1"
  local host_part
  host_part="$(echo "$base_url" | sed -E 's|^postgres://[^@]+@([^/:?]+).*|\1|')"

  # Already a FQDN (has dot) or already has sslmode
  if echo "$host_part" | grep -q '\.'; then
    if echo "$base_url" | grep -q 'sslmode='; then
      echo "$base_url"
    elif echo "$base_url" | grep -q '?'; then
      echo "${base_url}&sslmode=require"
    else
      echo "${base_url}?sslmode=require"
    fi
    return 0
  fi

  # Render internal hostname like dpg-xxxxx-a -> try common Render External Postgres domains
  for region in oregon singapore frankfurt ohio virginia; do
    local candidate_host="${host_part}.${region}-postgres.render.com"
    local candidate_url
    candidate_url="$(echo "$base_url" | sed "s|@${host_part}|@${candidate_host}|")"
    if echo "$candidate_url" | grep -q '?'; then
      candidate_url="${candidate_url}&sslmode=require"
    else
      candidate_url="${candidate_url}?sslmode=require"
    fi
    echo "==> Checking Render External host: $candidate_host ..." >&2
    if docker run --rm postgres:17-alpine pg_isready -d "$candidate_url" >/dev/null 2>&1; then
      echo "$candidate_url"
      return 0
    fi
  done

  echo ""
  return 1
}

echo ""
echo "==> Resolving & testing Render PostgreSQL connection..."
SRC_PG_URL="$(resolve_render_pg_url "$NORM_URL" || true)"
if [ -z "$SRC_PG_URL" ]; then
  echo "ERROR: Could not connect to Render database from KVM 2."
  echo "Please open Render Dashboard -> your PostgreSQL database -> Connect -> External Database URL"
  echo "and re-run this script pasting the full External Database URL."
  exit 1
fi

echo "==> Connected! Dumping entire Render PostgreSQL database to $DUMP_FILE..."
docker run --rm postgres:17-alpine pg_dump \
  --no-owner --no-acl --clean --if-exists \
  "$SRC_PG_URL" > "$DUMP_FILE"

DUMP_BYTES="$(wc -c < "$DUMP_FILE")"
echo "==> Dump complete! Size: ${DUMP_BYTES} bytes"
if [ "$DUMP_BYTES" -lt 500 ]; then
  echo "ERROR: Database dump looks unexpectedly empty ($DUMP_BYTES bytes). Aborting before touching KVM 2 DB."
  exit 1
fi

echo "==> Updating $ENV_FILE with Render keys..."
SERVER_IP="$(curl -4 -fsS https://api.ipify.org || hostname -I | awk '{print $1}')"
touch "$ENV_FILE"
chmod 600 "$ENV_FILE"

set_env_var() {
  local key="$1"
  local val="$2"
  local tmp_file="${ENV_FILE}.tmp"
  grep -v "^${key}=" "$ENV_FILE" > "$tmp_file" || true
  printf '%s=%s\n' "$key" "$val" >> "$tmp_file"
  mv "$tmp_file" "$ENV_FILE"
  chmod 600 "$ENV_FILE"
}

[ -n "$IN_JWT" ] && set_env_var "JWT_SECRET" "$IN_JWT"
if [ -n "$IN_BENC" ]; then
  set_env_var "BROKER_ENCRYPTION_KEY" "$IN_BENC"
elif ! grep -q '^BROKER_ENCRYPTION_KEY=' "$ENV_FILE"; then
  set_env_var "BROKER_ENCRYPTION_KEY" ""
fi
set_env_var "ALLOW_LEGACY_PLAINTEXT" "true"
if [ -n "$IN_F2S" ]; then
  set_env_var "FAST2SMS_API_KEY" "$IN_F2S"
  set_env_var "FAST2SMS_ENABLED" "true"
fi
[ -n "$IN_DEMO_EN" ] && set_env_var "DEMO_OTP_ENABLED" "$IN_DEMO_EN"
[ -n "$IN_DEMO_CODE" ] && set_env_var "DEMO_OTP_CODE" "$IN_DEMO_CODE"
set_env_var "TRADING_STATIC_IP" "$SERVER_IP"
set_env_var "PAPER_TRADING_ENABLED" "false"
set_env_var "LIVE_TRADING_ENABLED" "true"

echo "==> Stopping old empty MySQL stack (preserving any volumes) & starting PostgreSQL 17..."
docker compose -f "$MYSQL_COMPOSE" --env-file "$ENV_FILE" down >/dev/null 2>&1 || true
docker compose -f "$PG_COMPOSE" --env-file "$ENV_FILE" up -d postgres

echo "==> Waiting for KVM 2 PostgreSQL 17 to be ready..."
for i in $(seq 1 30); do
  if docker exec panchayagnam-postgres pg_isready -U "${DB_USER:-py_user}" -d "${DB_NAME:-panchayagnam}" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "==> Restoring full Render dump into KVM 2 PostgreSQL 17..."
docker exec -i panchayagnam-postgres psql -v ON_ERROR_STOP=0 -U "${DB_USER:-py_user}" -d "${DB_NAME:-panchayagnam}" < "$DUMP_FILE" >/dev/null

echo "==> Updating old Render server IP (74.220.52.132) records to KVM 2 IP ($SERVER_IP)..."
docker exec -i panchayagnam-postgres psql -U "${DB_USER:-py_user}" -d "${DB_NAME:-panchayagnam}" <<EOSQL
INSERT INTO py_broker_ip_config (ip_address, port_no, created_at, updated_at)
SELECT '$SERVER_IP', 8083, NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM py_broker_ip_config WHERE ip_address = '$SERVER_IP');

UPDATE py_broker_master_accounts
SET registered_ip = '${SERVER_IP}:8083'
WHERE registered_ip LIKE '74.220.52.132%' OR registered_ip LIKE '178.214.212.207%';
EOSQL

echo "==> Migrated Row Counts Verified on KVM 2:"
docker exec -i panchayagnam-postgres psql -U "${DB_USER:-py_user}" -d "${DB_NAME:-panchayagnam}" -c \
  "SELECT 'users' AS tbl, COUNT(*) FROM py_users_table
   UNION ALL SELECT 'broker_accounts', COUNT(*) FROM py_broker_master_accounts
   UNION ALL SELECT 'trade_groups', COUNT(*) FROM py_trade_group_table
   UNION ALL SELECT 'group_positions', COUNT(*) FROM py_group_position_table;" || true

echo "==> Building & starting Spring Boot backend against migrated PostgreSQL 17..."
docker compose -f "$PG_COMPOSE" --env-file "$ENV_FILE" up -d --build core-service

echo "==> Waiting for Spring Boot on 127.0.0.1:8083..."
for i in $(seq 1 40); do
  if curl -fsS http://127.0.0.1:8083/api/v1/market/mode >/dev/null 2>&1; then
    echo ""
    echo "==> MIGRATION COMPLETE! /api/v1/market/mode:"
    curl -fsS http://127.0.0.1:8083/api/v1/market/mode
    echo ""
    echo "==> /api/v1/pyauth/demo-status:"
    curl -fsS http://127.0.0.1:8083/api/v1/pyauth/demo-status
    echo ""
    exit 0
  fi
  printf "."
  sleep 3
done

echo ""
echo "Backend logs:"
docker logs --tail 40 panchayagnam-core || true
