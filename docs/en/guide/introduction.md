---
title: Introduction
description: What is this project, why use it, and what do you need before starting
---

# Introduction

New to this project? Start here. This page explains what the project does and what you need before installing.

## What Is This Project?

This is a community-maintained feed that provides **smaller Tailscale packages** for OpenWrt routers and devices.

[Tailscale](https://tailscale.com/) is a zero-config VPN that lets you securely connect your devices into a private network (a "tailnet"). It is built on WireGuard and works through NAT and firewalls without port forwarding.

The official OpenWrt Tailscale package can be large or outdated on release branches. This project rebuilds the **exact same Tailscale source code** and provides three variants for different hardware constraints:

- Merges `tailscale` + `tailscaled` into a single multicall binary
- Prunes non-OpenWrt features via upstream `cmd/featuretags` (desktop, cloud, Kubernetes, embedded webclient, Drive, logtail, etc.)
- **Standard / Tiny** apply [UPX](https://upx.github.io/) compression (`--best --lzma`) to save flash; **Full** ships an uncompressed ELF for lower non-reclaimable RAM overhead

**Result:** Smaller flash or memory footprint while tracking upstream Tailscale releases. See [Build Variants](/en/guide/variants) to choose the right build.

::: tip No Functional Changes
The source code is taken directly from the [official Tailscale repository](https://github.com/tailscale/tailscale) with no modifications. Only compiler flags and UPX compression are added. See the [Security Statement](/en/reference/security) for details.
:::

## Is This Safe to Use?

Yes. The entire build process is:

- **Open-source** — all scripts and workflows are public on GitHub
- **Automated** — packages are built by GitHub Actions, no manual uploads
- **Auditable** — every build log is publicly available
- **Reproducible** — you can build the packages yourself using the [Build Guide](/en/build/)

See the [Security Statement](/en/reference/security) for full details.

## Prerequisites

Before installing, make sure your device meets these requirements:

| Requirement | Minimum | Notes |
|-------------|---------|-------|
| OpenWrt version | 22.03 or later | 21.02 is untested (Tiny keeps `iptables` support) |
| Storage space | ≥ 6–35 MB free | Installed footprint: ~4.7 MB for Tiny, ~7.6 MB for Standard, ~27–30 MB for Full (~11 MB download) |
| RAM | ≥ 256 MB recommended | Tight-RAM devices should use **Tiny** or **Full** and see [Memory Optimization](/en/guide/oom) |
| Kernel modules | `kmod-tun`, `ca-bundle` | Usually pre-installed |
| Network | Access to GitHub or a mirror | Needed to download packages |

::: warning Low-RAM Devices
If your device has less than 256 MB RAM, the Standard (UPX) build may be killed by the OOM Killer. Check [Build Variants](/en/guide/variants) to pick **Tiny** or **Full**, and see [Memory Optimization](/en/guide/oom) for `zram`, `GOMEMLIMIT`, and `GOGC`.
:::

## Package Types

OpenWrt changed its package manager starting from version 25.12. You need to pick the right package type:

| OpenWrt Version | Package Manager | Package Type |
|----------------|----------------|-------------|
| 25.12 or later | APK | `.apk` |
| 24.10 or earlier | OPKG | `.ipk` |

Not sure which version you have? The [Quick Start](/en/guide/quick-start) guide shows you how to check.

## Next Steps

- [Quick Start](/en/guide/quick-start) — Choose your installation method
- [FAQ](/en/reference/faq) — Common questions answered
- [Supported Architectures](/en/reference/architectures) — Check if your device is supported
