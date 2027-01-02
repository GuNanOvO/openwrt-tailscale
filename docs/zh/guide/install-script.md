---
title: 安装脚本
description: 一键安装脚本完整参考 — 所有 CLI 选项、安装模式、模式切换、Cron 自动更新
---

# 安装脚本

一键安装脚本是在 OpenWrt 设备上运行 Tailscale 最简单的方式。脚本会自动检测设备架构、包管理器并处理所有设置。

::: warning 请选择正确的脚本
| 脚本 | 语言 | 适用用户 |
|------|------|---------|
| `install.sh` | 中文 | 中国大陆用户 |
| `install_en.sh` | English | 非中国大陆用户 |
:::

## 快速使用
### 中国大陆用户（中文版）
下载脚本本身可以选择直连、jsDelivr 镜像或第三方代理；脚本运行后所需的软件包与资源也会按自身的代理列表选择下载源。  
For Mainland China users only. For other regions, please use `install_en.sh`.

**方式一：直连 GitHub（推荐，无第三方代理）**
```sh
# 方式一：直连 GitHub
wget -O /usr/sbin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

**方式二：jsDelivr 镜像（GitHub 访问受限时使用）**
```sh
# 方式二：jsDelivr 镜像
wget -O /usr/sbin/install.sh https://cdn.jsdelivr.net/gh/GuNanOvO/openwrt-tailscale@main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```
> jsDelivr 对分支文件存在缓存；如果刚刚发布了新版本，请优先使用直连方式。

**方式三：第三方加速代理（备选）**
```sh
# 方式三：第三方加速代理
wget -O /usr/sbin/install.sh https://ghfast.top/https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

::: danger 第三方代理免责声明
第三方加速代理不受本项目管控。我们仅考虑到部分网络访问 GitHub 受限，才提供这些我们认为相对可靠的代理作为备选；其可用性、稳定性与安全性由对应服务提供方负责，本项目不作任何保证。使用第三方代理意味着下载请求会经过该服务，请自行评估风险。请优先使用直连或 jsDelivr。
:::

### 非中国大陆用户（英文版，无代理）
英文版本，不带有任何网络代理，请在网络环境良好的情况下使用。
```sh
# 非中国大陆用户（英文版，无代理）
wget -O /usr/sbin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install_en.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

### 自定义代理
使用你自己的 GitHub 代理（仅 `install.sh` 支持，且需要交互式终端）。脚本只会尝试该代理 — 不会回退到内置代理。
```sh
# 自定义代理
wget -O /usr/sbin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh --custom-proxy
```

脚本会启动交互式菜单。也可以通过命令行参数跳过菜单：

```sh
# 静默持久安装（默认 standard）
sh install.sh --persistent-install --yes

# 安装低内存 tiny 版本（或无压缩 full 版本）
sh install.sh --variant tiny --persistent-install --yes
sh install.sh --variant full --persistent-install --yes

# 二进制安装到 U 盘（standard / tiny）
sh install.sh --variant tiny --bin-install /mnt/usb --yes

# 静默更新（自动沿用当前已安装版本）
sh install.sh --update --yes
```

## 命令行选项

### 通用选项

| 选项 | 说明 |
|------|------|
| `--help` | 显示帮助信息，列出所有选项 |
| `--yes` / `-y` | 跳过所有确认提示（免交互模式） |

### 安装模式（互斥）

| 选项 | 说明 |
|------|------|
| `--persistent-install` | 通过 opkg/apk 包管理器安装（重启后保留） |
| `--temp-install` | 安装到 `/tmp`（易失，重启后丢失） |
| `--bin-install [路径]` | 直接二进制复制安装，可选自定义路径 |
| `--mode persistent\|temp\|binary [路径]` | 统一模式选择器（同上） |

### 安装选项

| 选项 | 说明 |
|------|------|
| `--variant <standard\|tiny\|full>` | 选择构建版本（也支持 `--variant=<值>`）。全新安装默认 `standard`；执行 `--update`、`--cron-check` 或切换模式时若省略，会自动沿用当前已安装版本。`full` 仅提供 `.ipk`/`.apk`，仅支持持久安装 |
| `--install-path <路径>` | 二进制模式的自定义安装路径（默认：`/usr/sbin`） |
| `--custom-proxy` | 使用自定义 GitHub 代理（仅 `install.sh` 支持，需交互式终端，不会回退到内置代理） |

### 其他操作

| 选项 | 说明 |
|------|------|
| `--uninstall` | 卸载 Tailscale（配合 `--yes` 静默执行） |
| `--update` | 更新到最新版本；搭配 `--variant <目标版本>` 时可同时跨版本切换 |
| `--cron-setup [间隔]` | 设置自动更新定时任务 |
| `--cron-remove` | 移除自动更新定时任务 |
| `--cron-check` | 检查并安装更新（由 cron 内部调用） |
| `--download-only` | 仅下载或恢复临时安装文件（内部参数，由临时模式启动包装脚本 `/usr/sbin/tailscaled` 调用） |

