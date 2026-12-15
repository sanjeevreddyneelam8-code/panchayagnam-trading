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

echo "==> Step 1: Current proxy pool (py_broker_ip_config):"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" \
  -c "SELECT id, ip_address, proxy_port, proxy_username, verified_exit_ip, whitelist_compatible, enabled FROM py_broker_ip_config ORDER BY id;"

echo "==> Step 2: Live-probing enabled proxies via curl to refresh actual Exit IPs..."
while IFS=$'\t' read -r -u 3 cid pip pport puser ppass cur_exit; do
  [ -z "${cid:-}" ] && continue
  if [ -z "${pport:-}" ] || [ "$pport" = "0" ]; then
    continue
  fi
  live_ip=""
  if [ -n "${puser:-}" ]; then
    live_ip="$(curl -4 -fsS --max-time 8 -x "http://${pip}:${pport}" --proxy-user "${puser}:${ppass}" https://api.ipify.org </dev/null 2>/dev/null || true)"
    if [ -z "$live_ip" ]; then
      live_ip="$(curl -4 -fsS --max-time 8 -x "http://${pip}:${pport}" --proxy-user "${puser}:${ppass}" https://ifconfig.me </dev/null 2>/dev/null || true)"
    fi
  else
    live_ip="$(curl -4 -fsS --max-time 8 -x "http://${pip}:${pport}" https://api.ipify.org </dev/null 2>/dev/null || true)"
  fi
  live_ip="$(printf '%s' "$live_ip" | tr -d '[:space:]')"
  if printf '%s' "$live_ip" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
    ao_code="$(curl -4 -o /dev/null -s -w '%{http_code}' --max-time 12 -x "http://${pip}:${pport}" --proxy-user "${puser}:${ppass}" https://apiconnect.angelone.in </dev/null 2>/dev/null || echo '000')"
    echo "   cfg id=${cid} (${pip}:${pport} user=${puser}) -> LIVE exit IP = ${live_ip} | SmartAPI HTTP=${ao_code} (was: ${cur_exit:-none})"
    docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -v ON_ERROR_STOP=1 \
      -c "UPDATE py_broker_ip_config SET verified_exit_ip = '${live_ip}', whitelist_compatible = true, enabled = true, last_verified_at = NOW(), verification_message = 'Verified via live curl (${live_ip}, SmartAPI HTTP ${ao_code})' WHERE id = ${cid};" </dev/null >/dev/null
    if [ "$live_ip" = "91.124.42.236" ]; then
      echo "   [WARN] cfg id=${cid} STILL exits via 91.124.42.236 on Proxy-Seller!"
    fi
  else
    echo "   [WARN] cfg id=${cid} (${pip}:${pport}) probe failed / timed out (kept exit IP: ${cur_exit:-none})"
  fi
done 3< <(docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -AtF $'\t' \
  -c "SELECT id, COALESCE(ip_address,''), COALESCE(proxy_port,0), COALESCE(proxy_username,''), COALESCE(proxy_password,''), COALESCE(verified_exit_ip,'') FROM py_broker_ip_config WHERE COALESCE(enabled,true)=true AND COALESCE(proxy_port,0)>0 ORDER BY id;" </dev/null)

echo "==> Step 3: Removing legacy demo/seed accounts & assigning exact ANGELONE (4) + PROFITMART (4) IPs..."
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;

-- Permanently remove legacy demo/seed broker accounts (AG789012, PM998877, Nov-2026 S559395, Demo Trader / 9999999999)
DO $$
DECLARE
  demo_ids BIGINT[];
  demo_cids TEXT[];
