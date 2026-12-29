---
title: APK Installation
description: Install Tailscale on OpenWrt 25.12+ using the APK package manager — step by step
---

# APK Installation (OpenWrt 25.12+)

This guide is for **OpenWrt 25.12 or later**, which uses the **APK** package manager.  
If you have an older version, go to [OPKG Installation](/en/guide/opkg-setup).

## **Step 1:** Download the public key
### Add the repository public key to the trusted keyring:  
Run the following command on your OpenWrt device:  
```sh
wget -O /etc/apk/keys/gunanovo@github.io.pub \
  https://gunanovo.github.io/openwrt-tailscale/key-build.rsa.pub
```
Or manually download the public key file to `/etc/apk/keys/` on your OpenWrt device.

> [!NOTE]
> OpenWrt's `sysupgrade` (firmware upgrade command) does not preserve custom public key files under `/etc/apk/keys/` by default. If `apk update` reports `UNTRUSTED signature` after a firmware upgrade, run the download command above again. To keep the key across upgrades, add just the key file to the sysupgrade backup list (avoid adding the whole directory so OpenWrt's own key is not carried over):

```sh
grep -qxF '/etc/apk/keys/gunanovo@github.io.pub' /etc/sysupgrade.conf || \
  echo '/etc/apk/keys/gunanovo@github.io.pub' >> /etc/sysupgrade.conf
```

You can verify it is included with `sysupgrade -l | grep gunanovo` (lists files included in the upgrade backup).

## **Step 2:** Add the repository
### Choose one variant and add its feed to your OpenWrt configuration:

All three feeds share the same public key from Step 1 — **configure only one feed** (see [Variants & Selection](/en/guide/variants) if unsure):

::: code-group
```sh [Standard (Default · UPX)]
echo "https://gunanovo.github.io/openwrt-tailscale/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```

```sh [Tiny (Low Memory · UPX)]
echo "https://gunanovo.github.io/openwrt-tailscale-tiny/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```

```sh [Full (Ample Flash · No UPX)]
echo "https://gunanovo.github.io/openwrt-tailscale-full/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```
:::

Or manually edit `/etc/apk/repositories.d/customfeeds.list` and add the matching line, for example:
```
https://gunanovo.github.io/openwrt-tailscale/{your-device-architecture}/packages.adb
```
Replace `{your-device-architecture}` with your device architecture (check with `cat /etc/apk/arch`).

## **Step 3:** Install Tailscale
### Choose your preferred method to install Tailscale:

#### Command line:
```sh
# Update package lists
apk update

# Install tailscale
apk add tailscale
```

#### Web UI:
1. Go to System → Software;
2. Click Update lists to refresh packages;
3. Search for "tailscale";
4. Install "tailscale";

> [!NOTE]
> The `"failed log upload"` message during installation is expected and can be safely ignored.


**Done.** Now configure Tailscale:

[Post-Installation Configuration →](/en/guide/post-install)
