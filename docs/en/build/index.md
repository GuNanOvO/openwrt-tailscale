---
title: Build Overview
description: How to build smaller Tailscale packages for OpenWrt — build system, scripts, and CI/CD pipeline
---

# Build Overview

This section covers how to build the smaller Tailscale packages yourself.

## Build System

The build system uses:

- **OpenWrt SDK** (24.10 for IPK, 25.12 for APK)
- **Docker containers** for reproducible builds
- **Go toolchain** and upstream `cmd/featuretags` (dynamically resolves build tags for `standard`, `tiny`, and `full`)
- **UPX** for binary compression (enabled on `standard` and `tiny`, disabled on `full`)

## Build Scripts

| Script | Purpose |
|--------|---------|
| `build_scripts/build_ipk.sh` | Build IPK packages (OpenWrt 24.10) |
| `build_scripts/build_apk.sh` | Build APK packages (OpenWrt 25.12+) |
| `build_scripts/prepare_go_for_openwrt.sh` | Prepare Go toolchain for OpenWrt SDK |
| `build_scripts/build_feed.sh` | One-shot script to build this package inside a self-built firmware buildroot (as a custom feed). See [Self-Build Firmware](/en/build/self-build) |

## CI/CD Pipeline

All builds are automated via GitHub Actions:

1. **Prepare & Validate**: Download latest UPX and Go, and pre-validate `cmd/featuretags` for `standard`, `tiny`, and `full`
2. **Build Matrix**: Cross-compile all three variants per architecture in shared SDK containers and run LocalAPI smoke tests
3. **Deploy**: Publish to the three variant feeds (GitHub Pages) and archive all packages in GitHub Releases

## Next Steps

- [Build IPK Packages](/en/build/ipk)
- [Build APK Packages](/en/build/apk)
- [Self-Build Firmware](/en/build/self-build)
