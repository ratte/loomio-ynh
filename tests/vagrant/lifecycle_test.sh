#!/bin/bash
# Tests upgrades, backup and restore with existing data.
# Run in the VM: tests/vagrant/vm.sh run /vagrant/tests/vagrant/lifecycle_test.sh
set -uo pipefail
# shellcheck source=tests/vagrant/lib.sh
source "$(dirname "$0")/lib.sh"

readonly OLD_VERSION="3.18.0"
readonly OLD_SHA256="e8fd75da245334d1fef003bd4f9a7933529606a97c6c56f25eeaa028efbca76a"
readonly BACKUP="loomio-lifecycle-test"
readonly NEW_DOMAIN="moved.loomio-ynh.test"
readonly TITLE="Lifecycle discussion"
VERSION="$(sed -nE 's/^version = "(.*)~ynh.*/\1/p' "$PKG/manifest.toml")"
REVISION="$(sed -nE 's/^version = ".*~(ynh.*)"/\1/p' "$PKG/manifest.toml")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# A copy of this package that installs the older Loomio release
make_old_package() {
    local raw="https://raw.githubusercontent.com/loomio/loomio/v$OLD_VERSION"
    cp -r "$PKG" "$WORK/old"
    sed -i -E \
        -e "s|^version = \"$VERSION~ynh|version = \"$OLD_VERSION~ynh|" \
        -e "s|tags/v$VERSION\.tar\.gz|tags/v$OLD_VERSION.tar.gz|" \
        -e "s|sha256 = \".*\"|sha256 = \"$OLD_SHA256\"|" \
        -e "/resources.ruby/,/version/ s|version = .*|version = \"$(curl -fsSL "$raw/.ruby-version")\"|" \
        -e "/resources.nodejs/,/version/ s|version = .*|version = \"$(curl -fsSL "$raw/.node-version")\"|" \
        "$WORK/old/manifest.toml"
}

# A copy that fails after the database was migrated
make_broken_package() {
    cp -r "$PKG" "$WORK/broken"
    sed -i -E "s|^(version = \".*~ynh).*\"|\199\"|" "$WORK/broken/manifest.toml"
    sed -i "s|^_loomio_prepare_db$|&\nynh_psql_db_shell <<< 'UPDATE groups SET name = NULL;'\nynh_die 'Broken on purpose'|" \
        "$WORK/broken/scripts/upgrade"
}

create_data() {
    rails "
        u = User.find_by(is_admin: true)
        g = Group.new(name: 'Lifecycle group', group_privacy: 'secret')
        GroupService.create(group: g, actor: u)
        d = DiscussionService.create(params: { title: '$TITLE', description: 'x', group_id: g.id, private: true }, actor: u)
        b = ActiveStorage::Blob.create_and_upload!(io: StringIO.new('loomio-test'), filename: 'life.txt')
        puts 'created'"
}

check_data() {
    check_eq "group is there" 1 "$(rails 'puts Group.where(name: "Lifecycle group").count')"
    check_eq "discussion is there" 1 "$(rails "puts Discussion.where(title: '$TITLE').count")"
    check_eq "uploaded file is there" "loomio-test" \
        "$(rails 'puts ActiveStorage::Blob.find_by(filename: "life.txt").download')"
}

check_settings() {
    check_eq "secrets are unchanged" "$SECRETS" "$(setting secret_key_base)$(setting vapid_private_key)"
    check_eq "custom.env is kept" "Custom name" "$(rails 'puts ENV["SITE_NAME"]')"
}

app_version() { yunohost app info "$APP" --output-as json | python3 -c 'import json,sys; print(json.load(sys.stdin)["version"])'; }

readonly UNPROTECTED_WARNING="systemd does not apply the protection of"

# upgrade_logged <log file> [option...]: upgrades to this package, keeping the output
upgrade_logged() {
    local log="$1"
    shift
    yunohost app upgrade "$APP" -u "$PKG" "$@" > "$log" 2>&1
}

step "Install Loomio $OLD_VERSION and create data"
make_old_package
check "install old version" yunohost app install "$WORK/old" --force --args "$INSTALL_ARGS"
check_eq "version is $OLD_VERSION" "$OLD_VERSION~$REVISION" "$(app_version)"
check_eq "data created" "created" "$(create_data)"
echo 'SITE_NAME="Custom name"' > "$DATA/custom.env"
SECRETS="$(setting secret_key_base)$(setting vapid_private_key)"
check_data

step "Upgrade to $VERSION"
upgrade_log="$(mktemp)"
check "upgrade" upgrade_logged "$upgrade_log"
check_not "no warning about switched-off protection" grep -q "$UNPROTECTED_WARNING" "$upgrade_log"
check_eq "version is $VERSION" "$VERSION~$REVISION" "$(app_version)"
check_eq "no migrations are pending" "false" \
    "$(rails 'puts ActiveRecord::Base.connection_pool.migration_context.needs_migration?')"
check_running
check_data
check_settings

check_hardening

step "Failed upgrade"
make_broken_package
check_not "broken upgrade reports failure" yunohost app upgrade "$APP" -u "$WORK/broken"
check_eq "version is still $VERSION" "$VERSION~$REVISION" "$(app_version)"
check_running
check_data
check_settings

step "Switch Hot Cell off with a forced upgrade"
check_hotcell
yunohost app setting "$APP" hotcell -v 0
# A drop-in like the one LXC images add for every service
mkdir -p "/etc/systemd/system/$APP-worker.service.d"
printf '[Service]\nPrivateDevices=no\n' > "/etc/systemd/system/$APP-worker.service.d/zzz-test.conf"
check "forced upgrade" upgrade_logged "$upgrade_log" --force
check "upgrade warns that the worker's protection is off" grep -q "$UNPROTECTED_WARNING.*$APP-worker" "$upgrade_log"
rm -r "/etc/systemd/system/$APP-worker.service.d"
systemctl daemon-reload
systemctl restart "$APP-worker"
check_running
check_hotcell_off
check_data
yunohost app setting "$APP" hotcell -v 1

step "Backup, remove, restore"
yunohost backup delete "$BACKUP" >/dev/null 2>&1
check "backup" yunohost backup create --apps "$APP" --name "$BACKUP"
check "remove" yunohost app remove "$APP" --purge
check_not "data directory is gone" test -e "$DATA"
check "restore" yunohost backup restore "$BACKUP" --apps "$APP" --force
check_running
check_hardening
check_hotcell
check_data
check_settings

step "Change domain"
echo untouched > "$WORK/victim"
ln -sf "$WORK/victim" "$DIR/loomio.env"
yunohost domain add "$NEW_DOMAIN" >/dev/null 2>&1
check "change URL" yunohost app change-url "$APP" --domain "$NEW_DOMAIN" --path /
check_eq "new domain answers" 200 \
    "$(curl -sk -o /dev/null -w '%{http_code}' --resolve "$NEW_DOMAIN:443:127.0.0.1" "https://$NEW_DOMAIN/up")"
check_eq "root does not write through links planted by the app" "untouched root" \
    "$(cat "$WORK/victim") $(stat -c %U "$WORK/victim")"
check_eq "Loomio uses the new domain" "$NEW_DOMAIN" "$(rails 'puts ENV["CANONICAL_HOST"]')"
check_data

finish
