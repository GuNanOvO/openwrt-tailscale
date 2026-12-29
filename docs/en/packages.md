---
title: Packages
description: Browse all available Tailscale packages across Standard, Tiny, and Full variants
---

# Packages

Browse available Tailscale packages for all supported architectures. Choose a [build variant](/en/guide/variants) first, then locate your device architecture below.

## How to Check Your Architecture

::: code-group
```sh [OpenWrt 25.12+ (APK)]
cat /etc/apk/arch
```

```sh [OpenWrt 24.10- (OPKG)]
opkg print-architecture | awk 'NF==3 && $3~/^[0-9]+$/ {print $2}' | tail -1
```
:::

::: warning Important
- Use `.ipk` packages for OpenWrt 24.10 or earlier
- Use `.apk` packages for OpenWrt 25.12 or later
- **Full** hosts `.ipk` and `.apk` packages only (no standalone `tailscaled` binary)
:::

---

<PackageBrowser lang="en" />

## Next Steps

- [Build Variants](/en/guide/variants) — Compare Standard, Tiny, and Full
- [Quick Start](/en/guide/quick-start) — Install Tailscale on your device
- [APK Setup Guide](/en/guide/apk-setup) — For OpenWrt 25.12+
- [OPKG Setup Guide](/en/guide/opkg-setup) — For OpenWrt 24.10-
