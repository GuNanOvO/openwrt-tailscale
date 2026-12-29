#!/usr/bin/env bash
# Verify x86_64 smoke-build artifacts across variants: package structure,
# permissions, binary architecture, UPX state, CLI flags, and LocalAPI runtime.
set -euo pipefail

artifact_dir="${1:-smoke-artifacts}"
arch="${2:-x86_64}"
sdk_version="${OPENWRT_APK_SDK:-25.12.0}"
sdk_image="ghcr.io/openwrt/sdk:${arch}-V${sdk_version}"
rootfs_image="${OPENWRT_ROOTFS_IMAGE:-ghcr.io/openwrt/rootfs:${arch}-openwrt-${sdk_version%.*}}"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

note() {
    echo "==> $*"
}

artifact_dir="$(cd "$artifact_dir" && pwd)"

check_hash() {
    local file="$1" hash_file="$2" expected actual
    [ -s "$file" ] || fail "missing $file"
    [ -s "$hash_file" ] || fail "missing $hash_file"
    expected="$(tr -d '[:space:]' < "$hash_file")"
    actual="$(sha256sum "$file" | awk '{print $1}')"
    [ "$actual" = "$expected" ] || fail "hash mismatch: $file"
    note "hash OK: $(basename "$file")"
}

check_tree() {
    local root="$1"
    [ -x "$root/usr/sbin/tailscaled" ] || fail "missing executable usr/sbin/tailscaled"
    [ -L "$root/usr/sbin/tailscale" ] || fail "usr/sbin/tailscale is not a symlink"
    [ "$(readlink "$root/usr/sbin/tailscale")" = "tailscaled" ] ||
        fail "usr/sbin/tailscale does not point to tailscaled"
    [ -x "$root/etc/init.d/tailscale" ] || fail "missing executable /etc/init.d/tailscale"
    [ -f "$root/etc/config/tailscale" ] || fail "missing /etc/config/tailscale"
    [ "$(stat -c %a "$root/etc/config/tailscale")" = "644" ] || fail "wrong config permissions"
    file "$root/usr/sbin/tailscaled" | grep -q 'ELF 64-bit' || fail "tailscaled is not ELF64"
    file "$root/usr/sbin/tailscaled" | grep -Eiq 'x86-64|x86_64|advanced micro devices x86-64' ||
        fail "tailscaled is not x86_64"
}

