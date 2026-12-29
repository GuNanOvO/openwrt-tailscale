---
title: Memory Optimization
description: Reduce Tailscale memory usage on OpenWrt via variant selection, zram-swap, and Go runtime tuning
---

# Memory Optimization

If your router has limited RAM, `tailscaled` may consume too much memory or be terminated by the Linux OOM Killer. Below are the recommended mitigations ordered by impact.

## Symptoms

You may need these optimizations if:
- Your router reboots or kills `tailscaled` shortly after startup due to low free RAM
- `tailscaled` is repeatedly killed by the OOM Killer
- Running `tailscale up` or `tailscale status` causes the daemon to crash

## 1. Pick a Low-RAM Variant

On devices without swap/zram, OOM risk is driven by **non-reclaimable resident memory (`RssAnon + RssShmem`)** rather than total `VmRSS`.

UPX-compressed binaries unpack their entire image into `tmpfs`/`shmem` via `memfd_create()` at startup, locking that memory so the kernel cannot reclaim it:

| Build Variant | Non-reclaimable RAM (`RssAnon + RssShmem`) | Best For |
|---|---:|---|
| Standard (UPX) | ~41 MiB | Routers with ≥ 256 MB RAM |
| **Tiny (Minimal + UPX)** | **~27 MiB** | **Both flash and RAM are tight (128 MB RAM or small flash)** |
| **Full (No UPX, on flash)** | **~14 MiB** | **Ample flash (e.g. ≥ 64–128 MB NAND) with tight free RAM** |

- If your router has **ample flash but tight free RAM**, switch to **Full (No UPX)** via persistent package installation (~66% less non-reclaimable RAM while keeping all features). Make sure it is installed on flash, not in `tmpfs` (`/tmp`).
- If **flash is also tight** (e.g. 16/32 MB) or you rely on `/tmp` mode, switch to **Tiny**. See [Build Variants](/en/guide/variants).

## 2. Enable `zram-swap`

On 128 MB routers or devices with ~40–50 MB free RAM after WiFi firmware reservations, enabling `zram-swap` lets the kernel compress and page out idle `RssAnon`/`RssShmem` pages instead of triggering OOM:

```sh
# OpenWrt 25.12+ (APK)
apk update && apk add zram-swap

# OpenWrt 24.10- (OPKG)
opkg update && opkg install zram-swap

/etc/init.d/zram start
```

## 3. Tune Go Runtime (`GOMEMLIMIT` / `GOGC`)

To cap Go heap spikes during heavy traffic or in large tailnets:

1. Edit the init script:

```sh
vi /etc/init.d/tailscale
```

2. Find this line:

```sh
procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode"
```

3. Append `GOMEMLIMIT` and `GOGC` (adjust `GOMEMLIMIT` such as `24MiB` or `32MiB` to match your budget):

```sh
procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode" GOMEMLIMIT=24MiB GOGC=10
```

4. Restart Tailscale:

```sh
/etc/init.d/tailscale restart
```

## How It Works

- `GOMEMLIMIT=24MiB` sets a soft memory limit for the Go runtime so GC runs more aggressively as usage approaches the limit, while avoiding unnecessary overhead when idle.
- `GOGC=10` triggers GC when the heap grows by 10% (default 100%), trading extra CPU cycles for lower peak memory.

::: warning
Setting `GOGC` too low (< 5) or `GOMEMLIMIT` too small can cause excessive GC CPU usage and degraded throughput. Start with `GOMEMLIMIT=24MiB` and `GOGC=10` and tune as needed.
:::
