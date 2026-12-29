---
title: APK 安装
description: 在 OpenWrt 25.12+ 上使用 APK 包管理器安装 Tailscale — 分步指南
---

# APK 安装 (OpenWrt 25.12+)

本指南适用于 **OpenWrt 25.12 或更新版本**，使用 **APK** 包管理器。  
如果使用旧版本，请前往 [OPKG 安装](/zh/guide/opkg-setup)。

## **第一步：** 下载公钥
### 添加软件源公钥到受信任密钥库：  
在你的 OpenWrt 设备上执行以下命令：  
```sh
wget -O /etc/apk/keys/gunanovo@github.io.pub \
  https://gunanovo.github.io/openwrt-tailscale/key-build.rsa.pub
```
或者手动下载公钥文件到你的OpenWrt设备的 /etc/apk/keys/ 目录下。

> [!NOTE]
> OpenWrt 的 `sysupgrade`（固件升级命令）默认不会保留 `/etc/apk/keys/` 下的自定义公钥。升级固件后如果 `apk update` 提示 `UNTRUSTED signature`，请重新执行上面的下载命令。为避免升级后丢失公钥，可单独将该公钥文件加入 sysupgrade 备份列表（建议只添加该文件，不要添加整个目录，以免覆盖 OpenWrt 自带公钥）：

```sh
grep -qxF '/etc/apk/keys/gunanovo@github.io.pub' /etc/sysupgrade.conf || \
  echo '/etc/apk/keys/gunanovo@github.io.pub' >> /etc/sysupgrade.conf
```

可通过 `sysupgrade -l | grep gunanovo`（列出升级时会备份的文件）确认公钥已纳入备份列表。

## **第二步：** 添加软件源
### 选择一个变体并将软件源添加到你的 OpenWrt 配置中：

三个软件源共用第一步导入的同一个公钥，**请只添加其中一个**（不知道选哪个？查看 [变体与选型](/zh/guide/variants)）：

::: code-group
```sh [Standard（默认 · UPX）]
echo "https://gunanovo.github.io/openwrt-tailscale/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```

```sh [Tiny（低内存 · UPX）]
echo "https://gunanovo.github.io/openwrt-tailscale-tiny/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```

```sh [Full（大闪存/低匿名内存 · 无 UPX）]
echo "https://gunanovo.github.io/openwrt-tailscale-full/$(cat /etc/apk/arch)/packages.adb" \
  >> /etc/apk/repositories.d/customfeeds.list
```
:::

或者手动编辑 `/etc/apk/repositories.d/customfeeds.list` 添加对应地址，例如：
```
https://gunanovo.github.io/openwrt-tailscale/{你的设备架构}/packages.adb
```
请注意将 `{你的设备架构}` 替换为你的设备架构，可使用 `cat /etc/apk/arch` 查看。

## **第三步：** 安装 Tailscale
### 选择你喜欢的方式安装 Tailscale：

#### 命令行方式：
```sh
# 更新软件包列表
apk update

# 安装tailscale
apk add tailscale
```

#### Web 界面方式：
1. 打开 系统 → 软件包（System → Software）;
2. 点击 更新列表（Update lists） 以刷新软件包;
3. 搜索 "tailscale" ;
4. 安装 "tailscale" ;

> [!NOTE]
> 安装过程中出现 `"failed log upload"` 报错属于正常现象，可以放心忽略。


**安装完成。** 接下来配置 Tailscale：

[安装后配置 →](/zh/guide/post-install)
