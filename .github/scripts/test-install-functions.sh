#!/bin/sh
# Unit checks for install.sh helpers. Run inside BusyBox/OpenWrt.
# Usage: sh test-install-functions.sh /repo [/repo/install.sh]
set -eu

if [ ! -f /.dockerenv ] && [ "${INSTALL_TEST_IN_CONTAINER:-0}" != "1" ]; then
    echo "refusing to run outside a container; set INSTALL_TEST_IN_CONTAINER=1 to override" >&2
    exit 1
fi

repo="${1:-/repo}"
script="${2:-$repo/install.sh}"
[ -f "$script" ] || { echo "missing script: $script" >&2; exit 1; }
trap 'rm -rf /tmp/install-mocks /tmp/install-not-a-dir /tmp/tailscale-install-test' EXIT INT TERM

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

mocks=/tmp/install-mocks
rm -rf "$mocks"
mkdir -p "$mocks/opkg" "$mocks/apk" "$mocks/none"
cat > "$mocks/opkg/opkg" <<'MOCK'
#!/bin/sh
if [ "$1" = "print-architecture" ]; then
    printf 'arch all 1\narch noarch 1\narch %s 10\n' "${MOCK_ARCH:-x86_64}"
fi
MOCK
cat > "$mocks/apk/apk" <<'MOCK'
#!/bin/sh
exit 0
MOCK
chmod +x "$mocks/opkg/opkg" "$mocks/apk/apk"

orig_path="$PATH"
INSTALL_SH_TESTING=1 . "$script"

# version_gt
version_gt "1.100.0" "1.99.0" || fail "1.100.0 > 1.99.0"
if version_gt "1.99.0" "1.100.0"; then fail "1.99.0 < 1.100.0"; fi
version_gt "1.106.4-r2" "1.106.4-r1" || fail "-r2 > -r1"
# version_gt is >=; callers check equality first.
version_gt "1.106.4-r1" "1.106.4-r1" || fail "equal versions"

# check_package_manager
PATH="$mocks/opkg"
PACKAGE_MANAGER=""
check_package_manager >/dev/null
[ "$PACKAGE_MANAGER" = "opkg" ] || fail "opkg detection"
PATH="$mocks/apk"
PACKAGE_MANAGER=""
check_package_manager >/dev/null
[ "$PACKAGE_MANAGER" = "apk" ] || fail "apk detection"
PATH="$mocks/none"
PACKAGE_MANAGER=""
check_package_manager >/dev/null 2>&1
[ -z "$PACKAGE_MANAGER" ] || fail "missing package manager detection"

# check_device_target
PATH="$mocks/opkg:$orig_path"
PACKAGE_MANAGER=opkg
DEVICE_TARGET=""
check_device_target >/dev/null
[ "$DEVICE_TARGET" = "x86_64" ] || fail "opkg arch parsing: $DEVICE_TARGET"
mkdir -p /etc/apk
printf 'x86_64\n' > /etc/apk/arch
PACKAGE_MANAGER=apk
DEVICE_TARGET=""
check_device_target >/dev/null
[ "$DEVICE_TARGET" = "x86_64" ] || fail "apk arch parsing: $DEVICE_TARGET"
if (
    export MOCK_ARCH=powerpc_64_e5500
    PACKAGE_MANAGER=opkg
    check_device_target
) >/dev/null 2>&1; then
    fail "unsupported architecture accepted"
fi

# validate_install_path
validate_install_path /tmp/tailscale-install-test >/dev/null
if validate_install_path /etc >/dev/null 2>&1; then fail "/etc accepted"; fi
if validate_install_path "/tmp/path with space" >/dev/null 2>&1; then fail "space accepted"; fi
touch /tmp/install-not-a-dir
if validate_install_path /tmp/install-not-a-dir/sub >/dev/null 2>&1; then
    fail "path below a file accepted"
fi


# test_proxy: first proxy fails, second succeeds (Chinese script only).
if type test_proxy >/dev/null 2>&1; then
    mkdir -p "$mocks/wget-proxy"
    cat > "$mocks/wget-proxy/wget" <<'MOCK'
#!/bin/sh
for arg in "$@"; do
    case "$arg" in
        *http://good/*) printf '1.106.4\n'; exit 0 ;;
        *http://bad/*) exit 1 ;;
    esac
