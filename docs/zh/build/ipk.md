---
title: 构建 IPK 包
description: 为 OpenWrt 24.10 构建 .ipk 包 — 前提条件、构建过程、输出
---

# 构建 IPK 包 (OpenWrt 24.10)

构建 `.ipk` 软件包的指南。

## 前提条件

- Docker
- OpenWrt 24.10 SDK 容器
- Go 工具链（由 `prepare_go_for_openwrt.sh` 准备）
- UPX 二进制

## 构建命令

```sh
./build_scripts/build_ipk.sh <版本> <目标架构>
```

通过 `TS_VARIANTS` 环境变量可一次构建多个变体（默认 `standard`）：

```sh
./build_scripts/build_ipk.sh 1.106.7 x86_64
TS_VARIANTS="standard tiny full" ./build_scripts/build_ipk.sh 1.106.7 x86_64
```

## 构建过程

1. 初始化 OpenWrt feeds 并安装 `golang` 包
2. 复制优化的 `package/tailscale/` 到 SDK 中
3. 设置 Go 交叉编译工具链
4. 使用优化参数编译
5. 按变体处理 UPX：`standard` 与 `tiny` 应用 UPX 压缩（`mips64`/`riscv64`/`loongarch64` 除外），`full` 跳过 UPX
6. 按变体输出包与索引到 `bin/variants/<variant>/<arch>/`

## 输出

- `tailscale-<版本>-r<release>.ipk` — 可安装的软件包
- `standard` / `tiny` 中的二进制默认使用 UPX `--best --lzma` 压缩（含裸 `tailscaled`）；`full` 不压缩且不单独输出裸 `tailscaled`

## 架构说明

| 架构 | UPX | 备注 |
|------|-----|------|
| x86_64, aarch64, arm, mips, mipsel, i386 | ✅ | UPX 压缩 |
| mips64, riscv64, loongarch64 | ❌ | 跳过 UPX（兼容性问题） |
