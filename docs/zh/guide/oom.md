---
title: 内存优化
description: 通过变体选型、zram 与 Go 运行时调优降低 OpenWrt 上 Tailscale 的内存占用
---

# 内存优化

如果设备运行内存有限，Tailscale 可能占用过多内存或被 Linux OOM Killer 杀死。以下按常用程度依次给出排查与优化方法。

## 症状

以下情况你可能需要此优化：
- 设备总内存或空闲内存有限，运行 `tailscaled` 后迅速触发 OOM 重启
- Tailscale 被 OOM Killer 杀死并反复重启
- 运行 `tailscale up` / `tailscale status` 时服务异常退出

## 1. 换低内存版本

在无 `swap`/`zram` 的设备上，决定是否触发 OOM 的关键指标不是 `VmRSS` 总量，而是**内核无法回收的常驻内存（`RssAnon + RssShmem`）**。

UPX 压缩程序在启动时会通过 `memfd_create()` 将完整程序解压到内存文件系统（`tmpfs`/`shmem`），这部分内存**无法被内核回收**：

| 版本 | 不可回收内存（`RssAnon + RssShmem`） | 适合的设备 |
|---|---:|---|
| Standard（UPX） | ~41 MiB | 常规 256 MB+ 路由器 |
| **Tiny（极限精简 + UPX）** | **~27 MiB** | **闪存与内存双紧（128 MB 内存或小闪存）** |
| **Full（无 UPX，装于闪存）** | **~14 MiB** | **闪存充裕（如 ≥ 64–128 MB NAND）但空闲 RAM 紧张** |

- 如果你的路由器**闪存充裕但空闲内存不足**，优先换装 **Full（无 UPX）** 持久包（不可回收内存比 Standard 减少约 66%，且功能完整）。注意必须安装在闪存中，不要放入 `/tmp`（`tmpfs`）。
- 如果路由器**闪存也很紧张**（如 16/32 MB）或需要使用 `/tmp` 临时模式，换装 **Tiny（极限精简版）**，详见[版本说明](/zh/guide/variants)。

## 2. 开启 `zram-swap`

对于 128 MB 或无线驱动保留后空闲仅 40–50 MB 的路由器（如部分 IPQ50xx 设备），开启 `zram-swap` 允许内核将 `RssAnon` / `RssShmem` 中的冷数据页压缩换出，通常能直接避免启动期 OOM：

```sh
# OpenWrt 25.12+ (APK)
apk update && apk add zram-swap

# OpenWrt 24.10- (OPKG)
opkg update && opkg install zram-swap

/etc/init.d/zram start
```

## 3. 调整 Go 内存参数（`GOMEMLIMIT` / `GOGC`）

当设备在大流量转发或节点数量较多时出现内存峰值，可以通过设置 `GOMEMLIMIT` 与 `GOGC` 限制 Go 堆内存增长：

1. 编辑 init 脚本：

```sh
vi /etc/init.d/tailscale
```

2. 找到以下行：

```sh
procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode"
```

3. 在该行后方加上环境变量（按设备余量调整 `GOMEMLIMIT`，如 `24MiB` 或 `32MiB`）：

```sh
procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode" GOMEMLIMIT=24MiB GOGC=10
```

4. 重启 Tailscale：

```sh
/etc/init.d/tailscale restart
```

## 原理说明

- `GOMEMLIMIT=24MiB` 为 Go 运行时设置软内存上限，在接近上限时主动触发 GC 并归还内存，比单纯调低 `GOGC` 更不易误伤日常吞吐。
- `GOGC=10` 指示 Go 运行时堆增长 10% 时即触发 GC（默认 100%），以更高的 CPU 占用换取更低的堆峰值。

::: warning
`GOGC` 设置过低（< 5）或 `GOMEMLIMIT` 过小可能导致 CPU 持续高占用与性能下降。建议从 `GOMEMLIMIT=24MiB`、`GOGC=10` 起步并观察实际表现。
:::
