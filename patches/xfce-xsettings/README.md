# Jammy XFCE X11 startup fix

The ArmSoM ARM64 build of `xfce4-settings` uses the Ubuntu Jammy source version
`4.16.2-1ubuntu2.22.04.1` and backports upstream commit
[`0875cfb`](https://github.com/xfce-mirror/xfce4-settings/commit/0875cfbafcd0cb9840253b517d05fb1ea1888f19).
The patch moves the X atom lookup outside the `XIfEvent` callback so
`xfsettingsd` can start without re-entering the Xlib display lock.
See the [Ubuntu Jammy source package](https://launchpad.net/ubuntu/jammy/+source/xfce4-settings/4.16.2-1ubuntu2.22.04.1)
for source downloads and licensing.

To rebuild in a Jammy ARM64 environment with Jammy source repositories enabled,
set `PATCH_DIR` to this directory's absolute path and run the following.

```bash
sudo apt-get build-dep xfce4-settings=4.16.2-1ubuntu2.22.04.1
sudo apt-get install devscripts
apt-get source xfce4-settings=4.16.2-1ubuntu2.22.04.1
cd xfce4-settings-4.16.2
patch_file=0875cfb-xfsettingsd-x11-deadlock.patch
cp "$PATCH_DIR/$patch_file" debian/patches/
printf '%s\n' "$patch_file" >> debian/patches/series
dch --newversion 4.16.2-1ubuntu2.22.04.1+armsom1 --distribution jammy \
    'Backport the upstream xfsettingsd X11 deadlock fix.'
dpkg-buildpackage -b -us -uc
```

The SDK ships `xfce4-settings_4.16.2-1ubuntu2.22.04.1+armsom1_arm64.deb` under
`packages/arm64/xfce-xsettings/`. Its SHA-256 is
`3a8038c56898f24e11cc0f5ec2547aa78f798d129f8aca274cb25e393380d10d`.
