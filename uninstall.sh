#!/usr/bin/env bash
set -euo pipefail

rm -f \
    "$HOME/.local/lib/ibus-unikey-super-fix.so" \
    "$HOME/.local/src/ibus-unikey-super-fix.c" \
    "$HOME/.local/libexec/ibus-engine-unikey-fixed" \
    "$HOME/.local/share/ibus/component/unikey.xml" \
    "$HOME/.config/systemd/user/org.freedesktop.IBus.session.GNOME.service.d/unikey-super-fix.conf" \
    "$HOME/.cache/ibus/bus/registry"

rmdir --ignore-fail-on-non-empty \
    "$HOME/.config/systemd/user/org.freedesktop.IBus.session.GNOME.service.d" 2>/dev/null || true

if systemctl --user list-unit-files org.freedesktop.IBus.session.GNOME.service >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user restart org.freedesktop.IBus.session.GNOME.service
    sleep 1
    if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] && [ -x /usr/libexec/ibus-x11 ]; then
        if ! pgrep -u "$USER" -x ibus-x11 >/dev/null 2>&1; then
            systemd-run --user --unit=ibus-x11-restore --description="IBus X11 bridge" /usr/libexec/ibus-x11 >/dev/null 2>&1 || true
        fi
    fi
fi

echo "Đã gỡ bỏ bản vá ibus-unikey-super-fix và khôi phục cấu hình mặc định."
