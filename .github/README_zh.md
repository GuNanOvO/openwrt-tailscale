[English Docs](./README.md) | **简体中文文档**

![Tailscale & OpenWrt](./banner.png)  

# 适用于 OpenWrt 设备的 最新的、更小的 Tailscale  

![GitHub release](https://img.shields.io/github/v/release/GuNanOvO/openwrt-tailscale?style=flat-square&color=2196f3)
![Views](https://api.visitorbadge.io/api/combined?path=https%3A%2F%2Fgithub.com%2FGuNanOvO%2Fopenwrt-tailscale&label=Views&countColor=%23a8d08d&style=flat-square)
![Downloads](https://img.shields.io/github/downloads/GuNanOvO/openwrt-tailscale/total?style=flat-square&color=4caf50)
![GitHub Stars](https://img.shields.io/github/stars/GuNanOvO/openwrt-tailscale?label=Stars&color=f1c40f&style=flat-square)
![OpenWrt 24.10](https://img.shields.io/badge/OpenWrt-24.10-2196f3?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1565c0)
![OpenWrt 25.12](https://img.shields.io/badge/OpenWrt-25.12-2196f3?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1565c0)
![IPK Package](https://img.shields.io/badge/IPK%20Package-OpenWrt-42a5f5?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1976d2)
![APK Package](https://img.shields.io/badge/APK%20Package-OpenWrt-42a5f5?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1976d2)  

### 本项目提供以下内容：

* 适用于多种架构的、最新的、更小的 **Tailscale `.ipk` / `.apk`** 软件包，提供 **Standard**、**Tiny** 与 **Full** 三种版本 — 详见 [版本说明](./VARIANTS_zh.md)
* 一键安装脚本，支持 **持久化安装**、**临时安装** Tailscale 至你的 OpenWrt 24.10- (OPKG) 或 OpenWrt 25.12+ (APK) 设备
* **OPKG 和 APK 软件源**，方便持续更新 ➡️ [ [文档站与软件包](https://gunanovo.github.io/openwrt-tailscale/) ]

---

### 使用方式：

> [!WARNING]  
> 请在使用前阅读以下内容  
> **需求说明:**
>
> * **存储空间（安装后）**：Tiny 约 `4.7 MB`，Standard 约 `7.6 MB`，Full 约 `27–30 MB`（下载包约 `11 MB`）；
> * **运行内存**：大约 60MB (运行时)；低内存设备请参考 [版本说明](./VARIANTS_zh.md) 选用 **Tiny** 或 **Full**；
> * **网络环境**：能够访问 GitHub 或代理镜像站；
> 
> **注意事项:**
>
> * 运行内存小于 256MB 的设备使用 Standard（UPX）可能触发 OOM，详见 [版本说明](./VARIANTS_zh.md) 与 [关于内存占用](https://github.com/GuNanOvO/openwrt-tailscale/issues/17)；  
> * 临时安装高度依赖于网络环境，可靠性较低！建议仅用于无法持久安装的设备；  
> * 多数设备或架构未经过测试，如果您测试不可用，烦请提出issues,我会尽快与您沟通进行修复；  

#### 一键式命令行脚本：

SSH 连接至 OpenWrt 设备执行。

**方式一：直连 GitHub（推荐，无第三方代理）**

```bash
wget -O /usr/sbin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

**方式二：jsDelivr 镜像（GitHub 访问受限时使用）**

```bash
wget -O /usr/sbin/install.sh https://cdn.jsdelivr.net/gh/GuNanOvO/openwrt-tailscale@main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

> jsDelivr 对分支文件存在缓存；如果刚刚发布了新版本，请优先使用直连方式。

**方式三：第三方加速代理（备选）**

```bash
wget -O /usr/sbin/install.sh https://ghfast.top/https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

> [!WARNING]
> 第三方加速代理不受本项目管控。我们仅考虑到部分网络访问 GitHub 受限，才提供这些我们认为相对可靠的代理作为备选；其可用性、稳定性与安全性由对应服务提供方负责，本项目不作任何保证。请优先使用直连或 jsDelivr。
>
> 使用第三方代理意味着下载请求会经过该服务，请自行评估风险。

For Mainland China users only. 
For other regions, please refer to [English README](./README.md)  

#### 一键式命令行脚本使用自定义代理：

使用参数`--custom-proxy`：

```bash
wget -O /usr/bin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install.sh && chmod +x /usr/bin/install.sh && /usr/bin/install.sh --custom-proxy
```

#### 添加软件源：

提供三个版本软件源（差异对比、公钥导入与切换方式详见 [版本说明](./VARIANTS_zh.md) 与 [文档站](https://gunanovo.github.io/openwrt-tailscale/)）：

- **Standard（默认 · UPX）**：`https://gunanovo.github.io/openwrt-tailscale/`
- **Tiny（低内存 · UPX）**：`https://gunanovo.github.io/openwrt-tailscale-tiny/`
- **Full（大闪存 · 无 UPX）**：`https://gunanovo.github.io/openwrt-tailscale-full/`

#### 自行安装ipk或apk软件包：

1. 参考 [版本说明](./VARIANTS_zh.md) 选好版本后，于本项目 [Releases](https://github.com/GuNanOvO/openwrt-tailscale/releases) 下载对应架构的 `.ipk` 或 `.apk` 软件包；
2. 可以于OpenWrt设备后台网页界面 -> 系统 -> 软件包
   -> 上传软件包，选择您下载的软件包进行上传并安装；

> [!NOTE]
> 一切安装结果成功与否以能否正常运行 `tailscale up` 为准，如若 `tailscale up` 正常返回登录url，则安装成功；如若显示 `command not found` 或其他错误，则安装失败；

#### **Luci 图形化界面推荐：**

为方便使用，免除大部分命令行操作，可自行选择使用：
来自于@Tokisaki-Galaxy开源项目：[luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community)。  
  
### 其他情况说明：

> [!NOTE]
> 如果你有如下情况出现：
>
>  1. 设备运行内存有限，在使用过程中出现tailscale占用极高运行内存;  
>  2. 或直接致使tailscale被OOM KILLER杀死并重启;  
>  3. 或你不清楚什么原因导致tailscale异常重启;  
>
> 则，你可以尝试以更高的CPU占用换取较低的内存占用，操作如下：  
>
>  1. 修改`/etc/init.d/tailscale`文件
>
>     ```bash
>     vi /etc/init.d/tailscale  
>     ```
>  2. 找到 `procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode"` 一行
>
>     ```bash
>     procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode"  
>     ```
>  3. 在该行后方加上参数 `GOMEMLIMIT=24MiB GOGC=10` 
>
>     ```bash
>     procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode" GOMEMLIMIT=24MiB GOGC=10  
>     ```
>
> 低内存设备建议优先改用 **Tiny** 或 **Full**（详见 [版本说明](./VARIANTS_zh.md)），并配合 `zram-swap`。  
> 更多信息，可查看issues：[关于内存占用](https://github.com/GuNanOvO/openwrt-tailscale/issues/17)

---

### 编译优化：

按 `TS_VARIANT`（`standard` / `tiny` / `full`）通过上游 `cmd/featuretags` 裁剪特性，详见 [Makefile](../package/tailscale/Makefile)、[resolve-featuretags.sh](../package/tailscale/resolve-featuretags.sh) 与 [版本说明](./VARIANTS_zh.md)：

* **特性裁剪**：基于上游 `cmd/featuretags` 解析（`standard`/`full` 保留 OpenWrt 完整功能，`tiny` 仅保留核心路由）
* **[LDFLAGS](../package/tailscale/Makefile#L49)**：`-s -w`
* **[UPX](https://upx.github.io/)（`--best --lzma`）**：`standard` 与 `tiny` 启用（`mips64*`、`riscv64*`、`loongarch64*` 除外），`full` 禁用

---

### 脚本逻辑:  

* **持久安装**：代替手动下载ipk包或apk包到设备，使用 `opkg install` 或 `apk add` 进行安装；  
* **临时安装**：下载二进制可执行文件至设备 `/tmp` 目录下，并在 `/usr/sbin` 目录下创建脚本连接；
* **断线保护**：安装/更新/切换在独立后台会话执行，SSH/Tailscale 连接中途断开不会中断安装；完整日志见 `/tmp/tailscale-install.log`；

以上两点，可详查于[install.sh](../install.sh)

---

### Powered By

**[[UPX](https://upx.github.io/)]**：UPX技术，为本项目编译如此小巧的tailscale包创造了可能；  
**[[Github Actions](https://github.com/features/actions)]**：用于自动化构建、发布、部署软件源；  
**[[Github加速代理-ghfast](https://ghfast.top/)]**: 本项目安装脚本中使用的加速代理服务其一；  
**[[Github加速代理-gh-proxy](https://gh-proxy.com/)]**: 本项目安装脚本中使用的加速代理服务其二；  
**[[Github加速代理-jsdelivr](https://www.jsdelivr.com/?docs=gh)]**: 本项目安装脚本中使用的加速代理服务其三；  

> 以上第三方加速代理仅作为 GitHub 访问受限时的备选，不受本项目管控或背书。

---

### 问题反馈  

遇到问题请至 [Issues](https://github.com/GuNanOvO/openwrt-tailscale/issues) 提交，请附上：

1. 目标平台架构信息（`opkg print-architecture`）
2. 安装模式（持久/临时/opkg安装/apk安装）
3. 相关日志片段

---

### 自行复刻

如果你需要对本项目进行fork复刻，检查 [有关对fork的说明](./FORK.md) 。

---

### 安全与免责声明

本项目是基于 [Tailscale 官方源码](https://github.com/tailscale/tailscale) 的第三方压缩优化版本，与官方无关。本项目所有源码、脚本、软件包按 “原样” 提供，所有编译、打包、发布步骤均由 [Github Actions](https://github.com/GuNanOvO/openwrt-tailscale/actions) 自动完成，使用本项目即表示您已知晓并自行承担潜在的安全与稳定性风险。

---

### License

本项目使用 **MIT协议**，并包含来自 [**Tailscale**](https://github.com/tailscale/tailscale) 项目的代码，该部分遵循 **BSD 3-Clause 协议**。  

---

> 💖 如果本项目对您有帮助，给我一颗小星星⭐表示支持，谢谢！  
