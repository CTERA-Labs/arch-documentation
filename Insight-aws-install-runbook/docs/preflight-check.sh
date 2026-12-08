#!/bin/bash
# preflight-check.sh - is this Portal server ready for the Insight initial load?
#
# Run it as root on EVERY server of the Portal, BEFORE Insight is configured in the Portal.
# It only reads: no file, setting, job or key is changed. What it checks depends on what the server runs:
#   - a database server (main or replica): everything the export needs, and the network.
#   - the server that runs Kafka Connect: the network. The live stream writes to S3 from that server,
#     so the S3 line must PASS there too, or nothing reaches Insight after the initial load.
#
#   bash preflight-check.sh <insight-host>/<tenant> <s3-region> [expected-portal-version]
#   bash preflight-check.sh insight.customer.example/finance us-east-1
#
# Each line is PASS, WARN, FAIL or INFO. Exit code 1 when anything FAILed.
# Written for 8.4.4000.73 (CLI RPM 8.4-20261130212954: the export directory is still under db_archive).

INSIGHT=${1:-}
REGION=${2:-}
EXPECT_VERSION=${3:-8.4.4000.73}

SERVICE=insight-initial-load
RPM_NAME=ctera-$SERVICE
JOB_JSON=/usr/local/ctera/data/microservices/jobs/insight-export/insight-export-job.json
EXPORT_DIR=/usr/local/lib/db_archive/$SERVICE
NEW_EXPORT_DIR=/usr/local/lib/ctera/work/$SERVICE
LOG_DIR=/usr/local/lib/ctera/work/logs/services/$SERVICE
PORTAL_CFG=/etc/ctera/portal.cfg
HIBERNATE_CFG=/usr/local/ctera/apache-tomcat/lib/portal/hibernate.cfg.xml
CREDS_FILE=/home/ctera/.aws/credentials
CONNECT_URL=http://localhost:8083
SDCONV_URL=http://127.0.0.1:9003/RPC2
MIN_FREE_GB=20

