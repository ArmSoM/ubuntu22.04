#!/bin/bash -e

(
set -e -o pipefail
TARGET_ROOTFS_DIR=./binary

if [[ -n $RK_ROOTFS_IMAGE ]]; then
	ROOTFSIMAGE=$RK_ROOTFS_IMAGE
else
	ROOTFSIMAGE=ubuntu-$SOC-$TARGET-rootfs.img
fi

./ch-mount.sh --check "$TARGET_ROOTFS_DIR"
echo Making rootfs!

sudo bash ../device/rockchip/common/data/armsom-audio/install.sh "$TARGET_ROOTFS_DIR" overlay/usr/share/alsa/ucm2/ucm.conf

# for script in ./post-build.sh ../device/rockchip/common/post-build.sh; do
# 	[ -x $script ] || continue
# 	sudo $script "$(realpath "$TARGET_ROOTFS_DIR")"
# done

sudo ./add-build-info.sh "$TARGET_ROOTFS_DIR"

# Apparent size, file block alignment, journal, and 10% free space.
usage=$(sudo du -x --apparent-size -sm -- "$TARGET_ROOTFS_DIR")
count=$(sudo find "$TARGET_ROOTFS_DIR" -xdev -printf . | wc -c)
IMAGE_SIZE_MB=$(( (${usage%%[[:space:]]*} + count * 4 / 1024 + 64) * 110 / 100 ))

./ch-mount.sh --check "$TARGET_ROOTFS_DIR"
temp_image=$(mktemp -- "$ROOTFSIMAGE.tmp.XXXXXXXX")
trap 'rm -f -- "$temp_image"' EXIT
sudo mkfs.ext4 -F -d "$TARGET_ROOTFS_DIR" "$temp_image" "$IMAGE_SIZE_MB"M
chmod 0644 -- "$temp_image"
mv -fT -- "$temp_image" "$ROOTFSIMAGE"

echo "Rootfs Image: $ROOTFSIMAGE"
)