::: tip 卸载说明
如果包管理器中的 `tailscale` 被其他包依赖（例如 `luci-app-tailscale-community`），卸载会被包管理器拒绝。脚本检测到后会**中止卸载并恢复服务**，避免依赖它的包损坏；请先卸载依赖包后再重试。

正常卸载会同时清理脚本创建的 cron 自动更新任务及其辅助脚本（`/usr/sbin/tailscale-update-check`、`/usr/sbin/tailscale-install.sh`），以及包管理器残留的备份配置（如 `/etc/config/tailscale-opkg`）。下载到 `/usr/sbin/install.sh` 的安装脚本会保留，便于后续重新安装。
:::

## 构建版本选择与切换

安装脚本支持 **Standard**、**Tiny**、**Full** 三个构建版本，详细对比见 [版本说明](/zh/guide/variants)：

| 版本 | 对应软件源仓库 | 说明 |
|------|------|------|
| `standard` | `gunanovo/openwrt-tailscale` | 默认，UPX 压缩，保留 OpenWrt 全功能 |
| `tiny` | `gunanovo/openwrt-tailscale-tiny` | 极限精简 + UPX，低内存/小闪存首选 |
| `full` | `gunanovo/openwrt-tailscale-full` | 无 UPX 压缩，不可回收内存最低，仅提供 `.ipk`/`.apk` 持久安装 |

- **自动识别已安装版本**：脚本会从 `tailscale version`（`(OpenWrt-UPX)` / `(OpenWrt-Tiny)` / `(OpenWrt-Full)`）识别当前版本，并以 `/usr/sbin/.tailscale_variant` 作为兜底记录。
- **跨版本切换**：命令行可通过 `--variant tiny --update --yes` 或 `--variant full --update --yes` 切换；交互菜单中可通过「**切换构建版本**」选择目标版本（会先探测目标软件源连通性，不可达时自动回滚原版本）。
- **`full` 专属限制**：拒绝 `--temp-install`、`--bin-install` 与 `--download-only`；持久安装/更新前（且在停止服务前）会检查目标可用存储是否大于 30 MB（原地升级 `full` 时会先计入现有二进制所占空间）。

## 安装模式详解

### 持久安装（`--persistent-install`）

使用系统的包管理器（`opkg` 或 `apk`）安装 Tailscale。由系统管理，重启后保留。

```sh
sh install.sh --persistent-install --yes
```

- 重启后保留，由系统包管理器管理
- 包含自启动 init 脚本
- 根据系统下载 `.ipk`（OpenWrt 24.10 及更早）或 `.apk`（OpenWrt 25.12+），并在 `/usr/sbin/.tailscale_variant` 记录当前构建版本
- 若系统缺少 `libc`、`kmod-tun`、`ca-bundle` 等运行依赖，安装前会自动刷新 `opkg` / `apk` 软件源索引
- 兼容 OpenWrt 25.12.0 的 `apk-tools 3.0.2`（自动探测是否支持 `--force-reinstall`；若受反向依赖限制且同哈希重装被跳过导致二进制缺失，会自动通过 `apk extract` 恢复）

### 临时安装（`--temp-install`）

将 `standard` 或 `tiny` 安装到 `/tmp` 目录（`full` 不支持临时安装）。文件**重启后丢失** — 开机时 `/usr/sbin/tailscaled` 包装脚本会附带 `--variant <standard|tiny> --tempinstall --download-only` 自动**仅下载**恢复对应版本文件（不启停服务，由 init 统一启动）。

```sh
sh install.sh --temp-install
```

- 适用于测试或存储极其有限的设备
- 需要足够的**内存**（而非存储）来存放二进制
- 自动安装依赖：`libc`、`kmod-tun`、`ca-bundle`

### 二进制安装（`--bin-install`）

直接复制 `standard` 或 `tiny` 二进制文件到文件系统（`full` 不支持二进制安装），不经过包管理器。适用场景：
- 没有包管理器可用
- 需要安装到外部存储（如 U 盘）
- 需要自定义安装位置

```sh
# 默认路径（/usr/sbin）
sh install.sh --bin-install

# 自定义路径（如 U 盘）
sh install.sh --bin-install /mnt/usb

# 使用 --install-path 指定
sh install.sh --bin-install --install-path /opt/bin

# 统一模式选择器
sh install.sh --mode binary /mnt/usb --yes
```

