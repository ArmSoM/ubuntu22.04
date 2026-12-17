#!/bin/bash -e

# Directory contains the target rootfs
TARGET_ROOTFS_DIR="binary"

if [ ! $SOC ]; then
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
    read input

    case $input in
        0)  exit ;;
        1)  SOC=rk3128 ;;
        2)  SOC=rk3528 ;;
        3)  SOC=rk3562 ;;
        4)  SOC=rk356x ;;
        5)  SOC=rk3576 ;;
        6)  SOC=rk3588 ;;
        *)  echo 'input soc number error, exit !'
            exit;;
    esac
    echo -e "\033[47;36m set SOC=$SOC...... \033[0m"
fi

if [ ! $TARGET ]; then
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
    read input

    case $input in
        0)  exit ;;
        1) TARGET=gnome ;;
        2) TARGET=xfce ;;
        3) TARGET=server ;;
        4) TARGET=gnome-full ;;
        5) TARGET=xfce-full ;;
        *)  echo -e "\033[47;36m input TARGET version number error, exit ! \033[0m"
            exit;;
    esac
    echo -e "\033[47;36m set TARGET=$TARGET...... \033[0m"
fi

install_packages() {
    case $SOC in
        rk3399|rk3399pro)
        MALI=midgard-t86x-r18p0
        MALI_PKG=libmali-*$MALI*-x11*
        ISP=rkisp
        ;;
        rk3328|rk3528)
        MALI=utgard-450
        MALI_PKG=libmali-*$MALI*-x11*
        ISP=rkisp
        MIRROR=carp-rk352x
        ;;
        rk3128|rk3036)
        MALI=utgard-400
        MALI_PKG=libmali-*$MALI*-x11*
        ISP=rkisp
        ;;
        rk3562)
        MALI=bifrost-g52-g13p0
        MALI_PKG=libmali-*$MALI*-x11-gbm*
        [[ "$TARGET" =~ ^gnome(-full)?$ ]] && MALI_PKG=libmali-*$MALI*-x11-wayland-gbm*
        ISP=rkaiq_rk3562
        MIRROR=carp-rk356x
        ;;
        rk356x|rk3566|rk3568)
        MALI=bifrost-g52-g13p0
        MALI_PKG=libmali-*$MALI*-x11-wayland-gbm*
        ISP=rkaiq_rk3568
        MIRROR=carp-rk356x
        ;;
        rk3576)
        MALI=bifrost-g52-g13p0
        MALI_PKG=libmali-*$MALI*-x11-wayland-gbm*
        ISP=rkaiq_rk3576
        ;;
        rk3588|rk3588s)
        MALI=valhall-g610-g24p0
        MALI_PKG=libmali-*$MALI*-x11-wayland-gbm*
        ISP=rkaiq_rk3588
        MIRROR=carp-rk3588
        ;;
    esac
}

case "${ARCH:-$1}" in
    arm|arm32|armhf)
        ARCH=armhf
        ;;
    *)
        ARCH=arm64
        ;;
esac

echo -e "\033[47;36m Building for $ARCH \033[0m"

if [ ! $VERSION ]; then
    VERSION="release"
fi

echo -e "\033[47;36m Building for $VERSION \033[0m"

if [ ! -e ubuntu-base-"$TARGET"-$ARCH-*.tar.gz ]; then
    echo "\033[41;36m Run mk-base-ubuntu.sh first \033[0m"
    exit -1
fi

finish() {
    ./ch-mount.sh -u "$TARGET_ROOTFS_DIR" || true
    exit -1
}
trap finish ERR

echo -e "\033[47;36m Extract image \033[0m"
./ch-mount.sh --check "$TARGET_ROOTFS_DIR" || exit 1
sudo rm -rf -- "$TARGET_ROOTFS_DIR"
sudo tar -xpf ubuntu-base-$TARGET-$ARCH-*.tar.gz

