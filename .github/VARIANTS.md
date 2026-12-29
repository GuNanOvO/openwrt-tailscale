**English** | [简体中文](./VARIANTS_zh.md)

[← Back to README](./README.md)

# Build Variants (Standard / Tiny / Full)

To fit everything from older low-RAM routers to x86/ARM64 devices, this project builds three variants from the same upstream Tailscale source using `cmd/featuretags`: **Standard**, **Tiny**, and **Full**.

---

## Comparison

| Item | Standard (Default) | Tiny (Low Memory) | Full (No UPX) |
|---|---|---|---|
| **Features** | Full OpenWrt features | Core routing only | Full OpenWrt features |
| **UPX Compression** | Yes (except `mips64*`, `riscv64*`, `loongarch64*`) | Yes (except `mips64*`, `riscv64*`, `loongarch64*`) | **No (uncompressed ELF)** |
| **Installed Disk Footprint (`x86_64`)** | `~7.6 MB` | `~4.7 MB` | **`~27–30 MB`** (uncompressed ELF) |
| **Download Package Size (`.ipk` / `.apk`)** | `~7.6 MB` | `~4.7 MB` | `~11 MB` (gzip archive) |
| **Non-reclaimable Startup RAM (`RssAnon + RssShmem`)** | `~41 MiB` | **`~27 MiB`** | **`~14 MiB`** (when installed on flash) |
| **Raw `tailscaled` Binary** | Provided | Provided | Not hosted on feed (`.ipk` / `.apk` only) |
| **`tailscale version` Stamp** | `(OpenWrt-UPX)` | `(OpenWrt-Tiny)` | `(OpenWrt-Full)` |
| **Feed URL** | `https://gunanovo.github.io/openwrt-tailscale/` | `https://gunanovo.github.io/openwrt-tailscale-tiny/` | `https://gunanovo.github.io/openwrt-tailscale-full/` |

> [!TIP]
> **Why does Full use less non-reclaimable RAM than UPX builds?**  
> A UPX-packed binary unpacks its entire image into `tmpfs`/`shmem` via `memfd_create()` at startup, which the Linux kernel cannot reclaim. An uncompressed **Full** binary maps code pages directly from flash via `mmap` (`RssFile`), so the kernel can drop and reload clean pages under memory pressure.
>
> Make sure **Full** is installed on flash (overlay or USB storage — **not** `/tmp`). Also note that `.ipk`/`.apk` archives use `gzip` compression, so Full downloads as `~11 MB` while unpacking to `~27–30 MB` on disk (`≥ 35 MB` free space recommended).

---

## Feature Differences

### Standard & Full (Full OpenWrt Features)

Keeps the networking and management features used on OpenWrt routers:
- Peer connectivity and NAT traversal (STUN / disco / Peer Relay client)
- Subnet Router and Exit Node (advertising and using)
- MagicDNS, system proxy support (`useproxy`), `iptables` and `nftables`
- **Tailscale SSH**, **Serve / Funnel**, **Peer Relay server**, **Taildrop**, Wake-on-LAN, etc.

Drops only non-OpenWrt integrations (Android, Synology, cloud, Kubernetes, systemd, NetworkManager), desktop GUI/browser helpers, the embedded `webclient` frontend, `drive` (Taildrive WebDAV), self-update, and `logtail` (already disabled in `tailscale.init`).

### Tiny (Core Routing Only)

Built for routers with both tight RAM and tight flash, keeping only core routing:
- Peer connectivity and NAT traversal (STUN / disco / portmapper)
- **Subnet Router** (advertising and using)
- **Exit Node** (advertising and using)
- **MagicDNS**, `iptables` / `nftables` firewall, and proxy support (`useproxy`)

**Removed in Tiny**: `netstack` (no Tailscale SSH, Serve/Funnel, outbound proxy, or GRO), Peer Relay server, Taildrop, diagnostics, and metrics.

---

## How to Choose

| Device Profile | Recommended Variant | Notes |
|---|---|---|
| Tight flash (16 MB / 32 MB) with adequate RAM (≥ 256 MB) | **Standard** | Small UPX package with full OpenWrt features |
| Both RAM and flash are tight (128 MB RAM, or < 45 MB free RAM) | **Tiny** | Smallest installed footprint (`~4.7 MB`) and ~35% lower non-reclaimable RAM than Standard |
| Ample flash (x86 router, ARM64 NAND, or USB overlay) | **Full** | Same features as Standard with the lowest non-reclaimable RAM (`~14 MiB`) |

Not sure which fits? Try the **Variant Calculator**:  
👉 [https://gunanovo.github.io/openwrt-tailscale/en/guide/variants#recommender](https://gunanovo.github.io/openwrt-tailscale/en/guide/variants#recommender)

---

## Feed Setup & Switching

All three feeds **share the same signing public keys** (`key-build.pub` for OPKG, `key-build.rsa.pub` for APK) and keep the package name **`tailscale`**, so `/etc/config/tailscale` and `/etc/tailscale/tailscaled.state` work across switches.

> [!WARNING]
> **Never enable multiple variant feeds at the same time.** Replace the old feed URL with your target variant's URL.

- **OPKG (OpenWrt 24.10 or earlier)**: replace the `src/gz openwrt-tailscale ...` URL in `/etc/opkg/customfeeds.conf` with your chosen feed, then run:
  ```sh
  opkg update && opkg install --force-reinstall tailscale
  ```
- **APK (OpenWrt 25.12 or later)**: replace the feed URL in `/etc/apk/repositories.d/customfeeds.list`, then run:
  ```sh
  apk update && apk del tailscale && apk add tailscale
  ```

Run `tailscale version` afterwards to confirm `(OpenWrt-UPX)`, `(OpenWrt-Tiny)`, or `(OpenWrt-Full)`.

---

## Low-Memory Tips

On devices with tight free RAM (e.g. `< 45 MB` free):
1. Pick **Tiny** if flash is tight, or **Full** if flash has `≥ 35 MB` free.
2. Enable **`zram-swap`** so idle memory pages can be compressed instead of triggering OOM.
3. Add `GOMEMLIMIT=24MiB GOGC=10` to `procd_set_param env` in `/etc/init.d/tailscale` and restart the service.
