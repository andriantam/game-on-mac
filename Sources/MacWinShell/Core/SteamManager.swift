import Foundation

public struct SteamGame: Identifiable, Equatable, Sendable {
    public let appId: String
    public let name: String
    public let installDir: String

    public var id: String { appId }

    public var isOvercooked: Bool {
        appId == "448510" || appId == "728880" || appId == "1243830" || name.lowercased().contains("overcooked")
    }
}

@MainActor
public final class SteamManager: ObservableObject {
    @Published public var isDownloadingInstaller: Bool = false
    @Published public var installedGames: [SteamGame] = []

    public init() {}

    public func isSteamInstalled(in bottle: BottleConfig) -> Bool {
        FileManager.default.fileExists(atPath: bottle.steamExePath)
    }

    public func scanInstalledGames(in bottle: BottleConfig) {
        let steamAppsDir = (bottle.driveCPath as NSString).appendingPathComponent("Program Files (x86)/Steam/steamapps")
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: steamAppsDir) else {
            installedGames = []
            return
        }

        var found: [SteamGame] = []
        for item in items where item.hasPrefix("appmanifest_") && item.hasSuffix(".acf") {
            let fullPath = (steamAppsDir as NSString).appendingPathComponent(item)
            guard let text = try? String(contentsOfFile: fullPath, encoding: .utf8) else { continue }
            if let appId = extractACFValue(key: "appid", from: text),
               let name = extractACFValue(key: "name", from: text) {
                // Skip Steamworks Common Redistributables
                if appId == "228980" { continue }
                let installDir = extractACFValue(key: "installdir", from: text) ?? name
                found.append(SteamGame(appId: appId, name: name, installDir: installDir))
            }
        }

