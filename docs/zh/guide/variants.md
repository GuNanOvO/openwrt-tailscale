---
title: 版本说明
description: Standard、Tiny 与 Full 三个 OpenWrt Tailscale 构建版本的功能差异、内存/体积对比与选择指南
---

# 版本说明

为了适配从老旧小内存路由器到高配软路由的不同设备，本项目基于同一份上游 Tailscale 源码构建了三个独立软件源版本：**Standard**、**Tiny** 和 **Full**。

## 版本推荐计算器 {#recommender}

输入你设备的空闲内存与可用闪存空间，快速获取对应的版本与安装方式建议：

<VariantRecommender lang="zh" />

## 版本对比

| 项目 | Standard（默认） | Tiny（极限精简版） | Full（无压缩完整版） |
|---|---|---|---|
| **功能集** | OpenWrt 完整功能 | 仅核心路由 | OpenWrt 完整功能 |
| **UPX 压缩** | 是（64 位例外架构除外） | 是（64 位例外架构除外） | **否（原生未压缩 ELF）** |
| **安装后闪存占用（`x86_64`）** | `~7.6 MB` | `~4.7 MB` | **`~27–30 MB`**（原生 ELF） |
| **下载包体大小（`.ipk` / `.apk`）** | `~7.6 MB` | `~4.7 MB` | `~11 MB`（gzip 压缩包） |
| **不可回收启动内存（`RssAnon + RssShmem`）** | `~41 MiB` | **`~27 MiB`** | **`~14 MiB`**（装于闪存时） |
| **裸 `tailscaled` 二进制** | 提供 | 提供 | 不在软件源托管（仅提供 `.ipk`/`.apk`） |
| **`tailscale version` 标识** | `(OpenWrt-UPX)` | `(OpenWrt-Tiny)` | `(OpenWrt-Full)` |
| **软件源地址** | `https://gunanovo.github.io/openwrt-tailscale/` | `https://gunanovo.github.io/openwrt-tailscale-tiny/` | `https://gunanovo.github.io/openwrt-tailscale-full/` |

::: tip 为什么 Full 的不可回收内存反而最低？
UPX 压缩后的程序在启动时会把完整镜像解压到内存文件系统（`tmpfs`/`shmem`），这部分内存 Linux 内核无法回收。未压缩的 **Full** 通过内核 `mmap` 按需从闪存读取代码页，属于可回收的文件页缓存（`RssFile`）。

前提是 **Full 必须安装在闪存（Overlay / 外置存储）**；如果放入基于 `tmpfs` 的 `/tmp` 目录，文件本身仍会占用运行内存。另外，`.ipk` / `.apk` 归档使用 `gzip` 压缩，因此 Full 下载包体仅约 `11 MB`，安装解压后的原生 ELF 实际占用约 `27–30 MB`（在支持透明压缩的 UBIFS/JFFS2 分区上会更小，建议预留 `≥ 35 MB` 可用空间）。
:::

## 功能差异

### Standard 与 Full（OpenWrt 完整功能）

保留路由器常用功能：
- 基础组网与 NAT 穿透（STUN / disco / Peer Relay 客户端）
- 子网路由（Subnet Router）与出口节点（Exit Node，含广告与使用）
- MagicDNS、系统代理（`useproxy`）、`iptables` 与 `nftables` 防火墙
- **Tailscale SSH**、**Serve / Funnel**、**Peer Relay 服务端**、**Taildrop 文件收发**、Wake-on-LAN 等

只去掉了路由器用不到的模块：Android / 群晖 / 公有云 / K8s / systemd / NetworkManager 集成、桌面 GUI/浏览器、内置前端 `webclient`、WebDAV 文件服务 `drive`、自更新以及已在 init 中默认禁用的日志上报（`logtail`）。

### Tiny（仅核心路由）

面向运行内存与闪存双紧的老旧路由器，只保留基础组网与路由：
- 基础 peer 连通与 NAT 穿透（STUN / disco / 端口映射）
- **子网路由（Subnet Router）**（广告与使用）
- **Exit Node 出口节点**（广告与使用）
- **MagicDNS**、`iptables` / `nftables` 防火墙与代理支持

**Tiny 去掉了**：`netstack`（即没有 Tailscale SSH、Serve/Funnel、出站代理、GRO）、Peer Relay 服务端、Taildrop、各类指标统计与诊断工具。

## 怎么选

| 设备情况 | 推荐版本 | 说明 |
|---|---|---|
| 闪存有限（16 MB / 32 MB）且运行内存充裕（≥ 256 MB） | **Standard** | UPX 体积小，功能齐全 |
| 运行内存与闪存均紧张（128 MB 内存，或空闲 RAM < 45 MB） | **Tiny** | 安装占用最小（`~4.7 MB`），不可回收内存比 Standard 少约 35% |
| 闪存充裕（x86 软路由、ARM64 大 NAND / 外置 USB）且需要完整功能或更低不可回收内存 | **Full** | 功能与 Standard 一致，无 UPX 解压开销与匿名内存常驻 |

## 切换版本

三个软件源**共用同一对签名公钥**，且软件包名均保持为 **`tailscale`**，配置文件 `/etc/config/tailscale` 与状态文件 `/etc/tailscale/tailscaled.state` 完全通用。

1. **不要同时启用多个软件源**。请编辑 `/etc/apk/repositories.d/customfeeds.list`（APK）或 `/etc/opkg/customfeeds.conf`（OPKG），将其中的旧软件源 URL 替换为目标版本的软件源地址。
2. 刷新索引并强制重装：

::: code-group
```sh [OpenWrt 25.12+ (APK)]
apk update
apk del tailscale && apk add tailscale
```

```sh [OpenWrt 24.10- (OPKG)]
opkg update
opkg install --force-reinstall tailscale
```
:::

3. 完成后可通过 `tailscale version` 确认后缀已切换为对应的 `(OpenWrt-UPX)`、`(OpenWrt-Tiny)` 或 `(OpenWrt-Full)`。
