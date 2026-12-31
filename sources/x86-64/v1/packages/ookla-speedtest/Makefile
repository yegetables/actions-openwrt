#
# OpenWrt 本地包：Ookla SpeedTest-CLI（预编译静态 x86_64 二进制）
# 来源 https://install.speedtest.net/app/cli/ （官方 CLI 分发页，EULA 见 https://www.speedtest.net/about/eula）
#
include $(TOPDIR)/rules.mk

PKG_NAME:=ookla-speedtest
PKG_VERSION:=1.3.0
PKG_RELEASE:=1

PKG_SOURCE:=ookla-speedtest-$(PKG_VERSION)-linux-x86_64.tgz
PKG_SOURCE_URL:=https://install.speedtest.net/app/cli
PKG_HASH:=e0ab79b62393c1d8950ac35cbf49385544b7bc515b6d2c354475dbccca055a7d

PKG_LICENSE:=Ookla-EULA
PKG_LICENSE_FILES:=speedtest.md

include $(INCLUDE_DIR)/package.mk

define Package/ookla-speedtest
	SECTION:=net
	CATEGORY:=Network
	DEPENDS:=@TARGET_x86_64
	TITLE:=Ookla SpeedTest CLI
	URL:=https://www.speedtest.net/apps/cli
endef

define Package/ookla-speedtest/description
	Ookla SpeedTest-CLI (prebuilt static x86_64 binary), installed to
	/usr/libexec/netspeedtest/speedtest for luci-app-netspeedtest.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(TAR) -xzf $(DL_DIR)/$(PKG_SOURCE) -C $(PKG_BUILD_DIR)
endef

define Build/Compile
endef

define Package/ookla-speedtest/install
	$(INSTALL_DIR) $(1)/usr/libexec/netspeedtest
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/speedtest $(1)/usr/libexec/netspeedtest/speedtest
endef

$(eval $(call BuildPackage,ookla-speedtest))
