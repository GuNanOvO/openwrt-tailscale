[English](./VARIANTS.md) | **简体中文**

[← 返回 README](./README_zh.md)

# 版本说明（Standard / Tiny / Full）

为了适配从老旧小内存路由器到高配软路由的不同设备，本项目基于同一份上游 Tailscale 源码构建了三个独立软件源版本：**Standard**、**Tiny** 和 **Full**。

---

## 版本对比

| 项目 | Standard（默认） | Tiny（极限精简版） | Full（无压缩完整版） |
|---|---|---|---|
| **功能集** | OpenWrt 完整功能 | 仅核心路由 | OpenWrt 完整功能 |
| **UPX 压缩** | 是（`mips64*` / `riscv64*` / `loongarch64*` 除外） | 是（`mips64*` / `riscv64*` / `loongarch64*` 除外） | **否（原生未压缩 ELF）** |
| **安装后闪存占用（`x86_64`）** | `~7.6 MB` | `~4.7 MB` | **`~27–30 MB`**（原生 ELF） |
| **下载包体大小（`.ipk` / `.apk`）** | `~7.6 MB` | `~4.7 MB` | `~11 MB`（gzip 压缩包） |
| **不可回收启动内存（`RssAnon + RssShmem`）** | `~41 MiB` | **`~27 MiB`** | **`~14 MiB`**（装于闪存时） |
| **裸 `tailscaled` 二进制** | 提供 | 提供 | 不在软件源托管（仅提供 `.ipk` / `.apk`） |
| **`tailscale version` 标识** | `(OpenWrt-UPX)` | `(OpenWrt-Tiny)` | `(OpenWrt-Full)` |
| **软件源地址** | `https://gunanovo.github.io/openwrt-tailscale/` | `https://gunanovo.github.io/openwrt-tailscale-tiny/` | `https://gunanovo.github.io/openwrt-tailscale-full/` |

> [!TIP]
> **为什么 Full 的不可回收内存反而最低？**  
> UPX 压缩的程序在启动时会把整个镜像解压到内存（`tmpfs`/`shmem`），这部分内存 Linux 内核无法回收。未压缩的 **Full** 通过 `mmap` 按需从闪存读取代码页，属于可回收的文件页缓存（`RssFile`）。
>
> 前提是 **Full 必须装在闪存（Overlay 或外置存储），不要放在 `/tmp`**。另外，`.ipk` / `.apk` 本身带 `gzip` 压缩，所以下载只有约 `11 MB`，装完解压后的原生 ELF 占约 `27–30 MB`（建议预留 `≥ 35 MB` 可用空间）。

---

## 功能差异

### Standard 与 Full（OpenWrt 完整功能）

保留路由器常用功能：
- 基础组网与 NAT 穿透（STUN / disco / Peer Relay 客户端）
- 子网路由（Subnet Router）与出口节点（Exit Node）
- MagicDNS、系统代理（`useproxy`）、`iptables` 与 `nftables` 防火墙
- **Tailscale SSH**、**Serve / Funnel**、**Peer Relay 服务端**、**Taildrop 文件收发**、Wake-on-LAN 等

只去掉了路由器用不到的模块：Android / 群晖 / 公有云 / K8s / systemd / NetworkManager 集成、桌面 GUI/浏览器、内置前端 `webclient`、`drive`（Taildrive WebDAV）、自更新以及 init 中本就禁用的 `logtail`。

### Tiny（仅核心路由）

面向闪存和内存都很紧张的旧路由器，只保留基础组网与路由：
- 基础 peer 连通与 NAT 穿透（STUN / disco / 端口映射）
- **子网路由（Subnet Router）**
- **Exit Node 出口节点**
- **MagicDNS**、`iptables` / `nftables` 防火墙与代理支持（`useproxy`）

**Tiny 去掉了**：`netstack`（即没有 Tailscale SSH、Serve/Funnel、出站代理、GRO）、Peer Relay 服务端、Taildrop、统计指标与诊断工具。

---

## 怎么选

| 设备情况 | 推荐版本 | 说明 |
|---|---|---|
| 闪存较小（16 MB / 32 MB）且内存够用（≥ 256 MB） | **Standard** | UPX 体积小，功能齐全 |
| 内存和闪存都紧张（128 MB 内存，或空闲 RAM < 45 MB） | **Tiny** | 安装占用最小（`~4.7 MB`），不可回收内存比 Standard 少约 35% |
| 闪存够大（x86 软路由、ARM64 大 NAND 或外接 U 盘） | **Full** | 功能和 Standard 一样，启动不可回收内存最低（`~14 MiB`） |

拿不准可以直接用文档站的 **版本推荐计算器**：  
👉 [https://gunanovo.github.io/openwrt-tailscale/zh/guide/variants#recommender](https://gunanovo.github.io/openwrt-tailscale/zh/guide/variants#recommender)

---

## 软件源配置与切换

三个软件源**共用同一套签名公钥**（OPKG 为 `key-build.pub`，APK 为 `key-build.rsa.pub`），包名都是 **`tailscale`**，配置文件 `/etc/config/tailscale` 和状态文件 `/etc/tailscale/tailscaled.state` 通用。

> [!WARNING]
> **不要同时启用多个软件源**，切换时直接把旧地址替换成目标版本地址即可。

- **OPKG（OpenWrt 24.10 及更早版本）**：把 `/etc/opkg/customfeeds.conf` 里的 `src/gz openwrt-tailscale ...` 改成目标软件源地址，然后执行：
  ```sh
  opkg update && opkg install --force-reinstall tailscale
  ```
- **APK（OpenWrt 25.12 及更高版本）**：把 `/etc/apk/repositories.d/customfeeds.list` 里的源地址改成目标软件源地址，然后执行：
  ```sh
  apk update && apk del tailscale && apk add tailscale
  ```

装完后跑一下 `tailscale version`，看到对应的 `(OpenWrt-UPX)`、`(OpenWrt-Tiny)` 或 `(OpenWrt-Full)` 就说明切换成功了。

---

## 低内存设置

如果设备空闲内存很紧（比如 `< 45 MB`）：
1. 闪存小优先选 **Tiny**；闪存够大（`≥ 35 MB`）优先选 **Full**。
2. 安装并开启 **`zram-swap`**，让内核能把暂时不用的内存页压缩换出，避免直接 OOM。
3. 在 `/etc/init.d/tailscale` 的 `procd_set_param env` 行末尾加上 `GOMEMLIMIT=24MiB GOGC=10`，再重启服务。
