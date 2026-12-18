import Foundation

public enum GraphicsBackend: String, Codable, CaseIterable, Identifiable, Sendable {
    case dxmt = "dxmt"
    case wined3d = "wined3d"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dxmt:
            return "DXVK-macOS (DirectX 11 → Vulkan → Metal)"
        case .wined3d:
            return "WineD3D (Built-in Fallback)"
        }
    }

    public var subtitle: String {
        switch self {
        case .dxmt:
            return "Verified DirectX 11 (Feature Level 11_0) on Apple Silicon + Wine 11.0"
        case .wined3d:
            return "Built-in Wine fallback backend"
        }
    }
}

public struct BottleConfig: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var graphicsBackend: GraphicsBackend
    public var enableXInputBridge: Bool
    public var disableWineRawHID: Bool
    public var enableMetalHUD: Bool
    public var enableESync: Bool
    public var enableMSync: Bool
    public var retinaMode: Bool
    public var useVirtualDesktopForSteam: Bool
    public var steamArgs: String

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        graphicsBackend: GraphicsBackend = .dxmt,
        enableXInputBridge: Bool = true,
        disableWineRawHID: Bool = true,
        enableMetalHUD: Bool = false,
        enableESync: Bool = true,
        enableMSync: Bool = false,
        retinaMode: Bool = false,
        useVirtualDesktopForSteam: Bool = false,
        steamArgs: String = "-cef-disable-gpu -cef-disable-gpu-compositing -cef-disable-sandbox -noverifyfiles"
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.graphicsBackend = graphicsBackend
        self.enableXInputBridge = enableXInputBridge
        self.disableWineRawHID = disableWineRawHID
        self.enableMetalHUD = enableMetalHUD
        self.enableESync = enableESync
        self.enableMSync = enableMSync
        self.retinaMode = retinaMode
        self.useVirtualDesktopForSteam = useVirtualDesktopForSteam
        self.steamArgs = steamArgs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        graphicsBackend = try c.decodeIfPresent(GraphicsBackend.self, forKey: .graphicsBackend) ?? .dxmt
        enableXInputBridge = try c.decodeIfPresent(Bool.self, forKey: .enableXInputBridge) ?? true
        disableWineRawHID = try c.decodeIfPresent(Bool.self, forKey: .disableWineRawHID) ?? true
        enableMetalHUD = try c.decodeIfPresent(Bool.self, forKey: .enableMetalHUD) ?? false
        enableESync = try c.decodeIfPresent(Bool.self, forKey: .enableESync) ?? true
        enableMSync = try c.decodeIfPresent(Bool.self, forKey: .enableMSync) ?? false
        retinaMode = try c.decodeIfPresent(Bool.self, forKey: .retinaMode) ?? false
        useVirtualDesktopForSteam = try c.decodeIfPresent(Bool.self, forKey: .useVirtualDesktopForSteam) ?? false
        steamArgs = try c.decodeIfPresent(String.self, forKey: .steamArgs) ?? "-cef-disable-gpu -cef-disable-gpu-compositing -cef-disable-sandbox -noverifyfiles"
    }

    public var driveCPath: String {
        (path as NSString).appendingPathComponent("drive_c")
    }

    public var shmFilePath: String {
        (driveCPath as NSString).appendingPathComponent("winemu_xinput.shm")
    }

    public var system32Path: String {
        (driveCPath as NSString).appendingPathComponent("windows/system32")
    }

    public var syswow64Path: String {
        (driveCPath as NSString).appendingPathComponent("windows/syswow64")
    }

    public var steamExePath: String {
        (driveCPath as NSString).appendingPathComponent("Program Files (x86)/Steam/steam.exe")
    }

    public var isInitialized: Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent("system.reg"))
    }
}

public enum AppPaths {
    public static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("MacWinShell", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var bottlesDir: URL {
        let dir = appSupportDir.appendingPathComponent("Bottles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var dxmtDir: URL {
        let dir = appSupportDir.appendingPathComponent("DXVK", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var profilesDir: URL {
        let dir = appSupportDir.appendingPathComponent("Profiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var logsDir: URL {
        let dir = appSupportDir.appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var logFileURL: URL {
        logsDir.appendingPathComponent("macwinshell.log")
    }

    public static var bottlesConfigURL: URL {
        appSupportDir.appendingPathComponent("bottles.json")
    }

    public static var win32ResourcesDir: URL? {
        findResourceSubdir("win32")
    }

    public static var macosResourcesDir: URL? {
        findResourceSubdir("macos")
    }

    private static func findResourceSubdir(_ name: String) -> URL? {
        let fm = FileManager.default
        if let bundleRes = Bundle.main.resourceURL?.appendingPathComponent(name),
           fm.fileExists(atPath: bundleRes.path) {
            return bundleRes
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/\(name)")
        if fm.fileExists(atPath: cwd.path) {
            return cwd
        }
        if let execURL = Bundle.main.executableURL {
            var dir = execURL.deletingLastPathComponent()
            for _ in 0..<5 {
                let candidate = dir.appendingPathComponent("Resources/\(name)")
                if fm.fileExists(atPath: candidate.path) {
                    return candidate
                }
                dir = dir.deletingLastPathComponent()
            }
        }
        return nil
    }
}
