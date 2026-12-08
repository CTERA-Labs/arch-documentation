#!/usr/bin/env bash
# portal-side-check.sh - run on a CTERA Portal server (or any machine on the
# Portal's network) to prove that this network can reach the Insight platform
# the way the Portal will: names resolve, port 443 answers, the served
# certificate chain verifies against your CA, and the sign-on endpoint answers
# as the platform.
#
#   ./portal-side-check.sh <admin-host> <user-host> [ca-bundle.pem]
#
# Example:
#   ./portal-side-check.sh insight-admin.example.gov insight.example.gov ca-bundle.pem
#
# Read-only. Sends a few HTTPS requests, writes nothing. Needs: bash, openssl,
# curl, getent (or host). Exit 0 when every check passes, 1 otherwise.
# Paste the whole output to the person installing the platform.

set -u
ADMIN="${1:-}"
USER_HOST="${2:-}"
CA="${3:-}"
if [ -z "$ADMIN" ] || [ -z "$USER_HOST" ]; then
  echo "usage: $0 <admin-host> <user-host> [ca-bundle.pem]" >&2
  exit 2
fi
if [ -n "$CA" ] && [ ! -f "$CA" ]; then
  echo "ERROR: $CA is not a file" >&2
  exit 2
fi

FAILED=0
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
note() { echo "      $1"; }

resolve() {
  if command -v getent >/dev/null 2>&1; then
    getent ahostsv4 "$1" | awk '{print $1}' | sort -u | tr '\n' ' '
  else
    host "$1" 2>/dev/null | awk '/has address/ {print $4}' | sort -u | tr '\n' ' '
  fi
}

echo "== this machine"
SRC="$(ip route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") print $(i+1)}' | head -1)"
echo "   source address: ${SRC:-unknown}   (the platform's load balancer must admit the range this machine's traffic arrives from)"
echo "   date: $(date -u +%Y-%m-%dT%H:%M:%SZ)  (a wrong clock fails certificate checks)"

for HOST in "$ADMIN" "$USER_HOST"; do
  echo
  echo "== $HOST"
  ADDRS="$(resolve "$HOST")"
  if [ -z "$ADDRS" ]; then
    fail "$HOST does not resolve from this machine: the DNS records must name the platform's load balancer address (both names, same address)"
    continue
  fi
  pass "$HOST resolves to $ADDRS"
  FIRST="${ADDRS%% *}"

  # 443 reachability: a timeout and a refusal mean different things.
  if timeout 8 bash -c "exec 3<>/dev/tcp/$FIRST/443" 2>/dev/null; then
    pass "port 443 on $FIRST accepts connections"
  else
    CODE=$?
    if [ "$CODE" = 124 ]; then
      fail "port 443 on $FIRST: no answer (timeout). Packets are dropped: the load balancer's security group does not admit ${SRC:-this machine}'s range, or there is no route from this network to $FIRST"
    else
      fail "port 443 on $FIRST: connection refused. The address answers and nothing accepts: the load balancer's listener or its targets"
    fi
    continue
  fi

  # The served chain, and whether it verifies against the CA given.
  OUT="$(echo | timeout 15 openssl s_client -connect "$FIRST:443" -servername "$HOST" -showcerts ${CA:+-CAfile "$CA"} 2>/dev/null)"
  COUNT="$(echo "$OUT" | grep -c 'BEGIN CERTIFICATE')"
  VERIFY="$(echo "$OUT" | awk -F': ' '/Verify return code/ {print $2}' | head -1)"
  note "certificates served: $COUNT"
  echo "$OUT" | awk '/^ *[0-9]+ s:/ {print "      " $0} /^ *i:/ {print "      " $0}'
  if [ -z "$CA" ]; then
    note "no CA file given: the chain was not verified (pass ca-bundle.pem as the third argument)"
  elif echo "$VERIFY" | grep -q '^0 '; then
    pass "the served chain verifies against $CA"
  else
    fail "the served chain does not verify against $CA: ${VERIFY:-no answer}. If $COUNT is 1 the gateway serves the leaf only: the intermediates are missing from tls.crt"
  fi
done

echo
echo "== sign-on endpoint"
ISS="$(curl -sS -m 15 ${CA:+--cacert "$CA"} "https://$ADMIN/dex/.well-known/openid-configuration" 2>&1)"
if echo "$ISS" | grep -q "\"issuer\": *\"https://$ADMIN/dex\""; then
  pass "https://$ADMIN/dex answers with its own issuer"
else
  fail "https://$ADMIN/dex/.well-known/openid-configuration did not answer as the platform: $(echo "$ISS" | head -c 200)"
fi

echo
if [ "$FAILED" = 0 ]; then
  echo "ALL PASSED: this network reaches the platform the way the Portal will."
else
  echo "FAILED: send this whole output to the person installing the platform."
fi
exit "$FAILED"
