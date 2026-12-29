---
title: 软件包
description: 浏览 Standard、Tiny 与 Full 三个变体的所有可用 Tailscale 软件包
---

# 软件包

浏览所有可用架构的 Tailscale 软件包。请先选择适合你设备的[版本](/zh/guide/variants)，再选择对应架构。

## 如何查看架构？

::: code-group
```sh [OpenWrt 25.12+ (APK)]
cat /etc/apk/arch
```

```sh [OpenWrt 24.10- (OPKG)]
opkg print-architecture | awk 'NF==3 && $3~/^[0-9]+$/ {print $2}' | tail -1
```
:::

::: warning 重要提示
- OpenWrt 24.10 或更早版本请使用 `.ipk` 包
- OpenWrt 25.12 或更高版本请使用 `.apk` 包
- **Full** 变体仅托管 `.ipk` 与 `.apk` 软件包，不单独提供裸 `tailscaled` 二进制
:::

---

<PackageBrowser lang="zh" />

## 下一步

- [版本说明](/zh/guide/variants) — 对比 Standard、Tiny 与 Full 差异
- [快速开始](/zh/guide/quick-start) — 在设备上安装 Tailscale
- [APK 配置指南](/zh/guide/apk-setup) — 适用于 OpenWrt 25.12+
- [OPKG 配置指南](/zh/guide/opkg-setup) — 适用于 OpenWrt 24.10-
