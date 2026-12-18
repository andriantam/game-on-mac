# game-on-mac

**Play Windows & Steam games on Mac (Apple Silicon M1/M2/M3/M4)** — a free, open-source macOS SwiftUI app (`MacWinShell`) for **Mac gaming** with one-click Windows Steam setup, **DirectX 11 → Metal 3** acceleration (**DXVK-macOS**), and a custom **120Hz live Bluetooth PS4 (DualShock 4) → Virtual Xbox 360 (XInput)** controller bridge.

Built as a lightweight, actively maintained open-source **Wine** shell (and a native SwiftUI alternative to archived wrappers like Whisky) for running Windows PC games — including **Overcooked! 2**, **Overcooked! All You Can Eat**, and other DirectX 9/10/11 Steam and `.exe` titles — directly on macOS.

> **Legal & Open-Source Notice**  
> This repository contains **only the open-source shell, controller bridge, and Vulkan/Steam shims**. It does **not** include or redistribute Steam, Overcooked, or any proprietary game binaries.  
> - **One-Click Install Steam** downloads the official `SteamSetup.exe` directly from Valve's CDN (`cdn.akamai.steamstatic.com`).  
> - **One-Click Install Overcooked** triggers Steam's official `steam://install/<AppID>` prompt inside your bottle — you must sign into Steam and own the game on your account.

---

## Features

- **Multi-Bottle Wine Management**: Create isolated Windows 10 (64-bit WoW64) Wine prefixes stored in `~/Library/Application Support/MacWinShell/Bottles/`.
- **One-Click Installers**:
  - **One-Click Install Steam**: Initializes the bottle, downloads/applies DXVK-macOS, and runs the official Windows Steam installer.
  - **One-Click Install Overcooked (via Steam)**: Applies the optimal DX11 + XInput controller preset and opens Steam's official install prompt for **Overcooked! 2**, **Overcooked! All You Can Eat**, or **Overcooked**.
- **Generic Windows & Steam Game Support**:
  - Automatically scans your bottle's Steam library (`steamapps/appmanifest_*.acf`) and launches any installed Steam game.
  - Run any standalone Windows `.exe` installer or game directly inside a bottle.
