#!/bin/bash
# Checks signing in with a YunoHost account through the Dex app.
# Run in the VM: tests/vagrant/vm.sh run /vagrant/tests/vagrant/dex_test.sh
set -uo pipefail
# shellcheck source=tests/vagrant/lib.sh
source "$(dirname "$0")/lib.sh"

readonly DEX_DOMAIN="dex.loomio-ynh.test"
readonly MEMBER="alice"
readonly TEST_PASSWORD="Yunohost-Test-1234"
readonly CA_SOURCE="/etc/yunohost/certs/yunohost.org/ca.pem"

# The VM has no public certificates, so let it trust YunoHost's own ones
trust_local_certificates() {
    cp "$CA_SOURCE" /usr/local/share/ca-certificates/yunohost-test.crt
    update-ca-certificates
}

# dex_login <user> <password>: prints the email of the person signed in to Loomio
dex_login() {
    local jar page form_url
    jar="$(mktemp)"
    page="$(mktemp)"
    form_url="$(curl -sL -b "$jar" -c "$jar" -o "$page" -w '%{url_effective}' "https://$DOMAIN/oauth/oauth")"
    curl -sL -b "$jar" -c "$jar" -o "$page" \
        --data-urlencode "login=$1" --data-urlencode "password=$2" "$form_url"
    curl -s -b "$jar" "https://$DOMAIN/api/v1/boot/site" \
        | python3 -c 'import json, sys
data = json.load(sys.stdin)
users = data.get("users") or [{}]
print(users[0].get("email") or "")' 2>/dev/null
    rm -f "$jar" "$page"
}

accounts_with() { rails "puts User.where(email: '$1').count"; }
dex_knows_loomio() { grep -q "id: $APP" /var/www/dex/config.yaml && systemctl is-active dex; }

step "Prepare Dex and a second YunoHost account"
check "trust local certificates" trust_local_certificates
yunohost domain add "$DEX_DOMAIN" >/dev/null 2>&1
check "install Dex" yunohost app install dex --force --args "domain=$DEX_DOMAIN&path=/"
yunohost user create "$MEMBER" --fullname "Alice Test" --domain loomio-ynh.test --password "$TEST_PASSWORD" >/dev/null 2>&1

step "Install Loomio with Dex"
check "install" yunohost app install "$PKG" --force --args "$INSTALL_ARGS&dex=dex"
check_running
check "Loomio is registered in Dex" wait_for 60 dex_knows_loomio
check_eq "Dex entry was written by Dex, not root" dex "$(stat -c %U "/var/www/dex/config.yaml.d/$APP")"
check "Dex secret is not in YunoHost's logs" no_secret_in_logs dex_secret

step "Sign in with YunoHost accounts"
check_eq "admin is signed in" "$ADMIN@loomio-ynh.test" "$(dex_login "$ADMIN" "$TEST_PASSWORD")"
check_eq "admin still has one account" 1 "$(accounts_with "$ADMIN@loomio-ynh.test")"
check_eq "new person is signed in" "$MEMBER@loomio-ynh.test" "$(dex_login "$MEMBER" "$TEST_PASSWORD")"
check_eq "new person is no admin" "false" "$(rails "puts User.find_by(email: '$MEMBER@loomio-ynh.test').is_admin.present?")"
check_eq "wrong password is refused" "" "$(dex_login "$MEMBER" "wrong-password")"

step "Upgrade with Dex"
check "forced upgrade" yunohost app upgrade "$APP" -u "$PKG" --force
check "Loomio is registered in Dex" wait_for 60 dex_knows_loomio
check_eq "sign-in works after the upgrade" "$MEMBER@loomio-ynh.test" "$(dex_login "$MEMBER" "$TEST_PASSWORD")"

step "Turn the YunoHost sign-in off and on again"
yunohost app setting "$APP" dex -v ""
check "upgrade with sign-in off" yunohost app upgrade "$APP" -u "$PKG" --force
check_eq "YunoHost sign-in is switched off" "" "$(rails 'puts ENV["OAUTH_APP_KEY"]')"
check_not "Loomio is no longer registered in Dex" test -e "/var/www/dex/config.yaml.d/$APP"
yunohost app setting "$APP" dex -v dex
check "upgrade with sign-in on" yunohost app upgrade "$APP" -u "$PKG" --force
check "Loomio is registered in Dex" wait_for 60 dex_knows_loomio
check_eq "sign-in works again" "$MEMBER@loomio-ynh.test" "$(dex_login "$MEMBER" "$TEST_PASSWORD")"

step "Remove Dex while Loomio uses it"
check "remove Dex" yunohost app remove dex --purge
check "upgrade without Dex" yunohost app upgrade "$APP" -u "$PKG" --force
check_running
check_eq "YunoHost sign-in is switched off" "" "$(rails 'puts ENV["OAUTH_APP_KEY"]')"
check "remove" yunohost app remove "$APP" --purge

finish
