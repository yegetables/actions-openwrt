# 踩坑记录：OpenWrt 本地构建

> 记的是本项目本地（Arch / omarchy 主机）编 OpenWrt 时踩过的坑：现象、根因、怎么修，
> 以及为什么 Actions（ubuntu-24.04）上同样的代码反而没事。结论都经过实测。
> 后面再遇到类似问题，先按这里的「通用套路」对一遍。

## 一、bind-libs 报 missing dependencies: libssl.so.4 / libcrypto.so.4

### 现象

本地 `make -j4 V=s` 跑到 `bind` 包时挂掉（`make -j1 V=s` 同样，不是并发问题）：

```
Package bind-libs is missing dependencies for the following libraries:
libcrypto.so.4
libssl.so.4
make[3]: *** [.../bin/packages/x86_64/packages/bind-libs-9.20.31-r1.apk] Error 1
make[2]: *** [package/Makefile:190: package/feeds/packages/net/bind/compile] Error 1
```

**同一个 config、同一份 feeds，GitHub Actions（ubuntu-24.04）却能过。**

### 根因

1. `bind` 编译产出的 `libdns-9.20.31.so` / `libns-9.20.31.so` / `libisccfg-9.20.31.so`
   的 `DT_NEEDED` 写成了 **`libssl.so.4` / `libcrypto.so.4`**，
   而 target 的 openssl 是 3.5.10，只提供 `.so.3`。

   ```bash
   readelf -d .../bind-libs/usr/lib/libdns-9.20.31.so | grep NEEDED
   #  Shared library: [libssl.so.4]
   #  Shared library: [libcrypto.so.4]
   ```

2. 这些 `.so.4` 是从**宿主机的** `/usr/lib/libssl.so` 链进来的。
   bind 是 autotools + libtool 构建，libtool 在 install 时会做一次 relink，
   命令里带着 **`-L/usr/lib`**（libtool 的 `libdir='/usr/lib'` 被拼进 relink 命令），
   并且这个 `-L/usr/lib` 排在 target 的 `-L.../staging_dir/target-x86_64_musl/usr/lib` **前面**。
   `ld` 按 `-L` 顺序找到的第一个 `libssl.so` 是主机的（Arch 上 `/usr/lib/libssl.so -> libssl.so.4`，
   openssl 4.1.1），于是把 `.so.4` 写进了 NEEDED。

   实测复现（用工具链的 gcc）：

   ```
   -L/usr/lib -L<target lib> -lssl  →  libssl.so.4   ← 踩坑
   -L<target lib> -L/usr/lib -lssl  →  libssl.so.3   ← 正常
   ```

3. **为什么 OpenWrt 的自我保护没生效**：
   OpenWrt 的 `tools/libtool` 自带补丁
   `120-strip-unsafe-dirs-for-relinking.patch`
   （"strip unsave directories from relink command, nuke every -L that looks like /usr/lib or /lib"），
   会在 relink 前把 `-L/usr/lib` 删掉。
   但 **bind 源码包自带一份老的 `ltmain.sh`（libtool 2.5.4 Debian）**，
   make 直接用它 → 没走 OpenWrt 的 host libtool → 补丁没起作用 → `-L/usr/lib` 留了下来。

4. **为什么 Actions 上能过**：
   ubuntu-24.04 是 Debian multiarch，`libssl-dev` 的 `.so` 在
   `/usr/lib/x86_64-linux-gnu/libssl.so`，**`/usr/lib/libssl.so` 根本不存在**，
   所以 `-L/usr/lib` 什么也没搜到，链接器退回 target 的 `.so.3`，正常。

   → 这是「**同代码不同宿主的文件系统布局**」导致的本地-only 失败，不是代码 bug。
   Arch 上 `/usr/lib` 放的是 openssl 4.x 的 `.so.4`，恰好被 hit 到。

### 修法（已采用，方案 B）

上游修复是 openwrt/packages **PR #31278**（2026-11-21 merge 到 master）——
只加一行 `PKG_FIXUP:=libtool`：让它 autoreconf、用 OpenWrt 的 host libtool
（带 120 补丁）重新生成 ltmain.sh。
**但 `openwrt-25.12` 分支还没这行**，我们的 feeds 又 pin 在 25.12.7 的 commit 上。

→ 在 `sources/x86-64/diy-part2-base.sh` 里做了幂等 sed（feeds update 之后跑）：

```bash
BIND_MK=feeds/packages/net/bind/Makefile
if [ -f "$BIND_MK" ] && ! grep -q '^PKG_FIXUP:=libtool' "$BIND_MK"; then
	sed -i '/^PKG_BUILD_PARALLEL:=1$/a PKG_FIXUP:=libtool' "$BIND_MK"
fi
```

