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

echo "==> Current py_broker_ip_config rows:"
docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" \
  -c "SELECT id, ip_address, proxy_port, proxy_username, verified_exit_ip, whitelist_compatible, enabled FROM py_broker_ip_config ORDER BY id;" </dev/null

any_fixed=0
any_working=0

echo "==> Testing current rows + direct exit IPs (ports 50100, 50101, HTTP & SOCKS5)..."
while IFS=$'\t' read -r -u 3 cid pip pport puser ppass cur_exit; do
  [ -z "${cid:-}" ] && continue
  if [ -z "${pport:-}" ] || [ "$pport" = "0" ]; then
    continue
  fi
  base_user="${puser%%_*}"
  matched_host=""
  matched_port=""
  matched_user=""
  matched_type=""
  matched_exit=""

  # 1) Try configured host:port first (HTTP then SOCKS5)
  for proto in HTTP SOCKS5; do
    flag="-x"
    url_pref="http"
    if [ "$proto" = "SOCKS5" ]; then
      url_pref="socks5h"
    fi
    for u in "$puser" "$base_user"; do
      [ -z "$u" ] && continue
      res="$(curl -4 -s --max-time 5 $flag "${url_pref}://${pip}:${pport}" --proxy-user "${u}:${ppass}" https://api.ipify.org </dev/null 2>/dev/null | tr -d '[:space:]' || true)"
      if printf '%s' "$res" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
        matched_host="$pip"; matched_port="$pport"; matched_user="$u"; matched_type="$proto"; matched_exit="$res"
        break 2
      fi
    done
  done

  # 2) If configured gateway timed out, test direct exit IP directly on 50100 / 50101
  if [ -z "$matched_host" ] && printf '%s' "${cur_exit:-}" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
    for try_port in 50100 50101 "$pport"; do
      [ -z "$try_port" ] && continue
      for proto in HTTP SOCKS5; do
        url_pref="http"
        [ "$proto" = "SOCKS5" ] && url_pref="socks5h"
        for u in "$puser" "$base_user"; do
          [ -z "$u" ] && continue
          res="$(curl -4 -s --max-time 5 -x "${url_pref}://${cur_exit}:${try_port}" --proxy-user "${u}:${ppass}" https://api.ipify.org </dev/null 2>/dev/null | tr -d '[:space:]' || true)"
          if printf '%s' "$res" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
            matched_host="$cur_exit"; matched_port="$try_port"; matched_user="$u"; matched_type="$proto"; matched_exit="$res"
            break 3
          fi
        done
      done
    done
  fi

  if [ -n "$matched_host" ]; then
    ao_code="$(curl -4 -o /dev/null -s -w '%{http_code}' --max-time 10 -x "$([ "$matched_type" = "SOCKS5" ] && echo socks5h || echo http)://${matched_host}:${matched_port}" --proxy-user "${matched_user}:${ppass}" https://apiconnect.angelone.in </dev/null 2>/dev/null || echo '000')"
    echo "   [OK] cfg id=${cid}: ${matched_type} ${matched_host}:${matched_port} (user=${matched_user}) -> exit=${matched_exit} | SmartAPI HTTP=${ao_code}"
    any_working=$((any_working + 1))
    if [ "$matched_host" != "$pip" ] || [ "$matched_port" != "$pport" ] || [ "$matched_user" != "$puser" ] || [ "$matched_exit" != "$cur_exit" ]; then
      docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -v ON_ERROR_STOP=1 \
        -c "UPDATE py_broker_ip_config SET ip_address='${matched_host}', proxy_port=${matched_port}, proxy_username='${matched_user}', proxy_type='${matched_type}', verified_exit_ip='${matched_exit}', whitelist_compatible=true, enabled=true, last_verified_at=NOW() WHERE id=${cid};" </dev/null >/dev/null
      docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -v ON_ERROR_STOP=1 \
        -c "UPDATE py_broker_ip_allocation SET proxy_ip='${matched_host}', proxy_port=${matched_port}, verified_exit_ip='${matched_exit}', whitelist_ip='${matched_exit}', whitelist_compatible=true, updated_at=NOW() WHERE proxy_config_id=${cid};" </dev/null >/dev/null
      any_fixed=$((any_fixed + 1))
    fi
  else
    echo "   [DEAD] cfg id=${cid}: neither ${pip}:${pport} nor direct ${cur_exit}:50100/50101 responded!"
  fi
done 3< <(docker exec "$PG_CONTAINER" psql -U "$DB_USER_NAME" -d "$DB_NAME_VAL" -AtF $'\t' \
  -c "SELECT id, COALESCE(ip_address,''), COALESCE(proxy_port,0), COALESCE(proxy_username,''), COALESCE(proxy_password,''), COALESCE(verified_exit_ip,'') FROM py_broker_ip_config WHERE COALESCE(enabled,true)=true AND COALESCE(proxy_port,0)>0 ORDER BY id;" </dev/null)

if [ "$any_working" -eq 0 ]; then
  echo ""
  echo "=================================================================="
  echo "ALL 5 PROXIES TIMED OUT BOTH VIA ${pip:-62.93.164.201} AND DIRECT IP!"
  echo "Action needed: Open proxy-seller.com -> IPv4 -> Copy IP:PORT:USER:PASS"
  echo "and send the NEW Host IP + Port (password hidden) in chat."
  echo "=================================================================="
  exit 1
fi

if [ "$any_fixed" -gt 0 ]; then
  echo "==> Updated $any_fixed proxy row(s)! Restarting core-service..."
  docker compose -f "$APP_DIR/deploy/docker-compose.kvm2.pg.yml" --env-file "$APP_DIR/.env" restart core-service
  for i in $(seq 1 40); do
    if curl -fsS http://127.0.0.1:8083/api/v1/market/mode >/dev/null 2>&1; then
      echo ""
      echo "==> core-service UP with live proxies!"
      break
    fi
    printf "."
    sleep 2
  done
fi
