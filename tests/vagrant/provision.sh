#!/bin/bash
# Installs and post-installs YunoHost inside the test VM, or inside the arm64
# container of .github/workflows/arm64.yml (idempotent).
# The credentials below are for this local throwaway VM only.
set -euo pipefail

readonly YNH_VERSION="${1:-13}"
readonly DOMAIN="loomio-ynh.test"
readonly APP_DOMAIN="loomio.loomio-ynh.test"
readonly ADMIN_USER="ynhadmin" # "admin" is reserved by YunoHost
readonly ADMIN_PASS="Yunohost-Test-1234"
readonly YNH_APT_SOURCES="/etc/apt/sources.list.d/yunohost.sources"

export DEBIAN_FRONTEND=noninteractive

if ! command -v yunohost >/dev/null; then
    apt-get update -qq
    apt-get install -y -qq curl ca-certificates jq
    if ! systemd-detect-virt --quiet --container; then
        # Headers let the VirtualBox Guest Additions rebuild for the upgraded kernel
        apt-get install -y -qq linux-headers-amd64 systemd-timesyncd
        # The box has no GRUB install device in debconf, which aborts the upgrade
        echo "grub-pc grub-pc/install_devices multiselect /dev/sda" | debconf-set-selections
    fi

    case "$YNH_VERSION" in
        # YunoHost 13 (trixie) is published in the "testing" channel
        13) url="https://install.yunohost.org/trixie" channel="testing" ;;
        12) url="https://install.yunohost.org" channel="stable" ;;
        *) echo "Unsupported YunoHost version: $YNH_VERSION" >&2; exit 1 ;;
    esac
    installer="$(mktemp)"
    curl -fsSL "$url" -o "$installer"
    bash "$installer" -a -d "$channel"
    rm -f "$installer"
fi

# Do not keep pulling testing upgrades afterwards
if [[ -f "$YNH_APT_SOURCES" ]]; then
    sed -i -E '/^Components:/ s/[[:space:]]+testing\b//' "$YNH_APT_SOURCES"
fi

if [[ ! -f /etc/yunohost/installed ]]; then
    yunohost tools postinstall \
        --domain "$DOMAIN" \
        --username "$ADMIN_USER" \
        --fullname "Test Admin" \
        --password "$ADMIN_PASS" \
        --ignore-dyndns \
        --force-diskspace
fi

if ! yunohost domain list --output-as plain | grep -qxF "$APP_DOMAIN"; then
    yunohost domain add "$APP_DOMAIN"
fi

# YunoHost restricts SSH to certain groups; keep "vagrant ssh" working
if id vagrant >/dev/null 2>&1; then
    groupadd -f ssh.app
    usermod -aG ssh.app vagrant
fi

echo "YunoHost ready: $ADMIN_USER / $ADMIN_PASS"