done
exit 1
MOCK
    chmod +x "$mocks/wget-proxy/wget"
    PATH="$mocks/wget-proxy:$orig_path"
    DEVICE_TARGET="x86_64"
    USE_CUSTOM_PROXY="false"
    AVAILABLE_URL_HEAD=""
    PROXYS="http://bad http://good"
    test_proxy >/dev/null
    [ "$AVAILABLE_URL_HEAD" = "http://good" ] || fail "proxy fallback: $AVAILABLE_URL_HEAD"
    if (
        PROXYS="http://bad"
        AVAILABLE_URL_HEAD=""
        USE_CUSTOM_PROXY="false"
        test_proxy
    ) >/dev/null 2>&1; then
        fail "all proxies failing should exit non-zero"
    fi
    # non_fatal=true must return 1 instead of exiting, and stale TS_PROXY_URL for
    # standard must not match ACTIVE_REPO=gunanovo/openwrt-tailscale-tiny
    set_variant "tiny" >/dev/null
    TS_PROXY_URL="https://ghfast.top/https://raw.githubusercontent.com/gunanovo/openwrt-tailscale/refs/heads/feed"
    PROXYS="http://bad"
    AVAILABLE_URL_HEAD=""
    if test_proxy "true" >/dev/null 2>&1; then
        fail "test_proxy non_fatal should fail when stale TS_PROXY_URL is for standard"
    fi
    TS_PROXY_URL=""
    set_variant "standard" >/dev/null
fi

# downloader: SHA256 success and mismatch.
sleep() { :; }
mkdir -p "$mocks/wget-download"
cat > "$mocks/wget-download/wget" <<'MOCK'
#!/bin/sh
out=""
url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -cO) out="$2"; shift 2 ;;
        --timeout=*) shift ;;
        http*) url="$1"; shift ;;
        *) shift ;;
    esac
done
case "$url" in
    *ipk.sha256|*apk.sha256) printf '%s\n' "${MOCK_HASH:-}" > "$out" ;;
    *) printf 'package-data\n' > "$out" ;;
esac
MOCK
printf '#!/bin/sh\nexit 0\n' > "$mocks/sleep"
chmod +x "$mocks/wget-download/wget" "$mocks/sleep"
PATH="$mocks/wget-download:$mocks:$orig_path"
TAILSCALE_FILE="tailscale-1.2.3-r1"
DEVICE_TARGET="x86_64"
PACKAGE_MANAGER="opkg"
AVAILABLE_URL_HEAD="http://mock"
TAILSCALE_URL="http://mock"
MOCK_HASH="$(printf 'package-data\n' | sha256sum | awk '{print $1}')"
export MOCK_HASH
rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.sha256"
downloader >/dev/null
[ -s "/tmp/$TAILSCALE_FILE.ipk" ] || fail "downloader did not produce the package"
if (
    MOCK_HASH="deadbeef"
    rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.sha256"
    downloader
) >/dev/null 2>&1; then
    fail "downloader accepted a bad SHA256"
fi
rm -f "/tmp/$TAILSCALE_FILE.ipk" "/tmp/$TAILSCALE_FILE.sha256"

# check_tailscale_install_status: none / persistent / temp / binary.
status_reset() {
    rm -f /usr/bin/tailscaled /usr/sbin/tailscaled /tmp/tailscaled /usr/sbin/.tailscale_install_mode
    rm -rf /tmp/binary-ts
    mkdir -p /usr/sbin
    TAILSCALE_INSTALL_STATUS="none"
    IS_TAILSCALE_INSTALLED="false"
    FOUND_TAILSCALE_FILE="false"
}

status_reset
check_tailscale_install_status >/dev/null || true
[ "$IS_TAILSCALE_INSTALLED" = "false" ] || fail "not-installed status"

status_reset
printf 'binary\n' > /usr/sbin/tailscaled
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_INSTALL_STATUS" = "persistent" ] || fail "persistent status: $TAILSCALE_INSTALL_STATUS"

status_reset
printf 'binary\n' > /tmp/tailscaled
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_INSTALL_STATUS" = "temp" ] || fail "temp status: $TAILSCALE_INSTALL_STATUS"

status_reset
mkdir -p /tmp/binary-ts
printf 'binary\n' > /tmp/binary-ts/tailscaled
ln -s /tmp/binary-ts/tailscaled /usr/sbin/tailscaled
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_INSTALL_STATUS" = "binary" ] || fail "binary status: $TAILSCALE_INSTALL_STATUS"

status_reset
mkdir -p /tmp/binary-ts
printf 'binary\n' > /tmp/binary-ts/tailscaled
printf 'binary:/tmp/binary-ts\n' > /usr/sbin/.tailscale_install_mode
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_INSTALL_STATUS" = "binary" ] || fail "marker status: $TAILSCALE_INSTALL_STATUS"
status_reset

