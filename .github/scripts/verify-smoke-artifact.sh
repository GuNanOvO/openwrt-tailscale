#!/usr/bin/env bash
# Verify the x86_64 smoke-build artifact: package structure, permissions,
# binary architecture, UPX runtime, and index metadata.
set -euo pipefail

artifact_dir="${1:-smoke-artifacts}"
arch="${2:-x86_64}"
sdk_version="${OPENWRT_APK_SDK:-25.12.0}"
sdk_image="ghcr.io/openwrt/sdk:${arch}-V${sdk_version}"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

note() {
    echo "==> $*"
}

artifact_dir="$(cd "$artifact_dir" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

version_file="$artifact_dir/version"
[ -s "$version_file" ] || fail "missing version file"
version="$(tr -d '[:space:]' < "$version_file")"
[ -n "$version" ] || fail "empty version file"

ipk="$(find "$artifact_dir" -maxdepth 1 -name 'tailscale-*.ipk' -print -quit)"
apk="$(find "$artifact_dir" -maxdepth 1 -name 'tailscale-*.apk' -print -quit)"
[ -n "$ipk" ] || fail "missing .ipk package"
[ -n "$apk" ] || fail "missing .apk package"
[ -s "$artifact_dir/tailscaled" ] || fail "missing tailscaled"
[ -s "$artifact_dir/packages.adb" ] || fail "missing packages.adb"
[ -s "$artifact_dir/Packages" ] || fail "missing Packages"
gzip -t "$artifact_dir/Packages.gz" || fail "invalid Packages.gz"

check_hash() {
    local file="$1" hash_file="$2" expected actual
    [ -s "$file" ] || fail "missing $file"
    [ -s "$hash_file" ] || fail "missing $hash_file"
    expected="$(tr -d '[:space:]' < "$hash_file")"
    actual="$(sha256sum "$file" | awk '{print $1}')"
    [ "$actual" = "$expected" ] || fail "hash mismatch: $file"
    note "hash OK: $(basename "$file")"
}

check_hash "$ipk" "$artifact_dir/ipk.sha256"
check_hash "$apk" "$artifact_dir/apk.sha256"
check_hash "$artifact_dir/tailscaled" "$artifact_dir/bin.sha256"
[ "$(stat -c %s "$artifact_dir/tailscaled")" = "$(tr -d '[:space:]' < "$artifact_dir/bin.size")" ] ||
    fail "bin.size mismatch"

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

note "checking IPK contents"
mkdir -p "$tmp/ipk-outer" "$tmp/ipk-root"
if tar -tzf "$ipk" >/dev/null 2>&1; then
    tar -xzf "$ipk" -C "$tmp/ipk-outer"
else
    (cd "$tmp/ipk-outer" && ar x "$ipk")
fi
[ -s "$tmp/ipk-outer/data.tar.gz" ] || fail "IPK has no data.tar.gz"
tar -xzf "$tmp/ipk-outer/data.tar.gz" -C "$tmp/ipk-root"
check_tree "$tmp/ipk-root"
note "IPK OK"

note "checking APK contents (apk-tools v3)"
mkdir -p "$tmp/apk-root"
docker run --rm \
    -u "$(id -u):$(id -g)" \
    -v "$artifact_dir:/art:ro" \
    -v "$tmp/apk-root:/out" \
    "$sdk_image" \
    sh -c '/builder/staging_dir/host/bin/apk --allow-untrusted extract --destination /out --no-chown "/art/$1"' _ "$(basename "$apk")"
check_tree "$tmp/apk-root"
note "APK OK"

note "checking UPX binary runs"
mkdir -p "$tmp/run"
cp "$artifact_dir/tailscaled" "$tmp/run/tailscale"
chmod +x "$tmp/run/tailscale"
# Use the matching OpenWrt rootfs so libgcc is already present; installing it
# from the Alpine CDN makes this check depend on an unrelated network fetch.
rootfs_image="${OPENWRT_ROOTFS_IMAGE:-ghcr.io/openwrt/rootfs:${arch}-openwrt-${sdk_version%.*}}"
output="$(docker run --rm -v "$tmp/run/tailscale:/tailscale:ro" "$rootfs_image" /tailscale version)"
echo "$output"
base_version="${version%%-*}"
echo "$output" | grep -q "$base_version" || fail "binary version mismatch: $base_version"

note "all smoke artifact checks passed: $version"
