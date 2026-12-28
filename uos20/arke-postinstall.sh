#!/bin/sh
# Refresh desktop/icon caches after installing Arke, then restart dde-launcher so
# the UOS 20 application menu picks up the new entry and icon immediately.
set -e

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    rm -f /usr/share/icons/hicolor/.icon-theme.cache
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 ||
        rm -f /usr/share/icons/hicolor/.icon-theme.cache
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications >/dev/null 2>&1 || true
fi

if command -v pkill >/dev/null 2>&1; then
    pkill -x dde-launcher >/dev/null 2>&1 || true
fi

exit 0
