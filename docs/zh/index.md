---
layout: home

hero:
  name: "OpenWrt Tailscale"
  text: "最新的、更小的 Tailscale"
  tagline: 专为 OpenWrt 打造的 Tailscale 软件源 — 提供 Standard、Tiny 与 Full 三种版本
  actions:
    - theme: brand
      text: 快速开始
      link: /zh/guide/quick-start
    - theme: alt
      text: 变体与选型
      link: /zh/guide/variants
    - theme: alt
      text: 浏览软件包
      link: /zh/packages
    - theme: alt
      text: GitHub
      link: https://github.com/GuNanOvO/openwrt-tailscale

features:
  - title: Standard（标准版 · UPX）
    details: 裁剪非 OpenWrt 特性并经 UPX 压缩，保留 SSH、Serve、Peer Relay 与 Taildrop，适合大多数路由器。
    link: /zh/guide/variants
  - title: Tiny（极限精简版 · UPX）
    details: 面向低内存与小闪存设备，保留基础组网、子网路由、Exit Node 与 MagicDNS，安装占用仅约 4.7 MB。
    link: /zh/guide/variants
  - title: Full（无压缩版 · No UPX）
    details: 与 Standard 功能一致且不经 UPX 压缩，启动不可回收内存最低，适合大闪存软路由。
    link: /zh/guide/variants

---

<script setup>
import { withBase } from 'vitepress'
</script>

<div style="text-align:center;margin-top:2rem;">
  <img :src="withBase('/banner.png')" alt="Tailscale for OpenWrt" style="max-width:100%;height:auto;border-radius:8px;">
</div>
