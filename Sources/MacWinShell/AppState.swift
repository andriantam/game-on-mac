import Foundation
import AppKit

@MainActor
public final class AppState: ObservableObject {
    @Published public var bottles: [BottleConfig] = []
    @Published public var selectedBottleID: UUID?
    @Published public var dx11TestOutput: String = ""
    @Published public var xinputTestOutput: String = ""

    public let wineEngine = WineEngine()
    public let dxmtManager = DXMTManager()
    public let steamManager = SteamManager()
    public let controllerManager = ControllerManager()

    public init() {
        loadBottles()
        if let bottle = selectedBottle {
            controllerManager.attachToBottle(bottle)
            steamManager.scanInstalledGames(in: bottle)
        }
    }

    public var selectedBottle: BottleConfig? {
        get {
            bottles.first(where: { $0.id == selectedBottleID }) ?? bottles.first
        }
        set {
            guard let updated = newValue,
                  let idx = bottles.firstIndex(where: { $0.id == updated.id }) else { return }
            bottles[idx] = updated
            saveBottles()
            controllerManager.attachToBottle(updated)
        }
    }

    public func selectBottle(_ id: UUID) {
        selectedBottleID = id
        if let bottle = selectedBottle {
            controllerManager.attachToBottle(bottle)
            steamManager.scanInstalledGames(in: bottle)
        }
    }

    public func createBottle(name: String) -> BottleConfig {
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        let path = AppPaths.bottlesDir.appendingPathComponent(safeName).path
        let bottle = BottleConfig(name: name, path: path)
        bottles.append(bottle)
        selectedBottleID = bottle.id
        saveBottles()
        controllerManager.attachToBottle(bottle)
        return bottle
    }

    public func initializeSelectedBottle() async {
        guard let bottle = selectedBottle else { return }
        let ok = await wineEngine.initializeBottle(bottle, dxmtDir: dxmtManager.currentDir)
        if ok {
            if !wineEngine.hasD3DMetal, DXMTManager.isDXMTPresent(at: dxmtManager.currentDir) {
                _ = dxmtManager.installIntoBottle(bottle, log: { [weak self] msg in
                    self?.wineEngine.log(msg)
                })
            }
            controllerManager.attachToBottle(bottle)
            steamManager.scanInstalledGames(in: bottle)
            objectWillChange.send()
        }
    }

    public func installDXMTAndApplyToSelectedBottle() async {
        let ok = await dxmtManager.downloadAndInstallLatest(log: { [weak self] msg in
            self?.wineEngine.log(msg)
        })
        if ok, let bottle = selectedBottle, bottle.isInitialized {
            _ = dxmtManager.installIntoBottle(bottle, log: { [weak self] msg in
                self?.wineEngine.log(msg)
            })
        }
    }

    public func applyOvercookedPreset() async {
        guard var bottle = selectedBottle else { return }
        bottle.graphicsBackend = .dxmt
        bottle.enableXInputBridge = true
        bottle.disableWineRawHID = true
        bottle.enableESync = true
        selectedBottle = bottle

        if !bottle.isInitialized {
            await initializeSelectedBottle()
        } else {
            _ = wineEngine.installXInputBridgeDLLs(into: bottle)
            await wineEngine.applyHIDSettings(for: bottle, dxmtDir: dxmtManager.currentDir)
            if !wineEngine.hasD3DMetal, DXMTManager.isDXMTPresent(at: dxmtManager.currentDir) {
                _ = dxmtManager.installIntoBottle(bottle, log: { [weak self] msg in
                    self?.wineEngine.log(msg)
                })
            }
        }
        controllerManager.attachToBottle(bottle)
        wineEngine.log("Applied optimal DX11 + XInput gaming preset (DXVK-macOS + Live Virtual Xbox 360 Bridge + No Double-Input).")
    }

    public func oneClickInstallSteam() async {
        guard let bottle = selectedBottle else { return }
        if !bottle.isInitialized {
            await initializeSelectedBottle()
        }
        if !wineEngine.hasD3DMetal && !DXMTManager.isDXMTPresent(at: dxmtManager.currentDir) {
            await installDXMTAndApplyToSelectedBottle()
        } else if !wineEngine.hasD3DMetal {
            _ = dxmtManager.installIntoBottle(bottle, log: { [weak self] msg in
                self?.wineEngine.log(msg)
            })
        }
        await steamManager.downloadAndRunSteamInstaller(
            in: bottle,
            wineEngine: wineEngine,
            dxmtDir: dxmtManager.currentDir
        )
    }

    public func oneClickInstallOvercooked(appId: String, name: String) async {
        guard selectedBottle != nil else { return }
        await applyOvercookedPreset()
        guard let updatedBottle = selectedBottle else { return }
        steamManager.installSteamGame(
            appId: appId,
            name: name,
            in: updatedBottle,
            wineEngine: wineEngine,
            dxmtDir: dxmtManager.currentDir
        )
    }

    public func runDX11Diagnostic() async {
        guard let bottle = selectedBottle else { return }
        if !bottle.isInitialized {
            await initializeSelectedBottle()
        }
        let res = await wineEngine.runDiagnosticExe(bottle: bottle, exeName: "dx11_test.exe", dxmtDir: dxmtManager.currentDir)
        dx11TestOutput = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func runXInputDiagnostic() async {
        guard let bottle = selectedBottle else { return }
        if !bottle.isInitialized {
            await initializeSelectedBottle()
        }
        controllerManager.attachToBottle(bottle)
        controllerManager.pollOnce()
        let res = await wineEngine.runDiagnosticExe(bottle: bottle, exeName: "xinput_test.exe", dxmtDir: dxmtManager.currentDir)
        xinputTestOutput = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func openBottleFolderInFinder() {
        guard let bottle = selectedBottle else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: bottle.path))
    }

    public func launchWinecfg() {
        guard let bottle = selectedBottle else { return }
        wineEngine.launchWindowsApp(bottle: bottle, executablePath: "winecfg", dxmtDir: dxmtManager.currentDir)
    }

    public func browseAndRunExe() {
        guard let bottle = selectedBottle else { return }
        let panel = NSOpenPanel()
        panel.title = "Select Windows Executable (.exe)"
        panel.allowedContentTypes = [.exe]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            wineEngine.launchWindowsApp(bottle: bottle, executablePath: url.path, dxmtDir: dxmtManager.currentDir)
        }
    }

    private func loadBottles() {
        if let data = try? Data(contentsOf: AppPaths.bottlesConfigURL),
           var decoded = try? JSONDecoder().decode([BottleConfig].self, from: data),
           !decoded.isEmpty {
            var migrated = false
            for i in decoded.indices {
                if decoded[i].steamArgs == "-no-cef-sandbox -noverifyfiles" {
                    decoded[i].steamArgs = "-cef-disable-gpu -cef-disable-gpu-compositing -cef-disable-sandbox -noverifyfiles"
                    migrated = true
                }
            }
            bottles = decoded
            selectedBottleID = decoded.first?.id
            if migrated { saveBottles() }
            return
        }

        let defaultPath = AppPaths.bottlesDir.appendingPathComponent("SteamGaming").path
        let defaultBottle = BottleConfig(name: "Steam Gaming", path: defaultPath)
        bottles = [defaultBottle]
        selectedBottleID = defaultBottle.id
        saveBottles()
    }

    private func saveBottles() {
        if let data = try? JSONEncoder().encode(bottles) {
            try? data.write(to: AppPaths.bottlesConfigURL)
        }
    }
}
