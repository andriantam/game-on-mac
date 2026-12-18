import SwiftUI

struct ControllerRemapView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var controllerManager: ControllerManager

    @State private var showingSaveProfileSheet = false
    @State private var newProfileName = ""
    @State private var isRunningTest = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                connectedControllersSection
                liveTelemetrySection
                profileAndBindingsSection
                analogSettingsSection
                verificationSection
            }
            .padding(24)
        }
        .sheet(isPresented: $showingSaveProfileSheet) {
            VStack(spacing: 16) {
                Text("Save Custom Controller Profile")
                    .font(.headline)
                TextField("Profile Name (e.g. Overcooked P1)", text: $newProfileName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button("Cancel") { showingSaveProfileSheet = false }
                    Spacer()
                    Button("Save") {
                        let trimmed = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            controllerManager.saveCurrentAsNewProfile(name: trimmed)
                            newProfileName = ""
                            showingSaveProfileSheet = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newProfileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 340)
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Bluetooth PS4 → Xbox 360 Live Remapper")
                    .font(.largeTitle.bold())
                Text("Changes apply immediately to running Windows apps (Overcooked, Steam, etc.) with zero restart.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Circle()
                    .fill(controllerManager.bridgeActive ? Color.green : Color.red)
                    .frame(width: 10, height: 10)
                Text(controllerManager.bridgeActive ? "XInput Bridge Active (120Hz)" : "Bridge Inactive")
                    .font(.callout.weight(.medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.12))
            .clipShape(Capsule())
        }
    }

    private var connectedControllersSection: some View {
        GroupBox("Connected Bluetooth Controllers (Slots 1–4)") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Toggle("Simulate Virtual PS4 Controller (for testing without hardware)", isOn: Binding(
                        get: { controllerManager.simulateVirtualPS4 },
                        set: { val in
                            controllerManager.simulateVirtualPS4 = val
                            controllerManager.refreshControllers()
                        }
                    ))
                    Spacer()
                    Button("Rescan Bluetooth") {
                        controllerManager.refreshControllers()
                    }
                }

                if controllerManager.connectedControllers.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No Bluetooth PS4 controllers detected yet.")
                            .foregroundStyle(.secondary)
                        Text("Hold Share + PS button on your DualShock 4 until the light bar flashes, then pair it in macOS System Settings → Bluetooth.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(controllerManager.connectedControllers) { ctrl in
                        HStack {
                            Image(systemName: ctrl.isDualShock4 ? "gamecontroller.fill" : "gamecontroller")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading) {
                                Text("Player \(ctrl.slotIndex + 1): \(ctrl.vendorName)")
                                    .fontWeight(.semibold)
                                Text(ctrl.isSimulated ? "Simulated DualShock 4 → Virtual Xbox 360 #\(ctrl.slotIndex + 1)" : "Bluetooth DualShock 4 → Virtual Xbox 360 #\(ctrl.slotIndex + 1)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !ctrl.isSimulated {
                                Button("Test Rumble") {
                                    controllerManager.testRumble(slot: ctrl.slotIndex)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if controllerManager.simulateVirtualPS4 {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Simulated PS4 Test Buttons (click to toggle pressed state):")
                            .font(.caption.bold())
                        HStack(spacing: 8) {
                            ForEach([PS4Input.cross, .circle, .square, .triangle, .l1, .r1, .options], id: \.self) { btn in
                                let pressed = controllerManager.simulatedSnapshot.pressed.contains(btn)
                                Button(btn.displayName) {
                                    if pressed {
                                        controllerManager.simulatedSnapshot.pressed.remove(btn)
                                    } else {
                                        controllerManager.simulatedSnapshot.pressed.insert(btn)
                                    }
                                    controllerManager.pollOnce()
                                }
                                .buttonStyle(.bordered)
                                .tint(pressed ? .blue : .secondary)
                            }
                        }
                    }
                }
            }
            .padding(8)
        }
    }

    private var liveTelemetrySection: some View {
        GroupBox("Live Slot 1 Output (What the Windows Game Receives)") {
            let state = controllerManager.liveXboxStates[0]
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Xbox 360 Buttons")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(formatXboxButtons(state.buttons))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(state.buttons == 0 ? .secondary : .primary)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Triggers (LT / RT)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text("\(state.leftTrigger) / \(state.rightTrigger)")
                        .font(.system(.body, design: .monospaced))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Left Stick")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text("(\(state.thumbLX), \(state.thumbLY))")
                        .font(.system(.body, design: .monospaced))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Right Stick")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text("(\(state.thumbRX), \(state.thumbRY))")
                        .font(.system(.body, design: .monospaced))
                }
            }
            .padding(8)
        }
    }

    private var profileAndBindingsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Custom PS4 → Xbox 360 Button Mapping")
                        .font(.headline)
                    Spacer()
                    Picker("Preset", selection: Binding(
                        get: { controllerManager.activeProfile.id },
                        set: { id in
                            if let match = controllerManager.savedProfiles.first(where: { $0.id == id }) {
                                controllerManager.selectProfile(match)
                            }
                        }
                    )) {
                        ForEach(controllerManager.savedProfiles) { prof in
                            Text(prof.name).tag(prof.id)
                        }
                    }
                    .frame(width: 240)

                    Button("Save As...") {
                        showingSaveProfileSheet = true
                    }
                }

                Divider()

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(PS4Input.allCases) { input in
                        let isPressed = controllerManager.liveRawSnapshots[0].pressed.contains(input)
                        HStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isPressed ? Color.blue : Color.secondary.opacity(0.25))
                                    .frame(width: 8, height: 8)
                                Text(input.displayName)
                                    .font(.callout)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { controllerManager.activeProfile.bindings[input] ?? .unbound },
                                set: { newVal in
                                    controllerManager.updateBinding(from: input, to: newVal)
                                }
                            )) {
                                ForEach(XboxOutput.allCases) { out in
                                    Text(out.displayName).tag(out)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(isPressed ? Color.blue.opacity(0.1) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .padding(8)
        }
    }

    private var analogSettingsSection: some View {
        GroupBox("Analog Sticks & Deadzones (Applied Live)") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 20) {
                    Toggle("Swap Left & Right Sticks", isOn: $controllerManager.activeProfile.swapSticks)
                    Toggle("Invert Left Y", isOn: $controllerManager.activeProfile.invertLeftY)
                    Toggle("Invert Right Y", isOn: $controllerManager.activeProfile.invertRightY)
                }

                HStack {
                    Text("Left Stick Deadzone: \(Int(controllerManager.activeProfile.leftDeadzone * 100))%")
                        .frame(width: 200, alignment: .leading)
                    Slider(value: $controllerManager.activeProfile.leftDeadzone, in: 0...0.35)
                }

                HStack {
                    Text("Right Stick Deadzone: \(Int(controllerManager.activeProfile.rightDeadzone * 100))%")
                        .frame(width: 200, alignment: .leading)
                    Slider(value: $controllerManager.activeProfile.rightDeadzone, in: 0...0.35)
                }
            }
            .padding(8)
        }
    }

    private var verificationSection: some View {
        GroupBox("Verify Virtual Xbox 360 Controller Inside Wine") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Runs our Windows XInput diagnostic inside Wine to confirm the live remapped Xbox 360 state.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(isRunningTest ? "Testing..." : "Run XInput Bridge Test") {
                        isRunningTest = true
                        Task {
                            await appState.runXInputDiagnostic()
                            isRunningTest = false
                        }
                    }
                    .disabled(isRunningTest)
                }

                if !appState.xinputTestOutput.isEmpty {
                    Text(appState.xinputTestOutput)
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

    private func formatXboxButtons(_ mask: UInt16) -> String {
        if mask == 0 { return "None" }
        var names: [String] = []
        let pairs: [(UInt16, String)] = [
            (0x1000, "A"), (0x2000, "B"), (0x4000, "X"), (0x8000, "Y"),
            (0x0100, "LB"), (0x0200, "RB"), (0x0010, "START"), (0x0020, "BACK"),
            (0x0040, "LS"), (0x0080, "RS"), (0x0400, "GUIDE"),
            (0x0001, "UP"), (0x0002, "DOWN"), (0x0004, "LEFT"), (0x0008, "RIGHT")
        ]
        for (bit, label) in pairs where (mask & bit) != 0 {
            names.append(label)
        }
        return names.joined(separator: " + ")
    }
}
