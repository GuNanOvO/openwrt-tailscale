# 关于 Fork 本仓库 `package` 目录自行编译的注意事项

# Notes on Forking the `package` Directory for Self-Building

部分用户会 fork 本仓库的 `package` 目录，并在 OpenWrt SDK 中自行编译。本文对 Makefile 中的关键配置进行说明，方便理解和按需调整。
Some users fork the `package` directory from this repository and build it using the OpenWrt SDK. This document explains key parts of the Makefile for better understanding and customization.

## 0. 自编译 OpenWrt 固件时的 Go 版本问题

如果你是从自己编译的 OpenWrt 固件源码树里直接构建本包，且该 buildroot 使用了官方 packages feed 自带的旧版 Go，那么较新的 Tailscale 源码可能会在编译阶段报错，例如：

- `go.mod requires go >= ...`
- `unknown directive: tool`

这通常不是 Makefile 本身的问题，而是因为构建时实际使用的 Go 版本太旧，无法满足 Tailscale 新版本的要求。

### 准备工作：把本包加入你的 buildroot

**方法 A：一键脚本（推荐）**

直接运行本仓库提供的 `build_feed.sh`：

```bash
# 远程模式（从 GitHub 拉取本仓库最新代码）
bash /path/to/openwrt-tailscale/build_scripts/build_feed.sh /path/to/openwrt/buildroot

# 本地模式（调试用，指向本地仓库副本）
bash /path/to/openwrt-tailscale/build_scripts/build_feed.sh /path/to/openwrt/buildroot /path/to/openwrt-tailscale
```

脚本会自动完成：替换 Go 工具链 → 添加本仓库为 feed → 移除其他 feed（如官方 `packages` feed）中的旧 tailscale → 选中并编译。脚本可重复执行；执行 `./scripts/feeds update -a` 后官方旧包会复活，重跑一次脚本即可。

> **为什么保留包名 `tailscale`**：本仓库的定位是"再打包分发"（发布预编译 ipk/apk 供安装），包名即升级标识，改名会导致现有用户无法通过 `opkg upgrade tailscale` 升级。自编译固件时，脚本通过移除官方旧包来实现"替换"，无需改名。

**方法 B：添加为 feed（手动）**

编辑 `feeds.conf.default`，加入一行：

```
src-git openwrt_tailscale https://github.com/GuNanOvO/openwrt-tailscale.git
```

然后更新 feed 并安装：

```bash
./scripts/feeds update openwrt_tailscale
./scripts/feeds install -p openwrt_tailscale tailscale
```

之后本包的 Makefile 会出现在 `package/feeds/openwrt_tailscale/tailscale/`。

> **注意**：如果 buildroot 的其他 feed（如官方 `packages` feed）里也提供了 `tailscale` 包，同名包会互相覆盖，可能导致编到旧版本。出现这种情况时，移除其他 feed 中的旧包：

```bash
rm -rf package/feeds/packages/tailscale
```

**方法 C：手动复制**

```bash
# 先克隆本仓库
git clone --depth=1 https://github.com/GuNanOvO/openwrt-tailscale.git /tmp/openwrt-tailscale

# 删除 feeds 中可能存在的旧 tailscale
rm -rf package/feeds/packages/tailscale

# 复制本包的 Makefile 和文件
cp -r /tmp/openwrt-tailscale/package/tailscale ./package/tailscale/
```

### 解决方案：直接编译进固件

步骤一：在 buildroot 根目录执行下面的脚本，用上游 Go 版本覆盖当前的 Go 工具链：

```bash
bash build_scripts/prepare_go_for_openwrt.sh /path/to/openwrt/buildroot 1.26.6
```

步骤二：在菜单中选中 tailscale 包（或者直接写入 `.config`）：

```bash
make menuconfig
# 进入 Network → VPN → 选中 tailscale（按 Y）
```

或直接追加到配置文件：

```bash
echo "CONFIG_PACKAGE_tailscale=y" >> .config
make defconfig
```

步骤三：直接全量编译固件（tailscale 会作为其中一部分自动编译）：

```bash
make -j$(nproc) V=s
```

> **注意**：不需要先手动执行 `make package/tailscale/compile`。全量 `make` 会自动把 `.config` 中选中的包都编译好并打包进固件镜像。

如果你只想要编译出 `.ipk` 包（而非完整固件），则执行：

```bash
bash build_scripts/prepare_go_for_openwrt.sh /path/to/openwrt/buildroot 1.26.6
make package/tailscale/compile -j$(nproc) V=s
# 或指定构建变体（standard / tiny / full，默认 standard）：
make package/tailscale/compile TS_VARIANT=tiny -j$(nproc) V=s
```

`build_feed.sh` 也支持 `--variant standard|tiny|full` 参数。

如果你使用的是非 amd64 主机，也可以显式指定 `GO_ARCH`：

```bash
GO_ARCH=arm64 bash build_scripts/prepare_go_for_openwrt.sh /path/to/openwrt/buildroot 1.26.6
```

---

## 1. 编译裁剪参数（通过 `TS_VARIANT` 与 `cmd/featuretags` 动态解析）

## 1. Build Tags (Dynamic `TS_VARIANT` & `cmd/featuretags`)

```makefile
TS_VARIANT ?= standard
GO_PKG_TAGS:=
```

