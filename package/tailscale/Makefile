#
# Copyright (C) 2021 CZ.NIC, z. s. p. o. (https://www.nic.cz/)
# Copyright (C) 2025 GuNan <gunanovo@gmail.com>
#
# This is free software, licensed under the BSD 3-Clause License.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=tailscale
PKG_VERSION:=1.106.7
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/tailscale/tailscale/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=2d94275c1370e6cf1e759fb292ba2b9907cf96de53094b9af19b12ae52abc38e

PKG_MAINTAINER:=GuNan <gunanovo@gmail.com>
PKG_LICENSE:=BSD-3-Clause
PKG_LICENSE_FILES:=LICENSE
PKG_CPE_ID:=cpe:/a:tailscale:tailscale

PKG_BUILD_DIR:=$(BUILD_DIR)/tailscale-$(PKG_VERSION)
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

TS_VARIANT ?= standard
ifneq ($(words $(TS_VARIANT)),1)
  $(error Unsupported TS_VARIANT '$(TS_VARIANT)'. Expected one of: standard, tiny, full)
endif
ifeq ($(filter $(TS_VARIANT),standard tiny full),)
  $(error Unsupported TS_VARIANT '$(TS_VARIANT)'. Expected one of: standard, tiny, full)
endif

ifeq ($(TS_VARIANT),standard)
  TS_STAMP_SUFFIX:=(OpenWrt-UPX)
  TS_PKG_TITLE:=Zero config VPN (UPX Compressed)
  TS_PKG_DESC_LINE:=A smaller version of Tailscale. Built for OpenWrt.
else ifeq ($(TS_VARIANT),tiny)
  TS_STAMP_SUFFIX:=(OpenWrt-Tiny)
  TS_PKG_TITLE:=Zero config VPN (Tiny, Low Memory)
  TS_PKG_DESC_LINE:=An ultra-minimal Tailscale build for low-memory OpenWrt devices.
else ifeq ($(TS_VARIANT),full)
  TS_STAMP_SUFFIX:=(OpenWrt-Full)
  TS_PKG_TITLE:=Zero config VPN (Full, No UPX)
  TS_PKG_DESC_LINE:=An uncompressed OpenWrt Tailscale build for devices with ample flash storage.
  DISABLE_UPX:=1
endif

GO_PKG:=tailscale.com/cmd/tailscaled
GO_PKG_LDFLAGS:=-s -w -X 'tailscale.com/version.longStamp=$(PKG_VERSION)-$(PKG_RELEASE) $(TS_STAMP_SUFFIX)'
GO_PKG_LDFLAGS_X:=tailscale.com/version.shortStamp=$(PKG_VERSION)
# By default, GO_PKG_TAGS is left empty and resolved dynamically from upstream
# cmd/featuretags in Build/Compile via resolve-featuretags.sh. Passing
# GO_PKG_TAGS manually on the make command line overrides dynamic resolution.
GO_PKG_TAGS:=

ifneq ($(filter mips64% riscv64% loongarch64%,$(ARCH)),)
  DISABLE_UPX:=1
endif

include $(INCLUDE_DIR)/package.mk
include $(TOPDIR)/feeds/packages/lang/golang/golang-package.mk

ifeq ($(strip $(GO_PKG_TAGS)),)
define Build/Compile
	$(GO_GENERAL_BUILD_CONFIG_VARS) \
	$(GO_PKG_BUILD_CONFIG_VARS) \
	$(GO_PKG_VARS) \
	$(SHELL) "$(CURDIR)/compile.sh" \
		"$(PKG_BUILD_DIR)" "$(TS_VARIANT)" \
		"$(GO_INCLUDE_DIR)/golang-build.sh" \
		$(GO_PKG_INSTALL_ARGS)
endef
endif

define Package/tailscale
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=$(TS_PKG_TITLE)
  URL:=https://github.com/GuNanOvO/openwrt-tailscale
  DEPENDS:=$(GO_ARCH_DEPENDS) +ca-bundle +kmod-tun
  PROVIDES:=tailscale tailscaled
endef

define Package/tailscale/description
  $(TS_PKG_DESC_LINE)
  It creates a secure network between your servers, computers,
  and cloud instances. Even when separated by firewalls or subnets.
endef

define Package/tailscale/conffiles
/etc/config/tailscale
/etc/tailscale/
endef

define Package/tailscale/install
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

	$(INSTALL_DIR) $(1)/usr/sbin $(1)/etc/init.d $(1)/etc/config
	$(INSTALL_BIN) $(GO_PKG_BUILD_BIN_DIR)/tailscaled $(1)/usr/sbin

	# [Maintainer Note] Save a copy of the binary for the repository.
    # Feel free to remove the next two lines for local builds.
	# 可选：以下两行仅用于为本项目仓库保留一份二进制副本，自行使用时可删除
	mkdir -p $(TOPDIR)/bin/packages/$(ARCH_PACKAGES)/base
	$(CP) $(GO_PKG_BUILD_BIN_DIR)/tailscaled $(TOPDIR)/bin/packages/$(ARCH_PACKAGES)/base/tailscaled

	$(LN) tailscaled $(1)/usr/sbin/tailscale
	$(INSTALL_BIN) ./files/tailscale.init $(1)/etc/init.d/tailscale
	$(INSTALL_DATA) ./files/tailscale.conf $(1)/etc/config/tailscale
endef

$(eval $(call BuildPackage,tailscale))
