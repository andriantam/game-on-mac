import SwiftUI
import AppKit

struct ConsoleView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var wineEngine: WineEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Console & Wine Logs")
                        .font(.largeTitle.bold())
                    Text("Live output from Wine, Steam, DXMT, and running Windows games.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Logs Folder") {
                    NSWorkspace.shared.open(AppPaths.logsDir)
                }
                Button("Copy Logs") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(wineEngine.logs.joined(separator: "\n"), forType: .string)
                }
                Button("Clear") {
                    wineEngine.clearLogs()
                }
                Button("Kill All Wine", role: .destructive) {
                    if let bottle = appState.selectedBottle {
                        wineEngine.killAllWineProcesses(for: bottle)
                    }
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(wineEngine.logs.enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(idx)
                        }
                    }
                    .padding(10)
                }
                .background(Color.black.opacity(0.88))
                .foregroundStyle(Color.green.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .onChange(of: wineEngine.logs.count) { _, newCount in
                    if newCount > 0 {
                        proxy.scrollTo(newCount - 1, anchor: .bottom)
                    }
                }
            }
        }
        .padding(24)
    }
}