**路径校验：**
- 被屏蔽的系统关键目录：`/`、`/bin`、`/boot`、`/dev`、`/etc`、`/lib`、`/proc`、`/sbin`、`/sys`、`/usr`、`/usr/bin`、`/usr/lib`、`/var`、`/rom`、`/overlay`
- 目录不存在时自动创建
- 检查父目录写权限
- 检查目标分区可用空间：更新采用"下载校验后原子替换"，需要约 1 倍二进制大小的空闲空间
- 空间不足但 `/tmp` 可用（与目标为不同文件系统）时自动使用**紧凑替换**（经 `/tmp` 暂存并备份旧程序；替换期间请勿断电）

**符号链接行为：**
- 安装到自定义路径时，会在 `/usr/sbin` 创建指向实际二进制位置的符号链接
- init.d 脚本会自动修改为使用正确的二进制路径

**模式与版本标记：**
- `/usr/sbin/.tailscale_install_mode` 记录安装模式和路径，即便二进制路径是 `/usr/sbin` 也能正确识别为二进制安装
- `/usr/sbin/.tailscale_variant` 记录当前构建版本

## 模式切换

脚本支持在任意安装模式之间切换，无需先卸载。可在交互菜单或命令行中使用（目标版本为 `full` 时不提供临时/二进制切换选项；若在临时/二进制模式下执行 `--variant full --update --yes` 且可用存储大于 30 MB，会自动转为持久安装）：

| 从 | 到 | 菜单选项 |
|----|-----|---------|
| 临时 | 持久 | 切换到持久安装 |
| 临时 | 二进制 | 切换到二进制安装 |
| 持久 | 临时 | 切换到临时安装 |
| 持久 | 二进制 | 切换到二进制安装 |
| 二进制 | 持久 | 切换到持久安装 |
| 二进制 | 临时 | 切换到临时安装 |

切换模式时，脚本会自动：
1. 停止正在运行的 Tailscale 服务
2. 清理上一个模式的文件（用户配置 `/etc/config/tailscale` 会保留，不会被默认配置覆盖）
3. 使用新模式安装（整个过程同样受断线保护）

## 断线保护与日志

安装、更新和模式切换的主体流程会在**独立后台会话**中执行：如果你正通过 SSH（尤其是 Tailscale 连接）操作，过程中网络短暂中断或连接掉线都不会打断安装。

- CLI 与交互菜单的安装/更新/切换均受保护
- 前台等待后台任务结束并显示日志末尾；完整日志位于 `/tmp/tailscale-install.log`
- 按 `Ctrl-C` 取消时，若正处于替换二进制等关键阶段，脚本会先回滚旧程序并恢复服务，再退出
- 后台任务超过 15 分钟未结束时给出提示，可稍后重连查看日志

## 交互菜单

不带参数运行脚本会启动交互式菜单，选项会根据当前安装状态动态显示：

- **显示基本信息** — 架构、内存、存储、安装状态、模式、本地/远程版本与当前构建版本
- **切换构建版本** — 在 `standard`、`tiny`、`full` 间切换目标源（切换前会探测连通性，不可达时自动回滚）
- **安装** — 持久 / 临时 / 二进制（仅在未安装时显示；选择 `full` 时隐藏临时和二进制项）
- **更新 / 切换至目标版本** — 有新版本可用，或目标构建版本与当前已安装版本不同时显示
- **卸载** — 已安装 Tailscale 时显示
- **切换模式** — 已安装 Tailscale 时显示（如临时 → 持久；`full` 模式下隐藏临时/二进制切换）
- **Cron 自动更新** — 设置 / 查看状态 / 移除（已安装时显示）
- **清理残留文件** — 当 Tailscale 文件存在但安装损坏时显示

菜单还会显示：
- 可用 / 总存储空间
- 可用 / 总内存
- 内存警告（< 60MB：可能无法运行，当前为 `standard` 时会提示可改用 `tiny` 或大闪存下改用 `full`；< 120MB：可能运行卡顿）
- 基于资源检查与目标构建版本判断每种安装模式是否可用

## Cron 自动更新

脚本可以设置一个 cron 定时任务，自动检查并安装 Tailscale 更新。

### 间隔格式

| 格式 | 示例 | 行为 |
|------|------|------|
| 预设名称 | `daily` | 每天 04:00 检查 |
| 预设名称 | `hourly` | 每小时检查 |
| 预设名称 | `weekly` | 每周日 04:00 检查 |
| 预设名称 | `monthly` | 每月 1 号 04:00 检查 |
| 分钟数 | `30` | 每 30 分钟检查 |
| 分钟数（带单位） | `30min` | 每 30 分钟检查 |
| 小时数（带单位） | `6h` | 每 6 小时检查（`0 */6`） |
| 指定时间 | `05:00` | 每天 05:00 检查 |
| 指定时间 | `22:30` | 每天 22:30 检查 |