# set_variant & auto_select_installed_variant
set_variant "tiny" >/dev/null
[ "$TAILSCALE_VARIANT" = "tiny" ] || fail "set_variant tiny"
[ "$ACTIVE_REPO" = "gunanovo/openwrt-tailscale-tiny" ] || fail "set_variant tiny repo: $ACTIVE_REPO"
set_variant "full" >/dev/null
[ "$TAILSCALE_VARIANT" = "full" ] || fail "set_variant full"
[ "$ACTIVE_REPO" = "gunanovo/openwrt-tailscale-full" ] || fail "set_variant full repo: $ACTIVE_REPO"
if set_variant "bogus" >/dev/null 2>&1; then
    fail "set_variant accepted bogus"
fi
if type test_proxy >/dev/null 2>&1; then
    USE_CUSTOM_PROXY="true"
    CUSTOM_PROXY_BASE="https://proxy.example.com"
    set_variant "tiny" >/dev/null
    case "$PROXYS" in
        "https://proxy.example.com/https://raw.githubusercontent.com/gunanovo/openwrt-tailscale-tiny/refs/heads/feed") ;;
        *) fail "set_variant did not preserve custom proxy: $PROXYS" ;;
    esac
    USE_CUSTOM_PROXY="false"
    CUSTOM_PROXY_BASE=""
fi
set_variant "standard" >/dev/null
TAILSCALE_LOCAL_VARIANT="tiny"
VARIANT_EXPLICIT="false"
auto_select_installed_variant
[ "$TAILSCALE_VARIANT" = "tiny" ] || fail "auto_select_installed_variant did not select tiny"
VARIANT_EXPLICIT="true"
set_variant "full" >/dev/null
auto_select_installed_variant
[ "$TAILSCALE_VARIANT" = "full" ] || fail "auto_select_installed_variant overrode explicit variant"
VARIANT_EXPLICIT="false"
set_variant "standard" >/dev/null

# Leaving binary mode must restore the canonical init path before the custom
# binary is removed, so package post-install hooks cannot call a missing path.
status_reset
mkdir -p /tmp/binary-ts /etc/init.d
printf 'binary\n' > /tmp/binary-ts/tailscaled
printf 'binary:/tmp/binary-ts\n' > "$TAILSCALE_MODE_MARKER"
cat > /etc/init.d/tailscale <<'INIT'
#!/bin/sh
procd_set_param command /tmp/binary-ts/tailscaled
INIT
IS_TAILSCALE_INSTALLED="true"
clean_old_installation >/dev/null
[ ! -e /tmp/binary-ts/tailscaled ] || fail "clean_old_installation left custom binary"
[ ! -e "$TAILSCALE_MODE_MARKER" ] || fail "clean_old_installation left mode marker"
grep -q '/usr/sbin/tailscaled' /etc/init.d/tailscale || fail "init path was not restored to /usr/sbin/tailscaled"
if grep -q '/tmp/binary-ts/tailscaled' /etc/init.d/tailscale; then
    fail "init still points at removed custom binary"
fi
rm -f /etc/init.d/tailscale

# check_tailscale_install_status variant detection + marker fallback
cat > "$mocks/tailscale" <<'MOCK'
#!/bin/sh
if [ "$1" = "version" ]; then
    printf '1.106.7\n  tailscale commit: deadbeef (OpenWrt-Tiny)\n'
fi
MOCK
chmod +x "$mocks/tailscale"
PATH="$mocks:$orig_path"
mkdir -p /usr/sbin
printf 'binary\n' > /usr/sbin/tailscaled
TAILSCALE_LOCAL_VARIANT=""
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_LOCAL_VARIANT" = "tiny" ] || fail "variant detection from tailscale version: $TAILSCALE_LOCAL_VARIANT"
cat > "$mocks/tailscale" <<'MOCK'
#!/bin/sh
if [ "$1" = "version" ]; then
    printf '1.106.7\n  tailscale commit: deadbeef (OpenWrt-Full)\n'
fi
MOCK
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_LOCAL_VARIANT" = "full" ] || fail "variant detection for full: $TAILSCALE_LOCAL_VARIANT"
rm -f /usr/sbin/tailscaled "$mocks/tailscale"
printf 'tiny\n' > /usr/sbin/.tailscale_variant
# Stale marker when nothing is installed must NOT set TAILSCALE_LOCAL_VARIANT
TAILSCALE_LOCAL_VARIANT=""
IS_TAILSCALE_INSTALLED="false"
check_tailscale_install_status >/dev/null || true
[ -z "$TAILSCALE_LOCAL_VARIANT" ] || fail "stale marker leaked when not installed: $TAILSCALE_LOCAL_VARIANT"
# Post-reboot temp wrapper (no /tmp/tailscaled) should fall back to marker
printf '#!/bin/sh\nexec /tmp/tailscaled "$@"\n' > /usr/sbin/tailscaled
TAILSCALE_LOCAL_VARIANT=""
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_LOCAL_VARIANT" = "tiny" ] || fail "variant fallback from marker: $TAILSCALE_LOCAL_VARIANT"

