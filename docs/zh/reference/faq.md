---
title: 常见问题
description: 关于精简版 Tailscale 软件包的常见问题解答
---

# 常见问题

第一次接触？先看[项目简介](/zh/guide/introduction)了解项目概况和前置要求。

## 安装

### 安装时出现 "failed log upload" 错误？

这是正常现象，可以忽略。不影响功能。

### 如何更新 Tailscale？

```sh
# APK（OpenWrt 25.12+）
apk update && apk upgrade tailscale

# OPKG（OpenWrt 24.10-）
opkg update && opkg upgrade tailscale
```

## 使用

### Tailscale 不断重启？

可能是内存不足（OOM）导致的。参见[内存优化](/zh/guide/oom)。

### 可以和 LuCI 一起用吗？

可以！安装 [luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community) 获取图形化管理界面。详见 [LuCI 管理界面](/zh/guide/luci)。

### 更新/重装会影响 luci-app-tailscale-community 等依赖包吗？

不会。依赖按包名 `tailscale` 建立，本仓库保持包名不变；持久更新/重装使用强制重装并保留包记录，`/etc/config/tailscale` 配置不会被覆盖；模式切换期间 LuCI 仍可通过 `/usr/sbin/tailscale` 正常调用 CLI。

### 卸载时提示 "tailscale 仍被包管理器登记"？

说明有包依赖 tailscale（例如 `luci-app-tailscale-community`），包管理器拒绝了删除。脚本为避免破坏依赖包会**中止卸载并恢复服务**；请先卸载依赖它的包后重试：

```sh
# OpenWrt 25.12+
apk del luci-app-tailscale-community
# OpenWrt 24.10-
opkg remove luci-app-tailscale-community
```

## 构建

### 如何将最新版 Tailscale 编入自编译固件？

如果你自己编译 OpenWrt 固件，且官方 `packages` feed 只提供旧版 tailscale，有两种方式：

1. **预编译 ipk 直接安装**（无需编译）：下载对应架构的 ipk 后 `opkg install`
2. **一键脚本 `build_feed.sh`**：自动替换 Go 工具链、注册 feed、移除官方旧包并编译

详细步骤见[自编译固件](/zh/build/self-build)。

### 如何选择 Standard、Tiny 和 Full 三个变体？

- **Standard**：默认推荐，UPX 压缩且保留 OpenWrt 全功能（含 SSH、Serve/Funnel、Peer Relay、Taildrop），安装占用约 `7.6 MB`，适合闪存有限且内存 ≥ 256 MB 的路由器。
- **Tiny**：极限精简 + UPX，仅保留基础组网、子网路由、Exit Node、MagicDNS 与防火墙支持，安装占用约 `4.7 MB`，适合低内存/小闪存设备。
- **Full**：与 Standard 功能一致但不做 UPX 压缩，安装占用约 `27–30 MB`（下载包体约 `11 MB`），不可回收内存最低（装于闪存时仅约 14 MiB），适合大闪存软路由或希望避免 UPX 内存占用的设备。

切换时只需替换为目标版本的软件源并执行 `apk del tailscale && apk add tailscale` / `opkg install --force-reinstall tailscale`，不要同时启用多个源。详见 [版本说明](/zh/guide/variants)。

### UPX 影响性能或内存吗？

UPX 在启动时将程序解压到内存后以原生速度运行，对转发性能几乎无影响；但解压镜像会占用不可回收的匿名/共享内存（`RssAnon + RssShmem`）。若设备闪存充裕而运行内存紧张，建议改用无 UPX 的 **Full** 变体，详见 [内存优化](/zh/guide/oom)。

## 还有问题？

- [GitHub Issues](https://github.com/GuNanOvO/openwrt-tailscale/issues) — 搜索或提交新问题