### 安全保护

自动更新包含安全检查：**仅在检测到真正处于 `active` 状态的节点连接时跳过更新**（`idle` 节点不会阻塞更新），防止网络正在使用时中断服务。

cron 任务会自动检测当前安装模式（持久 / 临时 / 二进制）与已安装的构建版本（`standard` / `tiny` / `full`），并在 `/var/log/tailscale-update.log` 中记录 `variant=...`。当使用新版 `install.sh` 升级或安装时，会自动同步更新 `/usr/sbin/tailscale-install.sh`。

### 示例

```sh
# 每天凌晨 4 点检查（默认）
sh install.sh --cron-setup daily

# 每 30 分钟检查
sh install.sh --cron-setup 30

# 每天 05:00 检查
sh install.sh --cron-setup 05:00

# 每小时检查
sh install.sh --cron-setup hourly

# 移除定时任务
sh install.sh --cron-remove
```

### 相关文件

| 文件 | 用途 |
|------|------|
| `/usr/sbin/tailscale-update-check` | 生成的 cron 脚本 |
| `/usr/sbin/tailscale-install.sh` | 安装脚本快照（cron 仅执行 `/usr/sbin` 下受信任路径） |
| `/usr/sbin/.tailscale_variant` | 当前构建版本标记（与 `tailscale version` 配合供更新与 cron 识别） |
| `/var/log/tailscale-update.log` | 更新日志 |
| `/etc/crontabs/root` | cron 条目（带 `# tailscale-auto-update` 标记） |

## 代理支持

### 内置代理（install.sh）

以下代理仅用于脚本运行时下载软件包与元数据；下载脚本本身可以选择直连、jsDelivr 或第三方代理（见上文）。这些第三方代理同样不受本项目管控。

中文脚本（`install.sh`）会按顺序自动尝试多个 GitHub 代理：

1. `https://ghfast.top/`
2. `https://gh-proxy.org/`
3. `https://cdn.jsdelivr.net/gh/`
4. `https://raw.githubusercontent.com/`（直连）

脚本会按当前选定的构建版本自动拼接对应仓库地址（`standard` / `tiny` / `full`），测试每个代理并使用第一个可用的。如果全部失败，脚本退出。若通过环境变量 `TS_PROXY_URL` 指定自定义地址，脚本会校验该 URL 必须对应当前目标构建版本的仓库，避免跨版本误用。

### 自定义代理

使用 `--custom-proxy` 提供你自己的代理 URL。**使用自定义代理时，脚本只会尝试该代理** — 不会回退到内置代理。如果自定义代理不可用，脚本退出。

### DNS 优化

启动时，脚本可能会提示将系统 DNS 修改为 `223.5.5.5` 和 `119.29.29.29` 以加快域名解析。此步骤可选，仅在交互模式下提供。

## 安全与完整性

- **SHA256 校验**：所有下载的文件（包和二进制）都会通过 SHA256 校验和验证
- **下载重试**：失败的下载最多重试 3 次
- **路径校验**：二进制安装屏蔽系统关键目录，且路径仅允许字母/数字/`._-` 字符
- **配置保护**：更新/切换/开机恢复不会覆盖已有的 `/etc/config/tailscale`
- **cron 加固**：定时任务只执行受信任的 `/usr/sbin` 路径，不访问世界可写目录（`/tmp`、`/mnt`）
- **架构检查**：不受支持的架构会在安装前被拒绝

## 完整示例

```sh
# 交互模式（菜单引导）
sh install.sh

# 静默持久安装（默认 standard / 指定 tiny 或 full）
sh install.sh --persistent-install --yes
sh install.sh --variant tiny --persistent-install --yes
sh install.sh --variant full --persistent-install --yes

# 切换到 tiny 或 full 版本
sh install.sh --variant tiny --update --yes
sh install.sh --variant full --update --yes

# 二进制安装到 U 盘，无确认
sh install.sh --bin-install /mnt/usb --yes

# 统一模式选择器
sh install.sh --mode binary /mnt/usb --yes

# 静默更新（自动重启服务）
sh install.sh --update --yes

# 静默卸载
sh install.sh --uninstall --yes

# 设置每天 5:00 自动更新
sh install.sh --cron-setup 05:00

# 移除自动更新 cron
sh install.sh --cron-remove
```

## 下一步

- [版本说明](/zh/guide/variants) — Standard / Tiny / Full 区别与设备计算器
- [安装后配置](/zh/guide/post-install) — 安装 Tailscale 后的配置
- [常见问题](/zh/reference/faq) — 常见问题与解决方案
- [浏览软件包](/zh/packages) — 所有可用架构
