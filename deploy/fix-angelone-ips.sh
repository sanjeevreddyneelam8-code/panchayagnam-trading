#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/panchayagnam"
cd "$APP_DIR"

if [ -f "$APP_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$APP_DIR/.env"
  set +a
fi

PG_CONTAINER="${PG_CONTAINER:-panchayagnam-postgres}"
DB_USER_NAME="${DB_USER:-py_user}"
DB_NAME_VAL="${DB_NAME:-panchayagnam}"

echo "==> Current IP pool (py_broker_ip_config):"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -c "SELECT id, ip_address, proxy_port, verified_exit_ip, whitelist_compatible, enabled FROM py_broker_ip_config ORDER BY id;"

echo "==> Updating ONLY ANGELONE accounts (PROFITMART untouched)..."
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;

UPDATE py_broker_ip_config
SET enabled = true
WHERE verified_exit_ip IN ('151.243.146.142', '82.38.232.36', '178.94.182.1', '151.247.89.32')
   OR ip_address IN ('151.243.146.142', '82.38.232.36', '178.94.182.1', '151.247.89.32');

UPDATE py_broker_master_accounts
SET registered_ip = CASE UPPER(client_id)
    WHEN 'D60759'     THEN '151.243.146.142:8082'
    WHEN 'AABW410382' THEN '82.38.232.36:8082'
    WHEN 'AACM939312' THEN '178.94.182.1:8082'
    WHEN 'D463572'    THEN '151.247.89.32:8082'
END
WHERE broker_type = 'ANGELONE'
  AND UPPER(client_id) IN ('D60759', 'AABW410382', 'AACM939312', 'D463572');

WITH desired(cid, eip, seq_no) AS (
  VALUES
    ('D60759',     '151.243.146.142', 1),
    ('AABW410382', '82.38.232.36',    2),
    ('AACM939312', '178.94.182.1',    3),
    ('D463572',    '151.247.89.32',   4)
),
resolved AS (
  SELECT d.cid,
         d.seq_no,
         cfg.id AS cfg_id,
         cfg.ip_address,
         cfg.proxy_port,
         COALESCE(NULLIF(cfg.verified_exit_ip, ''), cfg.ip_address) AS eff_exit
  FROM desired d
  JOIN LATERAL (
    SELECT id, ip_address, proxy_port, verified_exit_ip
    FROM py_broker_ip_config
    WHERE COALESCE(enabled, true) = true
      AND (verified_exit_ip = d.eip OR ip_address = d.eip)
    ORDER BY CASE WHEN verified_exit_ip = d.eip THEN 0 ELSE 1 END, id ASC
    LIMIT 1
  ) cfg ON true
)
UPDATE py_broker_ip_allocation a
SET proxy_config_id  = r.cfg_id,
    proxy_ip         = r.ip_address,
    proxy_port       = r.proxy_port,
    verified_exit_ip = r.eff_exit,
    whitelist_ip     = r.eff_exit,
    sequence_number  = r.seq_no,
    active           = true,
    updated_at       = NOW(),
    last_assigned_at = NOW()
FROM resolved r
WHERE a.broker_type = 'ANGELONE'
  AND UPPER(a.connection_key) = r.cid;

-- Keep ProfitMart untouched; clear stale ANGELONE JWT session tokens so they refresh cleanly on their locked IP
UPDATE py_broker_token_table t
SET is_active = false,
    updated_at = NOW()
FROM py_broker_master_accounts a
WHERE t.broker_account_id = a.py_broker_id
  AND a.broker_type = 'ANGELONE'
  AND UPPER(a.client_id) IN ('D60759', 'AABW410382', 'AACM939312', 'D463572');

COMMIT;

SELECT broker_type, client_id, created_at, registered_ip
FROM py_broker_master_accounts
WHERE broker_type IN ('ANGELONE', 'PROFITMART')
ORDER BY broker_type, created_at ASC;
SQL

echo "==> Rebuilding & restarting core-service with permanent IP lock..."
docker compose -f "$APP_DIR/deploy/docker-compose.kvm2.pg.yml" --env-file "$APP_DIR/.env" up -d --build core-service

echo "==> Waiting for core-service to boot..."
for i in $(seq 1 40); do
  if curl -fsS http://127.0.0.1:8083/api/v1/market/mode >/dev/null 2>&1; then
    echo ""
    echo "==> core-service UP!"
    break
  fi
  printf "."
  sleep 2
done

echo "==> Final DB verification (ANGELONE + PROFITMART):"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -c "SELECT broker_type, client_id, created_at, registered_ip, last_login_status FROM py_broker_master_accounts WHERE broker_type IN ('ANGELONE', 'PROFITMART') ORDER BY broker_type, created_at ASC;"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -c "SELECT broker_type, client_id, proxy_config_id, verified_exit_ip FROM py_broker_ip_allocation WHERE broker_type IN ('ANGELONE', 'PROFITMART') ORDER BY broker_type, sequence_number ASC;"
