#!/bin/bash
# Controls the test VM. Full output goes to logs/, only a summary is printed.
#
#   tests/vagrant/vm.sh up            create the VM and save the "clean" snapshot
#   tests/vagrant/vm.sh reset         go back to the "clean" snapshot
#   tests/vagrant/vm.sh run <command> sync the package and run a command as root
#   tests/vagrant/vm.sh check         check that YunoHost works in the VM
set -euo pipefail

readonly SNAPSHOT="clean"
readonly TAIL_LINES=25

cd "$(dirname "$0")/../.."
mkdir -p logs

# logged <name> <command...>: log everything, print the result (and the tail on failure)
logged() {
    local name="$1" start=$SECONDS status=0
    shift
    local log
    log="logs/$(date +%Y%m%d-%H%M%S)-$name.log"
    "$@" >"$log" 2>&1 || status=$?
    if [[ "$status" -eq 0 ]]; then
        echo "OK    $name ($((SECONDS - start))s) $log"
    else
        echo "FAIL  $name, exit $status ($((SECONDS - start))s) $log"
        tail -n "$TAIL_LINES" "$log"
        grep '^FAILED ' "$log" || true
    fi
    grep '^RESULT ' "$log" || true
    return "$status"
}

in_vm() { vagrant ssh -c "sudo bash -c $(printf '%q' "$1")" -- -T; }

# A restored snapshot starts with the old time, which breaks apt and TLS
sync_clock() { in_vm "date -u -s @$(date +%s)"; }

has_snapshot() { vagrant snapshot list 2>/dev/null | grep -qw "$SNAPSHOT"; }

check_vm() {
    # shellcheck disable=SC2016 # expanded inside the VM
    in_vm 'set -e
        grep -q "^VERSION_CODENAME=trixie" /etc/os-release
        yunohost --version
        for s in nginx postfix slapd yunohost-api; do systemctl is-active "$s"; done
        yunohost domain list --output-as plain | grep -xF loomio.loomio-ynh.test
        curl -ksf -o /dev/null https://localhost/yunohost/admin/
        test "$(id -u)" = 0'
}

case "${1:-}" in
    up)
        logged up vagrant up --provider virtualbox
        logged check check_vm
        has_snapshot || logged snapshot vagrant snapshot save "$SNAPSHOT"
        ;;
    reset)
        logged reset vagrant snapshot restore --no-provision "$SNAPSHOT"
        logged clock sync_clock
        ;;
    run)
        [[ -n "${2:-}" ]] || { echo "usage: $0 run <command>" >&2; exit 2; }
        logged rsync vagrant rsync
        logged run in_vm "$2"
        ;;
    check) logged check check_vm ;;
    *)
        sed -n '2,8s/^# \{0,1\}//p' "$0"
        exit 2
        ;;
esac
