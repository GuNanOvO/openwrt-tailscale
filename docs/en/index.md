---
layout: home

hero:
  name: "OpenWrt Tailscale"
  text: "Latest, Smaller Tailscale"
  tagline: Dedicated Tailscale feeds for OpenWrt — Standard, Tiny, and Full builds for different flash and RAM budgets
  actions:
    - theme: brand
      text: Get Started
      link: /en/guide/quick-start
    - theme: alt
      text: Variants & Selection
      link: /en/guide/variants
    - theme: alt
      text: View Packages
      link: /en/packages
    - theme: alt
      text: GitHub
      link: https://github.com/GuNanOvO/openwrt-tailscale

features:
  - title: Standard (UPX)
    details: Strips non-OpenWrt features with UPX compression while keeping SSH, Serve, Peer Relay, and Taildrop. Ideal for most routers.
    link: /en/guide/variants
  - title: Tiny (Low Memory · UPX)
    details: Minimal core build (~4.7 MB installed) keeping basic connectivity, Subnet Router, Exit Node, and MagicDNS for tight-RAM devices.
    link: /en/guide/variants
  - title: Full (No UPX)
    details: Same feature set as Standard without UPX compression — lowest non-reclaimable RAM overhead for ample-flash routers.
    link: /en/guide/variants

---

<script setup>
import { withBase } from 'vitepress'
</script>

<div style="text-align:center;margin-top:2rem;">
  <img :src="withBase('/banner.png')" alt="Tailscale for OpenWrt" style="max-width:100%;height:auto;border-radius:8px;">
</div>