# packages folder
sudo mkdir -p $TARGET_ROOTFS_DIR/packages
sudo cp -rpf packages/$ARCH/* $TARGET_ROOTFS_DIR/packages

#GPU/CAMERA packages folder
install_packages
sudo mkdir -p $TARGET_ROOTFS_DIR/packages/install_packages
sudo cp -rpfv packages/$ARCH/libmali/$MALI_PKG.deb $TARGET_ROOTFS_DIR/packages/install_packages
sudo cp -rpfv packages/$ARCH/${ISP:0:5}/camera_engine_$ISP*.deb $TARGET_ROOTFS_DIR/packages/install_packages

#linux kernel deb
kernel_headers=(../linux-headers-*.deb)
if [ -f "${kernel_headers[0]}" ]; then
    [ "${#kernel_headers[@]}" = 1 ] || { echo "Expected exactly one kernel headers DEB" >&2; exit 1; }
    Image_Deb=$(basename "${kernel_headers[0]}")
    [ -f "../${Image_Deb/headers/image}" ] || { echo "Matching kernel image DEB missing" >&2; exit 1; }
    sudo mkdir -p $TARGET_ROOTFS_DIR/var/lib/armsom/kernel-packages
    sudo touch $TARGET_ROOTFS_DIR/boot/build-host
    sudo cp -vrpf ../${Image_Deb} $TARGET_ROOTFS_DIR/var/lib/armsom/kernel-packages
    sudo cp -vrpf ../${Image_Deb/headers/image} $TARGET_ROOTFS_DIR/var/lib/armsom/kernel-packages
fi

# overlay folder
sudo cp -rpf overlay/* $TARGET_ROOTFS_DIR/
if [ "$SOC/$ARCH/${TARGET%-full}" = rk3528/arm64/xfce ]; then
    sudo cp -R overlay-rk3528-utgard-450-xfce/. "$TARGET_ROOTFS_DIR/"
fi

# overlay-firmware folder
sudo cp -rpf overlay-firmware/* $TARGET_ROOTFS_DIR/

# overlay-debug folder
# adb, video, camera  test file
if [ "$VERSION" == "debug" ]; then
    sudo cp -rpf overlay-debug/* $TARGET_ROOTFS_DIR/
fi

## hack the serial
sudo cp -f overlay/usr/lib/systemd/system/serial-getty@.service $TARGET_ROOTFS_DIR/lib/systemd/system/serial-getty@.service

echo -e "\033[47;36m Change root.....................\033[0m"
if [ "$ARCH" == "armhf" ]; then
    sudo cp /usr/bin/qemu-arm-static $TARGET_ROOTFS_DIR/usr/bin/
elif [ "$ARCH" == "arm64"  ]; then
    sudo cp /usr/bin/qemu-aarch64-static $TARGET_ROOTFS_DIR/usr/bin/
fi

./ch-mount.sh -m $TARGET_ROOTFS_DIR

ID=$(stat --format %u $TARGET_ROOTFS_DIR)

cat << EOF | sudo chroot $TARGET_ROOTFS_DIR

# Fixup owners
if [ "$ID" -ne 0 ]; then
    find / -user $ID -exec chown -h 0:0 {} \;
fi
for u in \$(ls /home/); do
    chown -h -R \$u:\$u /home/\$u
done

# Add embedfire packages source
mkdir -p /etc/apt/keyrings
curl -fsSL https://Embedfire.github.io/keyfile | gpg --dearmor -o /etc/apt/keyrings/embedfire.gpg
chmod a+r /etc/apt/keyrings/embedfire.gpg
echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/embedfire.gpg] https://cloud.embedfire.com/mirrors/ebf-debian carp-lbc main" | tee /etc/apt/sources.list.d/embedfire-lbc.list > /dev/null
if [ $MIRROR ]; then
    echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/embedfire.gpg] https://cloud.embedfire.com/mirrors/ebf-debian $MIRROR main" | tee /etc/apt/sources.list.d/embedfire-$MIRROR.list > /dev/null
fi

export LC_ALL=C.UTF-8

# Avoid long APT stalls; retain normal signature, TLS and date checks.
printf '%s\n' 'Acquire::http::Timeout "15";' 'Acquire::https::Timeout "15";' \
    'Acquire::Retries "1";' > /etc/apt/apt.conf.d/80armsom-network
apt-get -o APT::Update::Error-Mode=any update || exit 1
apt-get upgrade -y

chmod o+x /usr/lib/dbus-1.0/dbus-daemon-launch-helper
chmod +x /etc/rc.local

export DEBIAN_FRONTEND=noninteractive
export APT_INSTALL="apt-get install -fy --allow-downgrades"
apt-get install -y alsa-utils alsa-ucm-conf || exit 1

echo -e "\033[47;36m ---------- armsom -------- \033[0m"
apt purge initramfs-tools -y

\${APT_INSTALL} dialog toilet u-boot-tools edid-decode logrotate fdisk
if [[ "$TARGET" == "gnome" || "$TARGET" == "gnome-full" ]]; then
    \${APT_INSTALL} gdisk blueman
    #Desktop background picture
    ln -sf /usr/share/xfce4/backdrops/armsom-wallpaper.png /usr/share/backgrounds/warty-final-ubuntu.png
elif [[ "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ]]; then
    \apt-get remove -y gnome-bluetooth
    \${APT_INSTALL} bluez bluez-tools 
    #Desktop background picture
    ln -sf /usr/share/xfce4/backdrops/armsom-wallpaper.png /usr/share/xfce4/backdrops/xubuntu-wallpaper.png
elif [ "$TARGET" == "server" ]; then
    \${APT_INSTALL} bluez bluez-tools
fi

\${APT_INSTALL} /packages/install_packages/*.deb

\${APT_INSTALL} python3 || exit 1
# RK3528/Sige1 uses cfg80211 with the SYN43752 SDIO module.
if [ "$SOC" = "rk3528" ]; then
    \${APT_INSTALL} wireless-regdb || exit 1
fi
if ls /var/lib/armsom/kernel-packages/*.deb >/dev/null 2>&1; then
    \${APT_INSTALL} /var/lib/armsom/kernel-packages/*.deb || exit 1
fi

echo -e "\033[47;36m ----- power management ----- \033[0m"
\${APT_INSTALL} pm-utils triggerhappy bsdmainutils
cp /etc/Powermanager/triggerhappy.service  /lib/systemd/system/triggerhappy.service
sed -i "s/#HandlePowerKey=.*/HandlePowerKey=ignore/" /etc/systemd/logind.conf

