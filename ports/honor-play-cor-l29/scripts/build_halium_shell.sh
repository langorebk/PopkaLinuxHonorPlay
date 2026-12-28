#!/usr/bin/env bash
# Configure & build PopkaLinux shell (NAOMI_MAINLINE=ON + NAOMI_HYBRIS=ON) for Honor Play COR-L29
# Intended to run inside arm64 Droidian chroot/device once Halium-9 boots (matching exact Qt6 patch version).
set -euo pipefail

SRC="${SRC:-$HOME/PopkaLinuxNothingPhone/shell}"
BLD="${BLD:-$HOME/naomi-cor-build}"

cmake -S "$SRC" -B "$BLD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DNAOMI_MAINLINE=ON \
  -DNAOMI_HYBRIS=ON \
  -DNAOMI_CAMERA=OFF \
  -DNAOMI_VIDEO=OFF \
  -DCMAKE_CXX_FLAGS="-DNAOMI_DEVICE_COR_L29" \
  -DCMAKE_C_FLAGS="-DNAOMI_DEVICE_COR_L29"

cmake --build "$BLD" -j"$(nproc)"

echo "=== Runtime env for Honor Play COR-L29 ==="
cat <<'EOF'
export QT_QPA_PLATFORM=eglfs
export QT_QPA_EGLFS_INTEGRATION=eglfs_naomi
export QT_PLUGIN_PATH=$BLD/plugins
unset QT_SCALE_FACTOR
export NAOMI_DENSITY=2.75
export NAOMI_REFRESH=60
export EGL_PLATFORM=hwcomposer
EOF
