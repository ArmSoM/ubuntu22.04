#!/bin/bash
# Run only inside the rootfs. The host passes the selected packages as arguments.
set -Ee -o pipefail
trap 'echo "Rootfs setup failed in ${BASH_SOURCE[0]}:$LINENO" >&2' ERR
[[ $0 == /packages/rootfs-chroot.sh ]] || { echo "Run this script inside the staged rootfs" >&2; exit 1; }
source /packages/target.sh
fix_rootfs_owners "$1"

# Add embedfire packages source
mkdir -p /etc/apt/keyrings
curl -fsSL https://Embedfire.github.io/keyfile | gpg --batch --yes --dearmor -o /etc/apt/keyrings/embedfire.gpg
chmod a+r /etc/apt/keyrings/embedfire.gpg
echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/embedfire.gpg] https://cloud.embedfire.com/mirrors/ebf-debian carp-lbc main" | tee /etc/apt/sources.list.d/embedfire-lbc.list > /dev/null
if [[ -n $MIRROR ]]; then
    echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/embedfire.gpg] https://cloud.embedfire.com/mirrors/ebf-debian $MIRROR main" | tee /etc/apt/sources.list.d/embedfire-$MIRROR.list > /dev/null
fi

update_packages

# Some minimal base images do not provide these legacy files.
if [[ -e /usr/lib/dbus-1.0/dbus-daemon-launch-helper ]]; then
    chmod o+x /usr/lib/dbus-1.0/dbus-daemon-launch-helper
fi
if [[ -f /etc/rc.local ]]; then
    chmod +x /etc/rc.local
fi
apt-get install -y alsa-utils alsa-ucm-conf || exit 1

echo -e "\033[47;36m ---------- armsom -------- \033[0m"
apt purge initramfs-tools -y

install_packages dialog toilet u-boot-tools edid-decode logrotate fdisk
if [[ "$TARGET" == "gnome" || "$TARGET" == "gnome-full" ]]; then
    install_packages gdisk blueman
    glib-compile-schemas /usr/share/glib-2.0/schemas || exit 1
    #Desktop background picture
    ln -sf /usr/share/xfce4/backdrops/armsom-wallpaper.png /usr/share/backgrounds/warty-final-ubuntu.png
