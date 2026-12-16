#!/bin/bash
# Checks a fresh install and its removal. Installs the app if it is missing.
# Run in the VM: tests/vagrant/vm.sh run /vagrant/tests/vagrant/install_test.sh
set -uo pipefail
# shellcheck source=tests/vagrant/lib.sh
source "$(dirname "$0")/lib.sh"

readonly MAILDIR="/var/mail/$ADMIN"

count_mail() { grep -rlF "$1" "$MAILDIR" 2>/dev/null | wc -l; }
got_mail() { [[ "$(count_mail "$1")" -gt 0 ]]; }

# post_json <path> <json>: sends a request the way Loomio's web client does
post_json() {
    local token
    token="$(awk '$6 == "csrftoken" {print $7}' "$cookies" | python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.stdin.read().strip()))')"
    status -X POST -b "$cookies" -c "$cookies" -H 'Content-Type: application/json' \
        -H "Origin: https://$DOMAIN" -H "X-CSRF-TOKEN: $token" -d "$2" "https://$DOMAIN$1"
}

step "Install"
if [[ ! -d "/etc/yunohost/apps/$APP" ]]; then
    check "install" yunohost app install "$PKG" --force --args "$INSTALL_ARGS"
fi
check_running
check_hardening
check_hotcell

step "Sign-in by mail and upload"
email="$(rails 'puts User.find_by(is_admin: true).email')"
cookies="$(mktemp)"
web -L -c "$cookies" -o /dev/null "https://$DOMAIN/"
check_eq "sign-in mail can be requested" 200 "$(post_json /api/v1/login_tokens "{\"email\":\"$email\"}")"
check "sign-in mail arrives in the mailbox" wait_for 60 got_mail "$APP@$DOMAIN"
code="$(rails 'puts LoginToken.last.code')"
check "mail contains the sign-in code" got_mail "$code"
check_eq "admin can sign in with the code" 200 \
    "$(post_json /api/v1/sessions "{\"user\":{\"email\":\"$email\",\"code\":\"$code\"}}")"
check_eq "admin page opens after sign-in" 200 "$(status -b "$cookies" "https://$DOMAIN/admin")"
check_not "admin page is closed without sign-in" test "$(status "https://$DOMAIN/admin")" = 200
rm -f "$cookies"

blob_path="$(rails 'b = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("loomio-test"), filename: "t.txt"); puts Rails.application.routes.url_helpers.rails_blob_path(b, only_path: true)')"
check_eq "uploaded file can be downloaded" "loomio-test" "$(web -L "https://$DOMAIN$blob_path")"
check "uploads are stored in the data directory" bash -c "find '$DATA/storage' -type f | grep -q ."

step "Remove"
db_name="$(setting db_name)"
check "remove" yunohost app remove "$APP" --purge
check_not "services are gone" bash -c "ls /etc/systemd/system/$APP*.service"
check_not "system user is gone" id "$APP"
check_not "sandbox user is gone" id "$APP-hotcell"
check_not "ptrace setting is gone" test -e "/etc/sysctl.d/60-$APP-hotcell.conf"
check_not "install directory is gone" test -e "$DIR"
check_not "data directory is gone" test -e "$DATA"
check_not "nginx config is gone" test -e "/etc/nginx/conf.d/$DOMAIN.d/$APP.conf"
check_not "database is gone" bash -c "sudo -u postgres psql -lqt | cut -d'|' -f1 | grep -qw '$db_name'"
check_not "YunoHost services are gone" bash -c "yunohost service status | grep -q '^$APP'"
check "nginx config is valid" nginx -t

finish
