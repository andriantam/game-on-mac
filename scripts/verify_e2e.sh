#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERIFY_PREFIX="$ROOT_DIR/build/verify-bottle"
WINE_BIN="/opt/homebrew/bin/wine"

echo "=== 1. Initializing verification Wine 11.0 bottle at $VERIFY_PREFIX ==="
rm -rf "$VERIFY_PREFIX"
WINEPREFIX="$VERIFY_PREFIX" WINEARCH=win64 WINEDEBUG=-all "$WINE_BIN" wineboot -u

echo "=== 2. Installing custom 32-bit & 64-bit XInput Bridge + DXVK-macOS DLLs ==="
cp "$ROOT_DIR/Resources/win32/x64/"xinput*.dll "$VERIFY_PREFIX/drive_c/windows/system32/"
cp "$ROOT_DIR/Resources/win32/x86/"xinput*.dll "$VERIFY_PREFIX/drive_c/windows/syswow64/"
DXVK_CUR="$HOME/Library/Application Support/MacWinShell/DXVK/current"
if [ -d "$DXVK_CUR/x64" ]; then
    cp "$DXVK_CUR/x64/d3d11.dll" "$DXVK_CUR/x64/d3d10core.dll" "$VERIFY_PREFIX/drive_c/windows/system32/"
    cp "$DXVK_CUR/x32/d3d11.dll" "$DXVK_CUR/x32/d3d10core.dll" "$VERIFY_PREFIX/drive_c/windows/syswow64/"
fi

echo "=== 3. Writing simulated PS4 -> Xbox 360 state to winemu_xinput.shm ==="
python3 - "$VERIFY_PREFIX/drive_c/winemu_xinput.shm" <<'PYEOF'
import struct, sys

shm_path = sys.argv[1]
header = struct.pack("<IIBBHI16s", 0x58494E50, 1, 1, 4, 0, 42, b"\x00" * 16)
slot0 = struct.pack("<IHBBhhhhBBHHHII", 7, 0x1200, 200, 255, 16000, -12000, 0, 0, 1, 1, 0, 0, 0, 0, 0)
empty_slot = b"\x00" * 32

with open(shm_path, "wb") as f:
    f.write(header + slot0 + empty_slot * 3)
print(f"Wrote {len(header + slot0 + empty_slot * 3)} bytes to {shm_path}")
PYEOF

echo "=== 4. Running xinput_test.exe inside Wine (verifying custom XInput Bridge) ==="
WINEPREFIX="$VERIFY_PREFIX" \
WINEDEBUG=-all \
MVK_CONFIG_LOG_LEVEL=0 \
WINEMU_XINPUT_SHM='C:\winemu_xinput.shm' \
WINEDLLOVERRIDES="xinput1_3,xinput1_4,xinput9_1_0=n;winemenubuilder.exe=d" \
"$WINE_BIN" "$ROOT_DIR/Resources/win32/tests/xinput_test.exe"

echo "=== 5. Running dx11_test.exe inside Wine (verifying DirectX 11 Feature Level 11_0) ==="
WINEPREFIX="$VERIFY_PREFIX" \
WINEDEBUG=-all \
MVK_CONFIG_LOG_LEVEL=0 \
DXVK_LOG_LEVEL=warn \
WINEDLLOVERRIDES="d3d11,d3d10core=n,b;winemenubuilder.exe=d" \
"$WINE_BIN" "$ROOT_DIR/Resources/win32/tests/dx11_test.exe"

echo "=== 6. Cleaning up verification bottle ==="
WINEPREFIX="$VERIFY_PREFIX" /Applications/Wine\ Stable.app/Contents/Resources/wine/bin/wineserver -k || true
rm -rf "$VERIFY_PREFIX"
echo "=== ALL END-TO-END TESTS PASSED ==="
