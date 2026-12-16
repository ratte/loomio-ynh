#!/bin/bash
# Checks that two instances run side by side and can be removed separately.
# Run in the VM: tests/vagrant/vm.sh run /vagrant/tests/vagrant/multi_test.sh
set -uo pipefail
# shellcheck source=tests/vagrant/lib.sh
source "$(dirname "$0")/lib.sh"

readonly SECOND_DOMAIN="second.loomio-ynh.test"
readonly SECOND_DIR="/var/www/${APP}__2"

up_status() { curl -sk -o /dev/null -w '%{http_code}' --resolve "$1:443:127.0.0.1" "https://$1/up"; }
second_rails() { sudo -u "${APP}__2" "$SECOND_DIR/loomio-run" bundle exec rails runner "$1" 2>/dev/null | tail -1; }

step "Install two instances"
yunohost domain add "$SECOND_DOMAIN" >/dev/null 2>&1
check "first instance" yunohost app install "$PKG" --force --args "$INSTALL_ARGS"
check "second instance" yunohost app install "$PKG" --force --args "${INSTALL_ARGS/$DOMAIN/$SECOND_DOMAIN}"
check_running
check_eq "second instance answers" 200 "$(up_status "$SECOND_DOMAIN")"
check "second background worker is active" systemctl is-active "${APP}__2-worker"
check "second sandbox is active" systemctl is-active "${APP}__2-hotcell"
check_not "second instance can't use the first sandbox" \
    sudo -u "${APP}__2" test -w "/run/$APP-hotcell/active_storage/work.sock"

step "Data is separate"
check_eq "group created in the second instance" "true" "$(second_rails 'puts Group.new(name: "Second").save(validate: false)')"
check_eq "first instance does not see it" 0 "$(rails 'puts Group.where(name: "Second").count')"

step "Remove the second instance"
check "remove" yunohost app remove "${APP}__2" --purge
check_not "second directory is gone" test -e "$SECOND_DIR"
check_running
check_hotcell

finish
