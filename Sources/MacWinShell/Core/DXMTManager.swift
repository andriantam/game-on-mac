import Foundation

/// Manages DXVK-macOS (DirectX 11 -> Vulkan -> Apple Metal 3 via MoltenVK) for Wine 11.0 on Apple Silicon.
@MainActor
public final class DXMTManager: ObservableObject {
    @Published public var installedVersion: String?
    @Published public var isDownloading: Bool = false
    @Published public var statusMessage: String = "Not installed"

    public var currentDir: URL {
        AppPaths.dxmtDir.appendingPathComponent("current", isDirectory: true)
    }

    private var versionFileURL: URL {
        AppPaths.dxmtDir.appendingPathComponent("version.txt")
    }

    public init() {
        refreshStatus()
    }

    nonisolated public static func isDXMTPresent(at dir: URL) -> Bool {
        let fm = FileManager.default
        let d3d11x64 = dir.appendingPathComponent("x64/d3d11.dll").path
        let d3d11x32 = dir.appendingPathComponent("x32/d3d11.dll").path
        return fm.fileExists(atPath: d3d11x64) && fm.fileExists(atPath: d3d11x32)
    }

    public func refreshStatus() {
        if Self.isDXMTPresent(at: currentDir) {
            let ver = (try? String(contentsOf: versionFileURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Installed"
            installedVersion = ver
            statusMessage = "DXVK-macOS \(ver) ready (DirectX 11 → Metal 3)"
        } else {
            installedVersion = nil
            statusMessage = "DXVK-macOS not installed yet"
        }
    }

    public func downloadAndInstallLatest(log: @escaping (String) -> Void) async -> Bool {
        isDownloading = true
        statusMessage = "Fetching latest DXVK-macOS release from GitHub..."
        defer { isDownloading = false }

        do {
            // Use full DXVK-macOS v1.10.3-20230507 release (includes dxgi.dll + d3d11.dll + d3d10core.dll + d3d9.dll for x64 & x32)
            let tagName = "v1.10.3-20230507"
            let assetName = "dxvk-macOS-async-v1.10.3-20230507.tar.gz"
            let downloadURL = URL(string: "https://github.com/Gcenx/DXVK-macOS/releases/download/\(tagName)/\(assetName)")!

            statusMessage = "Downloading \(assetName)..."
            log("DXVK-macOS: Downloading \(downloadURL.absoluteString)...")

            let (tmpArchive, _) = try await URLSession.shared.download(from: downloadURL)
            let extractDir = AppPaths.dxmtDir.appendingPathComponent("extract_\(UUID().uuidString)", isDirectory: true)
            let fm = FileManager.default
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            statusMessage = "Extracting \(assetName)..."
            let tarRes = await Task.detached {
                WineEngine.runSyncCapture(
                    executable: "/usr/bin/tar",
                    arguments: ["-xzf", tmpArchive.path, "-C", extractDir.path],
                    env: ProcessInfo.processInfo.environment
                )
            }.value

            try? fm.removeItem(at: tmpArchive)

            guard tarRes.exitCode == 0 else {
                statusMessage = "Failed to extract DXVK-macOS archive"
                log("DXVK-macOS tar error: \(tarRes.output)")
                try? fm.removeItem(at: extractDir)
                return false
            }

            guard let payloadRoot = findPayloadRoot(in: extractDir) else {
                statusMessage = "Unexpected DXVK-macOS archive structure"
                log("DXVK-macOS: Could not locate x64/x32 inside extracted archive.")
                try? fm.removeItem(at: extractDir)
                return false
            }

            if fm.fileExists(atPath: currentDir.path) {
                try fm.removeItem(at: currentDir)
            }
            try fm.moveItem(at: payloadRoot, to: currentDir)
            try? fm.removeItem(at: extractDir)
            try tagName.write(to: versionFileURL, atomically: true, encoding: .utf8)

            refreshStatus()
            log("DXVK-macOS \(tagName) installed successfully to \(currentDir.path)")
            return true
        } catch {
            statusMessage = "DXVK-macOS download failed: \(error.localizedDescription)"
            log("DXVK-macOS error: \(error.localizedDescription)")
            return false
        }
    }

    public func installIntoBottle(_ bottle: BottleConfig, log: @escaping (String) -> Void) -> Bool {
        guard Self.isDXMTPresent(at: currentDir) else {
            log("DXVK-macOS: Not downloaded yet. Download DXVK-macOS first.")
            return false
        }

        let fm = FileManager.default
        let dlls = ["d3d11.dll", "d3d10core.dll", "d3d9.dll", "dxgi.dll"]
        let pairs: [(URL, String)] = [
            (currentDir.appendingPathComponent("x64"), bottle.system32Path),
            (currentDir.appendingPathComponent("x32"), bottle.syswow64Path)
        ]

        var copiedCount = 0
        for (srcDir, dstDir) in pairs {
            guard fm.fileExists(atPath: srcDir.path), fm.fileExists(atPath: dstDir) else { continue }
            for name in dlls {
                let src = srcDir.appendingPathComponent(name)
                let dst = URL(fileURLWithPath: dstDir).appendingPathComponent(name)
                guard fm.fileExists(atPath: src.path) else { continue }
                do {
                    if fm.fileExists(atPath: dst.path) {
                        try fm.removeItem(at: dst)
                    }
                    try fm.copyItem(at: src, to: dst)
                    copiedCount += 1
                } catch {
                    log("DXVK-macOS: Failed to copy \(name) to \(dstDir): \(error.localizedDescription)")
                }
            }
        }

        log("DXVK-macOS: Installed \(copiedCount) DirectX 11 DLLs into bottle '\(bottle.name)'.")
        return copiedCount > 0
    }

    private func findPayloadRoot(in root: URL) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: root.appendingPathComponent("x64").path) &&
           fm.fileExists(atPath: root.appendingPathComponent("x32").path) {
            return root
        }
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else {
            return nil
        }
        for case let url as URL in enumerator {
            if url.lastPathComponent == "x64" {
                return url.deletingLastPathComponent()
            }
        }
        return nil
    }
}
