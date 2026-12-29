---
title: 构建概览
description: 自行构建精简版 Tailscale 软件包 — 构建系统、脚本、CI/CD 流水线
---

# 构建概览

本部分介绍如何自行构建精简版 Tailscale 软件包。

## 构建系统

使用以下工具链：

- **OpenWrt SDK**（24.10 用于 IPK，25.12 用于 APK）
- **Docker 容器**用于可复现构建
- **Go 工具链**与上游 `cmd/featuretags`（动态生成 `standard`、`tiny`、`full` 变体的构建标签）
- **UPX**用于二进制压缩（`standard` 与 `tiny` 启用，`full` 禁用）

## 构建脚本

| 脚本 | 用途 |
|------|------|
| `build_scripts/build_ipk.sh` | 构建 IPK 包 (OpenWrt 24.10) |
| `build_scripts/build_apk.sh` | 构建 APK 包 (OpenWrt 25.12+) |
| `build_scripts/prepare_go_for_openwrt.sh` | 为 OpenWrt SDK 准备 Go 工具链 |
| `build_scripts/build_feed.sh` | 在自编译固件的 buildroot 中一键构建本包（以自定义 feed 方式）。详见[自编译固件](/zh/build/self-build) |

## CI/CD 流水线

所有构建通过 GitHub Actions 自动化：

1. **准备与校验**：下载最新 UPX 和 Go，并对 `standard`/`tiny`/`full` 预校验 `cmd/featuretags`
2. **构建矩阵**：在同容器内复用缓存为所有架构编译三个变体，并做 Smoke 运行时验证
3. **部署**：推送到三变体各自独立软件源（GitHub Pages）+ 统一归档至 GitHub Release

## 下一步

- [构建 IPK 包](/zh/build/ipk)
- [构建 APK 包](/zh/build/apk)
- [自编译固件](/zh/build/self-build)
