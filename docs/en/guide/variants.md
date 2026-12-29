---
title: Build Variants
description: Compare Standard, Tiny, and Full OpenWrt Tailscale builds — features, memory/flash footprint, and selection guide
---

# Build Variants

To fit everything from older low-RAM routers to x86/ARM64 devices, this project publishes three separate package feeds built from the same upstream Tailscale source using `cmd/featuretags`: **Standard**, **Tiny**, and **Full**.

## Variant Calculator {#recommender}

Enter your router's free RAM and free flash space to get a variant and installation recommendation:

<VariantRecommender lang="en" />

## Comparison

| Item | Standard (Default) | Tiny (Low Memory) | Full (No UPX) |
|---|---|---|---|
| **Features** | Full OpenWrt features | Core routing only | Full OpenWrt features |
| **UPX Compression** | Yes (except 64-bit exclusions) | Yes (except 64-bit exclusions) | **No (uncompressed ELF)** |
| **Installed Disk Footprint (`x86_64`)** | `~7.6 MB` | `~4.7 MB` | **`~27–30 MB`** (uncompressed ELF) |
| **Download Package Size (`.ipk` / `.apk`)** | `~7.6 MB` | `~4.7 MB` | `~11 MB` (gzip archive) |
| **Non-reclaimable Startup RAM (`RssAnon + RssShmem`)** | `~41 MiB` | **`~27 MiB`** | **`~14 MiB`** (when installed on flash) |
| **Raw `tailscaled` Binary** | Provided | Provided | Not hosted on feed (`.ipk`/`.apk` only) |
| **`tailscale version` Stamp** | `(OpenWrt-UPX)` | `(OpenWrt-Tiny)` | `(OpenWrt-Full)` |
| **Feed URL** | `https://gunanovo.github.io/openwrt-tailscale/` | `https://gunanovo.github.io/openwrt-tailscale-tiny/` | `https://gunanovo.github.io/openwrt-tailscale-full/` |

::: tip Why does Full use less non-reclaimable RAM than UPX builds?
A UPX-packed binary unpacks its entire image into `tmpfs`/`shmem` via `memfd_create()` at startup. That anonymous/shared memory cannot be reclaimed by the Linux kernel. An uncompressed **Full** binary maps its code pages directly from flash via `mmap` (`RssFile`), allowing the kernel to drop and reload clean code pages under memory pressure.

This requires installing **Full** on flash (overlay or USB storage) — placing an uncompressed binary in `tmpfs` (`/tmp`) still consumes RAM. Note also that `.ipk`/`.apk` archives use `gzip` compression, so Full downloads as `~11 MB` while unpacking to `~27–30 MB` on disk (less on transparently compressed UBIFS/JFFS2; `≥ 35 MB` free space is recommended).
:::

## Feature Differences

### Standard & Full (Full OpenWrt Features)

Includes networking and management features used on OpenWrt routers:
- Peer connectivity and NAT traversal (STUN / disco / Peer Relay client)
- Subnet Router and Exit Node (both advertising and using)
- MagicDNS, system proxy support (`useproxy`), `iptables` and `nftables`
- **Tailscale SSH**, **Serve / Funnel**, **Peer Relay server**, **Taildrop**, Wake-on-LAN, etc.

Drops only non-OpenWrt integrations (Android, Synology, cloud, Kubernetes, systemd, NetworkManager), desktop GUI/browser helpers, the embedded `webclient` frontend, `drive` (Taildrive WebDAV), self-update, and `logtail` (already disabled in `tailscale.init`).

### Tiny (Core Routing Only)

Designed for low-RAM and small-flash routers, keeping only core routing:
- Basic peer connectivity and NAT traversal (STUN / disco / port mapping)
- **Subnet Router** (advertise & use)
- **Exit Node** (advertise & use)
- **MagicDNS**, `iptables` / `nftables` firewall support, and proxy support

**Removed in Tiny**: `netstack` (Tailscale SSH, Serve/Funnel, outbound proxy, GRO), Peer Relay server, Taildrop, metrics, and diagnostic helpers.

## How to Choose

| Device Profile | Recommended Variant | Notes |
|---|---|---|
| Tight flash (16 MB / 32 MB) with adequate RAM (≥ 256 MB) | **Standard** | Small UPX package with full OpenWrt features |
| Both RAM and flash are tight (128 MB RAM, or < 45 MB free RAM) | **Tiny** | Smallest installed footprint (`~4.7 MB`) and ~35% lower non-reclaimable RAM than Standard |
| Ample flash (x86, ARM64 NAND, or USB overlay) wanting full features or lowest non-reclaimable RAM | **Full** | Same features as Standard with no UPX decompression or anonymous RAM overhead |

## Switching Variants

All three feeds **share the same signing public keys** and keep the package name **`tailscale`**. Your `/etc/config/tailscale` and `/etc/tailscale/tailscaled.state` are preserved across switches.

1. **Do not enable multiple feeds at the same time.** Replace the existing feed URL in `/etc/apk/repositories.d/customfeeds.list` (APK) or `/etc/opkg/customfeeds.conf` (OPKG) with the target variant's feed URL.
2. Refresh package lists and reinstall:

::: code-group
```sh [OpenWrt 25.12+ (APK)]
apk update
apk del tailscale && apk add tailscale
```

```sh [OpenWrt 24.10- (OPKG)]
opkg update
opkg install --force-reinstall tailscale
```
:::

3. Run `tailscale version` to confirm the active stamp (`(OpenWrt-UPX)`, `(OpenWrt-Tiny)`, or `(OpenWrt-Full)`).