BEGIN
  SELECT COALESCE(array_agg(a.py_broker_id), ARRAY[]::BIGINT[]),
         COALESCE(array_agg(UPPER(a.client_id)), ARRAY[]::TEXT[])
  INTO demo_ids, demo_cids
  FROM py_broker_master_accounts a
  LEFT JOIN py_users_table u ON u.py_id = a.py_id
  WHERE UPPER(a.client_id) IN ('AG789012', 'PM998877', '1100345678', 'FP9876543', 'ZR123456', 'ZR442190',
                                'UP654321', 'UP662910', 'MO554433', 'GW332211', 'GR887766', 'GR88766')
     OR (UPPER(a.client_id) = 'S559395' AND a.created_at < '2026-12-01')
     OR LOWER(COALESCE(u.full_name, '')) = 'demo trader'
     OR COALESCE(u.phone_number, '') = '9999999999';

  IF array_length(demo_ids, 1) IS NOT NULL THEN
    DELETE FROM py_broker_ip_allocation
    WHERE broker_account_id = ANY(demo_ids)
       OR UPPER(connection_key) = ANY(demo_cids)
       OR UPPER(client_id) = ANY(demo_cids);

    IF to_regclass('py_copy_trading_child_accounts') IS NOT NULL THEN
      DELETE FROM py_copy_trading_child_accounts WHERE UPPER(client_id) = ANY(demo_cids);
    END IF;
    IF to_regclass('py_token_refresh_history') IS NOT NULL THEN
      DELETE FROM py_token_refresh_history WHERE broker_account_id = ANY(demo_ids);
    END IF;
    IF to_regclass('py_trade_group_members_table') IS NOT NULL THEN
      DELETE FROM py_trade_group_members_table WHERE broker_account_id = ANY(demo_ids);
    END IF;
    IF to_regclass('py_group_position_table') IS NOT NULL THEN
      DELETE FROM py_group_position_table WHERE broker_account_id = ANY(demo_ids);
    END IF;
    IF to_regclass('py_group_trade_log') IS NOT NULL THEN
      DELETE FROM py_group_trade_log WHERE broker_account_id = ANY(demo_ids);
    END IF;
    DELETE FROM py_broker_token_table WHERE broker_account_id = ANY(demo_ids);
    DELETE FROM py_broker_secret_table WHERE broker_account_id = ANY(demo_ids);
    DELETE FROM py_broker_master_accounts WHERE py_broker_id = ANY(demo_ids);
  END IF;
END $$;

UPDATE py_broker_ip_config
SET enabled = true
WHERE verified_exit_ip IN ('151.243.146.142', '82.38.232.36', '178.94.182.1', '151.247.89.32', '151.242.178.134')
   OR ip_address IN ('151.243.146.142', '82.38.232.36', '178.94.182.1', '151.247.89.32', '151.242.178.134');

-- 1) Update py_broker_master_accounts.registered_ip for ANGELONE
UPDATE py_broker_master_accounts
SET registered_ip = CASE UPPER(client_id)
    WHEN 'D60759'     THEN '151.243.146.142:8082'
    WHEN 'AABW410382' THEN '82.38.232.36:8082'
    WHEN 'AACM939312' THEN '178.94.182.1:8082'
    WHEN 'D463572'    THEN '151.247.89.32:8082'
END
WHERE broker_type = 'ANGELONE'
  AND UPPER(client_id) IN ('D60759', 'AABW410382', 'AACM939312', 'D463572');

-- 2) Update py_broker_master_accounts.registered_ip for PROFITMART (matching Image 2)
UPDATE py_broker_master_accounts
SET registered_ip = CASE RIGHT(UPPER(client_id), 5)
    WHEN '10001' THEN '151.247.89.32:8082'
    WHEN '10003' THEN '82.38.232.36:8082'
    WHEN '10002' THEN '151.242.178.134:8082'
    WHEN '60002' THEN '178.94.182.1:8082'
END
WHERE broker_type = 'PROFITMART'
  AND RIGHT(UPPER(client_id), 5) IN ('10001', '10003', '10002', '60002');

