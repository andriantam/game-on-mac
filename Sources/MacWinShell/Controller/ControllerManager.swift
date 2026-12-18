import Foundation
import GameController
import CoreHaptics

public struct ConnectedControllerInfo: Identifiable, Equatable {
    public let id: String
    public let slotIndex: Int
    public let vendorName: String
    public let isDualShock4: Bool
    public let isSimulated: Bool
}

@MainActor
public final class ControllerManager: ObservableObject {
    @Published public var connectedControllers: [ConnectedControllerInfo] = []
    @Published public var activeProfile: ControllerMappingProfile = .standardXbox
    @Published public var savedProfiles: [ControllerMappingProfile] = ControllerMappingProfile.builtInPresets
    @Published public var liveRawSnapshots: [RawPS4Snapshot] = Array(repeating: RawPS4Snapshot(), count: 4)
    @Published public var liveXboxStates: [VirtualXboxState] = Array(repeating: VirtualXboxState(), count: 4)
    @Published public var simulateVirtualPS4: Bool = false
    @Published public var simulatedSnapshot: RawPS4Snapshot = RawPS4Snapshot()
    @Published public var bridgeActive: Bool = false
    @Published public var bridgePath: String = "Not connected"

    private let shm = SHMBridge()
    private var gcControllers: [GCController] = []
    private var hapticEngines: [String: CHHapticEngine] = [:]
    private var lastRumbleSeq: [UInt32] = [0, 0, 0, 0]
    private var pollTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    public init() {
        // CRITICAL: keep receiving Bluetooth PS4 controller events even while Wine/Overcooked is focused!
        GCController.shouldMonitorBackgroundEvents = true
        loadSavedProfiles()
        setupObservers()
        refreshControllers()
        startPolling()
    }

