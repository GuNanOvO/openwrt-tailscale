#!/usr/bin/env bash
# End-to-end install/uninstall test inside an OpenWrt rootfs container.
# procd is not running in the container, so service start is expected to fail;
# package installation, file layout, and uninstall are what we verify here.
set -euo pipefail

image="${1:?image required}"
script="${2:?script required}"
mode="${3:-persistent}"
[ -f "$script" ] || { echo "missing $script" >&2; exit 1; }

case "$mode" in
    persistent|bin|temp) ;;
    *) echo "invalid mode: $mode" >&2; exit 1 ;;
esac

docker run --rm -v "$PWD:/repo:ro" "$image" sh -c '
    set -e
    cp "/repo/$1" /tmp/install.sh
    chmod +x /tmp/install.sh
    mkdir -p /var/lock /var/run
    if command -v opkg >/dev/null 2>&1; then
        opkg update >/dev/null 2>&1 || true
    fi

    case "$2" in
        persistent) install_args="--persistent-install --yes" ;;
        bin)        install_args="--bin-install /tmp/tailscale-bin --yes" ;;
        temp)       install_args="--temp-install --yes" ;;
    esac

    # shellcheck disable=SC2086
    if ! /tmp/install.sh $install_args >/tmp/install.out 2>&1; then
        echo "install exited non-zero (container service start is expected to fail)"
        tail -40 /tmp/tailscale-install.log 2>/dev/null || tail -40 /tmp/install.out
    fi

    case "$2" in
        persistent)
            [ -x /usr/sbin/tailscaled ] || { echo "tailscaled missing" >&2; exit 1; }
            [ -e /usr/sbin/tailscale ] || { echo "tailscale CLI missing" >&2; exit 1; }
            /usr/sbin/tailscale version | head -2
            ;;
        bin)
            [ -x /tmp/tailscale-bin/tailscaled ] || { echo "binary missing" >&2; exit 1; }
            [ -L /tmp/tailscale-bin/tailscale ] || { echo "binary CLI symlink missing" >&2; exit 1; }
            [ -L /usr/sbin/tailscaled ] || { echo "usr symlink missing" >&2; exit 1; }
            [ -e /usr/sbin/tailscale ] || { echo "usr CLI symlink missing" >&2; exit 1; }
            /tmp/tailscale-bin/tailscale version | head -2
            ;;
        temp)
            [ -x /tmp/tailscaled ] || { echo "temp binary missing" >&2; exit 1; }
            [ -e /tmp/tailscale ] || { echo "temp CLI missing" >&2; exit 1; }
            [ -x /usr/sbin/tailscaled ] || { echo "temp wrapper missing" >&2; exit 1; }
            [ -x /usr/sbin/tailscale ] || { echo "temp CLI wrapper missing" >&2; exit 1; }
            /usr/sbin/tailscale version | head -2
            ;;
    esac
    [ -f /etc/init.d/tailscale ] || { echo "init script missing" >&2; exit 1; }
    [ -f /etc/config/tailscale ] || { echo "config missing" >&2; exit 1; }

    if ! /tmp/install.sh --uninstall --yes >/tmp/uninstall.out 2>&1; then
        echo "uninstall failed" >&2
        tail -40 /tmp/tailscale-uninstall.log 2>/dev/null || tail -40 /tmp/uninstall.out
        exit 1
    fi

    if command -v apk >/dev/null 2>&1; then
        [ -z "$(apk info -e tailscale 2>/dev/null || true)" ] ||
            { echo "tailscale is still in the apk database" >&2; exit 1; }
    fi
    case "$2" in
        persistent) rm_paths="/usr/sbin/tailscale /usr/sbin/tailscaled" ;;
        bin)        rm_paths="/usr/sbin/tailscale /usr/sbin/tailscaled /tmp/tailscale-bin/tailscale /tmp/tailscale-bin/tailscaled" ;;
        temp)       rm_paths="/usr/sbin/tailscale /usr/sbin/tailscaled /tmp/tailscale /tmp/tailscaled" ;;
    esac
    for p in $rm_paths; do
        { [ ! -e "$p" ] && [ ! -L "$p" ]; } || { echo "not removed: $p" >&2; exit 1; }
    done
    { [ ! -e /etc/init.d/tailscale ] && [ ! -L /etc/init.d/tailscale ]; } ||
        { echo "init script not removed" >&2; exit 1; }
    { [ ! -e /etc/config/tailscale ] && [ ! -L /etc/config/tailscale ]; } ||
        { echo "config not removed" >&2; exit 1; }
    echo "install/uninstall OK: $1 ($2 mode)"
' _ "$script" "$mode"