        // Put Overcooked titles at the top
        found.sort { a, b in
            if a.isOvercooked != b.isOvercooked {
                return a.isOvercooked
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        installedGames = found
    }

    public func downloadAndRunSteamInstaller(
        in bottle: BottleConfig,
        wineEngine: WineEngine,
        dxmtDir: URL?
    ) async {
        isDownloadingInstaller = true
        defer { isDownloadingInstaller = false }

        let downloadsDir = (bottle.driveCPath as NSString).appendingPathComponent("users/Public/Downloads")
        try? FileManager.default.createDirectory(atPath: downloadsDir, withIntermediateDirectories: true)
        let installerPath = (downloadsDir as NSString).appendingPathComponent("SteamSetup.exe")

        if !FileManager.default.fileExists(atPath: installerPath) {
            wineEngine.log("Downloading official Windows SteamSetup.exe...")
            do {
                let url = URL(string: "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe")!
                let (tmpURL, _) = try await URLSession.shared.download(from: url)
                if FileManager.default.fileExists(atPath: installerPath) {
                    try FileManager.default.removeItem(atPath: installerPath)
                }
                try FileManager.default.moveItem(at: tmpURL, to: URL(fileURLWithPath: installerPath))
                wineEngine.log("Downloaded SteamSetup.exe.")
            } catch {
                wineEngine.log("ERROR downloading SteamSetup.exe: \(error.localizedDescription)")
                return
            }
        }

        wineEngine.launchWindowsApp(
            bottle: bottle,
            executablePath: installerPath,
            arguments: [],
            workingDirectory: downloadsDir,
            dxmtDir: dxmtDir
        )
    }

    public func launchSteam(in bottle: BottleConfig, wineEngine: WineEngine, dxmtDir: URL?, extraArgs: [String] = []) {
        guard isSteamInstalled(in: bottle) else {
            wineEngine.log("Steam is not installed in bottle '\(bottle.name)' yet.")
            return
        }

        // Prevent duplicate Steam instances cleanly (wait for wineserver to finish shutting down!)
        if !extraArgs.contains("-applaunch") {
            wineEngine.killAllWineProcesses(for: bottle, wait: true)
        }

        // Always ensure --in-process-gpu shim is installed on steamwebhelper.exe (fixes Steam black window on macOS Wine)
        installWebHelperShimIfNeeded(in: bottle, wineEngine: wineEngine)

        // Disable GPU acceleration for Steam's Chromium UI (fixes black window on Wine/macOS)
        // Games launched by Steam still use full hardware-accelerated DirectX 11 (DXVK-macOS -> Metal 3).
        if let wine = wineEngine.wineBinaryPath {
            let env = wineEngine.buildEnvironment(for: bottle, dxmtDir: dxmtDir)
            Task.detached {
                WineEngine.runSyncCapture(
                    executable: wine,
                    arguments: ["reg", "add", "HKCU\\Software\\Valve\\Steam", "/v", "GPUAccelWebViewsV3", "/t", "REG_DWORD", "/d", "0", "/f"],
                    env: env
                )
                WineEngine.runSyncCapture(
                    executable: wine,
                    arguments: ["reg", "add", "HKCU\\Software\\Valve\\Steam", "/v", "H264HWAccel", "/t", "REG_DWORD", "/d", "0", "/f"],
                    env: env
                )
            }
        }

        let baseArgs = bottle.steamArgs
            .split(separator: " ")
            .map(String.init)
        if bottle.useVirtualDesktopForSteam {
            wineEngine.launchWindowsApp(
                bottle: bottle,
                executablePath: "explorer",
                arguments: ["/desktop=Steam,1280x800", "C:\\Program Files (x86)\\Steam\\steam.exe"] + baseArgs + extraArgs,
                dxmtDir: dxmtDir
            )
        } else {
            wineEngine.launchWindowsApp(
                bottle: bottle,
                executablePath: bottle.steamExePath,
                arguments: baseArgs + extraArgs,
                dxmtDir: dxmtDir
            )
        }
    }

    public func launchGame(_ game: SteamGame, in bottle: BottleConfig, wineEngine: WineEngine, dxmtDir: URL?) {
        // For Overcooked! 2, launch directly against the running Steam session so it gets DXVK dxgi+d3d11 cleanly
        if game.appId == "728880" {
            let gameDir = (bottle.driveCPath as NSString).appendingPathComponent("Program Files (x86)/Steam/steamapps/common/\(game.installDir)")
            let exePath = (gameDir as NSString).appendingPathComponent("Overcooked2.exe")
            if FileManager.default.fileExists(atPath: exePath) {
                let appIdFile = (gameDir as NSString).appendingPathComponent("steam_appid.txt")
                try? "728880\n".write(toFile: appIdFile, atomically: true, encoding: .utf8)
                wineEngine.launchWindowsApp(
                    bottle: bottle,
                    executablePath: exePath,
                    arguments: ["-screen-fullscreen", "0", "-screen-width", "1280", "-screen-height", "720"],
                    workingDirectory: gameDir,
                    dxmtDir: dxmtDir
                )
                return
            }
        }
        launchSteam(in: bottle, wineEngine: wineEngine, dxmtDir: dxmtDir, extraArgs: ["-applaunch", game.appId])
    }

    public func installSteamGame(appId: String, name: String, in bottle: BottleConfig, wineEngine: WineEngine, dxmtDir: URL?) {
        guard isSteamInstalled(in: bottle) else {
            wineEngine.log("Steam must be installed first before installing \(name) (AppID \(appId)).")
            return
        }
        wineEngine.log("Opening official Steam install dialog for \(name) (steam://install/\(appId))...")
        launchSteam(in: bottle, wineEngine: wineEngine, dxmtDir: dxmtDir, extraArgs: ["steam://install/\(appId)"])
    }

    private func installWebHelperShimIfNeeded(in bottle: BottleConfig, wineEngine: WineEngine) {
        guard let win32Dir = AppPaths.win32ResourcesDir else { return }
        let shimSrc = win32Dir.appendingPathComponent("steam_helper/steamwebhelper_shim.exe")
        let fm = FileManager.default
        guard fm.fileExists(atPath: shimSrc.path) else { return }

        let cefDir = (bottle.driveCPath as NSString).appendingPathComponent("Program Files (x86)/Steam/bin/cef/cef.win64")
        let targetExe = (cefDir as NSString).appendingPathComponent("steamwebhelper.exe")
        let realExe = (cefDir as NSString).appendingPathComponent("steamwebhelper_real.exe")
        guard fm.fileExists(atPath: targetExe) else { return }

        // If targetExe is > 500KB, it's the real Steam binary (either first run or overwritten by a Steam update)
        let targetSize = (try? fm.attributesOfItem(atPath: targetExe)[.size] as? NSNumber)?.intValue ?? 0
        if targetSize > 500_000 {
            do {
                if fm.fileExists(atPath: realExe) {
                    try fm.removeItem(atPath: realExe)
                }
                try fm.moveItem(atPath: targetExe, toPath: realExe)
                try fm.copyItem(atPath: shimSrc.path, toPath: targetExe)
                wineEngine.log("Installed --in-process-gpu shim on steamwebhelper.exe.")
            } catch {
                wineEngine.log("Warning: failed to install steamwebhelper shim: \(error.localizedDescription)")
            }
        }
    }

    private func extractACFValue(key: String, from text: String) -> String? {
        let pattern = "\"\(key)\"\\s+\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let valRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[valRange])
    }
}