# OpenWrt BusyBox often builds tr without POSIX character classes; menu input
# trimming and variant-marker fallback must not rely on [:space:].
real_tr="$(command -v tr)"
mkdir -p "$mocks/limited-tr"
cat > "$mocks/limited-tr/tr" <<MOCK
#!/bin/sh
for arg in "\$@"; do
    case "\$arg" in
        *'[:space:]'*)
            echo "tr: character class not supported" >&2
            exit 1
            ;;
    esac
done
exec "$real_tr" "\$@"
MOCK
chmod +x "$mocks/limited-tr/tr"
PATH="$mocks/limited-tr:$mocks:$orig_path"
if ! type trim_input >/dev/null 2>&1; then
    fail "trim_input helper missing"
fi
[ "$(trim_input ' 2 ')" = "2" ] || fail "trim_input did not trim whitespace"
[ "$(trim_input '2a')" = "2a" ] || fail "trim_input stripped non-whitespace characters"
rm -f /usr/sbin/tailscaled "$mocks/tailscale" /tmp/tailscaled
printf '#!/bin/sh\nexec /tmp/tailscaled "$@"\n' > /usr/sbin/tailscaled
printf 'standard\n' > /usr/sbin/.tailscale_variant
TAILSCALE_LOCAL_VARIANT=""
check_tailscale_install_status >/dev/null || true
[ "$TAILSCALE_LOCAL_VARIANT" = "standard" ] || fail "standard variant fallback from marker: $TAILSCALE_LOCAL_VARIANT"
rm -f /usr/sbin/tailscaled /usr/sbin/.tailscale_variant
PATH="$mocks:$orig_path"

# get_tailscale_info with full variant (must hit openwrt-tailscale-full and not require bin.size)
mkdir -p "$mocks/wget-full"
cat > "$mocks/wget-full/wget" <<'MOCK'
#!/bin/sh
for arg in "$@"; do
    case "$arg" in
        *openwrt-tailscale-full*/version) printf '1.106.7-r1\n'; exit 0 ;;
        *openwrt-tailscale-tiny*/version) printf '1.106.7-r1\n'; exit 0 ;;
        *openwrt-tailscale-tiny*/bin.size) printf '4928307\n'; exit 0 ;;
        */bin.size) exit 1 ;;
    esac
done
exit 1
MOCK
chmod +x "$mocks/wget-full/wget"
PATH="$mocks/wget-full:$orig_path"
set_variant "full" >/dev/null
AVAILABLE_URL_HEAD="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
DEVICE_TARGET="x86_64"
DEVICE_MEM_FREE="64"
DEVICE_STORAGE_AVAILABLE="40"
get_tailscale_info
[ "$TAILSCALE_FILE_SIZE" = "30" ] || fail "full file size expected 30, got $TAILSCALE_FILE_SIZE"
[ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ] || fail "full persistent installable expected true"
[ "$TAILSCALE_TEMP_INSTALLABLE" = "false" ] || fail "full temp installable expected false"
[ "$TAILSCALE_BINARY_INSTALLABLE" = "false" ] || fail "full binary installable expected false"
# Low-flash full guard: 15MB free + 7MB standard binary = 22MB <= 30 -> false
DEVICE_STORAGE_AVAILABLE="15"
TAILSCALE_INSTALL_STATUS="persistent"
mkdir -p /usr/sbin
dd if=/dev/zero of=/usr/sbin/tailscaled bs=1048576 count=7 2>/dev/null
get_tailscale_info
[ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "false" ] || fail "full should not be installable on 15M free + 7M standard"
# In-place full upgrade: 17MB free + 28MB existing full binary = 45MB > 30 -> true
DEVICE_STORAGE_AVAILABLE="17"
dd if=/dev/zero of=/usr/sbin/tailscaled bs=1048576 count=28 2>/dev/null
get_tailscale_info
[ "$TAILSCALE_PERSISTENT_INSTALLABLE" = "true" ] || fail "full in-place upgrade should be installable on 17M free + 28M existing"
rm -f /usr/sbin/tailscaled
TAILSCALE_INSTALL_STATUS="none"
DEVICE_STORAGE_AVAILABLE="40"
set_variant "tiny" >/dev/null
AVAILABLE_URL_HEAD="https://raw.githubusercontent.com/${ACTIVE_REPO}/refs/heads/feed"
get_tailscale_info
[ "$TAILSCALE_FILE_SIZE" = "4" ] || fail "tiny file size expected 4, got $TAILSCALE_FILE_SIZE"
set_variant "standard" >/dev/null

