import Foundation

public enum PS4Input: String, Codable, CaseIterable, Identifiable, Sendable {
    case cross
    case circle
    case square
    case triangle
    case l1
    case r1
    case l2
    case r2
    case l3
    case r3
    case share
    case options
    case psButton
    case touchpadClick
    case dpadUp
    case dpadDown
    case dpadLeft
    case dpadRight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cross: return "Cross (✕)"
        case .circle: return "Circle (○)"
        case .square: return "Square (□)"
        case .triangle: return "Triangle (△)"
        case .l1: return "L1 Bumper"
        case .r1: return "R1 Bumper"
        case .l2: return "L2 Trigger"
        case .r2: return "R2 Trigger"
        case .l3: return "L3 (Left Stick Click)"
        case .r3: return "R3 (Right Stick Click)"
        case .share: return "Share"
        case .options: return "Options"
        case .psButton: return "PS Button"
        case .touchpadClick: return "Touchpad Click"
        case .dpadUp: return "D-Pad Up"
        case .dpadDown: return "D-Pad Down"
        case .dpadLeft: return "D-Pad Left"
        case .dpadRight: return "D-Pad Right"
        }
    }
}

public enum XboxOutput: String, Codable, CaseIterable, Identifiable, Sendable {
    case a
    case b
    case x
    case y
    case lb
    case rb
    case lt
    case rt
    case ls
    case rs
    case back
    case start
    case guide
    case dpadUp
    case dpadDown
    case dpadLeft
    case dpadRight
    case unbound

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .a: return "Xbox A"
        case .b: return "Xbox B"
        case .x: return "Xbox X"
        case .y: return "Xbox Y"
        case .lb: return "Xbox LB"
        case .rb: return "Xbox RB"
        case .lt: return "Xbox LT (Trigger)"
        case .rt: return "Xbox RT (Trigger)"
        case .ls: return "Xbox LS (Left Click)"
        case .rs: return "Xbox RS (Right Click)"
        case .back: return "Xbox Back / View"
        case .start: return "Xbox Start / Menu"
        case .guide: return "Xbox Guide"
        case .dpadUp: return "Xbox D-Pad Up"
        case .dpadDown: return "Xbox D-Pad Down"
        case .dpadLeft: return "Xbox D-Pad Left"
        case .dpadRight: return "Xbox D-Pad Right"
        case .unbound: return "Unbound (Disabled)"
        }
    }

    public var xinputBitMask: UInt16 {
        switch self {
        case .dpadUp: return 0x0001
        case .dpadDown: return 0x0002
        case .dpadLeft: return 0x0004
        case .dpadRight: return 0x0008
        case .start: return 0x0010
        case .back: return 0x0020
        case .ls: return 0x0040
        case .rs: return 0x0080
        case .lb: return 0x0100
        case .rb: return 0x0200
        case .guide: return 0x0400
        case .a: return 0x1000
        case .b: return 0x2000
        case .x: return 0x4000
        case .y: return 0x8000
        case .lt, .rt, .unbound: return 0
        }
    }
}

public struct RawPS4Snapshot: Equatable, Sendable {
    public var pressed: Set<PS4Input> = []
    public var l2Value: Float = 0
    public var r2Value: Float = 0
    public var leftX: Float = 0
    public var leftY: Float = 0
    public var rightX: Float = 0
    public var rightY: Float = 0

    public init() {}
}