默认留空 `GO_PKG_TAGS`，在 `Build/Compile` 阶段通过 `compile.sh` 调用 `resolve-featuretags.sh` 与上游 `cmd/featuretags` 动态解析裁剪标签（`featuretags.known` 锁定并校验上游特性集合）：
By default, `GO_PKG_TAGS` is empty and resolved dynamically at build time from upstream `cmd/featuretags` via `compile.sh` + `resolve-featuretags.sh` (guarded by `featuretags.known`):

* `TS_VARIANT=standard` / `full`：保留 OpenWrt 完整功能（含 `taildrop`、`ssh`、`serve`、`relayserver`、`iptables`），移除桌面/公有云/K8s/`webclient`/`drive`/`logtail` 等非 OpenWrt 模块
* `TS_VARIANT=tiny`：精简核心路由，以 `--min --add=...` 仅保留基础连通、NAT 穿透、子网路由、Exit Node、MagicDNS 与防火墙支持
* 若在 `make` 命令行显式传入 `GO_PKG_TAGS=...`，将覆盖动态解析，按自定义标签编译
  Passing `GO_PKG_TAGS=...` on the `make` command line overrides dynamic resolution.

---

## 2. 禁用 UPX 的架构与变体判断

## 2. Disable UPX on Unsupported Architectures or `full` Variant

```makefile
ifeq ($(TS_VARIANT),full)
  DISABLE_UPX:=1
endif

ifneq ($(filter mips64% riscv64% loongarch64%,$(ARCH)),)
  DISABLE_UPX:=1
endif
```

该逻辑用于在 `TS_VARIANT=full` 或以下架构上禁用 UPX：
This disables UPX compression for `TS_VARIANT=full` or on the following architectures:

* mips64
* riscv64
* loongarch64

原因：这些架构上 UPX 兼容性较差，可能导致程序异常。
Reason: UPX may be unstable or unsupported on these architectures.

---

## 3. UPX 压缩逻辑

## 3. UPX Compression Logic

```makefile
	if [ "$(DISABLE_UPX)" != "1" ]; then \
		if [ -f "$(TOPDIR)/upx/upx" ]; then \
			if ! $(TOPDIR)/upx/upx -t $(GO_PKG_BUILD_BIN_DIR)/tailscaled >/dev/null 2>&1; then \
				echo "==> UPX enabling on ARCH $(ARCH) (variant=$(TS_VARIANT))"; \
				$(TOPDIR)/upx/upx --best --lzma $(GO_PKG_BUILD_BIN_DIR)/tailscaled; \
			else \
				echo "==> UPX already compressed on ARCH $(ARCH) (variant=$(TS_VARIANT))"; \
			fi; \
		else \
			echo "==> UPX not found, skipping compression on ARCH $(ARCH) (variant=$(TS_VARIANT))"; \
		fi; \
	else \
		echo "==> UPX disabled on ARCH $(ARCH) (variant=$(TS_VARIANT))"; \
	fi
```

该代码用于对 `tailscaled` 二进制进行压缩：
This section compresses the `tailscaled` binary using UPX:

* 自动检测 `$(TOPDIR)/upx/upx` 是否存在，不存在时自动跳过而不报错
  Automatically skips without failing if `$(TOPDIR)/upx/upx` is not present
* 自动检测是否已压缩，未压缩则执行 `--best --lzma` 压缩
  Detects whether already compressed and applies `--best --lzma` if not

说明：
Note:

* 若不需要压缩，可移除此段代码
  This block can be removed if compression is not needed

---

## 4. 额外导出二进制文件（可选）

## 4. Extra Binary Export (Optional)

```makefile
mkdir -p $(TOPDIR)/bin/packages/$(ARCH_PACKAGES)/base
$(CP) $(GO_PKG_BUILD_BIN_DIR)/tailscaled $(TOPDIR)/bin/packages/$(ARCH_PACKAGES)/base/tailscaled
```

该代码会在编译完成后额外复制一份 `tailscaled`：
This copies the `tailscaled` binary after build:

* 输出路径：`bin/packages/.../base/`
* Output path: `bin/packages/.../base/`

用途：
Purpose:

* 方便直接获取二进制文件
  Easy access to raw binary
* 用于调试或手动分发
  Useful for debugging or manual distribution

说明：
Note:

* 如果只需要 `.ipk` 或 `.apk` 包，可以删除这两行
  Can be safely removed if only `.ipk` or `.apk` packages are needed

---

## 总结建议

## Recommendations

* 需要平衡体积与完整功能 → `TS_VARIANT=standard`（默认）
  Balanced size and full features → `TS_VARIANT=standard` (default)

* 需要更低内存与最小体积 → `TS_VARIANT=tiny`
  Lowest RAM and smallest size → `TS_VARIANT=tiny`

* 闪存充裕且不要 UPX 解压开销 → `TS_VARIANT=full`
  Ample flash without UPX overhead → `TS_VARIANT=full`

* 需要自定义裁剪标签 → 传入 `GO_PKG_TAGS=...` 覆盖动态解析
  Custom tag set → pass `GO_PKG_TAGS=...` to override dynamic resolution

* 仅用于标准打包 → 删除额外二进制导出
  Standard packaging only → remove extra binary export

---

如有问题欢迎反馈。
Feedback is welcome if you encounter any issues.