# cron_check_update: skip equal/missing, update when newer and idle, skip when active.
CRON_LOG="/tmp/cron-test.log"
cron_called="/tmp/cron-called"
persistent_install() { echo persistent >> "$cron_called"; return 0; }
temp_install() { echo temp >> "$cron_called"; return 0; }
binary_install() { echo binary >> "$cron_called"; return 0; }
cat > "$mocks/tailscale" <<'MOCK'
#!/bin/sh
if [ "$1" = "status" ]; then
    printf '%s\n' "${MOCK_STATUS:-100.64.0.1 idle}"
fi
MOCK
chmod +x "$mocks/tailscale"
PATH="$mocks:$orig_path"
TAILSCALE_INSTALL_STATUS="persistent"
CRON_LOG="/tmp/cron-test.log"

reset_cron() { rm -f "$CRON_LOG" "$cron_called"; }
TAILSCALE_LOCAL_VERSION=""; TAILSCALE_LATEST_VERSION="1.2.4"
reset_cron; cron_check_update; [ ! -s "$cron_called" ] || fail "cron updated without local version"
TAILSCALE_LOCAL_VERSION="1.2.3"; TAILSCALE_LATEST_VERSION=""
reset_cron; cron_check_update; [ ! -s "$cron_called" ] || fail "cron updated without remote version"
TAILSCALE_LOCAL_VERSION="1.2.3"; TAILSCALE_LATEST_VERSION="1.2.3"
reset_cron; cron_check_update; [ ! -s "$cron_called" ] || fail "cron updated an equal version"
TAILSCALE_LOCAL_VERSION="1.2.3"; TAILSCALE_LATEST_VERSION="1.2.4"; MOCK_STATUS="100.64.0.1 idle"; export MOCK_STATUS
reset_cron; cron_check_update; grep -q persistent "$cron_called" || fail "cron did not update an idle peer"
TAILSCALE_LOCAL_VERSION="1.2.3"; TAILSCALE_LATEST_VERSION="1.2.4"; MOCK_STATUS="100.64.0.1 active"; export MOCK_STATUS
reset_cron; cron_check_update; [ ! -s "$cron_called" ] || fail "cron updated with an active peer"

# Uninstall must remove cron integration and package-manager config backups,
# while keeping the user-managed installer at /usr/sbin/install.sh.
mkdir -p /etc/crontabs /etc/config /etc/init.d /usr/sbin
printf '0 4 * * * /usr/sbin/tailscale-update-check >/dev/null 2>&1 %s\n' "$CRON_ID" > /etc/crontabs/root
printf '#!/bin/sh\n' > "$CRON_SCRIPT"
printf '#!/bin/sh\n' > /usr/sbin/tailscale-install.sh
printf '#!/bin/sh\n' > /usr/sbin/install.sh
printf 'backup\n' > /etc/config/tailscale-opkg
printf 'config\n' > /etc/config/tailscale
printf '#!/bin/sh\n' > /etc/init.d/tailscale
if ! (
    tailscale_stoper() { :; }
    ip() { :; }
    script_exit() { exit 0; }
    YES_MODE="true"
    TAILSCALE_INSTALL_STATUS="temp"
    PACKAGE_MANAGER="opkg"
    PATH="$mocks/opkg:$mocks:$orig_path"
    remove
) >/dev/null 2>&1; then
    fail "remove() failed in uninstall cleanup test"
fi
if grep -q "$CRON_ID" /etc/crontabs/root 2>/dev/null; then
    fail "uninstall left cron entry"
fi
[ ! -e "$CRON_SCRIPT" ] || fail "uninstall left cron script"
[ ! -e /usr/sbin/tailscale-install.sh ] || fail "uninstall left cron installer snapshot"
[ ! -e /etc/config/tailscale-opkg ] || fail "uninstall left opkg config backup"
[ -f /usr/sbin/install.sh ] || fail "uninstall removed user installer /usr/sbin/install.sh"
rm -f /etc/crontabs/root /usr/sbin/install.sh /etc/config/tailscale /etc/init.d/tailscale

echo "install helper checks passed: $script"
