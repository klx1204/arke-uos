# arke-uos — UOS 20 builds of Arke

This repository is a fork of [Arke](https://github.com/Koimsurai/Arke) for building an
aarch64 `.deb` that runs on UOS 20 (glibc 2.28, Mali libmali EGL).

It is a **modified version of Arke**, based on Arke, and is not official. The patches are in
this directory and are applied at build time to an upstream tag; `main` tracks upstream
`main` plus the workflow and patches (only new files are added here).

## Build

The workflow `.github/workflows/uos20-deb.yml` runs on `workflow_dispatch` and once a day.
It:

1. Picks the newest stable upstream `v*` tag (or the tag given in the dispatch input).
2. Clones `Koimsurai/Arke` at that tag inside a `debian:10` container on
   `ubuntu-24.04-arm`, so the binary needs glibc ≤ 2.28 and gets the same GStreamer 1.14,
   ALSA and xkbcommon generation as UOS 20.
3. Applies the patches here, builds with the `release-fast` profile (`ARKE_UNPORTED=1`),
   packages the deb with nFPM 2.49.1, checks the glibc symbol baseline is ≤ 2.28, and
   installs/runs `arke --version` and `arke --desktop-entry` in Debian 10.
4. Uploads the `.deb` and `SHA256SUMS` as an Actions artifact (`arke-uos20-<tag>-<UOS_REV>`, kept 90
   days). No GitHub release is created.

Trigger and download from this machine:

```sh
gh workflow run uos20-deb.yml -R klx1204/arke-uos
gh run list -R klx1204/arke-uos --workflow uos20-deb.yml
gh run download -R klx1204/arke-uos -n arke-uos20-v0.15.1-uos20.4
```

Or manually: `TAG=v0.15.1 bash uos20/ci-build.sh` (needs Docker).

## Patches

- `arke-uos20.patch`: interface scale up to 200%, Wayland wheel events from KWin 5.27,
  wgpu limits clamped to the Mali adapter, and the WebGL instance-data path when
  `VERTEX_STORAGE` is missing.
- `wgpu-hal-30.0.1.patch`: accept tier-1 EGL configs on Linux, use
  `eglGetPlatformDisplayEXT` for EGL 1.4, and accept `WindowKind::Unknown` on Wayland
  (Mali libmali).
- `atlas-uos.patch`: put image atlas tiles back on the shared polychrome pages with the
  bucketed allocator (0.13.2 behaviour). Mali GLES stopped drawing file and place icons
  after 0.15.1 separated image pages and switched to `etagere::AtlasAllocator`.
- `color-format-uos.patch`: on the GL backend, upload the color atlas as `Rgba8Unorm`
  instead of `Bgra8Unorm`. Mali libmali's GLES rejects BGRA uploads to RGBA8 with
  `GL_INVALID_OPERATION`, so every color image (file/place icons, thumbnails) stayed empty.
- `x11-file-clipboard-uos.patch`: under Wayland, also put copied files on the X11
  clipboard (XWayland) with the same MIME types. DDE's `dde-clipboard-daemon` republishes
  the Wayland selection for XWayland programs without `text/uri-list`, leaving only
  `x-special/gnome-copied-files` and the path as `text/plain`, so WeChat/WeCom pasted the
  path text. The patch takes the X11 selection back after the daemon's republish (verified
  against our own `x-special/gnome-copied-files` bytes), so XWayland apps see the whole
  MIME set. Note: KWin 5.27 / UOS does not bridge file drag-and-drop from Wayland windows to
  XWayland windows, so dragging files from Arke (or `dde-file-manager`) to WeChat/WeCom
  still does nothing; copy the files in Arke and paste them instead.
- `nfpm-uos20.patch`: `libc6 (>= 2.28)`, `libgcc-s1 | libgcc1`, and the postinstall script
  that refreshes the icon/desktop caches and restarts `dde-launcher`.
- `arke-postinstall.sh`: the postinstall script above.

The application name, binary (`arke`) and app id stay as upstream so the deb upgrades an
installed Arke in place. If these builds are ever distributed publicly (release, store,
download link), follow Arke's `NOTICE` and `TRADEMARK.md`: give the modified version its own
name/logo/app id, mark it as modified with a date, and ship the source (AGPL-3.0).
