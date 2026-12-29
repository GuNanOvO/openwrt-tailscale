---
title: 构建 APK 包
description: 为 OpenWrt 25.12+ 构建 .apk 包 — 前提条件、构建过程、签名
---

# 构建 APK 包 (OpenWrt 25.12+)

构建 `.apk` 软件包的指南。

## 前提条件

- Docker
- OpenWrt 25.12 SDK 容器
- Go 工具链
- UPX 二进制
- RSA 签名密钥（用于仓库索引）

## 构建命令

```sh
./build_scripts/build_apk.sh <版本> <目标架构>
```

通过 `TS_VARIANTS` 环境变量可一次构建多个变体（默认 `standard`）：

```sh
./build_scripts/build_apk.sh 1.106.7 x86_64
TS_VARIANTS="standard tiny full" ./build_scripts/build_apk.sh 1.106.7 x86_64
```

## 构建过程

1. 初始化 OpenWrt feeds 并安装 `golang` 包
2. 复制优化的 `package/tailscale/` 到 SDK 中
3. 设置 Go 交叉编译工具链
4. 使用优化参数编译
5. 按变体处理 UPX：`standard` 与 `tiny` 应用 UPX 压缩（`mips64`/`riscv64`/`loongarch64` 除外），`full` 跳过 UPX
6. 生成 `packages.adb` 索引并签名，输出到 `bin/variants/<variant>/<arch>/`

## APK 仓库索引

与 OPKG 不同，APK 使用每个架构一个索引文件（`packages.adb`），内嵌签名。

构建脚本自动：
1. 使用 `apk mkndx` 生成索引
2. 用 RSA 密钥签名
3. 验证输出