本地重编时记得先把上次生成的该死产物清掉（否则会复用已坏掉的 `.so` 和 libtool）：
`build_dir/target-x86_64_musl/bind-9.20.31`；以及 `staging_dir` 里可能已装上旧的 bind 库。

### 另一条路：容器里编（方案 A，未采用）

把 openwrt 源码目录挂进 `docker run --rm -v ... -w /src ubuntu:24.04` 里编
（本机已有 ubuntu:24.04 镜像，docker/podman 都可用）。
宿主环境跟 Actions 完全一致（multiarch 布局），**所有「链到宿主库」类问题一次性消失**，
对任何架构（含 ARM Cortex-A53 / mediatek filogic）都通用。
代价：容器里要天生装一遍编译依赖（immortalwrt 的 init_build_environment.sh 或自己 apt）。

### 通用套路（以后遇到类似的）

- 症状是 `Package X is missing dependencies for the following libraries: libfoo.so.N`
  而 `N` 不该出现在 target → 先 `readelf -d` 看是哪个 `.so` 的 NEEDED，
  再 `grep -r <so名>` 找是哪个 `-l`/`-L` 参数来的。
- 看构建日志里该包的**链接命令**（`build.out.log` 里搜包名/`.so`），检查有没有
  `-L/usr/lib`、`-L/lib`、`/usr/local/lib` 这类宿主路径。
- `libtool` 类包（autotools）容易有 relink 问题 → 看它源码里是不是自带 `ltmain.sh`；
  是的话加 `PKG_FIXUP:=libtool` 让 OpenWrt 的 libtool 接手。
- AUR 的 `openwrt-devel` 只是拉依赖的 metapackage，`openwrt-toolchain-*` 是给「用 SDK 编包」的外部工具链，
  **都不是** buildroot 全量编译的解法。

---

## 二、顺带踩过的其它坑（简记）

### 2.1 环境变量名撞 GNU make 内置变量 → `scripts/config` 编译失败

`TARGET_ARCH=x86_64` 作为 env 导出后，make 的内置 `COMPILE.c` 规则把 `$(TARGET_ARCH)` 拼进命令：
`cc -O2 x86_64 -c -o conf.o conf.c` → `cc: error: x86_64: linker input file not found`。
**修**：env 不要叫 `TARGET_ARCH`（改名/删掉；现在 workflow 里已无此变量）。

### 2.2 环境变量名撞 OpenWrt 自己的 `PROFILE?=`

`include/target.mk:143` 有 `PROFILE?=$(CONFIG_TARGET_PROFILE)`；
env 里 `PROFILE=<profile名>` 会覆盖它（`?=` 认为环境变量已定义）→
产物名变成 `openwrt-x86-64-<profile名>.manifest` / `-rootfs.tar.gz`（当时 profile 叫 kmod-compat，现在的 v1 也一样会中招）。
**修**：workflow 里改用 `BUILD_PROFILE`。

**教训**：往 workflow/env 写变量名之前，先把名字跟
`make -p -f /dev/null` 的内置变量、`grep -r '\bNAME\b' include/` 对一遍。

### 2.3 omarchy 的 `systemd-oomd` 会在内存压力大时杀整个 app.slice

编译 LLVM 时内存 PSI 压力到 60%（10s）→ systemd-oomd 把 `app.slice/alma-server.service`
整个 cgroup（含从该会话起的构建进程）SIGKILL。
omarchy 的 `low-memory.sh` 已经给了 zram（zstd，整 RAM）+ swappiness=100，
**不要**按“加 swap 就安全”想——oomd 看的是 PSI 压力，不看 free swap。
**修**：构建放到 `systemd-run --user --unit=owrt-build --slice=background.slice ...`
（background.slice 的 `ManagedOOMMemoryPressure=auto`，不是 kill 候选），
并降并发（`JOBS=4`）；另可 `omarchy system tiny`（无头/低内存档，仅新版本有）。

### 2.4 `smartdns-ui` 会拖进整条 rust 链

`feeds/packages/net/smartdns/Makefile` 里 `PKG_BUILD_DEPENDS:=PACKAGE_smartdns-ui:rust/host`
→ 从源码编 LLVM + rustc（4000+ 步，本地数小时 / Actions 也 2 小时+）。
只想要普通 smartdns 就别选 `smartdns-ui`（`smartdns` + `luci-app-smartdns` 本身不依赖 rust）。

### 2.5 本机 omarchy 版本没有 `omarchy system tiny`

`omarchy version` 4.6.3-1（`/usr/share/omarchy/version` 4.0.0.alpha）没有上游 quattro 分支的
tiny / cloud-headless 功能；`omarchy system` 只有 logout/reboot/firmware/shutdown。
无头 server 版（Omarchy Server）还只是 plan。
