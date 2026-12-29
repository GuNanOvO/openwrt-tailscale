# OpenWrt Tailscale — Tiny Feed (Low Memory, UPX)

This repository hosts the automated **Tiny** (Low Memory, UPX) OpenWrt package feed for [GuNanOvO/openwrt-tailscale](https://github.com/GuNanOvO/openwrt-tailscale).

- **Target devices**: Low-memory / small-flash OpenWrt routers.
- **Included features**: Basic connectivity, Subnet Router, Exit Node, MagicDNS, `iptables`/`nftables`, NAT traversal.
- **Omitted features**: `netstack` (Serve/Funnel, Tailscale SSH, outbound proxy, GRO), Taildrop, Peer Relay server, Drive, and non-OpenWrt integrations.

## Usage

### OpenWrt 24.10 or earlier (OPKG)

```sh
wget -O /tmp/key-build.pub https://gunanovo.github.io/openwrt-tailscale-tiny/key-build.pub
opkg-key add /tmp/key-build.pub
echo "src/gz openwrt-tailscale https://gunanovo.github.io/openwrt-tailscale-tiny/$(opkg print-architecture | awk 'NF==3 && $3~/^[0-9]+$/ {print $2}' | tail -1)" >> /etc/opkg/customfeeds.conf
opkg update && opkg install tailscale
```

### OpenWrt 25.12 or later (APK)

```sh
wget -O /etc/apk/keys/gunanovo@github.io.pub https://gunanovo.github.io/openwrt-tailscale-tiny/key-build.rsa.pub
echo "https://gunanovo.github.io/openwrt-tailscale-tiny/$(cat /etc/apk/arch)/packages.adb" >> /etc/apk/repositories.d/customfeeds.list
apk update && apk add tailscale
```

## Documentation & Issues

- Documentation: [https://gunanovo.github.io/openwrt-tailscale/](https://gunanovo.github.io/openwrt-tailscale/)
- Issues & source: [https://github.com/GuNanOvO/openwrt-tailscale/issues](https://github.com/GuNanOvO/openwrt-tailscale/issues)