public struct ControllerMappingProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var bindings: [PS4Input: XboxOutput]
    public var swapSticks: Bool
    public var invertLeftX: Bool
    public var invertLeftY: Bool
    public var invertRightX: Bool
    public var invertRightY: Bool
    public var leftDeadzone: Float
    public var rightDeadzone: Float
    public var triggerThreshold: Float

    public init(
        id: UUID = UUID(),
        name: String,
        bindings: [PS4Input: XboxOutput],
        swapSticks: Bool = false,
        invertLeftX: Bool = false,
        invertLeftY: Bool = false,
        invertRightX: Bool = false,
        invertRightY: Bool = false,
        leftDeadzone: Float = 0.08,
        rightDeadzone: Float = 0.08,
        triggerThreshold: Float = 0.15
    ) {
        self.id = id
        self.name = name
        self.bindings = bindings
        self.swapSticks = swapSticks
        self.invertLeftX = invertLeftX
        self.invertLeftY = invertLeftY
        self.invertRightX = invertRightX
        self.invertRightY = invertRightY
        self.leftDeadzone = leftDeadzone
        self.rightDeadzone = rightDeadzone
        self.triggerThreshold = triggerThreshold
    }

    public static let standardXbox = ControllerMappingProfile(
        name: "Standard Xbox 360",
        bindings: [
            .cross: .a,
            .circle: .b,
            .square: .x,
            .triangle: .y,
            .l1: .lb,
            .r1: .rb,
            .l2: .lt,
            .r2: .rt,
            .l3: .ls,
            .r3: .rs,
            .share: .back,
            .options: .start,
            .psButton: .guide,
            .touchpadClick: .back,
            .dpadUp: .dpadUp,
            .dpadDown: .dpadDown,
            .dpadLeft: .dpadLeft,
            .dpadRight: .dpadRight
        ]
    )

    public static let swappedFaceABXY = ControllerMappingProfile(
        name: "Swapped Face (A↔B, X↔Y)",
        bindings: [
            .cross: .b,
            .circle: .a,
            .square: .y,
            .triangle: .x,
            .l1: .lb,
            .r1: .rb,
            .l2: .lt,
            .r2: .rt,
            .l3: .ls,
            .r3: .rs,
            .share: .back,
            .options: .start,
            .psButton: .guide,
            .touchpadClick: .back,
            .dpadUp: .dpadUp,
            .dpadDown: .dpadDown,
            .dpadLeft: .dpadLeft,
            .dpadRight: .dpadRight
        ]
    )

    public static let overcookedErgonomic = ControllerMappingProfile(
        name: "Overcooked (Triggers↔Bumpers)",
        bindings: [
            .cross: .a,
            .circle: .b,
            .square: .x,
            .triangle: .y,
            .l1: .lt,
            .r1: .rt,
            .l2: .lb,
            .r2: .rb,
            .l3: .ls,
            .r3: .rs,
            .share: .back,
            .options: .start,
            .psButton: .guide,
            .touchpadClick: .back,
            .dpadUp: .dpadUp,
            .dpadDown: .dpadDown,
            .dpadLeft: .dpadLeft,
            .dpadRight: .dpadRight
        ]
    )

    public static var builtInPresets: [ControllerMappingProfile] {
        [standardXbox, swappedFaceABXY, overcookedErgonomic]
    }

    public func map(_ raw: RawPS4Snapshot) -> VirtualXboxState {
        var out = VirtualXboxState()
        out.connected = true

        var buttons: UInt16 = 0
        var lt: Float = 0
        var rt: Float = 0

        for input in PS4Input.allCases {
            guard let target = bindings[input], target != .unbound else { continue }

            let analogValue: Float
            switch input {
            case .l2:
                analogValue = raw.l2Value
            case .r2:
                analogValue = raw.r2Value
            default:
                analogValue = raw.pressed.contains(input) ? 1.0 : 0.0
            }

            let isActive = analogValue >= triggerThreshold
            switch target {
            case .lt:
                lt = max(lt, analogValue)
            case .rt:
                rt = max(rt, analogValue)
            case .unbound:
                break
            default:
                if isActive {
                    buttons |= target.xinputBitMask
                }
            }
        }

        out.buttons = buttons
        out.leftTrigger = UInt8(clamping: Int((lt * 255.0).rounded()))
        out.rightTrigger = UInt8(clamping: Int((rt * 255.0).rounded()))

        let rawLX = swapSticks ? raw.rightX : raw.leftX
        let rawLY = swapSticks ? raw.rightY : raw.leftY
        let rawRX = swapSticks ? raw.leftX : raw.rightX
        let rawRY = swapSticks ? raw.leftY : raw.rightY

        let lx = applyAxis(rawLX, deadzone: leftDeadzone, invert: invertLeftX)
        let ly = applyAxis(rawLY, deadzone: leftDeadzone, invert: invertLeftY)
        let rx = applyAxis(rawRX, deadzone: rightDeadzone, invert: invertRightX)
        let ry = applyAxis(rawRY, deadzone: rightDeadzone, invert: invertRightY)

        out.thumbLX = floatToShort(lx)
        out.thumbLY = floatToShort(ly)
        out.thumbRX = floatToShort(rx)
        out.thumbRY = floatToShort(ry)
        return out
    }

    private func applyAxis(_ value: Float, deadzone: Float, invert: Bool) -> Float {
        let v = invert ? -value : value
        let mag = abs(v)
        if mag < deadzone { return 0 }
        let scaled = (mag - deadzone) / max(0.001, 1.0 - deadzone)
        return max(-1.0, min(1.0, v >= 0 ? scaled : -scaled))
    }

    private func floatToShort(_ value: Float) -> Int16 {
        let clamped = max(-1.0, min(1.0, value))
        if clamped < 0 {
            return Int16(clamping: Int((clamped * 32768.0).rounded()))
        } else {
            return Int16(clamping: Int((clamped * 32767.0).rounded()))
        }
    }
}
