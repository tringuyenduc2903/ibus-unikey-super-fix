# ibus-unikey-super-fix

> User-space fix for `ibus-unikey` swallowing `Super` (Windows) key shortcuts (such as `Super+Space`, `Super+D`, `Super+Shift+Space`) on Ubuntu / GNOME Wayland — no `sudo` required, persists across reboots and `apt upgrade`.

## Vấn đề & Nguyên nhân
Trên Ubuntu/GNOME (đặc biệt trên Wayland), khi đang bật bộ gõ tiếng Việt **`ibus-unikey`** (`0.7.0~beta1`), các tổ hợp phím có phím **Windows (`Super`)** như `Super+Space` (đổi ngôn ngữ), `Super+Shift+Space`, `Super+D`, `Super+H`, `Super+P`... không hoạt động, trong khi chuyển sang tiếng Anh lại bình thường.

Nguyên nhân là hàm `process_key_event` của `ibus-unikey` chỉ bỏ qua phím tắt có `Ctrl` (`IBUS_CONTROL_MASK`) và `Alt` (`IBUS_MOD1_MASK`), nhưng **quên kiểm tra `Mod4` / `Super` / `Hyper` / `Meta`**, khiến bộ gõ "nuốt" sự kiện phím (`handled=True`) trước khi GNOME kịp xử lý phím tắt.

*(Đã kiểm chứng trên Ubuntu 26.04.1 LTS / GNOME Shell 50.1 Wayland / `ibus-unikey 0.7.0~beta1-3`.)*

## Thành phần trong thư mục
- `ibus-unikey-super-fix.c`: Mã nguồn thư viện vá nhẹ (C, ~80 dòng) dùng `LD_PRELOAD` bọc `IBusEngineClass.process_key_event` của `IBusUnikeyEngine`. Khi phát hiện tổ hợp phím có `Mod4`/`Super`/`Hyper`/`Meta`, nó chuyển cờ `IBUS_CONTROL_MASK` để `ibus-unikey` tự commit từ tiếng Việt đang gõ dở và trả về `FALSE` cho GNOME xử lý.
- `install.sh`: Script cài đặt tự động ở **user-space** (không cần `sudo`, không sửa file hệ thống, giữ nguyên sau khi khởi động lại và `apt upgrade`).
- `verify.sh`: Script kiểm tra tự động (test `Super+Space`, `Super+Shift+Space`, `Super+d`, và gõ Telex tiếng Việt rồi bấm `Super+Space` giữa từ).
- `uninstall.sh`: Script gỡ bỏ sạch sẽ và khôi phục cấu hình mặc định.

## Yêu cầu
- Ubuntu / Debian chạy GNOME + IBus (`ibus-unikey`) trên kiến trúc 64-bit (`x86_64` / `aarch64`)
- Trình biên dịch `gcc` (nếu chưa có: `sudo apt install gcc`)
- Để chạy `verify.sh`: `python3-ibus-1.0` (thường đã cài sẵn trên Ubuntu Desktop)

## Hướng dẫn sử dụng

### 1. Cài đặt
```bash
chmod +x install.sh verify.sh uninstall.sh
./install.sh
```

### 2. Kiểm tra
```bash
./verify.sh
```
Tất cả các dòng đều hiện `[OK]` là thành công. Sau đó thử bấm `Windows + Space` hoặc các phím tắt `Windows + ...` khi đang ở bộ gõ tiếng Việt.

### 3. Gỡ cài đặt (nếu muốn quay lại mặc định)
```bash
./uninstall.sh
```

## Cơ chế hoạt động (cài đặt thủ công nếu cần)
Script `install.sh` tạo các file trong thư mục người dùng (`$HOME`):

1. `~/.local/src/ibus-unikey-super-fix.c` → biên dịch thành `~/.local/lib/ibus-unikey-super-fix.so`:
   ```bash
   gcc -shared -fPIC -O2 -Wall -Wextra \
     -o ~/.local/lib/ibus-unikey-super-fix.so \
     ~/.local/src/ibus-unikey-super-fix.c -ldl
   ```
2. `~/.local/libexec/ibus-engine-unikey-fixed`: Script bọc nạp `LD_PRELOAD=~/.local/lib/ibus-unikey-super-fix.so` trước khi chạy `/usr/libexec/ibus-engine-unikey`.
3. `~/.local/share/ibus/component/unikey.xml`: Định nghĩa component `Unikey` trỏ về wrapper ở bước 2.
4. `~/.config/systemd/user/org.freedesktop.IBus.session.GNOME.service.d/unikey-super-fix.conf`: Thiết lập `IBUS_COMPONENT_PATH=$HOME/.local/share/ibus/component:/usr/share/ibus/component` để `ibus-daemon` ưu tiên component người dùng trước component hệ thống.
5. Xoá `~/.cache/ibus/bus/registry` và khởi động lại `org.freedesktop.IBus.session.GNOME.service` (kèm `ibus-x11` cho các ứng dụng XWayland).
