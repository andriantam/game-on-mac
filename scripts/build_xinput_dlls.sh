#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT_DIR/Resources/win32"

mkdir -p "$OUT_DIR/x64" "$OUT_DIR/x86" "$OUT_DIR/tests"

echo "Building 64-bit XInput bridge DLL..."
x86_64-w64-mingw32-gcc -O2 -Wall -Wextra -shared \
    "$ROOT_DIR/win32/xinput_bridge/xinput_bridge.c" \
    "$ROOT_DIR/win32/xinput_bridge/xinput.def" \
    -o "$OUT_DIR/x64/xinput1_4.dll" \
    -Wl,--enable-stdcall-fixup -lkernel32

cp "$OUT_DIR/x64/xinput1_4.dll" "$OUT_DIR/x64/xinput1_3.dll"
cp "$OUT_DIR/x64/xinput1_4.dll" "$OUT_DIR/x64/xinput9_1_0.dll"

echo "Building 32-bit XInput bridge DLL..."
i686-w64-mingw32-gcc -O2 -Wall -Wextra -shared \
    "$ROOT_DIR/win32/xinput_bridge/xinput_bridge.c" \
    "$ROOT_DIR/win32/xinput_bridge/xinput.def" \
    -o "$OUT_DIR/x86/xinput1_4.dll" \
    -Wl,--kill-at,--enable-stdcall-fixup -lkernel32

cp "$OUT_DIR/x86/xinput1_4.dll" "$OUT_DIR/x86/xinput1_3.dll"
cp "$OUT_DIR/x86/xinput1_4.dll" "$OUT_DIR/x86/xinput9_1_0.dll"

echo "Building Windows verification harnesses..."
x86_64-w64-mingw32-gcc -O2 -Wall -Wextra \
    "$ROOT_DIR/win32/tests/xinput_test.c" \
    -o "$OUT_DIR/tests/xinput_test.exe"

x86_64-w64-mingw32-gcc -O2 -Wall -Wextra \
    "$ROOT_DIR/win32/tests/dx11_test.c" \
    -o "$OUT_DIR/tests/dx11_test.exe" -ldxguid -luuid

i686-w64-mingw32-gcc -O2 -Wall -Wextra \
    "$ROOT_DIR/win32/tests/dx11_test.c" \
    -o "$OUT_DIR/tests/dx11_test_x86.exe" -ldxguid -luuid

echo "Building Steam --in-process-gpu webhelper shim..."
mkdir -p "$OUT_DIR/steam_helper"
x86_64-w64-mingw32-gcc -O2 -Wall -Wextra -municode -mwindows \
    "$ROOT_DIR/win32/steam_helper/steamwebhelper_shim.c" \
    -o "$OUT_DIR/steam_helper/steamwebhelper_shim.exe"

echo "Building macOS MoltenVK 32-bit DX11 ICD proxy..."
MACOS_OUT="$ROOT_DIR/Resources/macos"
mkdir -p "$MACOS_OUT"
clang -arch x86_64 -O2 -shared \
    "$ROOT_DIR/macos/mvk_proxy/mvk_fix32.c" \
    -o "$MACOS_OUT/libMoltenVK_macwinshell.dylib"
codesign --force -s - "$MACOS_OUT/libMoltenVK_macwinshell.dylib"

echo "Built all Windows DLLs, shims, and macOS Vulkan proxy"
ls -lh "$OUT_DIR/x64" "$OUT_DIR/x86" "$OUT_DIR/tests"