elif [[ "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ]]; then
    apt-get remove -y gnome-bluetooth
    install_packages bluez bluez-tools
    #Desktop background picture
    ln -sf /usr/share/xfce4/backdrops/armsom-wallpaper.png /usr/share/xfce4/backdrops/xubuntu-wallpaper.png
elif [ "$TARGET" == "server" ]; then
    install_packages bluez bluez-tools
fi

install_packages /packages/install_packages/*.deb
verify_debs /packages/install_packages/*.deb

install_packages python3 || exit 1
# RK3528/Sige1 uses cfg80211 with the SYN43752 SDIO module.
if [ "$SOC" = "rk3528" ]; then
    install_packages wireless-regdb || exit 1
fi
install_kernel_packages

echo -e "\033[47;36m ----- power management ----- \033[0m"
install_packages pm-utils triggerhappy bsdmainutils
configure_power_key

echo -e "\033[47;36m ----------- RGA  ----------- \033[0m"
install_packages /packages/rga2/*.deb

if [[ "$TARGET" == "gnome" || "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ Setup Video---------- \033[0m"
    install_packages gstreamer1.0-plugins-bad gstreamer1.0-plugins-base gstreamer1.0-plugins-ugly gstreamer1.0-tools gstreamer1.0-alsa \
    gstreamer1.0-plugins-base-apps

    install_packages /packages/mpp/*.deb
    install_packages /packages/gst-rkmpp/*.deb
    install_packages /packages/gstreamer/*.deb
    if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
        install_packages gstreamer1.0-plugins-good gstreamer1.0-x || exit 1
    fi
elif [ "$TARGET" == "server" ]; then
    echo -e "\033[47;36m ------ Setup Video---------- \033[0m"
    install_packages /packages/mpp/*.deb
    install_packages /packages/gst-rkmpp/*.deb
    install_packages v4l-utils || exit 1
    if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
        # Camera capture, JPEG and H.264/MP4 recording on Server images.
        install_packages gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad || exit 1
    fi
fi

if [[ "$TARGET" == "gnome" || "$TARGET" == "gnome-full" ]]; then
    echo -e "\033[47;36m ----- Install Xserver------- \033[0m"
    install_packages /packages/xserver/*.deb
    apt-mark hold xserver-common xserver-xorg-core xserver-xorg-legacy xserver-xorg-dev
elif [[ "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ----- Install Xserver------- \033[0m"
    install_packages /packages/xserver/*.deb
    apt-mark hold xserver-common xserver-xorg-core xserver-xorg-legacy xserver-xorg-dev
fi

if [[ "$TARGET" == "gnome" || "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    if [ "$SOC" = "rk3528" ]; then
        install_packages /packages/xserver/utgard-450/armsom-rk3528-glamor_1.0_arm64.deb || exit 1
    fi
    echo -e "\033[47;36m ----- Install Camera ------- \033[0m"
    install_packages cheese v4l-utils

    echo -e "\033[47;36m ----- Wayland/Weston ------- \033[0m"
    install_packages libseat-dev
    # Jammy can use the distribution's Wayland libraries without a vendor override.
    if compgen -G '/packages/wayland/*.deb' >/dev/null; then
        install_packages /packages/wayland/*.deb
    fi
    echo -e "\033[47;36m ------ update chromium ----- \033[0m"
    install_packages /packages/chromium/*.deb
fi

echo -e "\033[47;36m ------- Install libdrm ------ \033[0m"
install_packages /packages/libdrm/*.deb

if [[ "$TARGET" == "gnome" || "$TARGET" == "xfce" || "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ libdrm-cursor -------- \033[0m"
    install_packages /packages/libdrm-cursor/*.deb

    if [ "$VERSION" == "debug" ]; then
        echo -e "\033[47;36m ------ Install glmark2 ------ \033[0m"
        install_packages glmark2-es2
    fi
fi

if [ -e "/usr/lib/aarch64-linux-gnu" ] ; then
    echo -e "\033[47;36m ------- move rknpu2 --------- \033[0m"
    mv /packages/rknpu2/rknpu2.tar  /
fi

echo -e "\033[47;36m ----- Install rktoolkit ----- \033[0m"
install_packages /packages/rktoolkit/*.deb

if [[ "$TARGET" == "gnome-full" || "$TARGET" == "xfce-full" ]]; then
    echo -e "\033[47;36m ------ Install scratch ------- \033[0m"
    install_packages /packages/embedfire/scratch_*.deb
fi

apt autoremove -y

# Backport the xfsettingsd X11 deadlock fix to Jammy XFCE.
if [[ "$ARCH" == "arm64" && ( "$TARGET" == "xfce" || "$TARGET" == "xfce-full" ) ]]; then
    xfce_settings_version=4.16.2-1ubuntu2.22.04.1+armsom1
    xfce_settings_deb="/packages/xfce-xsettings/xfce4-settings_${xfce_settings_version}_arm64.deb"
    apt-get install -y --no-install-recommends "$xfce_settings_deb" || exit 1
    xfce_settings_installed=$(dpkg-query -W -f='${Version} ${Status}' xfce4-settings) || exit 1
    if [ "$xfce_settings_installed" != "$xfce_settings_version install ok installed" ]; then
        echo "Failed to verify the Jammy xfce4-settings backport" >&2
        exit 1
    fi
    xfce_settings_hash=$(sha256sum "$xfce_settings_deb") || exit 1
    mkdir -p /var/lib/armsom || exit 1
    printf '%s\n' "${xfce_settings_hash%% *}" > /var/lib/armsom/xfce-xsettings.sha256 || exit 1
fi

configure_server_console
configure_time

# The unified CLI is shared by Jammy desktop and Server. The GUI adapter is Debian-only.
if [[ "$ISP/$ARCH" == rkaiq_rk3576/arm64 || "$ISP/$ARCH" == rkaiq_rk3588/arm64 ]]; then
    camera_soc=${ISP#rkaiq_}
    camera_debs=(/packages/camera/"${camera_soc^^}"/armsom-camera_*_arm64.deb)
    if [[ ${#camera_debs[@]} != 1 || ! -f "${camera_debs[0]}" ]]; then
        echo "Expected one armsom-camera package for $camera_soc" >&2
        exit 1
    fi
    # The RK MPP plugin needs GStreamer 1.22. Jammy Server ships 1.20.
    apt-get install -y --no-remove --no-install-recommends "${camera_debs[0]}" \
        /packages/gstreamer/libgstreamer1.0-0_*.deb /packages/gstreamer/gstreamer1.0-tools_*.deb \
        /packages/gstreamer/gir1.2-gstreamer-1.0_*.deb /packages/mpp/librockchip-mpp1_*.deb \
        /packages/gst-rkmpp/gstreamer1.0-rockchip1_*.deb || exit 1
    # Check the plugin ABI without caching the build host's lack of an MPP encoder.
    GST_PLUGIN_SYSTEM_PATH_1_0='' GST_REGISTRY=/packages/camera-registry.bin \
        gst-inspect-1.0 /usr/lib/aarch64-linux-gnu/gstreamer-1.0/libgstrockchipmpp.so \
        > /packages/camera-mpp.log 2>&1 || { cat /packages/camera-mpp.log >&2; exit 1; }
    camera_hash=$(sha256sum "${camera_debs[0]}") || exit 1
    mkdir -p /var/lib/armsom || exit 1
    printf '%s\n' "${camera_hash%% *}" > /var/lib/armsom/camera-packages.sha256 || exit 1
fi

# The vendor packages above are installed locally; keep remote feeds opt-in.
for source in /etc/apt/sources.list.d/embedfire-lbc.list /etc/apt/sources.list.d/embedfire-$MIRROR.list; do
    [ ! -f "$source" ] || mv "$source" "$source.disabled"
done

hold_upgradable_packages
configure_network_services
systemctl enable mxa-manager.service
trim_dri_drivers

# 自动化创建 mxa-manager 系统用户
if ! id "mxa-manager" &>/dev/null; then
    useradd --system --no-create-home --shell /usr/sbin/nologin mxa-manager
    echo "系统用户 mxa-manager 创建成功。"
else
    echo "提示：用户 mxa-manager 已经存在。"
fi

rm -f -- /root/.bash_history
finish_rootfs
