#!/usr/bin/env bash
# Fast argument-level checks for install.sh / install_en.sh.
# Full installation is tested separately because it needs an OpenWrt rootfs.
set -euo pipefail

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

expect_ok() {
    local script="$1"; shift
    if ! sh "$script" "$@" >/dev/null 2>&1; then
        fail "expected success: $script $*"
    fi
}

expect_fail() {
    local script="$1"; shift
    if sh "$script" "$@" >/dev/null 2>&1; then
        fail "expected failure: $script $*"
    fi
}

for script in install.sh install_en.sh; do
    echo "==> $script"
    help="$(sh "$script" --help)"
    for option in --persistent-install --temp-install --bin-install --mode --variant --cron-setup --uninstall; do
        case "$help" in
            *"$option"*) ;;
            *) fail "$script --help does not mention $option" ;;
        esac
    done

    expect_ok "$script" --help
    expect_fail "$script" --definitely-unknown
    expect_fail "$script" --temp-install --persistent-install
    expect_fail "$script" --mode bogus
    expect_fail "$script" --install-path
    expect_fail "$script" --variant
    expect_fail "$script" --variant --yes
    expect_fail "$script" --variant --persistent-install
    expect_fail "$script" --variant=
    expect_fail "$script" --variant bogus
    expect_fail "$script" --variant=bogus
    expect_fail "$script" --variant full --temp-install
    expect_fail "$script" --variant full --bin-install
    expect_fail "$script" --variant full --mode temp
    expect_fail "$script" --variant full --mode binary
done

# --custom-proxy is Chinese-only and needs a terminal; non-interactive runs
# must fail instead of looping on EOF.
if sh install.sh --custom-proxy </dev/null >/dev/null 2>&1; then
    fail "install.sh accepted --custom-proxy without a terminal"
fi

# The Chinese and English installers must expose the same CLI options.
# --custom-proxy is intentionally Chinese-only: install_en.sh is direct-only.
options() {
    sh "$1" --help | grep -oE -- '--[a-z][a-z-]*' | sort -u
}
if ! diff -u <(options install.sh | grep -v '^--custom-proxy$') <(options install_en.sh); then
    fail "install.sh and install_en.sh expose different CLI options"
fi

# BusyBox ash is the shell used on many OpenWrt images; catch compatibility
# differences that dash does not expose.
if command -v docker >/dev/null 2>&1; then
    echo "==> busybox ash"
    docker run --rm -v "$PWD:/repo:ro" busybox:1.36 sh -c '
        set -e
        for s in install.sh install_en.sh; do
            sh -n "/repo/$s"
            sh "/repo/$s" --help >/dev/null
            if sh "/repo/$s" --definitely-unknown >/dev/null 2>&1; then
                echo "FAIL: $s accepted an unknown argument under busybox" >&2
                exit 1
            fi
            if sh "/repo/$s" --temp-install --persistent-install >/dev/null 2>&1; then
                echo "FAIL: $s accepted conflicting modes under busybox" >&2
                exit 1
            fi
            if sh "/repo/$s" --mode bogus >/dev/null 2>&1; then
                echo "FAIL: $s accepted an invalid mode under busybox" >&2
                exit 1
            fi
            if sh "/repo/$s" --variant bogus >/dev/null 2>&1; then
                echo "FAIL: $s accepted an invalid variant under busybox" >&2
                exit 1
            fi
            if sh "/repo/$s" --variant --yes >/dev/null 2>&1; then
                echo "FAIL: $s accepted missing --variant value before --yes under busybox" >&2
                exit 1
            fi
            if sh "/repo/$s" --variant full --temp-install >/dev/null 2>&1; then
                echo "FAIL: $s accepted full + temp-install under busybox" >&2
                exit 1
            fi
        done
    '
else
    echo "SKIP: docker not available; BusyBox ash checks were not run"
fi

echo "all install-script argument checks passed"
