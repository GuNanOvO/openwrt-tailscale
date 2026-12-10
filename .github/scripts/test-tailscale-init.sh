#!/bin/sh
# Verify the optional procd group wiring in the package init script.
set -eu

repo="${1:-.}"
init="$repo/package/tailscale/files/tailscale.init"
[ -f "$init" ] || { echo "init script not found: $init" >&2; exit 1; }

calls="$(mktemp)"
trap 'rm -f "$calls"' EXIT

config_load() { :; }
config_get() { eval "$1=\${CONFIG_$3:-${4:-}}"; }
config_get_bool() { eval "$1=\${CONFIG_$3:-${4:-}}"; }
service_running() { return 0; }
procd_open_instance() { echo "open" >> "$calls"; }
procd_set_param() { echo "$*" >> "$calls"; }
procd_append_param() { :; }
procd_close_instance() { echo "close" >> "$calls"; }
logger() { echo "$*" >> "$calls"; }

# shellcheck source=/dev/null
. "$init"

run_case() {
    CONFIG_group="$1"
    : > "$calls"
    set +e
    start_service
    rc=$?
    set -e
}

# Unset group: no procd group parameter, normal start.
run_case ""
[ "$rc" -eq 0 ] || { echo "empty group: start_service failed" >&2; exit 1; }
! grep -q '^group ' "$calls" || { echo "empty group unexpectedly passed to procd" >&2; exit 1; }

# Existing group: passed through as-is.
run_case root
[ "$rc" -eq 0 ] || { echo "valid group: start_service failed" >&2; exit 1; }
grep -qx 'group root' "$calls" || { echo "valid group not passed to procd" >&2; exit 1; }

# Missing group: fail fast before opening the procd instance.
run_case definitely-not-a-real-group-xyz
[ "$rc" -eq 1 ] || { echo "missing group should fail" >&2; exit 1; }
grep -q "group 'definitely-not-a-real-group-xyz' does not exist" "$calls" ||
    { echo "missing group was not logged" >&2; exit 1; }
! grep -qx 'open' "$calls" || { echo "procd instance opened before group validation" >&2; exit 1; }

echo "tailscale init group checks passed"
