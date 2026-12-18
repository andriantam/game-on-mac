import SwiftUI

enum SidebarTab: String, CaseIterable, Identifiable {
    case games = "Steam & Games"
    case controllers = "PS4 → Xbox Remapper"
    case graphics = "DirectX 11 & Bottle"
    case console = "Console & Logs"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .games: return "gamecontroller.fill"
        case .controllers: return "slider.horizontal.3"
        case .graphics: return "cpu.fill"
        case .console: return "terminal.fill"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var wineEngine: WineEngine
    @EnvironmentObject var dxmtManager: DXMTManager
    @EnvironmentObject var controllerManager: ControllerManager

    @State private var selectedTab: SidebarTab

    init(initialTab: SidebarTab = .games) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                List(SidebarTab.allCases, selection: $selectedTab) { tab in
                    Label(tab.rawValue, systemImage: tab.icon)
                        .tag(tab)
                }
                .listStyle(.sidebar)

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(wineEngine.wineBinaryPath != nil ? Color.green : Color.red)
                            .frame(width: 8, height: 8)
                        Text(wineEngine.wineVersionString)
                            .font(.caption)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill((wineEngine.hasD3DMetal || dxmtManager.installedVersion != nil) ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(wineEngine.hasD3DMetal ? "DX11/12: Apple D3DMetal Ready" : (dxmtManager.installedVersion != nil ? "DX11: DXVK-macOS Ready" : "DX11: Install DXVK-macOS"))
                            .font(.caption)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(controllerManager.connectedControllers.isEmpty ? Color.secondary : Color.blue)
                            .frame(width: 8, height: 8)
                        Text("Controllers: \(controllerManager.connectedControllers.count) connected")
                            .font(.caption)
                    }
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            Group {
                switch selectedTab {
                case .games:
                    GamesView()
                case .controllers:
                    ControllerRemapView()
                case .graphics:
                    GraphicsSettingsView()
                case .console:
                    ConsoleView()
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .automatic) {
                    if let bottle = appState.selectedBottle {
                        Picker("Bottle", selection: Binding(
                            get: { bottle.id },
                            set: { appState.selectBottle($0) }
                        )) {
                            ForEach(appState.bottles) { b in
                                Text(b.name).tag(b.id)
                            }
                        }
                        .frame(width: 190)
                    }

                    if wineEngine.activeProcessCount > 0 {
                        Button(role: .destructive) {
                            if let bottle = appState.selectedBottle {
                                wineEngine.killAllWineProcesses(for: bottle)
                            }
                        } label: {
                            Label("Stop Wine (\(wineEngine.activeProcessCount))", systemImage: "stop.circle.fill")
                        }
                    }
                }
            }
        }
    }
}
