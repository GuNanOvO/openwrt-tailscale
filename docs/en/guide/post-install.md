---
title: Post-Installation Configuration
description: Configure Tailscale after installation — connect to network, enable auto-start, manage updates
---

# Post-Installation Configuration

After installing Tailscale, you need to connect your device to your Tailscale network.

## Basic Setup

**Simple usage:**
```sh
# Log in to the Tailscale network
tailscale up
```

**Example usage:**
```sh
# Log in to the Tailscale network with custom hostname, no Tailscale DNS, advertise subnet routes, act as exit node
tailscale up \
  --accept-dns=false \
  --advertise-routes=10.0.0.0/24 \
  --advertise-exit-node
```

**More configuration options:** See the [OpenWrt official docs](https://openwrt.org/docs/guide-user/services/vpn/tailscale/start) or [Tailscale official docs](https://tailscale.com/docs)

::: warning OpenWrt 22.03 Users
Add `--netfilter-mode=off` to your `tailscale up` command. For OpenWrt 23+, do **not** include this flag.
:::

## Common Configuration Options

| Flag | Description |
|------|-------------|
| `--hostname=NAME` | Set a custom hostname |
| `--accept-dns=false` | Don't use Tailscale DNS |
| `--advertise-routes=x.x.x.x/xx` | Advertise subnet routes |
| `--advertise-exit-node` | Act as exit node |
| `--accept-routes` | Accept routes advertised by other devices |
| `--netfilter-mode=off` | Disable netfilter (required for OpenWrt 22.03) |

## Optional procd Group

To match tailscaled's own egress traffic, for example with an nftables `meta skgid` rule for policy-based DNS routing, run it with a dedicated primary group:

```sh
# Create the group once, or use an existing group
grep -q '^tsdns:' /etc/group || echo 'tsdns:x:65533:' >> /etc/group
uci set tailscale.settings.group='tsdns'
uci commit tailscale
/etc/init.d/tailscale restart
```

The group must already exist in `/etc/group`; the init script refuses to start if it does not. The default is the root group. This changes only the primary GID; tailscaled still runs as root with its normal capabilities.

## Enable Auto-Start

```sh
/etc/init.d/tailscale enable
/etc/init.d/tailscale start
```

## Check Status

```sh
/etc/init.d/tailscale status
tailscale status
tailscale ip
```

## Update Tailscale

```sh
# APK
apk update && apk upgrade tailscale

# OPKG
opkg update && opkg upgrade tailscale
```

You can also update with the one-click script (auto-detects the install mode and is disconnect-protected, suitable for remote SSH/Tailscale sessions):

```sh
sh install.sh --update --yes
```

## Uninstall

```sh
/etc/init.d/tailscale stop
/etc/init.d/tailscale disable
# For APK package manager
apk del tailscale
# For OPKG package manager
opkg remove tailscale
rm -rf /etc/tailscale /var/lib/tailscale
```

::: tip
If `apk del` / `opkg remove` refuses to remove the package (another package depends on it, e.g. `luci-app-tailscale-community`), remove the dependent package first and retry.
:::

## Next Steps

- [LuCI Web UI](/en/guide/luci) — Graphical management interface
- [Memory Optimization](/en/guide/oom) — Reduce memory usage
- [FAQ](/en/reference/faq) — Common questions
