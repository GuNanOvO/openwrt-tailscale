**English Docs** | [简体中文文档](README_zh.md)

![Tailscale & OpenWrt](./banner.png)

# The Latest, Smaller Tailscale for OpenWrt Devices

![GitHub release](https://img.shields.io/github/v/release/GuNanOvO/openwrt-tailscale?style=flat-square&color=2196f3)
![Views](https://api.visitorbadge.io/api/combined?path=https%3A%2F%2Fgithub.com%2FGuNanOvO%2Fopenwrt-tailscale&label=Views&countColor=%23a8d08d&style=flat-square)
![Downloads](https://img.shields.io/github/downloads/GuNanOvO/openwrt-tailscale/total?style=flat-square&color=4caf50)
![GitHub Stars](https://img.shields.io/github/stars/GuNanOvO/openwrt-tailscale?label=Stars&color=f1c40f&style=flat-square)
![OpenWrt 24.10](https://img.shields.io/badge/OpenWrt-24.10-2196f3?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1565c0)
![OpenWrt 25.12](https://img.shields.io/badge/OpenWrt-25.12-2196f3?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1565c0)
![IPK Package](https://img.shields.io/badge/IPK%20Package-OpenWrt-42a5f5?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1976d2)
![APK Package](https://img.shields.io/badge/APK%20Package-OpenWrt-42a5f5?style=flat-square&logo=OpenWrt&logoColor=white&labelColor=1976d2)

### This repository provides:

* The latest and smaller **Tailscale `.ipk` / `.apk` packages** across three variants (**Standard**, **Tiny**, **Full**) — see [Build Variants](./VARIANTS.md)
* One-click installation scripts supporting **persistent installation** and **temporary installation** on OpenWrt 24.10- (OPKG) and OpenWrt 25.12+ (APK)
* **OPKG & APK feeds** for continuous updates ➡️ [ [Documentation & Packages](https://gunanovo.github.io/openwrt-tailscale/) ]

---

### Usage:

> [!WARNING]
> Please read the following before use
> **Requirements:**
>
> * **Storage (installed)**: `~4.7 MB` (Tiny), `~7.6 MB` (Standard), or `~27–30 MB` (Full, `~11 MB` download)
> * **RAM**: About 60MB (runtime); for low-RAM devices, pick **Tiny** or **Full** in [Build Variants](./VARIANTS.md)
> * **Network**: Ability to access GitHub
>
> **Notes:**
>
> * Devices with less than 256MB RAM may OOM with Standard (UPX); see [Build Variants](./VARIANTS.md) and [About memory usage](https://github.com/GuNanOvO/openwrt-tailscale/issues/17)
> * Temporary installation heavily depends on network stability and is less reliable — recommended only for devices where persistent installation is impossible
> * Most devices/architectures are untested; if you encounter issues, please open an issue and I will respond as soon as possible

#### One-click CLI Installation Script

SSH into your OpenWrt device and run:

```bash
wget -O /usr/sbin/install.sh https://raw.githubusercontent.com/GuNanOvO/openwrt-tailscale/main/install_en.sh && chmod +x /usr/sbin/install.sh && /usr/sbin/install.sh
```

#### Add OPKG/APK Feed

Three variant feeds are available (comparison, key setup, and switching steps in [Build Variants](./VARIANTS.md) and [Docs](https://gunanovo.github.io/openwrt-tailscale/)):

- **Standard (Default · UPX)**: `https://gunanovo.github.io/openwrt-tailscale/`
- **Tiny (Low Memory · UPX)**: `https://gunanovo.github.io/openwrt-tailscale-tiny/`
- **Full (Ample Flash · No UPX)**: `https://gunanovo.github.io/openwrt-tailscale-full/`

#### Manual ipk/apk Installation

1. Choose your variant ([Build Variants](./VARIANTS.md)) and download the matching `.ipk` or `.apk` from [Releases](https://github.com/GuNanOvO/openwrt-tailscale/releases)
2. On your OpenWrt device's web UI, go to System → Software → Upload Package, select the downloaded package, and install it

> [!NOTE]
> The ultimate criterion for a successful installation is whether `tailscale up` runs correctly. If it returns a login URL, the installation succeeded. If it shows `command not found` or other errors, the installation failed.

#### Recommended LuCI GUI

For easier usage with minimal CLI interaction, you may optionally use the community LuCI app from @Tokisaki-Galaxy's open-source project: [luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community)

### Additional Notes:

> [!NOTE]
> If you experience any of the following:
>
> 1. Very high memory usage by Tailscale
> 2. Tailscale being killed and restarted by OOM Killer
> 3. Unexpected Tailscale restarts with unknown cause
>
> You can trade higher CPU usage for lower memory usage as follows:
>
> 1. Edit `/etc/init.d/tailscale`
>
>    ```bash
>    vi /etc/init.d/tailscale
>    ```
> 2. Locate the line:
>
>    ```bash
>    procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode"
>    ```
> 3. Append `GOMEMLIMIT=24MiB GOGC=10` to the line:
>
>    ```bash
>    procd_set_param env TS_DEBUG_FIREWALL_MODE="$fw_mode" GOMEMLIMIT=24MiB GOGC=10
>    ```
>
> On low-RAM devices, consider switching to **Tiny** or **Full** (see [Build Variants](./VARIANTS.md)) and enabling `zram-swap`.
> For more details, see issue: [About memory usage](https://github.com/GuNanOvO/openwrt-tailscale/issues/17)

---

### Build Optimizations

Build size and feature pruning are handled dynamically via upstream `cmd/featuretags` per `TS_VARIANT` (`standard`, `tiny`, `full`). See [Makefile](../package/tailscale/Makefile), [resolve-featuretags.sh](../package/tailscale/resolve-featuretags.sh), and [Build Variants](./VARIANTS.md) for details:

* **Feature pruning**: resolved from upstream `cmd/featuretags` (full OpenWrt features on `standard`/`full`; core routing only on `tiny`)
* **[LDFLAGS](../package/tailscale/Makefile#L49)**: `-s -w`
* **[UPX](https://upx.github.io/) (`--best --lzma`)**: enabled on `standard` and `tiny` (except `mips64*`, `riscv64*`, `loongarch64*`); disabled on `full`

---

### Script Logic

* **Persistent installation**: Automatically downloads ipk/apk packages and installs them using `opkg install` or `apk add`
* **Temporary installation**: Downloads the binary executable to `/tmp` and creates a script symlink in `/usr/sbin`
* **Disconnect protection**: installs/updates/switches run in a detached background session — an SSH/Tailscale connection drop does not interrupt the install (full log: `/tmp/tailscale-install.log`)

For details, see [install_en.sh](../install_en.sh)

---

### Powered By

**[[UPX](https://upx.github.io/)]** – Binary compression technology that makes ultra‑small Tailscale builds possible  
**[[GitHub Actions](https://github.com/features/actions)]** – Used for automated build, release, and feed deployment  

---

### Issue Reporting

Please submit issues via [Issues](https://github.com/GuNanOvO/openwrt-tailscale/issues) and include:

1. Target platform architecture (`opkg print-architecture`)
2. Installation mode (persistent / temporary / opkg / apk)
3. Relevant log snippets

---

### Forking This Project

If you plan to fork this project, please check [Notes on Forking](./FORK.md) .

---

### Security Statement

This project is a third‑party compressed and optimized redistribution based on the official [Tailscale source code](https://github.com/tailscale/tailscale). It is unrelated to the official project. All source code, scripts, and packages are provided “AS IS”. All build, packaging, and release steps are automated by [GitHub Actions](https://github.com/GuNanOvO/openwrt-tailscale/actions). By using this project, you acknowledge and assume all potential security and stability risks.

---

### License

This project is licensed under the **MIT License** and includes code from the [**Tailscale**](https://github.com/tailscale/tailscale) project, which is licensed under **BSD 3-Clause**.

---

> 💖 If this project helps you, please consider giving it a ⭐!