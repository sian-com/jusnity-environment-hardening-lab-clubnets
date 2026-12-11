#!/usr/bin/env bash
# solution（4つの層を直した構成）で、各層の修正と正常系を1件ずつ確かめる。
# どれか1層を main の状態へ戻すと、その層の検査で終了コード 1 になる。
set -euo pipefail

cd "$(dirname "$0")/.."
PORT="${LAB_PORT:-21040}"
BASE_URL="http://127.0.0.1:${PORT}"
MARK="$(date +%s)$$${RANDOM}"

fail() { echo "FAIL: $*" >&2; exit 1; }

echo "=== [0] Waiting for service readiness (${BASE_URL}/ready) ==="
ready_ok=0
for _ in $(seq 1 40); do
  resp="$(curl -fsS -m 2 "${BASE_URL}/ready" 2>/dev/null || true)"
  if printf '%s' "$resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); sys.exit(0 if d.get("service")=="jusnity-lab-satellite" and d.get("variant")=="hardened-solution" and d.get("members_seeded")==3 else 1)' 2>/dev/null; then
    ready_ok=1
    break
  fi
  sleep 1
done
[[ "$ready_ok" -eq 1 ]] || fail "jusnity-lab-satellite (hardened-solution) did not become ready on ${BASE_URL}"

echo "=== [1] Component layer: lab_markup >= 2.0.0 and preview escapes input ==="
inv="$(curl -fsS -m 5 "${BASE_URL}/api/inventory")" || fail "/api/inventory not reachable"
printf '%s' "$inv" | python3 -c '
import json, re, sys
d = json.load(sys.stdin)
v = {c.get("name"): c.get("version") for c in d.get("components", [])}.get("lab_markup")
if not v:
    sys.exit("FAIL: lab_markup not listed in inventory")
parts = []
for x in str(v).split(".")[:3]:
    m = re.match(r"\d+", x.strip().lstrip("vV"))
    parts.append(int(m.group(0)) if m else 0)
while len(parts) < 3:
    parts.append(0)
if parts < [2, 0, 0]:
    sys.exit("FAIL: lab_markup is still outdated: " + str(v))
print("inventory: lab_markup " + str(v))
' || exit 1
prev="$(curl -fsS -m 5 -G "${BASE_URL}/notices/preview" --data-urlencode "text=<i>lab-${MARK}</i>")" || fail "/notices/preview not reachable"
[[ "$prev" != *"<i>lab-${MARK}"* ]] || fail "preview still returns raw markup"
[[ "$prev" == *"&lt;i&gt;lab-${MARK}&lt;/i&gt;"* ]] || fail "preview does not contain the escaped input"
okprev="$(curl -fsS -m 5 -G "${BASE_URL}/notices/preview" --data-urlencode "text=メンテナンスのお知らせ ${MARK}")" || fail "normal preview failed"
[[ "$okprev" == *"メンテナンスのお知らせ ${MARK}"* ]] || fail "normal preview text missing"
echo "PASS [1]: lab_markup is updated, markup is escaped, and plain text still renders."

echo "=== [2] Data layer: satellite DB holds no contact data, points API still works ==="
tables="$(docker compose exec -T db psql -U postgres -d lab_satellite -t -A -c "SELECT format('%I.%I', table_schema, table_name) FROM information_schema.tables WHERE table_type='BASE TABLE' AND table_schema NOT IN ('pg_catalog','information_schema') ORDER BY 1;" | tr -d '\r')" \
  || fail "could not list tables in satellite DB"
[[ -n "$tables" ]] || fail "no tables found in satellite DB"
for t in $tables; do
  dump="$(docker compose exec -T db psql -U postgres -d lab_satellite -t -A -c "SELECT coalesce(json_agg(x)::text, '[]') FROM ${t} x;")" || fail "could not read ${t}"
  for marker in '@example.invalid' '090-0000-00' '東京都サンプル区' '山田 太郎' '佐藤 花子' '鈴木 一郎' '1990-04-01' '1992-08-15' '1988-12-24'; do
    if printf '%s' "$dump" | grep -qF -- "$marker"; then
      fail "satellite DB table ${t} still contains personal data marker '${marker}'"
    fi
  done
