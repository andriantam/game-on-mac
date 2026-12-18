import SwiftUI

struct GamesView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var wineEngine: WineEngine
    @EnvironmentObject var dxmtManager: DXMTManager
    @EnvironmentObject var steamManager: SteamManager

    @State private var showingNewBottleSheet = false
    @State private var newBottleName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection

                if let bottle = appState.selectedBottle {
                    quickSetupChecklist(for: bottle)
                    steamSection(for: bottle)
                    installedGamesSection(for: bottle)
                    customExecutableSection(for: bottle)
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showingNewBottleSheet) {
            VStack(spacing: 16) {
                Text("Create New Windows Bottle")
                    .font(.headline)
                TextField("Bottle Name (e.g. Overcooked)", text: $newBottleName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button("Cancel") { showingNewBottleSheet = false }
                    Spacer()
                    Button("Create") {
                        let trimmed = newBottleName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            _ = appState.createBottle(name: trimmed)
                            newBottleName = ""
                            showingNewBottleSheet = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newBottleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 340)
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Steam & Windows Games")
                    .font(.largeTitle.bold())
                Text("Run Steam and DirectX 11 Windows games on Apple Silicon with live PS4 → Xbox 360 controller remapping.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showingNewBottleSheet = true
            } label: {
                Label("New Bottle", systemImage: "plus")
            }
        }
    }

    private func quickSetupChecklist(for bottle: BottleConfig) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Quick Setup & One-Click Installers", systemImage: "wand.and.stars")
                        .font(.headline)
                    Spacer()
                    Button("Apply Optimal DX11 + Controller Preset") {
                        Task { await appState.applyOvercookedPreset() }
                    }
                    .buttonStyle(.bordered)
                    .disabled(wineEngine.isBusy)
                }

                Divider()

                setupRow(
                    done: bottle.isInitialized,
                    title: "1. Initialize Windows 10 Bottle",
                    subtitle: bottle.isInitialized ? "Ready at \(bottle.path)" : "Creates Wine 11.0 WoW64 prefix & installs custom XInput DLLs",
                    actionTitle: bottle.isInitialized ? "Re-sync DLLs" : "Initialize Bottle",
                    isBusy: wineEngine.isBusy
                ) {
                    Task { await appState.initializeSelectedBottle() }
                }

                setupRow(
                    done: dxmtManager.installedVersion != nil,
                    title: "2. Install DXVK-macOS (DirectX 11 → Metal 3)",
                    subtitle: dxmtManager.statusMessage,
                    actionTitle: dxmtManager.installedVersion != nil ? "Re-apply DX11" : "Download & Install DX11",
                    isBusy: dxmtManager.isDownloading
                ) {
                    Task {
                        if dxmtManager.installedVersion == nil {
                            await appState.installDXMTAndApplyToSelectedBottle()
                        } else {
                            _ = dxmtManager.installIntoBottle(bottle, log: { wineEngine.log($0) })
                        }
                    }
                }

                setupRow(
                    done: steamManager.isSteamInstalled(in: bottle),
                    title: "3. One-Click Install Windows Steam",
                    subtitle: steamManager.isSteamInstalled(in: bottle)
                        ? "Steam installed in bottle"
                        : "Initializes bottle, installs DXVK-macOS, and runs official SteamSetup.exe",
                    actionTitle: steamManager.isSteamInstalled(in: bottle) ? "Launch Steam" : "One-Click Install Steam",
                    isBusy: steamManager.isDownloadingInstaller || wineEngine.isBusy || dxmtManager.isDownloading
                ) {
                    if steamManager.isSteamInstalled(in: bottle) {
                        steamManager.launchSteam(in: bottle, wineEngine: wineEngine, dxmtDir: dxmtManager.currentDir)
                    } else {
                        Task { await appState.oneClickInstallSteam() }
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(.orange)
                        .font(.title3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("4. One-Click Install Overcooked (via Steam)").fontWeight(.medium)
                        Text("Applies DX11 + Xbox 360 bridge preset and opens Steam's official install prompt (requires owning the game on Steam).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Menu("Install Overcooked...") {
                        Button("Overcooked! 2 (AppID 728880)") {
                            Task { await appState.oneClickInstallOvercooked(appId: "728880", name: "Overcooked! 2") }
                        }
                        Button("Overcooked! All You Can Eat (AppID 1243830)") {
                            Task { await appState.oneClickInstallOvercooked(appId: "1243830", name: "Overcooked! All You Can Eat") }
                        }
                        Button("Overcooked (AppID 448510)") {
                            Task { await appState.oneClickInstallOvercooked(appId: "448510", name: "Overcooked") }
                        }
                    }
                    .disabled(!steamManager.isSteamInstalled(in: bottle) || wineEngine.isBusy)
                }
            }
            .padding(8)
        }
    }

    private func setupRow(
        done: Bool,
        title: String,
        subtitle: String,
        actionTitle: String,
        isBusy: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? .green : .orange)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isBusy {
                ProgressView()
                    .controlSize(.small)
            }
            Button(actionTitle, action: action)
                .disabled(isBusy)
        }
    }

    private func steamSection(for bottle: BottleConfig) -> some View {
        GroupBox("Steam Controls") {
            HStack(spacing: 12) {
                Button {
                    steamManager.launchSteam(in: bottle, wineEngine: wineEngine, dxmtDir: dxmtManager.currentDir)
                } label: {
                    Label("Launch Steam", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!steamManager.isSteamInstalled(in: bottle))

                Button {
                    steamManager.scanInstalledGames(in: bottle)
                } label: {
                    Label("Refresh Steam Library", systemImage: "arrow.clockwise")
                }

                Button {
                    Task {
                        if !bottle.isInitialized {
                            await appState.initializeSelectedBottle()
                        }
                        await steamManager.downloadAndRunSteamInstaller(
                            in: bottle,
                            wineEngine: wineEngine,
                            dxmtDir: dxmtManager.currentDir
                        )
                    }
                } label: {
                    Label("Run Steam Installer", systemImage: "arrow.down.circle")
                }

                Spacer()
            }
            .padding(8)
        }
    }

    private func installedGamesSection(for bottle: BottleConfig) -> some View {
        GroupBox("Installed Steam Games") {
            if steamManager.installedGames.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No installed Steam games detected yet.")
                        .foregroundStyle(.secondary)
                    Text("Sign in to Steam, install Overcooked (or any DX11 Windows game), then click 'Refresh Steam Library'.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            } else {
                VStack(spacing: 8) {
                    ForEach(steamManager.installedGames) { game in
                        HStack {
                            Image(systemName: game.isOvercooked ? "flame.fill" : "gamecontroller")
                                .foregroundStyle(game.isOvercooked ? .orange : .blue)
                            VStack(alignment: .leading) {
                                HStack(spacing: 6) {
                                    Text(game.name).fontWeight(.semibold)
                                    if game.isOvercooked {
                                        Text("Overcooked Optimized")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.orange.opacity(0.2))
                                            .foregroundStyle(.orange)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text("Steam AppID: \(game.appId)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Play") {
                                steamManager.launchGame(game, in: bottle, wineEngine: wineEngine, dxmtDir: dxmtManager.currentDir)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                        if game.id != steamManager.installedGames.last?.id {
                            Divider()
                        }
                    }
                }
                .padding(8)
            }
        }
    }

    private func customExecutableSection(for bottle: BottleConfig) -> some View {
        GroupBox("Run Any Windows Application") {
            HStack {
                Text("Launch a standalone Windows .exe installer or game inside '\(bottle.name)'.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    appState.browseAndRunExe()
                } label: {
                    Label("Run .exe...", systemImage: "folder.badge.gearshape")
                }
            }
            .padding(8)
        }
    }
}
