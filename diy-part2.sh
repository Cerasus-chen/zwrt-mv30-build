#!/bin/bash
#
# ZWRT F7615MV30 云编译 - DIY part 2（feeds install 之后、make defconfig 之前执行，cwd = openwrt/）
# 用途：
#   1) 从 PON 机型默认包列表里彻底摘掉 design 主题；
#   2) 注入 uci-defaults 脚本，把 Footstrap 设为开箱默认主题。
#

# ---- 1. 取消编入 design 主题（双保险） ----
# 上游把 luci-theme-design 写死在 ZTE_ONU_COMMON_PACKAGES 中，
# 机型 profile 会 select DEFAULT_luci-theme-design；.config 里写
# "# CONFIG_PACKAGE_luci-theme-design is not set" 可覆盖 kconfig 的 default y，
# 这里再从源头删掉，避免 defconfig 后又被强拉回来。
sed -i 's/ luci-theme-design//' target/linux/zte/image/pon-onus.mk
# 若以后上游把 design 挪到 routers.mk / 其他 mk，可按需补一行：
# sed -i 's/ luci-theme-design//' target/linux/zte/image/routers.mk

# ---- 2. 设置默认主题为 Footstrap ----
# 关键点：.config 只决定"编入哪些包"，管不到 UCI 默认值。
#   - luci-theme-bootstrap 的 30_luci-theme-bootstrap 会抢先设置
#     luci.main.mediaurlbase=/luci-static/bootstrap；
#   - luci-theme-footstrap 的 30_luci-theme-footstrap 用 set_opt（不覆盖已有值），
#     所以固件刷完默认还是 bootstrap。
# 解决：注入高前缀 99- 的 uci-defaults，最后执行并显式覆盖；
# buildroot 会自动把 $(TOPDIR)/files/ 下内容叠加进 rootfs。
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'EOF'
#!/bin/sh
uci -q set luci.themes.Footstrap=/luci-static/footstrap
uci -q set luci.main.mediaurlbase=/luci-static/footstrap
uci -q commit luci
exit 0
EOF
# uci-defaults 脚本不应带可执行位
chmod 644 files/etc/uci-defaults/99-default-theme

# ---- 3. 防御：确保 RUBY_ENABLE_YJIT 关闭，不触发 rust/host ----
# 上游 packages feed 的 ruby 在 aarch64 默认开 YJIT → PKG_BUILD_DEPENDS 拉 rust/host。
# 若 .config 忘了写 "# CONFIG_RUBY_ENABLE_YJIT is not set"，这里补一行挡住 make defconfig。
if ! grep -q 'CONFIG_RUBY_ENABLE_YJIT' .config; then
    echo '# CONFIG_RUBY_ENABLE_YJIT is not set' >>.config
    echo '[FIX] 已补写 CONFIG_RUBY_ENABLE_YJIT 关闭'
fi

# ---- 4. 兜底核对（构建日志里可查） ----
grep -n 'luci-theme-design' target/linux/zte/image/pon-onus.mk || echo '[OK] design 已从机型默认包移除'
grep -n 'RUBY_ENABLE_YJIT' .config || true
cat files/etc/uci-defaults/99-default-theme
