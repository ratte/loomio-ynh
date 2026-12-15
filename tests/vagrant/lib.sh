#!/bin/bash
# Shared helpers for the tests that run as root inside the VM.

# shellcheck disable=SC2034 # used by the scripts that source this file
readonly PKG="/vagrant" APP="loomio" DOMAIN="loomio.loomio-ynh.test" ADMIN="ynhadmin"
readonly DIR="/var/www/$APP" DATA="/home/yunohost.app/$APP"
readonly INSTALL_ARGS="domain=$DOMAIN&init_main_permission=visitors&admin=$ADMIN&open_registration=0"
PASS=0
FAIL=0

step() { echo; echo "=== $*"; }
ok() { echo "PASS $*"; PASS=$((PASS + 1)); }
ko() { echo "FAILED $*"; FAIL=$((FAIL + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else ko "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ko "$d"; else ok "$d"; fi; }
check_eq() { if [[ "$2" == "$3" ]]; then ok "$1"; else ko "$1 (expected '$2', got '$3')"; fi; }
finish() { echo; echo "RESULT $PASS passed, $FAIL failed"; [[ "$FAIL" -eq 0 ]]; }

web() { curl -sk --resolve "$DOMAIN:443:127.0.0.1" "$@"; }
status() { web -o /dev/null -w '%{http_code}' "$@"; }
rails() { sudo -u "$APP" "$DIR/loomio-run" bundle exec rails runner "$1" 2>/dev/null | tail -1; }
setting() { yunohost app setting "$APP" "$1"; }

# wait_for <seconds> <command...>
wait_for() {
    local end=$((SECONDS + $1))
    shift
    until "$@" >/dev/null 2>&1; do
        [[ "$SECONDS" -lt "$end" ]] || return 1
        sleep 2
    done
}

# The app could replace its own files, so root must never run them
root_refuses_loomio_run() { ! "$DIR/loomio-run" true; }

# no_secret_in_logs <setting...>: YunoHost's logs can be shared with one click
no_secret_in_logs() {
    local key value
    for key in "$@"; do
        value="$(setting "$key")"
        [[ -n "$value" ]] || return 1
        if grep -rqF -- "$value" /var/log/yunohost; then return 1; fi
    done
}

# Sends wrong sign-in codes while pretending to come from a private network
last_status_of_spoofed_sign_ins() {
    local jar token code codes=""
    jar="$(mktemp)"
    web -L -c "$jar" -o /dev/null "https://$DOMAIN/"
    token="$(awk '$6 == "csrftoken" {print $7}' "$jar" | python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.stdin.read().strip()))')"
    for _ in 1 2 3 4 5 6 7; do
        # The request comes from a public address, or the limits would not apply
        code="$(status -X POST -b "$jar" -H 'Content-Type: application/json' -H "Origin: https://$DOMAIN" \
            -H "X-CSRF-TOKEN: $token" -H 'X-Forwarded-For: 203.0.113.7' -H "Forwarded: for=10.0.0.1" \
            -d '{"user":{"email":"nobody@example.org","code":"100000"}}' "https://$DOMAIN/api/v1/sessions")"
        codes+="$code "
    done
    echo "spoofed sign-in answers: $codes" >&2
    rm -f "$jar"
    echo "$code"
}

check_hardening() {
    check_eq "sign-in limit can't be bypassed with a Forwarded header" 429 "$(last_status_of_spoofed_sign_ins)"
    check "root refuses to run the app's loomio-run" root_refuses_loomio_run
    check_eq "app can't replace its log files" "root:$APP 750" "$(stat -c '%U:%G %a' "/var/log/$APP")"
    check "secrets are not in YunoHost's logs" no_secret_in_logs secret_key_base inbound_email_password vapid_private_key
}

websocket_status() {
    web -o /dev/null -w '%{http_code}' --http1.1 --max-time 5 \
        -H "Connection: Upgrade" -H "Upgrade: websocket" -H "Origin: https://$DOMAIN" \
        -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
        "https://$DOMAIN$1" || true
}

job_done() {
    [[ "$(rails 'puts SolidQueue::Job.where.not(finished_at: nil).exists? || SolidQueue::RecurringExecution.exists?')" == "true" ]]
}

check_running() {
    local port asset service
    port="$(setting port)"
    for service in "$APP" "$APP-worker"; do
        check "$service is active" systemctl is-active "$service"
        check_eq "$service did not crash and restart" 0 "$(systemctl show -p NRestarts --value "$service")"
    done
    check_eq "health check over HTTPS" 200 "$(status "https://$DOMAIN/up")"
    check_eq "start page over HTTPS" 200 "$(status -L "https://$DOMAIN/")"
    asset="$(grep -oE '/vue/assets/[^"]+\.js' "$DIR/public/vue/index.html" | head -1)"
    check_eq "web client script is served" 200 "$(status "https://$DOMAIN$asset")"
    check_eq "user manual is served" 200 "$(status -L "https://$DOMAIN/docs/en/")"
    check_eq "WebSocket /cable connects" 101 "$(websocket_status /cable)"
    check_eq "WebSocket /collab_server connects" 101 "$(websocket_status /collab_server)"
    check "app listens on localhost only" bash -c "ss -Hltn 'sport = :$port' | grep -q 127.0.0.1"
    check_not "app is not reachable from outside" bash -c "ss -Hltn 'sport = :$port' | grep -qvE '127.0.0.1'"
    check_eq "config is private" "400 $APP" "$(stat -c '%a %U' "$DIR/loomio.env")"
    check "background jobs are processed" wait_for 120 job_done
    check_eq "admin account exists" "true" "$(rails 'puts User.find_by(is_admin: true).email_verified')"
}
