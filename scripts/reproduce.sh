#!/usr/bin/env bash
# main（設定不備のある構成）で、4つの層の不備がそろっていることを確かめる。
# 1件でも期待と違えば終了コード 1 で止まる。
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
  if printf '%s' "$resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); sys.exit(0 if d.get("service")=="jusnity-lab-satellite" else 1)' 2>/dev/null; then
    ready_ok=1
    break
  fi
  sleep 1
done
[[ "$ready_ok" -eq 1 ]] || fail "jusnity-lab-satellite did not become ready on ${BASE_URL}"

echo "=== [1] Component layer: outdated lab_markup (<2.0.0) renders input without escaping ==="
inv="$(curl -fsS -m 5 "${BASE_URL}/api/inventory")" || fail "/api/inventory not reachable"
printf '%s' "$inv" | python3 -c '
import json, sys
d = json.load(sys.stdin)
v = {c.get("name"): c.get("version") for c in d.get("components", [])}.get("lab_markup")
if not v:
    sys.exit("FAIL: lab_markup not listed in inventory")
if int(str(v).split(".")[0]) >= 2:
    sys.exit("FAIL: expected outdated lab_markup (<2.0.0), got " + str(v))
print("inventory: lab_markup " + str(v) + " (fictional advisory LAB-ADV-2026-01 affects < 2.0.0)")
' || exit 1
prev="$(curl -fsS -m 5 -G "${BASE_URL}/notices/preview" --data-urlencode "text=<i>lab-${MARK}</i>")" || fail "/notices/preview not reachable"
[[ "$prev" == *"<i>lab-${MARK}</i>"* ]] || fail "expected raw (unescaped) markup in preview on vulnerable main"
echo "REPRODUCED [1]: outdated component is in use and the preview returns the input unescaped."

echo "=== [2] Data layer: satellite DB keeps contact data the app never uses ==="
pii_sql="SELECT count(*) FROM lab_members WHERE email LIKE '%@example.invalid' AND phone LIKE '090-0000-00%' AND address LIKE '東京都サンプル区%';"
pii="$(docker compose exec -T db psql -U postgres -d lab_satellite -t -A -c "$pii_sql" 2>/dev/null || true)"
[[ "$pii" == "3" ]] || fail "expected 3 member rows with email/phone/address in satellite DB, got '${pii}'"
pts="$(curl -fsS -m 5 "${BASE_URL}/api/members/1001/points")" || fail "points API not reachable"
printf '%s' "$pts" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if set(d) != {"member_no", "nickname", "point_balance"}:
    sys.exit("FAIL: unexpected points response keys " + str(sorted(d)))
' || exit 1
echo "REPRODUCED [2]: DB holds email/phone/address/birth_date for 3 members although the API only uses nickname and balance."

echo "=== [3] Runtime layer: app runs as root and can write into the directory the gateway serves ==="
uid="$(docker compose exec -T app id -u 2>/dev/null | tr -d '\r' || true)"
[[ "$uid" == "0" ]] || fail "expected app to run as root (uid 0), got '${uid}'"
# 侵入されたと仮定し、アプリの実行ユーザーとしてファイルを1つ置く（攻撃コードは使わない）
write_py='import sys; open(sys.argv[1], "w").write(sys.argv[2])'
docker compose exec -T app python3 -c "$write_py" "/app/public/lab-planted-${MARK}.txt" "planted-${MARK}" >/dev/null 2>&1 \
  || fail "could not write into /app/public as app user"
dl="$(curl -fsS -m 5 "${BASE_URL}/files/lab-planted-${MARK}.txt" || true)"
[[ "$dl" == "planted-${MARK}" ]] || fail "expected planted file to be downloadable via /files/, got '${dl}'"
echo "REPRODUCED [3]: uid=0, and a file written by the app user was downloaded from outside via the gateway."

echo "=== [4] Log layer: the download leaves no access log line ==="
sleep 1
[[ -n "$(docker compose ps -q gateway)" ]] || fail "gateway container not found"
glogs="$(docker compose logs --no-color --no-log-prefix gateway 2>&1)" || fail "docker compose logs gateway failed"
if printf '%s' "$glogs" | grep -q "lab-planted-${MARK}"; then
  fail "expected no access log line for the planted download on vulnerable main"
fi
echo "REPRODUCED [4]: gateway logs contain no record of GET /files/lab-planted-${MARK}.txt"

echo "ALL VULNERABILITY REPRODUCTION CHECKS PASSED"