- **DirectX 11 → Metal 3 Acceleration**:
  - Automatically downloads and installs [DXVK-macOS](https://github.com/Gcenx/DXVK-macOS) (`d3d11.dll`, `d3d10core.dll`, `d3d9.dll`, `dxgi.dll`) for both 64-bit and 32-bit games.
  - Includes a custom MoltenVK ICD proxy (`macos/mvk_proxy/mvk_fix32.c`) to fix 32-bit DX11 external memory issues on Apple Silicon.
  - Automatically detects Apple's **D3DMetal** if Game Porting Toolkit is installed.
- **Steam Black-Window Fix**: Automatically injects a lightweight `--in-process-gpu` shim (`win32/steam_helper/steamwebhelper_shim.c`) and disables Chromium GPU acceleration in the Wine registry so the Steam UI renders reliably while games keep full hardware DX11 acceleration.
- **Live 120Hz Bluetooth PS4 → Xbox 360 Controller Bridge**:
  - Custom 32-bit & 64-bit Windows `xinput1_3.dll`, `xinput1_4.dll`, and `xinput9_1_0.dll` backed by shared memory (`C:\winemu_xinput.shm`).
  - Remap buttons, swap/invert sticks, adjust deadzones, and switch profiles **live while a game is running** (up to 4 players, with rumble support).
  - Suppresses Wine's raw HID passthrough to eliminate double-input / duplicate-controller bugs in co-op games like Overcooked.

---

## Screenshots

### 1. Steam & Windows Games (One-Click Installers & Library)
![Steam & Windows Games](docs/screenshots/01-games-and-steam.png)

### 2. Bluetooth PS4 → Xbox 360 Live Remapper
![PS4 to Xbox 360 Live Remapper](docs/screenshots/02-controller-remapper.png)

### 3. DirectX 11 & Bottle Settings
![DirectX 11 and Bottle Settings](docs/screenshots/03-graphics-and-bottle.png)

### 4. Console & Wine Logs
![Console and Wine Logs](docs/screenshots/04-console-logs.png)

---

## Compatibility (Play Windows Games on Mac)

**game-on-mac** works as a general-purpose launcher to run Windows and Steam games on Apple Silicon Macs:

| Category | Support | Notes |
| --- | --- | --- |
| **DirectX 9 / 10 / 11 games** | Supported | Translated via DXVK-macOS → MoltenVK → Metal 3 (Feature Level `11_0`). |
| **Steam games** | Supported | Auto-detected from `steamapps` and launched via `-applaunch <AppID>`. |
| **Standalone `.exe` games & installers** | Supported | Use **Run .exe...** in the Games tab. |
| **Local Co-op / Controller games (1–4 players)** | Supported | Live XInput bridge works for any XInput-compatible game. |
| **DirectX 12 games** | Partial | Requires Apple Game Porting Toolkit (`D3DMetal.framework`) installed. |
| **Kernel Anti-Cheat multiplayer** | Not Supported | Games using Vanguard, EAC/BattlEye kernel drivers, or Ricochet will not run under Wine. |

---

## Installation (Build from Source)

### Prerequisites

- **macOS 14.0 (Sonoma) or later** on **Apple Silicon (M1/M2/M3/M4)**
- **Xcode Command Line Tools**:
  ```bash
  xcode-select --install
  ```
- **Homebrew** packages:
  1. **Wine** (choose `wine-stable` or `wine-staging`):
     ```bash
     brew install --cask wine-stable
     ```
  2. **MinGW-w64** (to cross-compile the open-source Windows XInput DLLs, Steam shim, and diagnostic `.exe` tools):
     ```bash
     brew install mingw-w64
     ```

### Build & Bundle `MacWinShell.app`

```bash
git clone https://github.com/andriantam/game-on-mac.git
cd game-on-mac
./scripts/bundle_app.sh
```

This script automatically:
1. Cross-compiles the 32-bit & 64-bit XInput bridge DLLs, `steamwebhelper_shim.exe`, and diagnostic tools (`dx11_test.exe`, `xinput_test.exe`).
2. Compiles the macOS MoltenVK 32-bit DX11 proxy (`libMoltenVK_macwinshell.dylib`).
3. Compiles the SwiftUI app and packages `build/MacWinShell.app`.

Launch the app:
```bash
open build/MacWinShell.app
```
(Optionally drag `build/MacWinShell.app` into `/Applications`.)

---

## Usage Guide

### Step 1: One-Click Install Steam
1. Open **MacWinShell** and go to **Steam & Games**.
2. Click **One-Click Install Steam**.
   - MacWinShell automatically initializes your Windows 10 Wine bottle, installs the custom XInput DLLs, downloads **DXVK-macOS**, and launches Valve's official `SteamSetup.exe`.
3. Complete the standard Steam setup wizard and sign in to your Steam account.

### Step 2: Install Overcooked (or Any Other Steam Game)
- **For Overcooked**: Click **Install Overcooked...** in Step 4 and choose:
  - **Overcooked! 2** (`AppID 728880`)
  - **Overcooked! All You Can Eat** (`AppID 1243830`)
  - **Overcooked** (`AppID 448510`)
  
  This applies the optimal DX11 + XInput controller preset and opens Steam's official install prompt for the selected game.
- **For Any Other Game**: Install any game inside Steam as usual, then click **Refresh Steam Library** in MacWinShell. Click **Play** next to any detected game, or use **Run .exe...** for non-Steam games.

### Step 3: Connect & Remap PS4 Controllers
1. Put your DualShock 4 into pairing mode (hold **Share + PS** until the light bar flashes) and pair it in **macOS System Settings → Bluetooth**.
2. Open the **PS4 → Xbox Remapper** tab in MacWinShell.
3. Click **Rescan Bluetooth** if needed — your controller appears in Slots 1–4.
4. Remap any button, adjust deadzones, swap/invert sticks, or save custom presets. **All changes apply immediately at 120Hz with zero game restart.**

---

## Settings Reference

Open the **DirectX 11 & Bottle** tab to customize per-bottle settings:

| Setting | Default | Description |
| --- | --- | --- |
| **DirectX 11 Backend** | `DXVK-macOS` | Translates DX9/10/11 to Metal 3 via MoltenVK. Switch to **WineD3D** only if a specific older game has rendering glitches with DXVK. |
| **Enable Live Virtual Xbox 360 XInput Bridge** | `On` | Routes Bluetooth controllers through MacWinShell's custom `xinput*.dll` shared-memory bridge. |
| **Disable Wine Raw HID Passthrough** | `On` | Disables `winebus` raw HID/SDL passthrough so games don't see both the raw PS4 controller and the virtual Xbox 360 controller (fixes duplicate players in Overcooked). |
| **Show Apple Metal Performance HUD** | `Off` | Enables `MTL_HUD_ENABLED=1` to show live FPS, frame time, and GPU stats on screen. |
| **Enable ESync** | `On` | Reduces Wine CPU synchronization overhead for smoother frame rates. |
| **Run Steam inside Wine Virtual Desktop** | `Off` | Launches Steam inside a `1280×800` Wine explorer window. Enable if Steam's native window fails to appear on your macOS version. |
| **Retina High-DPI Mode** | `Off` | Enables sharp native Retina scaling in Wine (`RetinaMode=Y`). Keep off for better performance in 3D games. |
| **Steam Launch Arguments** | `-cef-disable-gpu -cef-disable-gpu-compositing -cef-disable-sandbox -noverifyfiles` | Disables Chromium GPU compositing for Steam's UI while keeping full GPU acceleration for games. |

---

## Troubleshooting

### Steam opens as a black or blank window
- Make sure **Steam Launch Arguments** still includes `-cef-disable-gpu -cef-disable-gpu-compositing -cef-disable-sandbox`.
- MacWinShell automatically installs `steamwebhelper_shim.exe` on every launch. If Steam just updated itself, click **Kill All Wine Processes** (in **DirectX 11 & Bottle** or **Console & Logs**) and launch Steam again.
- If the issue persists, toggle **Run Steam inside Wine Virtual Desktop (1280×800)** on.

### Duplicate controllers / one controller moves two characters
- Go to **DirectX 11 & Bottle** and make sure **Disable Wine Raw HID Passthrough** is checked.
- Restart the game (and Steam if needed) so `winebus` picks up the registry change.

### Controller isn't responding in-game
1. Open **PS4 → Xbox Remapper** and confirm the top-right pill says **XInput Bridge Active (120Hz)** and buttons highlight live under **Live Slot 1 Output**.
2. Click **Run XInput Bridge Test** at the bottom of the Remapper tab — it should report `Slot 0 CONNECTED`.
3. If `xinput1_4.dll` fails to load, go to **DirectX 11 & Bottle** and click **Re-install XInput DLLs**.

### DirectX 11 crash or low FPS
1. Open **DirectX 11 & Bottle** and click **Run DirectX 11 Test**.
2. Confirm the output shows `SUCCESS! Feature Level: 11_0` and your Apple GPU adapter.
3. If DXVK-macOS isn't installed or got overwritten, click **Re-install DXVK-macOS**.

### "Wine binary not found"
- Install Wine via Homebrew (`brew install --cask wine-stable` or `wine-staging`), then relaunch MacWinShell.
- MacWinShell automatically searches `/Applications/Wine Stable.app`, `/Applications/Wine Staging.app`, `/Applications/Wine Crossover.app`, `/Applications/Game Porting Toolkit.app`, and `/opt/homebrew/bin/wine`.

### Game or Steam won't close / hangs in background
- Click **Stop Wine** in the toolbar or **Kill All Wine Processes** in **Console & Logs** (runs `wineserver -k` cleanly for the active bottle).

### Inspecting Logs
- Live logs are shown in **Console & Logs** and persisted to `~/Library/Application Support/MacWinShell/Logs/macwinshell.log`.

---

## Project Structure

```text
├── Package.swift                      # Swift Package manifest (macOS 14+)
├── Sources/MacWinShell/
│   ├── MacWinShellApp.swift           # App entrypoint
│   ├── AppState.swift                 # Bottle state, presets, one-click installers
│   ├── Core/
│   │   ├── BottleConfig.swift         # Bottle config & AppPaths
│   │   ├── WineEngine.swift           # Wine detection, env, registry, process runner
│   │   ├── DXMTManager.swift          # DXVK-macOS downloader & installer
│   │   └── SteamManager.swift         # Steam installer, shim, library scanner & launcher
│   ├── Controller/
│   │   ├── ControllerManager.swift    # 120Hz GCController polling & rumble
│   │   ├── ControllerMapping.swift    # PS4 -> Xbox 360 profiles & deadzones
│   │   └── SHMBridge.swift            # Shared-memory writer (winemu_xinput.shm)
│   └── UI/                            # SwiftUI views for all 4 tabs
├── win32/
│   ├── xinput_bridge/                 # C source for 32/64-bit xinput*.dll
│   ├── steam_helper/                  # C source for steamwebhelper --in-process-gpu shim
│   └── tests/                         # C source for dx11_test.exe & xinput_test.exe
├── macos/mvk_proxy/                   # C source for MoltenVK 32-bit DX11 ICD proxy
├── scripts/
│   ├── build_xinput_dlls.sh           # Cross-compiles Win32 DLLs/shims & macOS proxy
│   ├── bundle_app.sh                  # Builds release MacWinShell.app bundle
│   └── verify_e2e.sh                  # Automated end-to-end Wine DX11 + XInput test
└── docs/screenshots/                  # README UI screenshots
```

---

## License

Licensed under the [MIT License](LICENSE).  
Built on top of open-source projects including [Wine](https://www.winehq.org/), [DXVK-macOS](https://github.com/Gcenx/DXVK-macOS), and [MoltenVK](https://github.com/KhronosGroup/MoltenVK).
