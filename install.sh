#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Kiểm tra điều kiện tiên quyết
if ! command -v gcc >/dev/null 2>&1; then
    echo "Lỗi: Chưa cài đặt 'gcc'. Hãy chạy: sudo apt install gcc" >&2
    exit 1
fi

UNIKEY_BIN=""
for candidate in /usr/libexec/ibus-engine-unikey /usr/lib/ibus/ibus-engine-unikey; do
    if [ -x "$candidate" ]; then
        UNIKEY_BIN="$candidate"
        break
    fi
done

if [ -z "$UNIKEY_BIN" ]; then
    echo "Lỗi: Không tìm thấy ibus-engine-unikey. Hãy cài: sudo apt install ibus-unikey" >&2
    exit 1
fi

LIB_DIR="$HOME/.local/lib"
SRC_DIR="$HOME/.local/src"
LIBEXEC_DIR="$HOME/.local/libexec"
COMP_DIR="$HOME/.local/share/ibus/component"
SYSTEMD_DROPIN_DIR="$HOME/.config/systemd/user/org.freedesktop.IBus.session.GNOME.service.d"

SO_PATH="$LIB_DIR/ibus-unikey-super-fix.so"
WRAPPER_PATH="$LIBEXEC_DIR/ibus-engine-unikey-fixed"
XML_PATH="$COMP_DIR/unikey.xml"
DROPIN_PATH="$SYSTEMD_DROPIN_DIR/unikey-super-fix.conf"

mkdir -p "$LIB_DIR" "$SRC_DIR" "$LIBEXEC_DIR" "$COMP_DIR" "$SYSTEMD_DROPIN_DIR"

# 2. Sao chép mã nguồn và biên dịch thư viện vá
echo "[1/4] Biên dịch $SO_PATH ..."
cp "$SCRIPT_DIR/ibus-unikey-super-fix.c" "$SRC_DIR/ibus-unikey-super-fix.c"
gcc -shared -fPIC -O2 -Wall -Wextra -o "$SO_PATH" "$SRC_DIR/ibus-unikey-super-fix.c" -ldl

# 3. Tạo wrapper script
echo "[2/4] Tạo wrapper $WRAPPER_PATH ..."
cat > "$WRAPPER_PATH" <<EOF
#!/bin/sh
export LD_PRELOAD="$SO_PATH\${LD_PRELOAD:+:\$LD_PRELOAD}"
exec "$UNIKEY_BIN" "\$@"
EOF
chmod +x "$WRAPPER_PATH"

# 4. Tạo user component XML ưu tiên hơn file hệ thống
echo "[3/4] Cấu hình IBus component và systemd user override ..."
cat > "$XML_PATH" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<!-- User override for ibus-unikey to fix Super/Mod4 shortcut handling -->
<component>
  <name>org.freedesktop.IBus.Unikey</name>
  <description>Unikey Component</description>
  <exec>$WRAPPER_PATH --ibus</exec>
  <version></version>
  <author>Vietnamese Input group</author>
  <license>GPL</license>
  <homepage>https://github.com/vn-input/ibus-unikey</homepage>
  <textdomain>ibus-unikey</textdomain>

  <engines exec="$UNIKEY_BIN --xml" />

</component>
EOF

cat > "$DROPIN_PATH" <<EOF
[Service]
Environment="IBUS_COMPONENT_PATH=$COMP_DIR:/usr/share/ibus/component"
EOF

# 5. Xoá cache registry và khởi động lại IBus
echo "[4/4] Khởi động lại dịch vụ IBus ..."
rm -f "$HOME/.cache/ibus/bus/registry"

if systemctl --user list-unit-files org.freedesktop.IBus.session.GNOME.service >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user restart org.freedesktop.IBus.session.GNOME.service
    sleep 1

    # Khởi động lại ibus-x11 cho các ứng dụng XWayland nếu cần
    if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] && [ -x /usr/libexec/ibus-x11 ]; then
        if ! pgrep -u "$USER" -x ibus-x11 >/dev/null 2>&1; then
            systemd-run --user --unit=ibus-x11-restore --description="IBus X11 bridge" /usr/libexec/ibus-x11 >/dev/null 2>&1 || true
        fi
    fi
else
    echo "Lưu ý: Không thấy unit org.freedesktop.IBus.session.GNOME.service."
    echo "Hãy thêm dòng sau vào ~/.profile rồi đăng xuất/đăng nhập lại:"
    echo "  export IBUS_COMPONENT_PATH=\"$COMP_DIR:/usr/share/ibus/component\""
fi

echo "Hoàn tất! Chạy '$SCRIPT_DIR/verify.sh' để kiểm tra kết quả."
