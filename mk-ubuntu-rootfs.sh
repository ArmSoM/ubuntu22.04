#!/bin/bash
set -e -o pipefail
cd -- "$(dirname -- "$0")"
source ../device/rockchip/common/data/armsom-rootfs/host.sh

# Directory contains the target rootfs
TARGET_ROOTFS_DIR="binary"

if [[ -z $SOC ]]; then
    echo "---------------------------------------------------------"
    echo "please enter soc number:"
    echo "请输入要构建CPU的序号:"
    echo "[0] Exit Menu"
    echo "[1] rk3128"
    echo "[2] rk3528"
    echo "[3] rk3562"
    echo "[4] rk3566/rk3568"
    echo "[5] rk3576"
    echo "[6] rk3588/rk3588s"
    echo "---------------------------------------------------------"
    read -r input

    case $input in
        0)  exit ;;
        1)  SOC=rk3128 ;;
        2)  SOC=rk3528 ;;
        3)  SOC=rk3562 ;;
        4)  SOC=rk356x ;;
        5)  SOC=rk3576 ;;
        6)  SOC=rk3588 ;;
        *)  echo 'input soc number error, exit !'
            exit 1;;
    esac
    echo -e "\033[47;36m set SOC=$SOC...... \033[0m"
fi

if [[ -z $TARGET ]]; then
    echo "---------------------------------------------------------"
    echo "please enter TARGET version number:"
    echo "请输入要构建的根文件系统版本:"
    echo "[0] Exit Menu"
    echo "[1] gnome"
    echo "[2] xfce"
    echo "[3] server"
    echo "[4] gnome-full"
    echo "[5] xfce-full"
    echo "---------------------------------------------------------"
    read -r input

    case $input in
        0)  exit ;;
        1) TARGET=gnome ;;
        2) TARGET=xfce ;;
        3) TARGET=server ;;
        4) TARGET=gnome-full ;;
        5) TARGET=xfce-full ;;
        *)  echo -e "\033[47;36m input TARGET version number error, exit ! \033[0m"
            exit 1;;
    esac
    echo -e "\033[47;36m set TARGET=$TARGET...... \033[0m"
fi

case "${ARCH:-$1}" in
    arm|arm32|armhf)
        ARCH=armhf
        ;;
    *)
        ARCH=arm64
        ;;
esac

echo -e "\033[47;36m Building for $ARCH \033[0m"

VERSION=${VERSION:-release}
echo "Building $TARGET for $SOC ($VERSION)"
case "$TARGET" in
    gnome|xfce|gnome-full|xfce-full|server) ;;
    *) echo "Unsupported Ubuntu target: $TARGET" >&2; exit 1 ;;
esac
rootfs_select_packages ubuntu
rootfs_extract ubuntu-base-"$TARGET"-"$ARCH"-*.tar.gz
rootfs_stage_packages

# overlay folder
sudo cp -rpf overlay/* "$TARGET_ROOTFS_DIR/"
if [[ "$TARGET" == "gnome" || "$TARGET" == "gnome-full" ]]; then
    sudo install -D -m 0644 ../device/rockchip/common/data/armsom-gnome/90_armsom-power.gschema.override \
        "$TARGET_ROOTFS_DIR/usr/share/glib-2.0/schemas/90_armsom-power.gschema.override"
fi
if [ "$SOC/$ARCH/${TARGET%-full}" = rk3528/arm64/xfce ]; then
    sudo cp -R overlay-rk3528-utgard-450-xfce/. "$TARGET_ROOTFS_DIR/"
fi

# overlay-firmware folder
sudo cp -rpf overlay-firmware/* "$TARGET_ROOTFS_DIR/"

# overlay-debug folder
# adb, video, camera  test file
if [ "$VERSION" == "debug" ]; then
    sudo cp -rpf overlay-debug/* "$TARGET_ROOTFS_DIR/"
fi

## hack the serial
sudo cp -f overlay/usr/lib/systemd/system/serial-getty@.service "$TARGET_ROOTFS_DIR/lib/systemd/system/serial-getty@.service"

echo -e "\033[47;36m Change root.....................\033[0m"
if [ "$ARCH" == "armhf" ]; then
    sudo cp /usr/bin/qemu-arm-static "$TARGET_ROOTFS_DIR/usr/bin/"
elif [ "$ARCH" == "arm64"  ]; then
    sudo cp /usr/bin/qemu-aarch64-static "$TARGET_ROOTFS_DIR/usr/bin/"
fi

sudo bash "$ROOTFS_DATA/armsom-init/install.sh" "$TARGET_ROOTFS_DIR" \
    "$SOC" "$ARCH" "$TARGET" "$VERSION"

# This process owns these mounts. Do not unmount a previous build's staging tree.
rootfs_check_staging
trap './ch-mount.sh -u "$TARGET_ROOTFS_DIR" || exit 1' EXIT
./ch-mount.sh -m "$TARGET_ROOTFS_DIR"
rootfs_chroot
trap - EXIT
./ch-mount.sh -u "$TARGET_ROOTFS_DIR"

TARGET="$TARGET" SOC="$SOC" ./mk-image.sh
