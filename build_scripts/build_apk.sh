#!/bin/bash
# this script is used to build tailscale apk package openwrt
# it is expected to be run in a docker container with openwrt 25.12 sdk
# it is designed for https://github.com/GuNanOvO/openwrt-tailscale project only
# and may not work properly in other environments
# author: GuNanOvO <gunanovo@gmail.com>
# repo: https://github.com/GuNanOvO/openwrt-tailscale
# date: 2026/2/26

PKG_VERSION="$1"
TARGET_ARCH="$2"
SDK_VERSION="$3"
echo "Arch: $TARGET_ARCH, Version: $PKG_VERSION, SDK Version: $SDK_VERSION"

set -e
cd /builder

# initialize feeds and install golang
./scripts/feeds update packages > /dev/null
./scripts/feeds install golang > /dev/null

mkdir -p /builder/package/lang
# ln -sf /builder/feeds/packages/lang/golang /builder/package/lang/golang

# remove original tailscale package
rm -rf /builder/package/tailscale
mkdir -p /builder/package/tailscale
# copy optimized tailscale package
# see https://github.com/GuNanOvO/openwrt-tailscale/tree/main/package/tailscale for details
cp -r /builder/tailscale/. /builder/package/tailscale/

# make defconfig to generate .config with default settings, which is required for go build
make defconfig > /dev/null 2>&1

# check go binary
[ -f /builder/go/bin/go ] || { echo "Error: Go binary missing"; exit 1; }

# use the pre-prepared go binary 
# avoid dependency resolution and installation during build
# which can be time-consuming and may fail due to network issues
# mkdir for go binary and link it to staging dir for go build
GO_VERS_FOLDER="go-$(sed -n 's/^GO_DEFAULT_VERSION:=//p' feeds/packages/lang/golang/golang-values.mk)"
mkdir -p "/builder/staging_dir/hostpkg/lib/$GO_VERS_FOLDER/bin"
ln -sf /builder/go/bin/go "/builder/staging_dir/hostpkg/lib/$GO_VERS_FOLDER/bin/go"
ln -sf /builder/go/bin/gofmt "/builder/staging_dir/hostpkg/lib/$GO_VERS_FOLDER/bin/gofmt"
if [ -d /builder/staging_dir/hostpkg/lib/go-cross/bin ]; then
    ln -sf /builder/go/bin/go /builder/staging_dir/hostpkg/lib/go-cross/bin/go
fi

echo "Using $(/builder/go/bin/go version)"

# Tailscale's OpenWrt DEPENDS (ca-bundle, kmod-tun) are runtime-only; the SDK
# staging tree already provides the toolchain. Package the small SDK toolchain
# once for libc/libgcc metadata, then skip the full dependency graph, which
# otherwise packages every kernel module.
echo "Preparing SDK toolchain package..."
make package/toolchain/compile NO_DEPS=1 -j"$(nproc)" V=s

TS_VARIANTS="${TS_VARIANTS:-standard}"
SKIP_SIGNING="${SKIP_SIGNING:-0}"
BASE_OUT_DIR="/builder/bin/packages/${TARGET_ARCH}/base"

for variant in $TS_VARIANTS; do
    case "$variant" in
        standard|tiny|full) ;;
        *)
            echo "Error: invalid TS_VARIANT '$variant'" >&2
            exit 1
            ;;
    esac
    echo ""
    echo "=========================================="
    echo "Building Tailscale APK variant: $variant"
    echo "=========================================="

    rm -f \
        "${BASE_OUT_DIR}"/tailscale*.apk \
        "${BASE_OUT_DIR}"/tailscaled \
        "${BASE_OUT_DIR}"/packages.adb

    make package/tailscale/clean > /dev/null 2>&1 || true
    make package/tailscale/compile TS_VARIANT="$variant" NO_DEPS=1 -j"$(nproc)" V=s

    # check package build result (match any -rN, PKG_RELEASE may change)
    SDK_APK="$(ls "${BASE_OUT_DIR}/tailscale-${PKG_VERSION}-r"*.apk 2>/dev/null | head -n1 || true)"
    if [ -n "$SDK_APK" ]; then
        echo "Build Success ($variant): APK Package generated at ${SDK_APK}"
        ls -lh "${BASE_OUT_DIR}/"
    else
        echo "Error: No build product found at expected location for variant=$variant"
        exit 1
    fi

    # The SDK artifact name (tailscale-<version>-r<release>.apk) is already the
    # name apk clients construct from the index, so no renaming is needed.
    echo "Making index ($variant, SKIP_SIGNING=$SKIP_SIGNING)..."
    (
        cd "$BASE_OUT_DIR"
        if [ "$SKIP_SIGNING" = "1" ]; then
            /builder/staging_dir/host/bin/apk mkndx \
                --output packages.adb \
                --allow-untrusted \
                "$(basename "$SDK_APK")"
        else
            /builder/staging_dir/host/bin/apk mkndx \
                --output packages.adb \
                --sign-key /builder/keys_repo/key-build.rsa \
                --keys-dir /builder/keys_repo/ \
                --allow-untrusted \
                "$(basename "$SDK_APK")"
        fi
    )

    if [ -f "${BASE_OUT_DIR}/packages.adb" ]; then
        echo "Index Generation Success ($variant): packages.adb generated (SKIP_SIGNING=$SKIP_SIGNING)"
    else
        echo "Error: Package index generation failed for variant=$variant, packages.adb not found"
        exit 1
    fi

    VARIANT_DIR="/builder/bin/variants/${variant}/${TARGET_ARCH}-${SDK_VERSION}"
    mkdir -p "$VARIANT_DIR"
    cp "$SDK_APK" "${BASE_OUT_DIR}/packages.adb" "$VARIANT_DIR/"
    if [ "$variant" != "full" ] && [ -f "${BASE_OUT_DIR}/tailscaled" ] && [ ! -f "${VARIANT_DIR}/tailscaled" ]; then
        cp "${BASE_OUT_DIR}/tailscaled" "$VARIANT_DIR/tailscaled"
    fi
done
