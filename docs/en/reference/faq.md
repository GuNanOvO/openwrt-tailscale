---
title: FAQ
description: Frequently asked questions about the smaller Tailscale packages for OpenWrt
---

# Frequently Asked Questions

New here? See the [Introduction](/en/guide/introduction) for project overview and prerequisites.

## Installation

### "failed log upload" error during installation?

This is expected and can be safely ignored. It's a non-critical log upload attempt that doesn't affect functionality.

### How do I update Tailscale?

```sh
# APK (OpenWrt 25.12+)
apk update && apk upgrade tailscale

# OPKG (OpenWrt 24.10-)
opkg update && opkg upgrade tailscale
```

## Usage

### Tailscale keeps restarting?

This might be due to OOM (out of memory). See [Memory Optimization](/en/guide/oom) for solutions.

### Can I use this with LuCI?

Yes! Install [luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community) for a graphical management interface. See [LuCI Web UI](/en/guide/luci) for details.

### Do updates/reinstalls affect packages like luci-app-tailscale-community?

No. Dependencies are by package name (`tailscale`) and this repository keeps the name; persistent updates/reinstalls force-reinstall while keeping the package record, `/etc/config/tailscale` is never overwritten, and during mode switches LuCI can still call the CLI through `/usr/sbin/tailscale`.

### Uninstall says "tailscale is still registered"?

It means another package depends on tailscale (e.g. `luci-app-tailscale-community`) and the package manager refused the removal. To avoid breaking dependent packages the script **aborts the uninstall and restores the service**; remove the dependent package first and retry:

```sh
# OpenWrt 25.12+
apk del luci-app-tailscale-community
# OpenWrt 24.10-
opkg remove luci-app-tailscale-community
```

## Build

### Can I build packages myself?

Yes! See the [Build Guide](/en/build/) for Docker-based build instructions.

### How to embed the latest Tailscale into a self-built firmware?

If you compile your own OpenWrt firmware and the official `packages` feed only ships an old tailscale, there are two options:

1. **Install the prebuilt ipk directly** (no compilation): download the ipk for your architecture and `opkg install` it
2. **One-click script `build_feed.sh`**: replaces the Go toolchain, registers the feed, removes the stale official package, and builds

See [Self-Build Firmware](/en/build/self-build) for details.

### How do I choose between Standard, Tiny, and Full?

- **Standard**: Default UPX-compressed build (~7.6 MB installed) with the full OpenWrt feature set (SSH, Serve/Funnel, Peer Relay, Taildrop). Best for tight-flash routers with ≥ 256 MB RAM.
- **Tiny**: Minimal UPX-compressed build (~4.7 MB installed) keeping core connectivity, Subnet Router, Exit Node, MagicDNS, and `iptables`/`nftables`. Best for low-RAM / small-flash routers.
- **Full**: Same feature set as Standard without UPX compression (~27–30 MB installed, ~11 MB download) — lowest non-reclaimable RAM (~14 MiB when installed on flash). Best for ample-flash routers (x86, ARM64 NAND, USB overlay).

To switch, replace your feed URL with the target variant's feed (never enable multiple feeds simultaneously) and reinstall `tailscale`. See [Build Variants](/en/guide/variants).

### Does UPX affect performance or memory?

UPX unpacks at startup and runs at native speed afterward, so throughput is unaffected. However, the unpacked image resides in non-reclaimable anonymous/shared RAM (`RssAnon + RssShmem`). If your device has ample flash but tight RAM, use the uncompressed **Full** variant instead — see [Memory Optimization](/en/guide/oom).

## Still have questions?

- [GitHub Issues](https://github.com/GuNanOvO/openwrt-tailscale/issues) — Search or open a new issue
