import Foundation

@MainActor
public final class WineEngine: ObservableObject {
    @Published public var wineBinaryPath: String?
    @Published public var wineserverBinaryPath: String?
    @Published public var wineVersionString: String = "Checking..."
    @Published public var hasD3DMetal: Bool = false
    @Published public var isCrossOverEngine: Bool = false
    @Published public var logs: [String] = []
    @Published public var activeProcessCount: Int = 0
    @Published public var isBusy: Bool = false

    private var runningProcesses: [Process] = []
    private let maxLogLines = 600

    public init() {
        detectWine()
    }

    public func detectWine() {
        let cx24App = AppPaths.appSupportDir.appendingPathComponent("Engine/WineCX24.app").path
        let cx24Wine = (cx24App as NSString).appendingPathComponent("Contents/SharedSupport/wine/bin/wine")
        let candidates = [
            cx24Wine,
            "/Applications/Wine Crossover.app/Contents/Resources/wine/bin/wine",
            "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wine",
            "/opt/homebrew/bin/wine",
            "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine",
            "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64",
            "/opt/homebrew/bin/wine64",
            "/usr/local/bin/wine"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            wineBinaryPath = path
            let dir = (path as NSString).deletingLastPathComponent
            let srv = (dir as NSString).appendingPathComponent("wineserver")
            if FileManager.default.isExecutableFile(atPath: srv) {
                wineserverBinaryPath = srv
            } else if FileManager.default.isExecutableFile(atPath: "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wineserver") {
                wineserverBinaryPath = "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wineserver"
            } else if FileManager.default.isExecutableFile(atPath: "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wineserver") {
                wineserverBinaryPath = "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wineserver"
            } else if FileManager.default.isExecutableFile(atPath: "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wineserver") {
                wineserverBinaryPath = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wineserver"
            }
            break
        }

        isCrossOverEngine = (wineBinaryPath?.contains("WineCX24.app") == true) || (wineBinaryPath?.contains("Wine Crossover.app") == true)
        hasD3DMetal = (wineBinaryPath?.contains("Game Porting Toolkit") == true) && FileManager.default.fileExists(
            atPath: "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external/D3DMetal.framework"
        )

        if let wine = wineBinaryPath {
            let env = baseRuntimeEnvironment()
            Task {
                let ver = await Task.detached {
                    Self.runSyncCapture(executable: wine, arguments: ["--version"], env: env)
                }.value
                self.wineVersionString = ver.output.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else {
            wineVersionString = "Not Found (install wine-stable via Homebrew)"
        }
    }

    private func baseRuntimeEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let cx24App = AppPaths.appSupportDir.appendingPathComponent("Engine/WineCX24.app").path
        if wineBinaryPath?.hasPrefix(cx24App) == true {
            let fw = "\(cx24App)/Contents/Frameworks"
            let wlib = "\(cx24App)/Contents/SharedSupport/wine/lib"
            let wlib64 = "\(cx24App)/Contents/SharedSupport/wine/lib64"
            env["DYLD_FALLBACK_LIBRARY_PATH"] = "\(fw):\(wlib):\(wlib64):/usr/lib"
        }
        return env
    }

    public func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let stamped = "[\(formatter.string(from: Date()))] \(message)"
        logs.append(stamped)
        if logs.count > maxLogLines {
            logs.removeFirst(logs.count - maxLogLines)
        }
        let lineData = Data((stamped + "\n").utf8)
        let logURL = AppPaths.logFileURL
        if FileManager.default.fileExists(atPath: logURL.path),
           let handle = try? FileHandle(forWritingTo: logURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: lineData)
            try? handle.close()
        } else {
            try? lineData.write(to: logURL)
        }
    }

    public func clearLogs() {
        logs.removeAll()
    }

    public func buildEnvironment(for bottle: BottleConfig, dxmtDir: URL?) -> [String: String] {
        var env = baseRuntimeEnvironment()
        env["WINEPREFIX"] = bottle.path
        env["WINEARCH"] = "win64"
        env["WINEDEBUG"] = "-all,err+macdrv,err+win,err+d3d,err+wgl,err+module,err+loaddll"
        env["WINEMU_XINPUT_SHM"] = "C:\\winemu_xinput.shm"

        var overrides: [String] = ["winemenubuilder.exe=d", "gameoverlayrenderer,gameoverlayrenderer64=d"]
        if bottle.enableXInputBridge {
            overrides.append("xinput1_3,xinput1_4,xinput9_1_0=n")
        }

        if hasD3DMetal {
            // Game Porting Toolkit ships Apple's D3DMetal (DirectX 11.1 & 12 -> Metal 3) as Wine builtins
            overrides.append("d3d11,dxgi,d3d10core=b")
        } else if bottle.graphicsBackend == .dxmt, let dxmt = dxmtDir, DXMTManager.isDXMTPresent(at: dxmt) {
            // Note: dxgi override is controlled via Wine registry (native for games, builtin for steam/steamwebhelper)
            overrides.append("d3d11,d3d10core,d3d9=n,b")
            env["DXVK_ASYNC"] = "1"
            env["DXVK_LOG_LEVEL"] = "warn"
            env["MVK_CONFIG_LOG_LEVEL"] = "0"
            env["MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS"] = "1"
            let cx24App = AppPaths.appSupportDir.appendingPathComponent("Engine/WineCX24.app").path
            let cxICD = "\(cx24App)/Contents/Resources/vulkan/icd.d/MoltenVK_icd.json"
            if isCrossOverEngine && FileManager.default.fileExists(atPath: cxICD) {
                env["VK_ICD_FILENAMES"] = cxICD
                env["WINEMSYNC"] = "1"
                env.removeValue(forKey: "WINEESYNC")
            } else if let icdPath = ensureMoltenVKProxyICD() {
                env["VK_ICD_FILENAMES"] = icdPath
            }
        }

        env["WINEDLLOVERRIDES"] = overrides.joined(separator: ";")

        if bottle.enableMetalHUD {
            env["MTL_HUD_ENABLED"] = "1"
        } else {
            env.removeValue(forKey: "MTL_HUD_ENABLED")
        }

        if bottle.enableESync && !isCrossOverEngine {
            env["WINEESYNC"] = "1"
        }
        if bottle.enableMSync || isCrossOverEngine {
            env["WINEMSYNC"] = "1"
        }

        let extraPath = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin:/opt/homebrew/bin:/usr/local/bin:/Applications/Wine Stable.app/Contents/Resources/wine/bin"
        if let currentPath = env["PATH"] {
            env["PATH"] = "\(extraPath):\(currentPath)"
        } else {
            env["PATH"] = extraPath
        }

        return env
    }

    /// Writes a Vulkan ICD JSON pointing to our bundled MoltenVK 32-bit DX11 fix proxy dylib.
    private func ensureMoltenVKProxyICD() -> String? {
        guard let macosDir = AppPaths.macosResourcesDir else { return nil }
        let dylibPath = macosDir.appendingPathComponent("libMoltenVK_macwinshell.dylib").path
        guard FileManager.default.fileExists(atPath: dylibPath) else { return nil }

        let icdURL = AppPaths.appSupportDir.appendingPathComponent("mvk_proxy_icd.json")
        let escapedPath = dylibPath.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let json = """
        {
            "file_format_version": "1.0.0",
            "ICD": {
                "library_path": "\(escapedPath)",
                "api_version": "1.4.0",
                "is_portability_driver": true
            }
        }
        """
        try? json.write(to: icdURL, atomically: true, encoding: .utf8)
        return icdURL.path
    }

    public func initializeBottle(_ bottle: BottleConfig, dxmtDir: URL?) async -> Bool {
        guard let wine = wineBinaryPath else {
            log("ERROR: Wine binary not found.")
            return false
        }
        isBusy = true
        defer { isBusy = false }

        do {
            try FileManager.default.createDirectory(atPath: bottle.path, withIntermediateDirectories: true)
        } catch {
            log("ERROR: Failed to create bottle directory: \(error.localizedDescription)")
            return false
        }

        let env = buildEnvironment(for: bottle, dxmtDir: dxmtDir)
        log("Initializing Wine 11.0 bottle '\(bottle.name)' at \(bottle.path)...")

        let bootRes = await Task.detached {
            Self.runSyncCapture(executable: wine, arguments: ["wineboot", "-u"], env: env)
        }.value

        if bootRes.exitCode != 0 {
            log("wineboot exited with code \(bootRes.exitCode): \(bootRes.output)")
        } else {
            log("Wine bottle initialized.")
        }

        // Set Windows 10 version for Steam & DX11 compatibility
        _ = await Task.detached {
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion", "/v", "CurrentVersion", "/t", "REG_SZ", "/d", "10.0", "/f"], env: env)
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion", "/v", "CurrentBuildNumber", "/t", "REG_SZ", "/d", "19045", "/f"], env: env)
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion", "/v", "ProductName", "/t", "REG_SZ", "/d", "Microsoft Windows 10", "/f"], env: env)
        }.value

        // Install custom XInput bridge DLLs
        _ = installXInputBridgeDLLs(into: bottle)

        // Configure Wine raw HID suppression to prevent double-input
        await applyHIDSettings(for: bottle, dxmtDir: dxmtDir)

        // Apply Retina setting
        await applyRetinaSetting(for: bottle, dxmtDir: dxmtDir)

        log("Bottle '\(bottle.name)' is ready!")
        return true
    }

    @discardableResult
    public func installXInputBridgeDLLs(into bottle: BottleConfig) -> Bool {
        guard let resDir = AppPaths.win32ResourcesDir else {
            log("WARNING: Resources/win32 not found. Run scripts/build_xinput_dlls.sh first.")
            return false
        }

        let fm = FileManager.default
        let dllNames = ["xinput1_3.dll", "xinput1_4.dll", "xinput9_1_0.dll"]
        let pairs: [(URL, String)] = [
            (resDir.appendingPathComponent("x64"), bottle.system32Path),
            (resDir.appendingPathComponent("x86"), bottle.syswow64Path)
        ]

        var ok = true
        for (srcDir, dstDir) in pairs {
            guard fm.fileExists(atPath: dstDir) else { continue }
            for name in dllNames {
                let src = srcDir.appendingPathComponent(name)
                let dst = URL(fileURLWithPath: dstDir).appendingPathComponent(name)
                guard fm.fileExists(atPath: src.path) else {
                    log("Missing \(src.path)")
                    ok = false
                    continue
                }
                do {
                    if fm.fileExists(atPath: dst.path) {
                        try fm.removeItem(at: dst)
                    }
                    try fm.copyItem(at: src, to: dst)
                } catch {
                    log("Failed to install \(name) into \(dstDir): \(error.localizedDescription)")
                    ok = false
                }
            }
        }

        if ok {
            log("Installed 32-bit & 64-bit MacWinShell XInput bridge DLLs into '\(bottle.name)'.")
        }
        return ok
    }

    public func applyHIDSettings(for bottle: BottleConfig, dxmtDir: URL?) async {
        guard let wine = wineBinaryPath else { return }
        let env = buildEnvironment(for: bottle, dxmtDir: dxmtDir)
        let disableVal = bottle.disableWineRawHID ? "1" : "0"
        let sdlVal = bottle.disableWineRawHID ? "0" : "1"

        _ = await Task.detached {
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKLM\\System\\CurrentControlSet\\Services\\winebus", "/v", "DisableHidraw", "/t", "REG_DWORD", "/d", disableVal, "/f"], env: env)
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKLM\\System\\CurrentControlSet\\Services\\winebus", "/v", "Enable SDL", "/t", "REG_DWORD", "/d", sdlVal, "/f"], env: env)
        }.value

        log("Wine raw HID passthrough \(bottle.disableWineRawHID ? "disabled (prevents duplicate controllers)" : "enabled").")
    }

    public func applyRetinaSetting(for bottle: BottleConfig, dxmtDir: URL?) async {
        guard let wine = wineBinaryPath else { return }
        let env = buildEnvironment(for: bottle, dxmtDir: dxmtDir)
        let val = bottle.retinaMode ? "Y" : "N"
        _ = await Task.detached {
            Self.runSyncCapture(executable: wine, arguments: ["reg", "add", "HKCU\\Software\\Wine\\Mac Driver", "/v", "RetinaMode", "/t", "REG_SZ", "/d", val, "/f"], env: env)
        }.value
    }

    public func launchWindowsApp(
        bottle: BottleConfig,
        executablePath: String,
        arguments: [String] = [],
        workingDirectory: String? = nil,
        dxmtDir: URL?
    ) {
        guard let wine = wineBinaryPath else {
            log("ERROR: Wine binary not found.")
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: wine)
        proc.arguments = [executablePath] + arguments
        proc.environment = buildEnvironment(for: bottle, dxmtDir: dxmtDir)
        if let wd = workingDirectory {
            proc.currentDirectoryURL = URL(fileURLWithPath: wd)
        } else {
            let parent = (executablePath as NSString).deletingLastPathComponent
            if FileManager.default.fileExists(atPath: parent) {
                proc.currentDirectoryURL = URL(fileURLWithPath: parent)
            }
        }

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let str = String(data: data, encoding: .utf8) else { return }
            let lines = str.split(whereSeparator: \.isNewline).map(String.init)
            Task { @MainActor [weak self] in
                for line in lines where !line.isEmpty {
                    self?.log(line)
                }
            }
        }

        proc.terminationHandler = { [weak self] finishedProc in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                self?.runningProcesses.removeAll { $0 === finishedProc }
                self?.activeProcessCount = self?.runningProcesses.count ?? 0
                self?.log("Process exited (code \(finishedProc.terminationStatus)): \((executablePath as NSString).lastPathComponent)")
            }
        }

        do {
            try proc.run()
            runningProcesses.append(proc)
            activeProcessCount = runningProcesses.count
            log("Launched: \(executablePath) \(arguments.joined(separator: " "))")
        } catch {
            log("ERROR launching \(executablePath): \(error.localizedDescription)")
        }
    }

    public func runDiagnosticExe(
        bottle: BottleConfig,
        exeName: String,
        arguments: [String] = [],
        dxmtDir: URL?
    ) async -> (exitCode: Int32, output: String) {
        guard let wine = wineBinaryPath else {
            return (-1, "Wine binary not found.")
        }
        guard let resDir = AppPaths.win32ResourcesDir else {
            return (-1, "Resources/win32 not found.")
        }
        let exePath = resDir.appendingPathComponent("tests/\(exeName)").path
        guard FileManager.default.fileExists(atPath: exePath) else {
            return (-1, "Test binary not found: \(exePath)")
        }

        let env = buildEnvironment(for: bottle, dxmtDir: dxmtDir)
        log("Running diagnostic: \(exeName) \(arguments.joined(separator: " "))")
        let result = await Task.detached {
            Self.runSyncCapture(executable: wine, arguments: [exePath] + arguments, env: env)
        }.value
        for line in result.output.split(whereSeparator: \.isNewline) {
            log("[\(exeName)] \(line)")
        }
        return result
    }

    public func killAllWineProcesses(for bottle: BottleConfig, wait: Bool = false) {
        for proc in runningProcesses where proc.isRunning {
            proc.terminate()
        }
        runningProcesses.removeAll()
        activeProcessCount = 0

        guard let srv = wineserverBinaryPath else { return }
        var env = baseRuntimeEnvironment()
        env["WINEPREFIX"] = bottle.path
        if wait {
            Self.runSyncCapture(executable: srv, arguments: ["-k"], env: env)
            Self.runSyncCapture(executable: srv, arguments: ["-w"], env: env)
        } else {
            Task.detached {
                Self.runSyncCapture(executable: srv, arguments: ["-k"], env: env)
            }
        }
        log("Stopped Wine processes for bottle '\(bottle.name)'.")
    }

    @discardableResult
    nonisolated public static func runSyncCapture(
        executable: String,
        arguments: [String],
        env: [String: String]
    ) -> (exitCode: Int32, output: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.environment = env

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            let output = String(data: data, encoding: .utf8) ?? ""
            return (proc.terminationStatus, output)
        } catch {
            return (-1, "Failed to run \(executable): \(error.localizedDescription)")
        }
    }
}
