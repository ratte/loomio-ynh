#!/bin/bash

# PostgreSQL extensions used by Loomio. Some need superuser rights, so they are
# created here and not by Loomio's migrations.
readonly loomio_extensions=(citext hstore pg_stat_statements pg_trgm pgcrypto)

# Memory limit for building the web client, same as upstream's Dockerfile
readonly loomio_node_memory_mb=2048

_loomio_create_extensions() {
    local extension
    for extension in "${loomio_extensions[@]}"; do
        ynh_psql_db_shell "$db_name" <<< "CREATE EXTENSION IF NOT EXISTS $extension;"
    done
}

# Runs a function without bash's trace, which would write secrets into
# YunoHost's logs. Don't use ynh_config_add or ynh_safe_rm inside: they turn the
# trace on again.
_loomio_untraced() {
    local trace_state
    trace_state="$(set +o | grep xtrace)"
    set +o xtrace
    "$@"
    eval "$trace_state"
}

# Generates the secrets that are still missing from the app settings
_loomio_ensure_secrets() {
    ynh_app_setting_set_default --key=secret_key_base --value="$(openssl rand -hex 64)"
    ynh_app_setting_set_default --key=inbound_email_password --value="$(openssl rand -hex 32)"
}

# Uploaded files live in the data directory, outside of the replaceable code
_loomio_link_data() {
    local link
    for link in storage public/system public/files; do
        ynh_safe_rm "$install_dir/$link"
        ln -s "$data_dir/$(basename "$link")" "$install_dir/$link"
    done
    chown -R "$app:$app" "$data_dir"
}

# Runs as Dex's user: root must not run or write files that Dex can replace
_loomio_register_in_dex() {
    local dex_dir entry
    dex_dir="$(ynh_app_setting_get --app="$dex" --key=install_dir)"
    entry="$dex_dir/config.yaml.d/$app"
    ynh_app_setting_set_default --key=dex_secret --value="$(openssl rand -hex 32)"

    # Package versions before 3.19.1~ynh2 created the entry as root
    if ! sudo -u "$dex" test -w "$entry"; then sudo -u "$dex" rm -f "$entry"; fi
    # Dex notices the new file and restarts by itself
    sudo -u "$dex" bash "$dex_dir/add_config.sh" "$app" "$app" "https://$domain/oauth/authorize" "$dex_secret"
}

# Registers Loomio in the chosen Dex app and adds the sign-in button. Loomio
# keeps working without it, so a missing Dex app is only a warning.
_loomio_add_dex_config() {
    # The admin may have chosen another Dex app, or none, since the last time
    if [[ "${dex_registered:-}" != "${dex:-}" ]]; then _loomio_remove_dex_config; fi
    if [[ -z "${dex:-}" || "$dex" == "_none" ]]; then return 0; fi
    if [[ ! -d "/etc/yunohost/apps/$dex" ]]; then
        ynh_print_warn "The app $dex is not installed: signing in with a YunoHost account is switched off"
        return 0
    fi

    local dex_url dex_path
    dex_path="$(ynh_app_setting_get --app="$dex" --key=path)"
    dex_url="https://$(ynh_app_setting_get --app="$dex" --key=domain)${dex_path%/}"
    _loomio_untraced _loomio_register_in_dex
    dex_registered="$dex"
    ynh_app_setting_set --key=dex_registered --value="$dex_registered"

    cat >> "$install_dir/loomio.env" << EOF

OAUTH_AUTH_URL=$dex_url/auth
OAUTH_TOKEN_URL=$dex_url/token
OAUTH_PROFILE_URL=$dex_url/userinfo
OAUTH_SCOPE="openid email profile"
OAUTH_APP_KEY=$app
OAUTH_APP_SECRET=$dex_secret
OAUTH_LOGIN_PROVIDER_NAME=YunoHost
EOF
}

_loomio_remove_dex_config() {
    if [[ -z "${dex_registered:-}" ]]; then return 0; fi
    if [[ -d "/etc/yunohost/apps/$dex_registered" ]]; then
        sudo -u "$dex_registered" rm -f \
            "$(ynh_app_setting_get --app="$dex_registered" --key=install_dir)/config.yaml.d/$app"
    fi
    dex_registered=""
    ynh_app_setting_delete --key=dex_registered
}

# The app owns its directory and could plant links there, which would make root
# overwrite other files. Only call this while the app is stopped.
_loomio_remove_planted_links() {
    local file
    for file in loomio.env loomio-run vapid.env; do
        if [[ -L "$install_dir/$file" ]]; then rm "$install_dir/$file"; fi
    done
}

_loomio_add_config() {
    _loomio_remove_planted_links

    # Stored once: the YunoHost account may be deleted later
    if [[ -z "${admin_mail:-}" ]]; then
        admin_mail="$(ynh_user_get_info --username="$admin" --key=mail)"
        ynh_app_setting_set --key=admin_mail --value="$admin_mail"
    fi

    ynh_config_add --template="loomio.env" --destination="$install_dir/loomio.env"
    if [[ "$open_registration" -eq 0 ]]; then
        echo "FEATURES_DISABLE_CREATE_USER=1" >> "$install_dir/loomio.env"
    fi
    _loomio_add_dex_config
    ynh_store_file_checksum "$install_dir/loomio.env"
    chown "$app:$app" "$install_dir/loomio.env"
    chmod 400 "$install_dir/loomio.env"

    ynh_config_add --template="loomio-run" --destination="$install_dir/loomio-run"
    chown "root:$app" "$install_dir/loomio-run"
    chmod 750 "$install_dir/loomio-run"
}

