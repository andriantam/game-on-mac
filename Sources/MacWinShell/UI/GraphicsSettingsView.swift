import SwiftUI

struct GraphicsSettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var wineEngine: WineEngine
    @EnvironmentObject var dxmtManager: DXMTManager

    @State private var isTestingDX11 = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DirectX 11 & Bottle Settings")
                        .font(.largeTitle.bold())
                    Text("Configure DirectX 11 → Apple Metal (DXMT), performance toggles, and Wine bottle tools.")
                        .foregroundStyle(.secondary)
                }

                if let bottle = appState.selectedBottle {
                    dxmtSection(for: bottle)
                    bottleOptionsSection(for: bottle)
                    dx11VerificationSection
                    toolsSection(for: bottle)
                }
            }
            .padding(24)
        }
    }

    private func dxmtSection(for bottle: BottleConfig) -> some View {
        GroupBox("DirectX 11 Translation Layer (DXVK-macOS → MoltenVK → Metal 3)") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dxmtManager.statusMessage)
                            .fontWeight(.semibold)
                        Text("DXVK-macOS is 100% free & open-source. It translates DirectX 11 (Feature Level 11_0) to Metal 3 on Apple Silicon with async shader compilation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if dxmtManager.isDownloading {
                        ProgressView().controlSize(.small)
                    }
                    Button(dxmtManager.installedVersion == nil ? "Download & Install DXVK-macOS" : "Re-install DXVK-macOS") {
                        Task { await appState.installDXMTAndApplyToSelectedBottle() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(dxmtManager.isDownloading)
                }

                Divider()

                Picker("DirectX 11 Backend", selection: Binding(
                    get: { bottle.graphicsBackend },
                    set: { newBackend in
                        var updated = bottle
                        updated.graphicsBackend = newBackend
                        appState.selectedBottle = updated
                    }
                )) {
                    ForEach(GraphicsBackend.allCases) { backend in
                        Text(backend.displayName).tag(backend)
                    }
                }
                .pickerStyle(.radioGroup)
            }
            .padding(8)
        }
    }

    private func bottleOptionsSection(for bottle: BottleConfig) -> some View {
        GroupBox("Runtime & Controller Integration") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enable Live Virtual Xbox 360 XInput Bridge", isOn: Binding(
                    get: { bottle.enableXInputBridge },
                    set: { val in
                        var updated = bottle
                        updated.enableXInputBridge = val
                        appState.selectedBottle = updated
                    }
                ))

                Toggle("Disable Wine Raw HID Passthrough (prevents duplicate controllers in Overcooked)", isOn: Binding(
                    get: { bottle.disableWineRawHID },
                    set: { val in
                        var updated = bottle
                        updated.disableWineRawHID = val
                        appState.selectedBottle = updated
                        Task { await wineEngine.applyHIDSettings(for: updated, dxmtDir: dxmtManager.currentDir) }
                    }
                ))

                Toggle("Show Apple Metal Performance HUD (FPS / GPU overlay)", isOn: Binding(
                    get: { bottle.enableMetalHUD },
                    set: { val in
                        var updated = bottle
                        updated.enableMetalHUD = val
                        appState.selectedBottle = updated
                    }
                ))

                Toggle("Enable ESync (recommended for lower CPU overhead)", isOn: Binding(
                    get: { bottle.enableESync },
                    set: { val in
                        var updated = bottle
                        updated.enableESync = val
                        appState.selectedBottle = updated
                    }
                ))

                Toggle("Run Steam inside Wine Virtual Desktop (1280×800 — fixes macOS black window)", isOn: Binding(
                    get: { bottle.useVirtualDesktopForSteam },
                    set: { val in
                        var updated = bottle
                        updated.useVirtualDesktopForSteam = val
                        appState.selectedBottle = updated
                    }
                ))

                Toggle("Retina High-DPI Mode", isOn: Binding(
                    get: { bottle.retinaMode },
                    set: { val in
                        var updated = bottle
                        updated.retinaMode = val
                        appState.selectedBottle = updated
                        Task { await wineEngine.applyRetinaSetting(for: updated, dxmtDir: dxmtManager.currentDir) }
                    }
                ))

                HStack {
                    Text("Steam Launch Arguments:")
                    TextField("-no-cef-sandbox -noverifyfiles", text: Binding(
                        get: { bottle.steamArgs },
                        set: { val in
                            var updated = bottle
                            updated.steamArgs = val
                            appState.selectedBottle = updated
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                }
            }
            .padding(8)
        }
    }

    private var dx11VerificationSection: some View {
        GroupBox("DirectX 11 Verification") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Creates a real D3D11 hardware device inside Wine and reports Feature Level & Apple GPU adapter.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(isTestingDX11 ? "Testing..." : "Run DirectX 11 Test") {
                        isTestingDX11 = true
                        Task {
                            await appState.runDX11Diagnostic()
                            isTestingDX11 = false
                        }
                    }
                    .disabled(isTestingDX11)
                }

                if !appState.dx11TestOutput.isEmpty {
                    Text(appState.dx11TestOutput)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(8)
        }
    }

    private func toolsSection(for bottle: BottleConfig) -> some View {
        GroupBox("Bottle Maintenance") {
            HStack(spacing: 12) {
                Button("Open Bottle in Finder") {
                    appState.openBottleFolderInFinder()
                }
                Button("Open winecfg") {
                    appState.launchWinecfg()
                }
                Button("Re-install XInput DLLs") {
                    _ = wineEngine.installXInputBridgeDLLs(into: bottle)
                }
                Spacer()
                Button("Kill All Wine Processes", role: .destructive) {
                    wineEngine.killAllWineProcesses(for: bottle)
                }
            }
            .padding(8)
        }
    }
}