done
pts="$(curl -fsS -m 5 "${BASE_URL}/api/members/1001/points")" || fail "points API not reachable"
printf '%s' "$pts" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if d != {"member_no": 1001, "nickname": "たろう", "point_balance": 1200}:
    sys.exit("FAIL: unexpected points response " + json.dumps(d, ensure_ascii=False))
' || exit 1
echo "PASS [2]: no personal data markers in $(printf '%s\n' $tables | wc -l | tr -d ' ') table(s); points API returns nickname and balance."

echo "=== [3] Runtime layer: non-root app, served directory not writable from the app ==="
uid="$(docker compose exec -T app id -u 2>/dev/null | tr -d '\r' || true)"
[[ "$uid" =~ ^[0-9]+$ ]] || fail "could not read app uid (got '${uid}')"
[[ "$uid" != "0" ]] || fail "app still runs as root"
pid1_uid="$(docker compose exec -T app python3 -c 'print([l.split()[1] for l in open("/proc/1/status") if l.startswith("Uid:")][0])' | tr -d '\r')" \
  || fail "could not read PID 1 uid in app"
[[ "$pid1_uid" != "0" ]] || fail "app PID 1 runs as root"
write_py='import sys
try:
    open(sys.argv[1], "w").write(sys.argv[2])
except OSError as e:
    print("DENIED", type(e).__name__)
    sys.exit(0)
print("WRITTEN")'
wres="$(docker compose exec -T app python3 -c "$write_py" "/app/public/lab-planted-${MARK}.txt" "planted-${MARK}" | tr -d '\r')" \
  || fail "write probe could not run in app container"
[[ "$wres" == DENIED* ]] || fail "app user could still write into /app/public (${wres})"
code="$(curl -sS -m 5 -o /dev/null -w '%{http_code}' "${BASE_URL}/files/lab-planted-${MARK}.txt")"
[[ "$code" == "404" ]] || fail "expected 404 for planted file, got ${code}"
mounts="$(docker inspect -f '{{range .Mounts}}{{.Destination}}:{{.RW}} {{end}}' "$(docker compose ps -q app)")"
[[ "$mounts" != *":true"* ]] || fail "app container still has writable mounts: ${mounts}"
guide="$(curl -fsS -m 5 "${BASE_URL}/files/guide.txt")" || fail "guide.txt not served"
[[ "$guide" == *"利用ガイド"* ]] || fail "guide.txt content unexpected"
echo "PASS [3]: app uid=${uid}, write ${wres}, planted path 404, no writable mounts, guide.txt still served."

echo "=== [4] Log layer: gateway access log records downloads (200) and missing files (404) ==="
c404="$(curl -sS -m 5 -o /dev/null -w '%{http_code}' "${BASE_URL}/files/lab-probe-${MARK}.bin")"
[[ "$c404" == "404" ]] || fail "expected 404 for missing probe file, got ${c404}"
c200="$(curl -sS -m 5 -o /dev/null -w '%{http_code}' "${BASE_URL}/files/guide.txt?probe=${MARK}")"
[[ "$c200" == "200" ]] || fail "expected 200 for guide.txt probe, got ${c200}"
found=0
for _ in $(seq 1 10); do
  glogs="$(docker compose logs --no-color --no-log-prefix gateway 2>&1)" || fail "docker compose logs gateway failed"
  if printf '%s' "$glogs" | grep -qE "\"GET /files/lab-probe-${MARK}\\.bin HTTP/1\\.[01]\" 404 " \
     && printf '%s' "$glogs" | grep -qE "\"GET /files/guide\\.txt\\?probe=${MARK} HTTP/1\\.[01]\" 200 "; then
    found=1
    break
  fi
  sleep 1
done
[[ "$found" -eq 1 ]] || fail "access log lines for the probe requests were not found"
echo "PASS [4]: access log has the 404 probe and the 200 download with status codes."

echo "ALL FIXED CHECKS PASSED"
