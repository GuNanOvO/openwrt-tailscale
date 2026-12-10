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

echo "install helper checks passed: $script"