-- 3) Upsert py_broker_ip_allocation for ANGELONE
WITH desired_ao(cid, eip, seq_no) AS (
  VALUES
    ('D60759',     '151.243.146.142', 1),
    ('AABW410382', '82.38.232.36',    2),
    ('AACM939312', '178.94.182.1',    3),
    ('D463572',    '151.247.89.32',   4)
),
resolved_ao AS (
  SELECT d.cid,
         d.seq_no,
         d.eip AS target_exit,
         acc.py_broker_id,
         acc.client_id,
         cfg.id AS cfg_id,
         COALESCE(cfg.ip_address, d.eip) AS eff_proxy_ip,
         cfg.proxy_port,
         COALESCE(NULLIF(cfg.verified_exit_ip, ''), cfg.ip_address, d.eip) AS eff_exit
  FROM desired_ao d
  JOIN py_broker_master_accounts acc
    ON acc.broker_type = 'ANGELONE' AND UPPER(acc.client_id) = d.cid
  LEFT JOIN LATERAL (
    SELECT id, ip_address, proxy_port, verified_exit_ip
    FROM py_broker_ip_config
    WHERE COALESCE(enabled, true) = true
      AND (verified_exit_ip = d.eip OR ip_address = d.eip)
    ORDER BY CASE WHEN COALESCE(proxy_port, 0) > 0 THEN 0 ELSE 1 END,
             CASE WHEN verified_exit_ip = d.eip THEN 0 ELSE 1 END,
             id ASC
    LIMIT 1
  ) cfg ON true
)
INSERT INTO py_broker_ip_allocation (
    broker_type, connection_key, client_id, broker_account_id,
    sequence_number, proxy_config_id, proxy_ip, proxy_port,
    verified_exit_ip, whitelist_ip, exclusive_required, whitelist_compatible,
    active, created_at, updated_at, last_assigned_at
)
SELECT
    'ANGELONE', UPPER(r.client_id), r.client_id, r.py_broker_id,
    r.seq_no, r.cfg_id, r.eff_proxy_ip, r.proxy_port,
    r.eff_exit, r.eff_exit, true, true,
    true, NOW(), NOW(), NOW()
FROM resolved_ao r
ON CONFLICT (broker_type, connection_key) DO UPDATE SET
    client_id            = EXCLUDED.client_id,
    broker_account_id    = EXCLUDED.broker_account_id,
    sequence_number      = EXCLUDED.sequence_number,
    proxy_config_id      = EXCLUDED.proxy_config_id,
    proxy_ip             = EXCLUDED.proxy_ip,
    proxy_port           = EXCLUDED.proxy_port,
    verified_exit_ip     = EXCLUDED.verified_exit_ip,
    whitelist_ip         = EXCLUDED.whitelist_ip,
    whitelist_compatible = EXCLUDED.whitelist_compatible,
    active               = true,
    updated_at           = NOW(),
    last_assigned_at     = NOW();

-- 4) Upsert py_broker_ip_allocation for PROFITMART
WITH desired_pm(suffix, eip, seq_no) AS (
  VALUES
    ('10001', '151.247.89.32',   1),
    ('10003', '82.38.232.36',    2),
    ('10002', '151.242.178.134', 3),
    ('60002', '178.94.182.1',    4)
),
resolved_pm AS (
  SELECT d.seq_no,
         d.eip AS target_exit,
         acc.py_broker_id,
         acc.client_id,
         cfg.id AS cfg_id,
         COALESCE(cfg.ip_address, d.eip) AS eff_proxy_ip,
         cfg.proxy_port,
         COALESCE(NULLIF(cfg.verified_exit_ip, ''), cfg.ip_address, d.eip) AS eff_exit
  FROM desired_pm d
  JOIN py_broker_master_accounts acc
    ON acc.broker_type = 'PROFITMART' AND RIGHT(UPPER(acc.client_id), 5) = d.suffix
  LEFT JOIN LATERAL (
    SELECT id, ip_address, proxy_port, verified_exit_ip
    FROM py_broker_ip_config
    WHERE COALESCE(enabled, true) = true
      AND (verified_exit_ip = d.eip OR ip_address = d.eip)
    ORDER BY CASE WHEN COALESCE(proxy_port, 0) > 0 THEN 0 ELSE 1 END,
             CASE WHEN verified_exit_ip = d.eip THEN 0 ELSE 1 END,
             id ASC
    LIMIT 1
  ) cfg ON true
)
INSERT INTO py_broker_ip_allocation (
    broker_type, connection_key, client_id, broker_account_id,
    sequence_number, proxy_config_id, proxy_ip, proxy_port,
    verified_exit_ip, whitelist_ip, exclusive_required, whitelist_compatible,
    active, created_at, updated_at, last_assigned_at
)
SELECT
    'PROFITMART', UPPER(r.client_id), r.client_id, r.py_broker_id,
    r.seq_no, r.cfg_id, r.eff_proxy_ip, r.proxy_port,
    r.eff_exit, r.eff_exit, true, true,
    true, NOW(), NOW(), NOW()
