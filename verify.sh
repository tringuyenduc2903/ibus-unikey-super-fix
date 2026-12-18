#!/usr/bin/env bash
set -euo pipefail

python3 - <<'PY'
import sys, time
import gi
gi.require_version("IBus", "1.0")
from gi.repository import IBus, GLib

bus = IBus.Bus()
if not bus.is_connected():
    print("FAIL: Không kết nối được tới IBus daemon.")
    sys.exit(1)

prev_engine = bus.get_global_engine().get_name() if bus.get_global_engine() else None
bus.set_global_engine("Unikey")
time.sleep(0.5)

ic = bus.create_input_context("verify-super-fix")
ic.set_capabilities(IBus.Capabilite.PREEDIT_TEXT | IBus.Capabilite.FOCUS)

committed = []
ic.connect("commit-text", lambda _ic, text: committed.append(text.get_text()))
ic.focus_in()

failed = False
checks = [
    ("Super+Space (MOD4)",       IBus.KEY_space, 57, IBus.ModifierType.MOD4_MASK, False),
    ("Super+Space (SUPER)",      IBus.KEY_space, 57, IBus.ModifierType.SUPER_MASK, False),
    ("Super+Shift+Space",        IBus.KEY_space, 57, IBus.ModifierType.MOD4_MASK | IBus.ModifierType.SHIFT_MASK, False),
    ("Super+d (MOD4|SUPER)",     IBus.KEY_d,     32, IBus.ModifierType.MOD4_MASK | IBus.ModifierType.SUPER_MASK, False),
    ("Ctrl+a",                   IBus.KEY_a,     30, IBus.ModifierType.CONTROL_MASK, False),
    ("Alt+a",                    IBus.KEY_a,     30, IBus.ModifierType.MOD1_MASK, False),
]

for label, kv, kc, mod, expected in checks:
    got = ic.process_key_event(kv, kc, mod)
    ok = (got == expected)
    if not ok:
        failed = True
    print(f"[{'OK' if ok else 'FAIL'}] {label:24s} -> handled={got} (expected={expected})")

# Kiểm tra gõ Telex tiếng Việt rồi bấm Super+Space giữa chừng
ic.reset()
committed.clear()
for ch in "tieengs":
    kv = ord(ch)
    ic.process_key_event(kv, 0, 0)
    ic.process_key_event(kv, 0, IBus.ModifierType.RELEASE_MASK)

res_mid = ic.process_key_event(IBus.KEY_space, 57, IBus.ModifierType.MOD4_MASK | IBus.ModifierType.SUPER_MASK)

ctx = GLib.MainContext.default()
for _ in range(20):
    while ctx.pending():
        ctx.iteration(False)
    time.sleep(0.01)

ok_vn = (res_mid is False) and ("tiếng" in committed)
if not ok_vn:
    failed = True
print(f"[{'OK' if ok_vn else 'FAIL'}] Gõ Telex 'tieengs' + Super+Space -> handled={res_mid}, committed={committed}")

ic.focus_out()
if prev_engine:
    bus.set_global_engine(prev_engine)

sys.exit(1 if failed else 0)
PY

PID="$(ps -eo pid,comm | awk '$2=="ibus-engine-uni"{print $1}' | head -n 1 || true)"
if [ -n "$PID" ] && grep -q "ibus-unikey-super-fix.so" "/proc/$PID/maps" 2>/dev/null; then
    echo "[OK] Thư viện ibus-unikey-super-fix.so đang được nạp trong ibus-engine-unikey (PID $PID)."
else
    echo "[WARN] Không xác nhận được .so trong /proc/PID/maps."
fi
