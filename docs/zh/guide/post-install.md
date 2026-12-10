---
title: 安装后配置
description: 安装 Tailscale 后的配置 — 连接网络、启用自启、管理更新
---

# 安装后配置

安装完成后，需要将设备接入 Tailscale 网络。

## 基本设置

**简单使用：**
```sh
# 登录到 tailscale 网络
tailscale up 
```

**示例用法：**
```sh
# 登录到 tailscale 网络，自定义主机名、不使用 Tailscale DNS、通告子网路由、充当出口节点
tailscale up \
  --accept-dns=false \
  --advertise-routes=10.0.0.0/24 \
  --advertise-exit-node
```

**更多配置用法**： 请查看 [OpenWrt 官方文档](https://openwrt.org/docs/guide-user/services/vpn/tailscale/start) 或 [Tailscale 官方文档](https://tailscale.com/docs)

::: warning OpenWrt 22.03 用户
添加 `--netfilter-mode=off` 参数。OpenWrt 23+ 则**不要**包含此参数。
:::

## 常用配置选项

| 选项 | 说明 |
|------|------|
| `--hostname=名称` | 设置自定义主机名 |
| `--accept-dns=false` | 不使用 Tailscale DNS |
| `--advertise-routes=x.x.x.x/xx` | 通告子网路由 |
| `--advertise-exit-node` | 充当出口节点 |
| `--accept-routes` | 接受其他设备通告的路由 |
| `--netfilter-mode=off` | 禁用 netfilter（OpenWrt 22.03 必需） |

## 可选 procd 组

如果需要匹配 tailscaled 自身的出站流量，例如用 nftables `meta skgid` 做策略 DNS 分流，可以让它以专用主组运行：

```sh
# 创建一次组，或使用已有组
grep -q '^tsdns:' /etc/group || echo 'tsdns:x:65533:' >> /etc/group
uci set tailscale.settings.group='tsdns'
uci commit tailscale
/etc/init.d/tailscale restart
```

该组必须已存在于 `/etc/group`，否则 init 脚本会拒绝启动。默认使用 root 组。这里只修改主 GID，tailscaled 仍以 root 身份和正常 capabilities 运行。

## 启用开机自启

```sh
/etc/init.d/tailscale enable
/etc/init.d/tailscale start
```

## 检查状态

```sh
/etc/init.d/tailscale status
tailscale status
tailscale ip
```

## 更新 Tailscale

```sh
# APK
apk update && apk upgrade tailscale

# OPKG
opkg update && opkg upgrade tailscale
```

也可以使用一键脚本更新（自动检测安装模式，过程带断线保护，适合 SSH/Tailscale 远程操作）：

```sh
sh install.sh --update --yes
```

## 卸载

```sh
/etc/init.d/tailscale stop
/etc/init.d/tailscale disable
# 对于 apk 包管理器
apk del tailscale  
# 对于opkg包管理器
opkg remove tailscale
rm -rf /etc/tailscale /var/lib/tailscale
```

::: tip
如果 `apk del` / `opkg remove` 提示无法删除（被其他包依赖，例如 `luci-app-tailscale-community`），请先卸载依赖它的包再执行卸载。
:::

## 下一步

- [LuCI 管理界面](/zh/guide/luci) — 图形化管理界面
- [内存优化](/zh/guide/oom) — 降低内存占用
- [常见问题](/zh/reference/faq) — 解答常见疑问
