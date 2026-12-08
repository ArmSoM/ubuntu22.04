#!/bin/bash

function mnt() {
    echo "MOUNTING"
    sudo mount -t proc /proc "$2/proc" || return
    sudo mount -t sysfs /sys "$2/sys" || return
    sudo mount -o bind /dev "$2/dev"
}

check_unmounted() {
    local root mounts target busy=0
    root=$(realpath -m -- "$1") || return 1
    mounts=$(findmnt -rn -o TARGET) || return 1
    while IFS= read -r target; do
        target=$(printf '%b' "$target")
        if [[ $target == "$root" || $target == "$root/"* ]]; then
            printf 'Rootfs mount still active: %s\n' "$target" >&2
            busy=1
        fi
    done <<< "$mounts"
    return "$busy"
}

function umnt() {
    local root=$2 name failed=0
    echo "UNMOUNTING"
    for name in dev sys proc; do
        if mountpoint -q -- "$root/$name"; then
            sudo umount -- "$root/$name" || failed=1
        fi
    done
    check_unmounted "$root" || failed=1
    return "$failed"
}

if [[ $1 == --check && -n $2 ]]; then
    check_unmounted "$2"
    exit $?
fi

if [ "$1" == "-m" ] && [ -n "$2" ] ;
then
    mnt "$1" "$2"
elif [ "$1" == "-u" ] && [ -n "$2" ];
then
    umnt "$1" "$2"
else
    echo ""
    echo "Either 1'st, 2'nd or both parameters were missing"
    echo ""
    echo "1'st parameter can be one of these: -m(mount) OR -u(umount)"
    echo "2'nd parameter is the full path of rootfs directory"
    echo ""
    echo "For example: ch-mount.sh -m /media/sdcard"
    echo ""
    echo 1st parameter : ${1}
    echo 2nd parameter : "$2"
    exit 2
fi
