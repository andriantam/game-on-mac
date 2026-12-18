import SwiftUI
import AppKit

final class MacWinShellAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct MacWinShellApp: App {
    @NSApplicationDelegateAdaptor(MacWinShellAppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup("MacWinShell") {
            MainView()
                .environmentObject(appState)
                .environmentObject(appState.wineEngine)
                .environmentObject(appState.dxmtManager)
                .environmentObject(appState.steamManager)
                .environmentObject(appState.controllerManager)
                .frame(minWidth: 940, minHeight: 640)
        }
        .windowStyle(.titleBar)
    }
}
