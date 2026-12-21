#!/usr/bin/env bash
# Pre-launch security gate (repo-local checks).
#
# Usage: tool/security_gate.sh
# Exit 0 = pass. Last line is "GATE: <n> failing checks".
#
# What this can judge from the repo alone: signing material, leaked credentials in
# the history, service keys in client/edge code, and whether every edge function
# authenticates its caller. It deliberately does NOT judge RLS: migrations are
# historical and superseded by later patches, so only the live database can answer
# that. The live SQL is in SECURITY-PRELAUNCH.md (section 6 and the verification
# block at the end).
set -uo pipefail

fail=0
say() { printf '%-48s %s\n' "$1" "$2"; }
bad() { say "$1" "FAIL ($2)"; fail=$((fail+1)); }
ok()  { say "$1" "ok"; }

# 1. No signing material tracked.
tracked=$(git ls-files | grep -E '(^|/)(key\.properties|.*\.jks|.*\.keystore|.*\.pem|.*\.p12)$' || true)
if [ -n "$tracked" ]; then bad "no signing material in git" "$(echo "$tracked" | tr '\n' ' ')"; else ok "no signing material in git"; fi

# 2. No service-role / secret key in client or edge code (comments excluded).
hits=$(grep -rInE 'service_role|sb_secret_|SUPABASE_SECRET_KEY *= *["'"'"'][A-Za-z0-9]' lib/ supabase/functions/ 2>/dev/null \
  | grep -vE ':[0-9]+: *(//|--|\*)' \
  | grep -vE 'Deno\.env\.get' || true)
if [ -n "$hits" ]; then bad "no service key in client/edge code" "$(echo "$hits" | wc -l) hit(s)"; else ok "no service key in client/edge code"; fi

# 3. No database URL with an inline password anywhere in the tree.
if grep -rInE 'postgres(ql)?://[^ "'"'"']+:[^ "'"'"']+@' --include='*.dart' --include='*.ts' --include='*.yml' --include='*.sql' . 2>/dev/null | grep -v node_modules | head -1 | grep -q .; then
  bad "no inline DB password in the tree" "match"
else ok "no inline DB password in the tree"; fi

# 4. Every edge function authenticates its caller: a user token, or the webhook secret
#    for the two functions pg_net calls (push, media-cleanup).
missing=""
for f in supabase/functions/*/index.ts; do
  if ! grep -qE 'auth\.getUser|x-webhook-secret' "$f"; then missing="$missing $(basename "$(dirname "$f")")"; fi
done
if [ -n "$missing" ]; then bad "edge functions authenticate the caller" "no check:$missing"; else ok "edge functions authenticate the caller"; fi

# 5. gitleaks over the whole history, with the repo's allowlist for public client keys.
GL=${GITLEAKS:-$(command -v gitleaks || true)}
if [ -z "$GL" ]; then
  say "gitleaks (history)" "SKIP (not installed here; CI runs it)"
else
  if "$GL" detect --source . --config .gitleaks.toml --no-banner --redact \
       --report-format json --report-path /tmp/gitleaks-gate.json >/dev/null 2>&1; then
    ok "gitleaks (history)"
  else
    n=$(python3 -c 'import json;print(len(json.load(open("/tmp/gitleaks-gate.json"))))' 2>/dev/null || echo "?")
    bad "gitleaks (history)" "$n finding(s)"
  fi
fi

echo
echo "GATE: $fail failing checks"
exit $([ "$fail" -eq 0 ] && echo 0 || echo 1)