verify_variant() {
    local vdir="$1" variant="$2"
    local tmp version_file version ipk apk test_bin expected_stamp upx_expected

    note "Verifying variant '$variant' in $vdir"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' RETURN

    version_file="$vdir/version"
    [ -s "$version_file" ] || fail "[$variant] missing version file"
    version="$(tr -d '[:space:]' < "$version_file")"
    [ -n "$version" ] || fail "[$variant] empty version file"

    ipk="$(find "$vdir" -maxdepth 1 -name 'tailscale-*.ipk' -print -quit)"
    apk="$(find "$vdir" -maxdepth 1 -name 'tailscale-*.apk' -print -quit)"
    [ -n "$ipk" ] || fail "[$variant] missing .ipk package"
    [ -n "$apk" ] || fail "[$variant] missing .apk package"
    [ -s "$vdir/packages.adb" ] || fail "[$variant] missing packages.adb"
    [ -s "$vdir/Packages" ] || fail "[$variant] missing Packages"
    gzip -t "$vdir/Packages.gz" || fail "[$variant] invalid Packages.gz"

    check_hash "$ipk" "$vdir/ipk.sha256"
    check_hash "$apk" "$vdir/apk.sha256"

    if [ "$variant" = "full" ]; then
        [ ! -e "$vdir/tailscaled" ] || fail "[full] unexpected raw tailscaled binary"
        [ ! -e "$vdir/bin.sha256" ] || fail "[full] unexpected bin.sha256"
        [ ! -e "$vdir/bin.size" ] || fail "[full] unexpected bin.size"
    else
        [ -s "$vdir/tailscaled" ] || fail "[$variant] missing tailscaled"
        check_hash "$vdir/tailscaled" "$vdir/bin.sha256"
        [ "$(stat -c %s "$vdir/tailscaled")" = "$(tr -d '[:space:]' < "$vdir/bin.size")" ] ||
            fail "[$variant] bin.size mismatch"
    fi

    note "[$variant] checking IPK contents"
    mkdir -p "$tmp/ipk-outer" "$tmp/ipk-root"
    if tar -tzf "$ipk" >/dev/null 2>&1; then
        tar -xzf "$ipk" -C "$tmp/ipk-outer"
    else
        (cd "$tmp/ipk-outer" && ar x "$ipk")
    fi
    [ -s "$tmp/ipk-outer/data.tar.gz" ] || fail "[$variant] IPK has no data.tar.gz"
    tar -xzf "$tmp/ipk-outer/data.tar.gz" -C "$tmp/ipk-root"
    check_tree "$tmp/ipk-root"
    note "[$variant] IPK OK"

    note "[$variant] checking APK contents (apk-tools v3)"
    mkdir -p "$tmp/apk-root"
    docker run --rm \
        -u "$(id -u):$(id -g)" \
        -v "$vdir:/art:ro" \
        -v "$tmp/apk-root:/out" \
        "$sdk_image" \
        sh -c '/builder/staging_dir/host/bin/apk --allow-untrusted extract --destination /out --no-chown "/art/$1"' _ "$(basename "$apk")"
    check_tree "$tmp/apk-root"
    note "[$variant] APK OK"

    test_bin="$tmp/apk-root/usr/sbin/tailscaled"
    if [ "$variant" = "full" ]; then
        upx_expected=0
    else
        upx_expected=1
    fi

    if grep -aq 'UPX!' "$test_bin"; then
        [ "$upx_expected" -eq 1 ] || fail "[$variant] binary is UPX-compressed but expected uncompressed"
        note "[$variant] UPX compression confirmed"
    else
        [ "$upx_expected" -eq 0 ] || fail "[$variant] binary is NOT UPX-compressed"
        note "[$variant] uncompressed binary confirmed"
    fi

    case "$variant" in
        standard) expected_stamp="(OpenWrt-UPX)" ;;
        tiny) expected_stamp="(OpenWrt-Tiny)" ;;
        full) expected_stamp="(OpenWrt-Full)" ;;
        *) fail "unknown variant: $variant" ;;
    esac

    mkdir -p "$tmp/run"
    cp "$test_bin" "$tmp/run/tailscale"
    chmod +x "$tmp/run/tailscale"

    note "[$variant] checking version & CLI flags"
    local ver_out help_out base_version
    ver_out="$(docker run --rm -v "$tmp/run/tailscale:/tailscale:ro" "$rootfs_image" /tailscale version)"
    echo "$ver_out"
    base_version="${version%%-*}"
    echo "$ver_out" | grep -qF "$base_version" || fail "[$variant] binary version mismatch: $base_version"
    echo "$ver_out" | grep -qF "$expected_stamp" || fail "[$variant] missing version stamp: $expected_stamp"

    help_out="$(docker run --rm -v "$tmp/run/tailscale:/tailscale:ro" "$rootfs_image" /tailscale up --help 2>&1)"
    for flag in --advertise-routes --advertise-exit-node --accept-routes --exit-node --accept-dns; do
        echo "$help_out" | grep -qF -- "$flag" || fail "[$variant] tailscale up --help missing $flag"
    done

    note "[$variant] checking LocalAPI daemon startup & status"
    local runtime_out
    if [ "$variant" = "tiny" ]; then
        if [ -c /dev/net/tun ]; then
            runtime_out="$(docker run --rm --network none \
                --cap-add=NET_ADMIN --device=/dev/net/tun \
                -e TS_DEBUG_FIREWALL_MODE=nftables \
                -v "$tmp/run/tailscale:/tailscale:ro" \
                "$rootfs_image" sh -c '
                    set -e
                    ln -sf /tailscale /tmp/tailscaled
                    /tmp/tailscaled --tun=tailscale0 --state=mem: --socket=/tmp/ts.sock --no-logs-no-support >/tmp/ts.log 2>&1 &
                    pid=$!
                    i=0
                    while [ ! -S /tmp/ts.sock ] && [ "$i" -lt 15 ]; do
                        kill -0 "$pid" 2>/dev/null || { cat /tmp/ts.log >&2; exit 1; }
                        sleep 1
                        i=$((i + 1))
                    done
                    [ -S /tmp/ts.sock ] || { echo "socket timeout" >&2; cat /tmp/ts.log >&2; kill "$pid" 2>/dev/null || true; exit 1; }
                    /tailscale --socket=/tmp/ts.sock status --json
                    rc=$?
                    kill "$pid" 2>/dev/null || true
                    wait "$pid" 2>/dev/null || true
                    exit $rc
                ')"
        else
            if [ "${CI:-}" = "true" ] || [ "${REQUIRE_TINY_TUN:-0}" = "1" ]; then
                fail "[$variant] /dev/net/tun unavailable in CI; refusing to skip live TUN LocalAPI check"
            fi
            note "[$variant] /dev/net/tun unavailable on host; skipping live TUN LocalAPI check (non-CI)"
            return 0
        fi
    else
        runtime_out="$(docker run --rm --network none \
            -v "$tmp/run/tailscale:/tailscale:ro" \
            "$rootfs_image" sh -c '
                set -e
                ln -sf /tailscale /tmp/tailscaled
                /tmp/tailscaled --tun=userspace-networking --state=mem: --socket=/tmp/ts.sock --no-logs-no-support >/tmp/ts.log 2>&1 &
                pid=$!
                i=0
                while [ ! -S /tmp/ts.sock ] && [ "$i" -lt 15 ]; do
                    kill -0 "$pid" 2>/dev/null || { cat /tmp/ts.log >&2; exit 1; }
                    sleep 1
                    i=$((i + 1))
                done
                [ -S /tmp/ts.sock ] || { echo "socket timeout" >&2; cat /tmp/ts.log >&2; kill "$pid" 2>/dev/null || true; exit 1; }
                /tailscale --socket=/tmp/ts.sock status --json
                rc=$?
                kill "$pid" 2>/dev/null || true
                wait "$pid" 2>/dev/null || true
                exit $rc
            ')"
    fi

    echo "$runtime_out" | grep -q '"BackendState"' || fail "[$variant] status --json missing BackendState"
    if echo "$runtime_out" | grep -Eiq 'Access denied|panic:'; then
        fail "[$variant] LocalAPI returned error/panic: $runtime_out"
    fi
    note "[$variant] LocalAPI runtime OK"
}

if [ -f "$artifact_dir/version" ]; then
    verify_variant "$artifact_dir" "standard"
else
    found_any=0
    for variant in standard tiny full; do
        if [ -d "$artifact_dir/$variant" ]; then
            verify_variant "$artifact_dir/$variant" "$variant"
            found_any=1
        fi
    done
    [ "$found_any" -eq 1 ] || fail "no variant directories found under $artifact_dir"
fi

note "all smoke artifact checks passed"
