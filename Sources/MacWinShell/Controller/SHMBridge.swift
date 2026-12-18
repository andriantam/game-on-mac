import Foundation
import Darwin

public struct VirtualXboxState: Equatable, Sendable {
    public var connected: Bool = false
    public var buttons: UInt16 = 0
    public var leftTrigger: UInt8 = 0
    public var rightTrigger: UInt8 = 0
    public var thumbLX: Int16 = 0
    public var thumbLY: Int16 = 0
    public var thumbRX: Int16 = 0
    public var thumbRY: Int16 = 0

    public init() {}
}

public struct RumbleFeedback: Equatable, Sendable {
    public var leftMotor: UInt16
    public var rightMotor: UInt16
    public var sequence: UInt32
}

/// Memory-mapped shared memory bridge matching win32/xinput_bridge/shm_protocol.h (160 bytes)
public final class SHMBridge {
    private static let magic: UInt32 = 0x58494E50 // 'XINP'
    private static let version: UInt32 = 1
    private static let maxSlots = 4
    private static let headerSize = 32
    private static let slotSize = 32
    private static let totalSize = 160

    private var fd: Int32 = -1
    private var basePtr: UnsafeMutableRawPointer?
    private var currentPath: String?
    private var packetNumbers: [UInt32] = [0, 0, 0, 0]
    private var lastStates: [VirtualXboxState] = Array(repeating: VirtualXboxState(), count: 4)
    private var heartbeat: UInt32 = 0

    public var isOpen: Bool { basePtr != nil }
    public var path: String? { currentPath }

    public init() {}

    deinit {
        close()
    }

    @discardableResult
    public func open(at filePath: String) -> Bool {
        if currentPath == filePath, basePtr != nil {
            return true
        }
        close()

        let parent = (filePath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)

        let descriptor = Darwin.open(filePath, O_RDWR | O_CREAT, S_IRUSR | S_IWUSR | S_IRGRP | S_IWGRP)
        guard descriptor >= 0 else {
            return false
        }

        if ftruncate(descriptor, off_t(Self.totalSize)) != 0 {
            Darwin.close(descriptor)
            return false
        }

        let mapped = mmap(nil, Self.totalSize, PROT_READ | PROT_WRITE, MAP_SHARED, descriptor, 0)
        guard mapped != MAP_FAILED, let ptr = mapped else {
            Darwin.close(descriptor)
            return false
        }

        self.fd = descriptor
        self.basePtr = ptr
        self.currentPath = filePath

        // Initialize header
        memset(ptr, 0, Self.totalSize)
        ptr.storeBytes(of: Self.magic.littleEndian, toByteOffset: 0, as: UInt32.self)
        ptr.storeBytes(of: Self.version.littleEndian, toByteOffset: 4, as: UInt32.self)
        ptr.storeBytes(of: UInt8(1), toByteOffset: 8, as: UInt8.self) // enabled
        ptr.storeBytes(of: UInt8(Self.maxSlots), toByteOffset: 9, as: UInt8.self)
        ptr.storeBytes(of: UInt16(0), toByteOffset: 10, as: UInt16.self)
        ptr.storeBytes(of: UInt32(1).littleEndian, toByteOffset: 12, as: UInt32.self)

        return true
    }

    public func close() {
        if let ptr = basePtr {
            ptr.storeBytes(of: UInt8(0), toByteOffset: 8, as: UInt8.self)
            munmap(ptr, Self.totalSize)
            basePtr = nil
        }
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
        currentPath = nil
    }

    public func setEnabled(_ enabled: Bool) {
        guard let ptr = basePtr else { return }
        ptr.storeBytes(of: UInt8(enabled ? 1 : 0), toByteOffset: 8, as: UInt8.self)
    }

    public func writeSlot(_ index: Int, state: VirtualXboxState) {
        guard let ptr = basePtr, index >= 0, index < Self.maxSlots else { return }
        let offset = Self.headerSize + index * Self.slotSize

        if state != lastStates[index] {
            packetNumbers[index] &+= 1
            lastStates[index] = state
        }

        ptr.storeBytes(of: packetNumbers[index].littleEndian, toByteOffset: offset + 0, as: UInt32.self)
        ptr.storeBytes(of: state.buttons.littleEndian, toByteOffset: offset + 4, as: UInt16.self)
        ptr.storeBytes(of: state.leftTrigger, toByteOffset: offset + 6, as: UInt8.self)
        ptr.storeBytes(of: state.rightTrigger, toByteOffset: offset + 7, as: UInt8.self)
        ptr.storeBytes(of: state.thumbLX.littleEndian, toByteOffset: offset + 8, as: Int16.self)
        ptr.storeBytes(of: state.thumbLY.littleEndian, toByteOffset: offset + 10, as: Int16.self)
        ptr.storeBytes(of: state.thumbRX.littleEndian, toByteOffset: offset + 12, as: Int16.self)
        ptr.storeBytes(of: state.thumbRY.littleEndian, toByteOffset: offset + 14, as: Int16.self)
        ptr.storeBytes(of: UInt8(state.connected ? 1 : 0), toByteOffset: offset + 16, as: UInt8.self)
        ptr.storeBytes(of: UInt8(1), toByteOffset: offset + 17, as: UInt8.self) // Xbox 360

        heartbeat &+= 1
        ptr.storeBytes(of: heartbeat.littleEndian, toByteOffset: 12, as: UInt32.self)
    }

    public func readRumble(slot index: Int) -> RumbleFeedback? {
        guard let ptr = basePtr, index >= 0, index < Self.maxSlots else { return nil }
        let offset = Self.headerSize + index * Self.slotSize
        let left = UInt16(littleEndian: ptr.load(fromByteOffset: offset + 18, as: UInt16.self))
        let right = UInt16(littleEndian: ptr.load(fromByteOffset: offset + 20, as: UInt16.self))
        let seq = UInt32(littleEndian: ptr.load(fromByteOffset: offset + 24, as: UInt32.self))
        return RumbleFeedback(leftMotor: left, rightMotor: right, sequence: seq)
    }
}