echo -e "\033[47;36m ----------- RGA  ----------- \033[0m"
\${APT_INSTALL} /packages/rga2/*.deb

if [[ "$TARGET" == "gnome" ||  "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ Setup Video---------- \033[0m"
    \${APT_INSTALL} gstreamer1.0-plugins-bad gstreamer1.0-plugins-base gstreamer1.0-plugins-ugly gstreamer1.0-tools gstreamer1.0-alsa \
    gstreamer1.0-plugins-base-apps

    \${APT_INSTALL} /packages/mpp/*
    \${APT_INSTALL} /packages/gst-rkmpp/*.deb
    \${APT_INSTALL} /packages/gstreamer/*.deb
    if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
        \${APT_INSTALL} gstreamer1.0-plugins-good gstreamer1.0-x || exit 1
    fi
elif [ "$TARGET" == "server" ]; then
    echo -e "\033[47;36m ------ Setup Video---------- \033[0m"
    \${APT_INSTALL} /packages/mpp/*
    \${APT_INSTALL} /packages/gst-rkmpp/*.deb
    \${APT_INSTALL} v4l-utils || exit 1
    if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
        # Camera capture, JPEG and H.264/MP4 recording on Server images.
        \${APT_INSTALL} gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad || exit 1
    fi
fi

if [[ "$TARGET" == "gnome" || "$TARGET" == "gnome-full" ]]; then
    echo -e "\033[47;36m ----- Install Xserver------- \033[0m"
    \${APT_INSTALL} /packages/xserver/*.deb
    apt-mark hold xserver-common xserver-xorg-core xserver-xorg-legacy xserver-xorg-dev
elif [[ "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ----- Install Xserver------- \033[0m"
    \${APT_INSTALL} /packages/xserver/*.deb
    apt-mark hold xserver-common xserver-xorg-core xserver-xorg-legacy xserver-xorg-dev
fi

if [[ "$TARGET" == "gnome" ||  "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    if [ "$SOC" = "rk3528" ]; then
        \${APT_INSTALL} /packages/xserver/utgard-450/armsom-rk3528-glamor_1.0_arm64.deb || exit 1
    fi
    echo -e "\033[47;36m ----- Install Camera ------- \033[0m"
    \${APT_INSTALL} cheese v4l-utils

    echo -e "\033[47;36m ----- Wayland/Weston ------- \033[0m"
    \${APT_INSTALL} libseat-dev
    \${APT_INSTALL} /packages/wayland/*.deb

    # echo -e "\033[47;36m ------ Install openbox ----- \033[0m"
    # \${APT_INSTALL} /packages/openbox/*.deb

    echo -e "\033[47;36m ------ update chromium ----- \033[0m"
    \${APT_INSTALL} /packages/chromium/*.deb

    # echo -e "\033[47;36m --------- firefox-esr ------ \033[0m"
    # \${APT_INSTALL} /packages/firefox/*.deb
fi

echo -e "\033[47;36m ------- Install libdrm ------ \033[0m"
\${APT_INSTALL} /packages/libdrm/*.deb

if [[ "$TARGET" == "gnome" ||  "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ libdrm-cursor -------- \033[0m"
    \${APT_INSTALL} /packages/libdrm-cursor/*.deb

    if [ "$VERSION" == "debug" ]; then
        echo -e "\033[47;36m ------ Install glmark2 ------ \033[0m"
        \${APT_INSTALL} glmark2-es2
    fi
fi

if [ -e "/usr/lib/aarch64-linux-gnu" ] ; then
echo -e "\033[47;36m ------- move rknpu2 --------- \033[0m"
mv /packages/rknpu2/rknpu2.tar  /
fi

echo -e "\033[47;36m ----- Install rktoolkit ----- \033[0m"
\${APT_INSTALL} /packages/rktoolkit/*.deb

if [[ "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ Install scratch ------- \033[0m"
    \${APT_INSTALL} /packages/embedfire/scratch_*.deb
fi

apt autoremove -y

# Backport the xfsettingsd X11 deadlock fix to Jammy XFCE.
if [[ "$ARCH" == "arm64" && ( "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ) ]]; then
    xfce_settings_version=4.16.2-1ubuntu2.22.04.1+armsom1
    xfce_settings_deb="/packages/xfce-xsettings/xfce4-settings_\${xfce_settings_version}_arm64.deb"
    apt-get install -y --no-install-recommends "\$xfce_settings_deb" || exit 1
    xfce_settings_installed=\$(dpkg-query -W -f='\${Version} \${Status}' xfce4-settings) || exit 1
    if [ "\$xfce_settings_installed" != "\$xfce_settings_version install ok installed" ]; then
        echo "Failed to verify the Jammy xfce4-settings backport" >&2
        exit 1
    fi
    xfce_settings_hash=\$(sha256sum "\$xfce_settings_deb") || exit 1
    mkdir -p /var/lib/armsom || exit 1
    printf '%s\n' "\${xfce_settings_hash%% *}" > /var/lib/armsom/xfce-xsettings.sha256 || exit 1
fi

# ArmSoM server images: expose the local text login on the display.
# This block runs inside the image chroot, never on the build host.
if [ "$TARGET" = server ]; then
    \${APT_INSTALL} kbd || exit 1
    systemctl set-default multi-user.target || exit 1
    systemctl mask bootanim.service || exit 1
    systemctl unmask getty@tty1.service || exit 1
    systemctl enable getty@tty1.service || exit 1
    chvt_path=\$(command -v chvt) || exit 1
    mkdir -p /etc/systemd/system/getty@tty1.service.d || exit 1
    printf '%s\n' '[Service]' 'TTYVTDisallocate=yes' \
        "ExecStartPre=-\${chvt_path} 1" \
        > /etc/systemd/system/getty@tty1.service.d/armsom-server-console.conf || exit 1
fi

# Use the distro time client on both new and cached base rootfs tarballs.
\${APT_INSTALL} --purge systemd-timesyncd || exit 1
systemctl unmask systemd-timesyncd.service || exit 1
systemctl enable systemd-timesyncd.service || exit 1
mkdir -p /usr/lib/systemd/timesyncd.conf.d || exit 1
printf '%s\n' '[Time]' 'NTP=ntp.aliyun.com time.cloudflare.com ntp.ubuntu.com' \
    > /usr/lib/systemd/timesyncd.conf.d/20-armsom.conf || exit 1
ln -snf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
printf '%s\n' Asia/Shanghai > /etc/timezone

# The unified CLI is shared by Jammy desktop and Server. The GUI adapter is Debian-only.
if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
    camera_soc=${ISP#rkaiq_}
    camera_debs=(/packages/camera/\${camera_soc^^}/armsom-camera_*_arm64.deb)
    if [[ \${#camera_debs[@]} != 1 || ! -f "\${camera_debs[0]}" ]]; then
        echo "Expected one armsom-camera package for \$camera_soc" >&2
        exit 1
    fi
    # The RK MPP plugin needs GStreamer 1.22. Jammy Server ships 1.20.
    apt-get install -y --no-remove --no-install-recommends "\${camera_debs[0]}" \
        /packages/gstreamer/libgstreamer1.0-0_*.deb /packages/gstreamer/gstreamer1.0-tools_*.deb \
        /packages/gstreamer/gir1.2-gstreamer-1.0_*.deb /packages/mpp/librockchip-mpp1_*.deb \
        /packages/gst-rkmpp/gstreamer1.0-rockchip1_*.deb || exit 1
    # Check the plugin ABI without caching the build host's lack of an MPP encoder.
    GST_PLUGIN_SYSTEM_PATH_1_0= GST_REGISTRY=/packages/camera-registry.bin \
        gst-inspect-1.0 /usr/lib/aarch64-linux-gnu/gstreamer-1.0/libgstrockchipmpp.so \
        > /packages/camera-mpp.log 2>&1 || { cat /packages/camera-mpp.log >&2; exit 1; }
    camera_hash=\$(sha256sum "\${camera_debs[0]}") || exit 1
    mkdir -p /var/lib/armsom || exit 1
    printf '%s\n' "\${camera_hash%% *}" > /var/lib/armsom/camera-packages.sha256 || exit 1
fi

# The vendor packages above are installed locally; keep remote feeds opt-in.
for source in /etc/apt/sources.list.d/embedfire-lbc.list /etc/apt/sources.list.d/embedfire-$MIRROR.list; do
    [ ! -f "\$source" ] || mv "\$source" "\$source.disabled"
done

# mark package to hold
apt list --upgradable | cut -d/ -f1 | xargs apt-mark hold

echo -e "\033[47;36m ------- Custom Script ------- \033[0m"
systemctl mask systemd-networkd-wait-online.service
systemctl mask NetworkManager-wait-online.service
systemctl disable hostapd
systemctl enable wifibt-init
systemctl enable mxa-manager.service
rm /lib/systemd/system/wpa_supplicant@.service

echo -e "\033[47;36m  ---------- Clean ----------- \033[0m"
if [ -e "/usr/lib/arm-linux-gnueabihf/dri" ] ;
then
    # Only preload libdrm-cursor for X
    sed -i "1aexport LD_PRELOAD=/usr/lib/arm-linux-gnueabihf/libdrm-cursor.so.1" /usr/bin/X
    cd /usr/lib/arm-linux-gnueabihf/dri/
    cp kms_swrast_dri.so swrast_dri.so rockchip_dri.so /
    rm /usr/lib/arm-linux-gnueabihf/dri/*.so
    mv /*.so /usr/lib/arm-linux-gnueabihf/dri/
elif [ -e "/usr/lib/aarch64-linux-gnu/dri" ];
then
    # Only preload libdrm-cursor for X
    sed -i "1aexport LD_PRELOAD=/usr/lib/aarch64-linux-gnu/libdrm-cursor.so.1" /usr/bin/X
    cd /usr/lib/aarch64-linux-gnu/dri/
    cp kms_swrast_dri.so swrast_dri.so rockchip_dri.so /
    rm /usr/lib/aarch64-linux-gnu/dri/*.so
    mv /*.so /usr/lib/aarch64-linux-gnu/dri/
    rm /etc/profile.d/qt.sh
fi

// fix: MACAddressPolicy 
truncate -s 0 /etc/machine-id
truncate -s 0 /var/lib/dbus/machine-id 2>/dev/null || true


# 自动化创建 mxa-manager 系统用户
if ! id "mxa-manager" &>/dev/null; then
    useradd --system --no-create-home --shell /usr/sbin/nologin mxa-manager
    echo "系统用户 mxa-manager 创建成功。"
else
    echo "提示：用户 mxa-manager 已经存在。"
fi

rm -rf /home/$(whoami)
rm -rf /var/lib/apt/lists/*
rm -rf /var/cache/
rm -rf /packages/
rm -rf /boot/*
rm -rf /root/.bash_history

EOF

./ch-mount.sh -u "$TARGET_ROOTFS_DIR" || exit 1

source ./mk-image.sh 