fails=0; warns=0
pass() { printf 'PASS  %s\n' "$*"; }
info() { printf 'INFO  %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; warns=$((warns + 1)); }
fail() { printf 'FAIL  %s\n' "$*"; fails=$((fails + 1)); }
section() { printf '\n== %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

if [ -z "$INSIGHT" ] || [ -z "$REGION" ]; then
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
fi
INSIGHT=${INSIGHT#https://}; INSIGHT=${INSIGHT%/}
INSIGHT_HOST=${INSIGHT%%/*}

echo "Insight initial load preflight on $(hostname) at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
[ "$(id -u)" = 0 ] || warn "not running as root: some checks may fail for lack of permission"

section "What this server runs"
port=""; sockdir=""
for d in /tmp /var/run/postgresql; do
  for s in "$d"/.s.PGSQL.*; do
    [ -S "$s" ] && [ -z "$port" ] && { port=${s##*.}; sockdir=$d; }
  done
done
kc_pid=$(pgrep -f 'ConnectDistributed|connect-distributed|ConnectStandalone' 2>/dev/null | head -n 1)
if [ -n "$port" ]; then info "a database (PostgreSQL socket $sockdir/.s.PGSQL.$port): the export can run here"
else info "no database: no export runs here, the export checks are skipped"; fi
if [ -n "$kc_pid" ]; then info "Kafka Connect (pid $kc_pid): the live stream writes to S3 from this server"
else info "no Kafka Connect process"; fi
[ -z "$port" ] && [ -z "$kc_pid" ] && warn "neither a database nor Kafka Connect runs here: only the network is checked"

section "Portal version and package"
if [ -r /etc/ctera/PORTAL_IMAGE_VERSION ]; then
  v=$(tr -d '[:space:]' < /etc/ctera/PORTAL_IMAGE_VERSION)
  if [ "$v" = "$EXPECT_VERSION" ]; then pass "Portal image version $v"; else warn "Portal image version is $v, expected $EXPECT_VERSION"; fi
else
  fail "/etc/ctera/PORTAL_IMAGE_VERSION cannot be read"
fi

grep -q '^CTERA_DB_MODE=.*external' "$PORTAL_CFG" 2>/dev/null && fail "portal.cfg says CTERA_DB_MODE=external: the initial load does not support an external database"

if [ -n "$port" ]; then  # ---- export checks: database servers only ----
if have rpm && r=$(rpm -q "$RPM_NAME" 2>/dev/null); then pass "package $r"; else fail "package $RPM_NAME is not installed"; fi
if [ -x /usr/local/bin/$SERVICE ]; then pass "command /usr/local/bin/$SERVICE"; else fail "/usr/local/bin/$SERVICE is missing"; fi
image=""
if [ -r "$JOB_JSON" ]; then
  pass "job definition $JOB_JSON"
  image=$(grep -o '"CONTAINER_IMAGE"[[:space:]]*:[[:space:]]*"[^"]*"' "$JOB_JSON" | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/')
else
  fail "job definition $JOB_JSON is missing"
fi

section "Tools the export needs"
for t in jq curl docker nomad consul psql; do
  if have "$t"; then pass "$t found"; else fail "$t not found in PATH"; fi
done
if have docker; then
  if [ -n "$image" ]; then
    if docker image inspect "$image" >/dev/null 2>&1; then pass "docker image $image is loaded"
    else fail "docker image $image is not loaded (docker load -i /opt/docker-images/$RPM_NAME.tar, then tag it)"; fi
  else
    warn "could not read the image name from the job definition; images found: $(docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep "$SERVICE" | tr '\n' ' ')"
  fi
fi

section "Export and log directories"
check_dir() {
  local d=$1 st
  if [ ! -d "$d" ]; then fail "$d does not exist"; return; fi
  st=$(stat -c '%U:%G %a' "$d" 2>/dev/null)
  case "$st" in
    *:ctera\ 2775) pass "$d ($st)";;
    *) fail "$d is $st, expected group ctera and mode 2775 (the Portal runs the CLI as ctera)";;
  esac
}
check_dir "$EXPORT_DIR"
check_dir "$LOG_DIR"
[ -d "$NEW_EXPORT_DIR" ] && warn "$NEW_EXPORT_DIR exists: a newer CLI package than this Portal build expects may be installed"
if [ -d "$EXPORT_DIR" ]; then
  free_kb=$(df -Pk "$EXPORT_DIR" 2>/dev/null | awk 'NR == 2 {print $4}')
  used=$(df -Ph "$EXPORT_DIR" 2>/dev/null | awk 'NR == 2 {print $5 " used, " $4 " free on " $6}')
  if [ -n "$free_kb" ] && [ "$free_kb" -ge $((MIN_FREE_GB * 1024 * 1024)) ]; then pass "space for the export: $used"
  else warn "less than ${MIN_FREE_GB}G free for the export: $used"; fi
  left=$(find "$EXPORT_DIR" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)
  [ "$left" -gt 0 ] && info "$EXPORT_DIR already holds $left entries (an earlier run?): $(ls -A "$EXPORT_DIR" 2>/dev/null | head -n 8 | tr '\n' ' ')"
fi

section "Nomad and Consul"
if have nomad; then
  if node=$(nomad node status -self 2>/dev/null); then
    name=$(echo "$node" | awk -F' *= *' '$1 == "Name" {print $2; exit}')
    status=$(echo "$node" | awk -F' *= *' '$1 == "Status" {print $2; exit}')
    elig=$(echo "$node" | awk -F' *= *' '$1 == "Eligibility" {print $2; exit}')
    if [ "$status" = ready ] && [ "$elig" = eligible ]; then pass "Nomad node $name is ready and eligible"
    else fail "Nomad node $name is $status / $elig"; fi
    echo "$node" | grep -q 'raw_exec' || warn "the Nomad node does not list the raw_exec driver, which the export job uses"
  else
    fail "nomad node status -self failed: the export runs through this server's Nomad client"
  fi
fi
if have consul; then
  if keys=$(consul kv get -recurse -keys insight-connector/ 2>&1); then
    pass "Consul KV can be read"
    if [ -z "$keys" ]; then info "no insight-connector keys yet (expected before Insight is configured)"
    else warn "insight-connector keys already exist: $(echo "$keys" | head -n 6 | tr '\n' ' ')"; fi
  else
    fail "Consul KV cannot be read: $(echo "$keys" | tail -n 1)"
  fi
fi

section "Database of this server"
PSQL=$(ls /usr/pgsql-*/bin/psql 2>/dev/null | sort -V | tail -n 1)
[ -n "$PSQL" ] || PSQL=psql
{
  dbuser=""
  [ -r "$PORTAL_CFG" ] && dbuser=$(sed -n 's/^CTERA_POSTGRES_USER=//p' "$PORTAL_CFG" | tail -n 1 | tr -d '[:space:]"')
  dbuser=${dbuser:-postgres}
  dbname=""
  [ -r "$HIBERNATE_CFG" ] && dbname=$(sed -n 's#.*"hibernate\.connection\.url"[^>]*>jdbc:postgresql://[^/]*/\([^?<]*\).*#\1#p' "$HIBERNATE_CFG" | head -n 1)
  dbname=${dbname:-postgres}
  q() { "$PSQL" -X -q -At -h "$sockdir" -p "$port" -U "$dbuser" -d "$dbname" -c "$1" 2>&1 </dev/null; }
  if rec=$(q "select pg_is_in_recovery()") && { [ "$rec" = t ] || [ "$rec" = f ]; }; then
    pass "connected to database $dbname as $dbuser"
    if [ "$rec" = t ]; then
      lag=$(q "select coalesce(extract(epoch from now()-pg_last_xact_replay_timestamp())::bigint, -1)")
      case "$lag" in
        ''|*[!0-9-]*) warn "this is a replica, but its replay lag could not be read: $lag";;
        *) if [ "$lag" -ge 0 ] && [ "$lag" -le 3600 ]; then pass "this is a REPLICA, replay lag ${lag}s (the export prefers a healthy replica)"
           else fail "this is a REPLICA and it is ${lag}s behind: the export refuses a replica more than 3600s behind"; fi;;
      esac
      hsf=$(q "show hot_standby_feedback"); delay=$(q "show max_standby_streaming_delay")
      if [ "$hsf" = on ] || [ "$delay" = -1 ]; then pass "a long scan survives on the standby (hot_standby_feedback=$hsf, max_standby_streaming_delay=$delay)"
      else warn "hot_standby_feedback=$hsf and max_standby_streaming_delay=$delay: a long scan on this standby can be cancelled"; fi
    else
      reps=$(q "select count(*) from pg_stat_replication")
      info "this is the PRIMARY database; streaming replicas connected: $reps (with a healthy replica the export runs on the replica's server, so run this check there too)"
    fi
    for tbl in files xattr; do
      [ "$(q "select to_regclass('public.$tbl') is not null")" = t ] || fail "table $tbl not found in database $dbname"
    done
    info "file rows (estimate): $(q "select reltuples::bigint from pg_class where oid = 'public.files'::regclass")"
  else
    fail "could not query the database through the socket as $dbuser: $(echo "$rec" | tail -n 1)"
  fi
}

section "Local services"
code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$SDCONV_URL" 2>/dev/null)
if [ "${code:-000}" != 000 ]; then pass "sdconv answers on $SDCONV_URL (HTTP $code)"
else fail "sdconv does not answer on $SDCONV_URL: the export needs it for the ACLs"; fi
fi  # ---- end of the export checks ----

section "Kafka Connect (the live stream after the initial load)"
if conns=$(curl -sf -m 15 "$CONNECT_URL/connectors?expand=status" 2>/dev/null); then
  pass "Kafka Connect answers on $CONNECT_URL"
  if have jq; then
    n=$(echo "$conns" | jq 'length' 2>/dev/null)
    if [ "${n:-0}" = 0 ]; then info "no connectors yet (expected before Insight is configured)"
    else
      # a failed task stays failed until it is restarted: show each one with the first line of its error
      bad=$(echo "$conns" | jq -r 'to_entries[] | .key as $n | .value.status.tasks[]? | select(.state != "RUNNING")
            | "\($n) task \(.id) is \(.state): \((.trace // "") | split("\n")[0] | .[0:200])"' 2>/dev/null)
      if [ -z "$bad" ]; then pass "$n connectors, every task RUNNING"
      else while IFS= read -r line; do fail "connector $line"; done <<< "$bad"; fi
    fi
  else
    warn "jq not found: connector task states were not checked (install jq and run this again); connectors now: $(echo "$conns" | head -c 300)"
  fi
  [ -z "$kc_pid" ] && warn "Kafka Connect does not run on this server (the port is only forwarded): run this script on the server that runs it too, the S3 line must PASS there"
else
  warn "Kafka Connect does not answer on $CONNECT_URL (messaging servers not set up, or not reachable from this server)"
fi
[ -n "$kc_pid" ] && info "Kafka Connect runs here: the 'S3 endpoint' line below decides whether the live stream can write to the bucket"

section "Portal credentials file"
if [ -f "$CREDS_FILE" ]; then
  info "$CREDS_FILE exists, last written $(stat -c %y "$CREDS_FILE" 2>/dev/null | cut -d. -f1) (the Portal writes it once Insight is configured)"
else
  info "$CREDS_FILE not there yet (expected before Insight is configured)"
fi

section "Network: Insight and S3"
# reach URL LABEL: any HTTP status proves DNS, route and TLS; 000 is a failure. A second try without
# certificate verification tells a certificate problem from a network one.
reach() {
  local url=$1 label=$2 code err
  err=$(curl -sS -o /dev/null -m 15 -w '%{http_code}' "$url" 2>&1); code=${err##*$'\n'}
  if [ "${#code}" = 3 ] && [ "$code" != 000 ]; then pass "$label reachable: $url (HTTP $code)"; return 0; fi
  code=$(curl -sk -o /dev/null -m 15 -w '%{http_code}' "$url" 2>/dev/null)
  if [ "${code:-000}" != 000 ]; then
    fail "$label answers (HTTP $code) but its certificate is not trusted by this server: $(echo "$err" | head -n 1)"
  else
    fail "$label NOT reachable: $url: $(echo "$err" | head -n 1)"
  fi
  return 1
}
if getent hosts "$INSIGHT_HOST" >/dev/null 2>&1; then pass "DNS resolves $INSIGHT_HOST -> $(getent hosts "$INSIGHT_HOST" | awk '{print $1; exit}')"
else fail "DNS does not resolve $INSIGHT_HOST"; fi
case "$INSIGHT" in
  */*) pass "Insight name has the air-gap form host/tenant ($INSIGHT)";;
  *) warn "Insight name '$INSIGHT' has no /tenant part: the Portal will treat it as SaaS, not air-gap";;
esac
reach "https://$INSIGHT/" "Insight host"
case "$REGION" in
  cn-*) s3host="s3.$REGION.amazonaws.com.cn";;
  *) s3host="s3.$REGION.amazonaws.com";;
esac
reach "https://$s3host/" "S3 endpoint of $REGION"
info "the Portal talks to Insight with Java's trust store, not this server's: a certificate from a private CA must be trusted there too"

section "Result"
echo "$(hostname): $fails FAIL, $warns WARN"
if [ "$fails" -gt 0 ]; then echo "NOT READY: fix the FAIL lines before Insight is configured."; exit 1; fi
echo "READY (review any WARN lines)."
exit 0
