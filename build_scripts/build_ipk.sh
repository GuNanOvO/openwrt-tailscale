#!/bin/bash
# this script is used to build tailscale ipk package for openwrt
# it is expected to be run in a docker container with openwrt 24.10 sdk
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
echo "Initializing feeds and installing golang package..."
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
mkdir -p /builder/staging_dir/hostpkg/bin
ln -sf /builder/go/bin/go /builder/staging_dir/hostpkg/bin/go
ln -sf /builder/go/bin/gofmt /builder/staging_dir/hostpkg/bin/gofmt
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
    echo "Building Tailscale IPK variant: $variant"
    echo "=========================================="

    rm -f \
        "${BASE_OUT_DIR}"/tailscale*.ipk \
        "${BASE_OUT_DIR}"/tailscaled \
        "${BASE_OUT_DIR}"/Packages \
        "${BASE_OUT_DIR}"/Packages.gz \
        "${BASE_OUT_DIR}"/Packages.sig

    make package/tailscale/clean > /dev/null 2>&1 || true
    make package/tailscale/compile TS_VARIANT="$variant" NO_DEPS=1 -j"$(nproc)" V=s

    # check package build result (match any -rN, PKG_RELEASE may change)
    SDK_IPK="$(ls "${BASE_OUT_DIR}/tailscale_${PKG_VERSION}-r"*"_${TARGET_ARCH}.ipk" 2>/dev/null | head -n1 || true)"
    if [ -n "$SDK_IPK" ]; then
        echo "Build Success ($variant): IPK Package generated at ${SDK_IPK}"
        ls -lh "${BASE_OUT_DIR}/"
    else
        echo "Error: No build product found at expected location for variant=$variant"
        echo "Build Failed"
        exit 1
    fi

    # rename the generated ipk package to the intermediate name expected by the release workflow
    echo "Renaming generated IPK package to standard format..."
    PKG_RELEASE="$(basename "$SDK_IPK" | sed -E 's/^tailscale_.*-r([0-9]+)_.*\.ipk$/\1/')"
    IPK_FINAL="${BASE_OUT_DIR}/tailscale-${PKG_VERSION}-r${PKG_RELEASE}.ipk"
    mv "$SDK_IPK" "$IPK_FINAL"
    ls -lh "$IPK_FINAL"

    if [ "$SKIP_SIGNING" = "1" ]; then
        # smoke builds: generate an unsigned index instead of requiring key-build
        make package/index CONFIG_SIGNED_PACKAGES= -j"$(nproc)" V=s
    else
        cp /builder/keys_repo/key-build.sec /builder/key-build
        make package/index -j"$(nproc)" V=s
    fi

    # check if the index files (and signature for signed builds) are generated
    if [ "$SKIP_SIGNING" = "1" ]; then
        if [ -f "${BASE_OUT_DIR}/Packages" ] && [ -s "${BASE_OUT_DIR}/Packages.gz" ]; then
            echo "Index Generation Success ($variant, unsigned): Packages and Packages.gz generated"
        else
            echo "Error: Package index generation failed for variant=$variant"
            exit 1
        fi
    else
        if [ -f "${BASE_OUT_DIR}/Packages" ] && [ -s "${BASE_OUT_DIR}/Packages.gz" ] && [ -f "${BASE_OUT_DIR}/Packages.sig" ]; then
            echo "Index Generation and Signing Success ($variant): Packages, Packages.gz, and Packages.sig generated"
        else
            echo "Error: Package signing failed for variant=$variant, Packages.sig not found or empty"
            exit 1
        fi
    fi

    VARIANT_DIR="/builder/bin/variants/${variant}/${TARGET_ARCH}-${SDK_VERSION}"
    mkdir -p "$VARIANT_DIR"
    cp "$IPK_FINAL" "${BASE_OUT_DIR}/Packages" "${BASE_OUT_DIR}/Packages.gz" "$VARIANT_DIR/"
    if [ "$SKIP_SIGNING" != "1" ]; then
        cp "${BASE_OUT_DIR}/Packages.sig" "$VARIANT_DIR/"
    fi
    if [ "$variant" != "full" ] && [ -f "${BASE_OUT_DIR}/tailscaled" ]; then
        cp "${BASE_OUT_DIR}/tailscaled" "$VARIANT_DIR/tailscaled"
    fi
done