# Never run this file as root: the app could have replaced it
_loomio_run() { ynh_exec_as_app "$install_dir/loomio-run" "$@"; }

_loomio_install_gems() {
    _loomio_run bundle config set --local path vendor/bundle
    _loomio_run bundle config set --local frozen true
    ynh_hide_warnings _loomio_run bundle install --jobs "$(nproc)"
    _loomio_run bundle clean
}

_loomio_ensure_push_keys() {
    if [[ -n "${vapid_private_key:-}" ]]; then return 0; fi
    local keys
    keys="$(_loomio_run bundle exec ruby -rweb-push -e 'k = WebPush.generate_key; puts k.public_key, k.private_key')"
    vapid_public_key="$(sed -n 1p <<< "$keys")"
    vapid_private_key="$(sed -n 2p <<< "$keys")"
    [[ -n "$vapid_private_key" ]] || ynh_die "Could not generate the browser push keys"
    ynh_app_setting_set --key=vapid_public_key --value="$vapid_public_key"
    ynh_app_setting_set --key=vapid_private_key --value="$vapid_private_key"
}

# Browser push keys need the web-push gem, so they come after the gems
_loomio_add_push_keys() {
    _loomio_untraced _loomio_ensure_push_keys
    ynh_config_add --template="vapid.env" --destination="$install_dir/vapid.env"
    chown "$app:$app" "$install_dir/vapid.env"
    chmod 400 "$install_dir/vapid.env"
}

_loomio_build_client() {
    local npm_version npm_dir="$install_dir/tmp/npm"
    npm_version="$(cat "$install_dir/.npm-version")"

    pushd "$install_dir/vue"
        # Loomio insists on an exact npm version
        ynh_hide_warnings ynh_exec_as_app npm_config_cache="$npm_dir/cache" \
            npm install --global --prefix "$npm_dir" "npm@$npm_version" --no-audit --no-fund
        ynh_hide_warnings ynh_exec_as_app PATH="$npm_dir/bin:$PATH" npm_config_cache="$npm_dir/cache" \
            npm ci --no-audit --no-fund
        ynh_hide_warnings ynh_exec_as_app PATH="$npm_dir/bin:$PATH" npm_config_cache="$npm_dir/cache" \
            NODE_OPTIONS="--max-old-space-size=$loomio_node_memory_mb" npm run build
    popd
    [[ -f "$install_dir/public/vue/index.html" ]] || ynh_die "The web client was not built"
}

# Built-in user manual (/docs). Loomio works without it, so failure is no error.
_loomio_build_docs() {
    local pagefind_dir="$install_dir/vue/node_modules/pagefind"
    local binary
    binary="$(find "$install_dir/vue/node_modules/@pagefind" -path '*/bin/pagefind_extended' -type f -print -quit)"
    if ! ynh_hide_warnings _loomio_run env PAGEFIND_BINARY="$binary" \
        PAGEFIND_LICENSE="$pagefind_dir/LICENSE/LICENSE" bundle exec ruby docs/help/build.rb; then
        ynh_print_warn "The built-in user manual could not be built"
        ynh_safe_rm "$install_dir/public/docs"
    fi
}

# Everything between unpacked sources and a runnable app
_loomio_build() {
    _loomio_install_gems
    _loomio_add_push_keys
    _loomio_build_client
    _loomio_build_docs
    ynh_hide_warnings _loomio_run bundle exec rails assets:precompile
    ynh_safe_rm "$install_dir/vue/node_modules"
    ynh_safe_rm "$install_dir/tmp/npm"
}

_loomio_prepare_db() {
    _loomio_create_extensions
    ynh_hide_warnings _loomio_run bundle exec rails db:prepare
}

# systemd opens the log files as root, so the app must not be able to swap them
# for links to other files
_loomio_protect_logs() {
    chown "root:$app" "/var/log/$app"
    chmod 750 "/var/log/$app"
    find "/var/log/$app" -type l -delete
}

_loomio_add_system_config() {
    ynh_config_add_nginx
    ynh_config_add_logrotate
    _loomio_protect_logs
    ynh_config_add_systemd
    ynh_config_add_systemd --service="$app-worker" --template="worker.service"
    yunohost service add "$app" --description="Loomio web app" --log="/var/log/$app/$app.log"
    yunohost service add "$app-worker" --description="Loomio background jobs" --log="/var/log/$app/$app-worker.log"
}

_loomio_start() {
    ynh_systemctl --service="$app" --action=start --wait_until="Listening on http"
    ynh_systemctl --service="$app-worker" --action=start
}

_loomio_stop() {
    ynh_systemctl --service="$app-worker" --action=stop
    ynh_systemctl --service="$app" --action=stop
}
