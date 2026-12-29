# OpenWrt Tailscale — Full Feed (No UPX)

This repository hosts the automated **Full** (No UPX, uncompressed ELF) OpenWrt package feed for [GuNanOvO/openwrt-tailscale](https://github.com/GuNanOvO/openwrt-tailscale).

- **Target devices**: x86/ARM64 routers and devices with ample flash storage (and low-RAM devices with sufficient flash that want to avoid UPX anonymous memory overhead).
- **Package contents**: `.ipk` and `.apk` packages only (raw `tailscaled` binaries are archived in [GitHub Releases](https://github.com/GuNanOvO/openwrt-tailscale/releases)).

## Usage

### OpenWrt 24.10 or earlier (OPKG)

```sh
wget -O /tmp/key-build.pub https://gunanovo.github.io/openwrt-tailscale-full/key-build.pub
opkg-key add /tmp/key-build.pub
echo "src/gz openwrt-tailscale https://gunanovo.github.io/openwrt-tailscale-full/$(opkg print-architecture | awk 'NF==3 && $3~/^[0-9]+$/ {print $2}' | tail -1)" >> /etc/opkg/customfeeds.conf
opkg update && opkg install tailscale
```

### OpenWrt 25.12 or later (APK)

```sh
wget -O /etc/apk/keys/gunanovo@github.io.pub https://gunanovo.github.io/openwrt-tailscale-full/key-build.rsa.pub
echo "https://gunanovo.github.io/openwrt-tailscale-full/$(cat /etc/apk/arch)/packages.adb" >> /etc/apk/repositories.d/customfeeds.list
apk update && apk add tailscale
```

## Documentation & Issues

- Documentation: [https://gunanovo.github.io/openwrt-tailscale/](https://gunanovo.github.io/openwrt-tailscale/)
- Issues & source: [https://github.com/GuNanOvO/openwrt-tailscale/issues](https://github.com/GuNanOvO/openwrt-tailscale/issues)