    deinit {
        pollTimer?.invalidate()
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    public func attachToBottle(_ bottle: BottleConfig) {
        if shm.open(at: bottle.shmFilePath) {
            shm.setEnabled(bottle.enableXInputBridge)
            bridgeActive = bottle.enableXInputBridge
            bridgePath = bottle.shmFilePath
        } else {
            bridgeActive = false
            bridgePath = "Failed to open \(bottle.shmFilePath)"
        }
    }

    public func setBridgeEnabled(_ enabled: Bool) {
        shm.setEnabled(enabled)
        bridgeActive = enabled && shm.isOpen
    }

    public func selectProfile(_ profile: ControllerMappingProfile) {
        activeProfile = profile
        saveActiveProfileSelection()
        // Immediately push updated mapping to shared memory
        pollOnce()
    }

    public func updateBinding(from input: PS4Input, to output: XboxOutput) {
        activeProfile.bindings[input] = output
        persistCurrentProfileIfCustom()
        pollOnce()
    }

    public func saveCurrentAsNewProfile(name: String) {
        var copy = activeProfile
        copy.id = UUID()
        copy.name = name
        savedProfiles.append(copy)
        activeProfile = copy
        persistProfilesToDisk()
    }

    public func testRumble(slot: Int) {
        guard slot >= 0, slot < gcControllers.count else { return }
        triggerHaptic(for: gcControllers[slot], intensity: 0.85, duration: 0.35)
    }

    private func setupObservers() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshControllers() }
        })
        observers.append(nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshControllers() }
        })
        GCController.startWirelessControllerDiscovery {}
    }

    public func refreshControllers() {
        gcControllers = Array(GCController.controllers().prefix(4))
        var infos: [ConnectedControllerInfo] = []
        for (idx, ctrl) in gcControllers.enumerated() {
            let name = ctrl.vendorName ?? "Bluetooth Controller \(idx + 1)"
            let isDS4 = ctrl.physicalInputProfile is GCDualShockGamepad ||
                        name.lowercased().contains("dualshock") ||
                        name.lowercased().contains("ps4") ||
                        name.lowercased().contains("wireless controller")
            infos.append(ConnectedControllerInfo(
                id: ObjectIdentifier(ctrl).debugDescription,
                slotIndex: idx,
                vendorName: name,
                isDualShock4: isDS4,
                isSimulated: false
            ))
        }
        if simulateVirtualPS4 && infos.count < 4 {
            infos.append(ConnectedControllerInfo(
                id: "simulated-ps4",
                slotIndex: infos.count,
                vendorName: "Simulated PS4 DualShock 4",
                isDualShock4: true,
                isSimulated: true
            ))
        }
        connectedControllers = infos
    }

    private func startPolling() {
        pollTimer?.invalidate()
        // 120Hz polling for ultra-low-latency live remapping
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollOnce()
            }
        }
        if let timer = pollTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    public func pollOnce() {
        var usedSlots = 0

        for idx in 0..<min(gcControllers.count, 4) {
            let ctrl = gcControllers[idx]
            let raw = captureRawSnapshot(from: ctrl)
            let mapped = activeProfile.map(raw)
            liveRawSnapshots[idx] = raw
            liveXboxStates[idx] = mapped
            shm.writeSlot(idx, state: mapped)

            if let rumble = shm.readRumble(slot: idx), rumble.sequence != lastRumbleSeq[idx] {
                lastRumbleSeq[idx] = rumble.sequence
                let power = Float(max(rumble.leftMotor, rumble.rightMotor)) / 65535.0
                if power > 0.05 {
                    triggerHaptic(for: ctrl, intensity: power, duration: 0.2)
                }
            }
            usedSlots += 1
        }

        if simulateVirtualPS4 && usedSlots < 4 {
            let mapped = activeProfile.map(simulatedSnapshot)
            liveRawSnapshots[usedSlots] = simulatedSnapshot
            liveXboxStates[usedSlots] = mapped
            shm.writeSlot(usedSlots, state: mapped)
            usedSlots += 1
        }

        // Clear disconnected slots
        for idx in usedSlots..<4 {
            let empty = VirtualXboxState()
            if liveXboxStates[idx].connected {
                liveXboxStates[idx] = empty
                liveRawSnapshots[idx] = RawPS4Snapshot()
            }
            shm.writeSlot(idx, state: empty)
        }
    }

    private func captureRawSnapshot(from controller: GCController) -> RawPS4Snapshot {
        var snap = RawPS4Snapshot()
        guard let gp = controller.extendedGamepad else { return snap }

        // On DualShock 4, Apple maps Cross=buttonA, Circle=buttonB, Square=buttonX, Triangle=buttonY
        if gp.buttonA.isPressed { snap.pressed.insert(.cross) }
        if gp.buttonB.isPressed { snap.pressed.insert(.circle) }
        if gp.buttonX.isPressed { snap.pressed.insert(.square) }
        if gp.buttonY.isPressed { snap.pressed.insert(.triangle) }

        if gp.leftShoulder.isPressed { snap.pressed.insert(.l1) }
        if gp.rightShoulder.isPressed { snap.pressed.insert(.r1) }

        snap.l2Value = gp.leftTrigger.value
        snap.r2Value = gp.rightTrigger.value
        if gp.leftTrigger.isPressed || snap.l2Value > 0.15 { snap.pressed.insert(.l2) }
        if gp.rightTrigger.isPressed || snap.r2Value > 0.15 { snap.pressed.insert(.r2) }

        if gp.leftThumbstickButton?.isPressed == true { snap.pressed.insert(.l3) }
        if gp.rightThumbstickButton?.isPressed == true { snap.pressed.insert(.r3) }

        if gp.buttonOptions?.isPressed == true { snap.pressed.insert(.share) }
        if gp.buttonMenu.isPressed { snap.pressed.insert(.options) }
        if gp.buttonHome?.isPressed == true { snap.pressed.insert(.psButton) }

        if let ds4 = gp as? GCDualShockGamepad, ds4.touchpadButton.isPressed {
            snap.pressed.insert(.touchpadClick)
        }

        if gp.dpad.up.isPressed { snap.pressed.insert(.dpadUp) }
        if gp.dpad.down.isPressed { snap.pressed.insert(.dpadDown) }
        if gp.dpad.left.isPressed { snap.pressed.insert(.dpadLeft) }
        if gp.dpad.right.isPressed { snap.pressed.insert(.dpadRight) }

        snap.leftX = gp.leftThumbstick.xAxis.value
        snap.leftY = gp.leftThumbstick.yAxis.value
        snap.rightX = gp.rightThumbstick.xAxis.value
        snap.rightY = gp.rightThumbstick.yAxis.value

        return snap
    }

    private func triggerHaptic(for controller: GCController, intensity: Float, duration: TimeInterval) {
        guard let haptics = controller.haptics else { return }
        let key = ObjectIdentifier(controller).debugDescription
        let engine: CHHapticEngine
        if let existing = hapticEngines[key] {
            engine = existing
        } else if let created = haptics.createEngine(withLocality: .default) {
            try? created.start()
            hapticEngines[key] = created
            engine = created
        } else {
            return
        }

        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: max(0.1, min(1.0, intensity))),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
            ],
            relativeTime: 0,
            duration: duration
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? engine.start()
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }

    // MARK: - Profile Persistence

    private var profilesFileURL: URL {
        AppPaths.profilesDir.appendingPathComponent("controller_profiles.json")
    }

    private func loadSavedProfiles() {
        guard let data = try? Data(contentsOf: profilesFileURL),
              let decoded = try? JSONDecoder().decode([ControllerMappingProfile].self, from: data),
              !decoded.isEmpty else {
            savedProfiles = ControllerMappingProfile.builtInPresets
            activeProfile = .standardXbox
            return
        }
        savedProfiles = decoded
        if let savedName = UserDefaults.standard.string(forKey: "MacWinShell.ActiveProfileName"),
           let match = savedProfiles.first(where: { $0.name == savedName }) {
            activeProfile = match
        } else {
            activeProfile = savedProfiles[0]
        }
    }

    private func persistProfilesToDisk() {
        if let data = try? JSONEncoder().encode(savedProfiles) {
            try? data.write(to: profilesFileURL)
        }
        saveActiveProfileSelection()
    }

    private func persistCurrentProfileIfCustom() {
        if let idx = savedProfiles.firstIndex(where: { $0.id == activeProfile.id }) {
            savedProfiles[idx] = activeProfile
            persistProfilesToDisk()
        }
    }

    private func saveActiveProfileSelection() {
        UserDefaults.standard.set(activeProfile.name, forKey: "MacWinShell.ActiveProfileName")
    }
}