FROM resolved_pm r
ON CONFLICT (broker_type, connection_key) DO UPDATE SET
    client_id            = EXCLUDED.client_id,
    broker_account_id    = EXCLUDED.broker_account_id,
    sequence_number      = EXCLUDED.sequence_number,
    proxy_config_id      = EXCLUDED.proxy_config_id,
    proxy_ip             = EXCLUDED.proxy_ip,
    proxy_port           = EXCLUDED.proxy_port,
    verified_exit_ip     = EXCLUDED.verified_exit_ip,
    whitelist_ip         = EXCLUDED.whitelist_ip,
    whitelist_compatible = EXCLUDED.whitelist_compatible,
    active               = true,
    updated_at           = NOW(),
    last_assigned_at     = NOW();

-- Clear stale ANGELONE JWT session tokens so TOTP auto-login refreshes cleanly on locked IPs
UPDATE py_broker_token_table t
SET is_active = false,
    updated_at = NOW()
FROM py_broker_master_accounts a
WHERE t.broker_account_id = a.py_broker_id
  AND a.broker_type = 'ANGELONE'
  AND UPPER(a.client_id) IN ('D60759', 'AABW410382', 'AACM939312', 'D463572');

-- Sync copy-trading child table static_ip to match py_broker_master_accounts
UPDATE py_copy_trading_child_accounts c
SET static_ip = split_part(a.registered_ip, ':', 1)
FROM py_broker_master_accounts a
WHERE UPPER(c.client_id) = UPPER(a.client_id)
  AND UPPER(c.broker) = a.broker_type::text
  AND a.broker_type IN ('ANGELONE', 'PROFITMART')
  AND COALESCE(a.registered_ip, '') <> '';

COMMIT;
SQL

echo "==> Step 4: Rebuilding & starting core-service with demo guard + 25s proxy timeout retry..."
docker compose -f "$APP_DIR/deploy/docker-compose.kvm2.pg.yml" --env-file "$APP_DIR/.env" up -d --build core-service

echo "==> Waiting for core-service to boot..."
for i in $(seq 1 60); do
  if curl -fsS http://127.0.0.1:8083/api/v1/market/mode >/dev/null 2>&1; then
    echo ""
    echo "==> core-service UP!"
    break
  fi
  printf "."
  sleep 2
done

echo "==> Step 5: Final DB verification (ANGELONE + PROFITMART):"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" \
  -c "SELECT broker_type, client_id, created_at, registered_ip, last_login_status FROM py_broker_master_accounts WHERE broker_type IN ('ANGELONE', 'PROFITMART') ORDER BY broker_type, created_at ASC;"
docker exec -i "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" \
  -c "SELECT broker_type, client_id, proxy_config_id, proxy_ip, proxy_port, verified_exit_ip FROM py_broker_ip_allocation WHERE broker_type IN ('ANGELONE', 'PROFITMART') ORDER BY broker_type, sequence_number ASC;"
