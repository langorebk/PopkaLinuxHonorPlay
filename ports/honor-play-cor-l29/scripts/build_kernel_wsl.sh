#!/usr/bin/env bash
# Reproducible Halium-9 (API 28) Kirin 970 kernel 4.9.148 builder for Honor Play COR-L29.
# Winning recipe discovered on live COR-L29:
#   - Base config MUST be live backups/stock-4.9.148.config (NOT merge_kirin970_defconfig),
#     so CONFIG_HWAA=y (f2fs /data crypto), HISI_HHEE=y, HKIP_ATKINFO=y, HISI_SUBPMU=y,
#     HISI_DIEID=y, and LOCALVERSION="" are preserved!
#   - Disable CONFIG_DEVTMPFS_MOUNT (Android init mounts /dev itself; Halium initrd mounts it explicitly).
#   - Disable Huawei duplicate/plugin flags: HW_CGROUP_PIDS, HW_QTAGUID_PID, HUAWEI_CFI, GCC_PLUGINS, MODULE_SIG*.
#   - Add fs/ksu_noop.c stub for COR_EMUI9.1_RKSU manual hooks without KernelSU.
#   - Pass HOSTCFLAGS="-fcommon" for GCC 11 host dtc build.
#   - Patch mkbootimg header raddr=0x07c00000 and saddr=0x00f00000 to match stock kernel.img byte-for-byte.
set -euo pipefail

PORT_WIN="/mnt/d/BRED/honor-play-port"
WORK="${WORK:-$HOME/cor-port}"
KERNEL_REPO="https://github.com/xixiaobei-bei/KernelSU_on_Huawei.git"
KERNEL_BRANCH="COR_EMUI9.1_RKSU"
GCC49_REPO="https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9.git"
MKBOOTIMG_REPO="https://android.googlesource.com/platform/system/tools/mkbootimg"
OUT_IMG="${OUT_IMG:-$PORT_WIN/out/kernel-stockbase-halium9-cor-l29.img}"
MEMTEST="${MEMTEST:-2}"

mkdir -p "$WORK" "$PORT_WIN/out"
cd "$WORK"

if ! command -v python >/dev/null 2>&1 && command -v python2 >/dev/null 2>&1; then
  ln -sf "$(command -v python2)" /usr/bin/python
fi

[ -d "$WORK/gcc49/.git" ] || git clone --depth=1 "$GCC49_REPO" "$WORK/gcc49"
[ -d "$WORK/kernel/.git" ] || git clone --depth=1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$WORK/kernel"
[ -d "$WORK/mkbootimg/.git" ] || git clone --depth=1 "$MKBOOTIMG_REPO" "$WORK/mkbootimg"

cd "$WORK/kernel"
sed -i "/kernelsu/Id" drivers/Kconfig drivers/Makefile || true
if [ ! -f fs/ksu_noop.c ]; then
  cat > fs/ksu_noop.c <<'EOF'
#include <linux/types.h>
#include <linux/cache.h>
struct file;
struct filename;
bool ksu_vfs_read_hook __read_mostly = false;
bool ksu_execveat_hook __read_mostly = false;
int ksu_handle_faccessat(int *dfd, const char __user **filename_user, int *mode, int *flags) { return 0; }
int ksu_handle_vfs_read(struct file **file_ptr, char __user **buf_ptr, size_t *count_ptr, loff_t **pos) { return 0; }
int ksu_handle_execveat(int *fd, struct filename **filename_ptr, void *argv, void *envp, int *flags) { return 0; }
int ksu_handle_execveat_sucompat(int *fd, struct filename **filename_ptr, void *argv, void *envp, int *flags) { return 0; }
int ksu_handle_stat(int *dfd, const char __user **filename_user, int *flags) { return 0; }
int ksu_handle_input_handle_event(unsigned int *type, unsigned int *code, int *value) { return 0; }
int ksu_handle_sys_reboot(int magic1, int magic2, unsigned int cmd, void __user **arg) { return 0; }
EOF
  grep -q "ksu_noop.o" fs/Makefile || echo "obj-y += ksu_noop.o" >> fs/Makefile
fi

mkdir -p out
cp "$PORT_WIN/backups/stock-4.9.148.config" out/.config
./scripts/kconfig/merge_config.sh -m -O out out/.config "$PORT_WIN/scripts/halium9.fragment"

for flag in CONFIG_DEVTMPFS_MOUNT CONFIG_HW_CGROUP_PIDS CONFIG_MODULE_SIG_FORCE CONFIG_MODULE_SIG_ALL CONFIG_MODULE_SIG CONFIG_GCC_PLUGINS CONFIG_GCC_PLUGIN_RANDSTRUCT CONFIG_GCC_PLUGIN_STRUCTLEAK CONFIG_HUAWEI_CFI; do
  sed -i "s/^${flag}=y/# ${flag} is not set/" out/.config
done
sed -i 's/^CONFIG_SYSTEM_TRUSTED_KEYS=.*/CONFIG_SYSTEM_TRUSTED_KEYS=""/' out/.config

export ARCH=arm64
export CROSS_COMPILE="$WORK/gcc49/bin/aarch64-linux-android-"
export CROSS_COMPILE_ARM32=arm-linux-gnueabi-
export PATH="$WORK/gcc49/bin:$PATH"

make O=out HOSTCFLAGS="-fcommon" olddefconfig
if ! grep -q "^CONFIG_NETFILTER_XT_MATCH_QTAGUID=y" out/.config; then
  sed -i 's/^CONFIG_HW_QTAGUID_PID=y/# CONFIG_HW_QTAGUID_PID is not set/' out/.config
  make O=out HOSTCFLAGS="-fcommon" olddefconfig
fi

make O=out HOSTCFLAGS="-fcommon" -j"$(nproc)" Image.gz

EXTRA_MEMTEST=""
[ "$MEMTEST" != "0" ] && EXTRA_MEMTEST=" memtest=$MEMTEST"
CMDLINE="loglevel=4 initcall_debug=n page_tracker=on unmovable_isolate1=2:192M,3:224M,4:256M printktimer=0xfff0a000,0x534,0x538 androidboot.selinux=permissive buildvariant=user${EXTRA_MEMTEST}"

python3 "$WORK/mkbootimg/mkbootimg.py" \
  --kernel out/arch/arm64/boot/Image.gz \
  --base 0x0 \
  --pagesize 2048 \
  --kernel_offset 0x00080000 \
  --ramdisk_offset 0x07c00000 \
  --second_offset 0x00f00000 \
  --tags_offset 0x07a00000 \
  --header_version 1 \
  --os_version 9 \
  --os_patch_level 2020-08 \
  --cmdline "$CMDLINE" \
  --output "$OUT_IMG"

python3 -c "
import struct
p = '$OUT_IMG'
b = bytearray(open(p, 'rb').read())
struct.pack_into('<I', b, 20, 0x07c00000)
struct.pack_into('<I', b, 28, 0x00f00000)
open(p, 'wb').write(b)
"
sha256sum "$OUT_IMG"
ls -lh "$OUT_IMG"
