import CoreGraphics
import Foundation
import IOKit
import IOKit.i2c

// Values cross the persistence/UI boundary as fractions, regardless of the
// range (e.g. 0...100 or 0...255) reported by an individual monitor.
protocol BrightnessProvider {
    func read() -> Double?
    func write(_ fraction: Double) -> Bool
    func saveSettings() -> Bool
    var supportsSave: Bool { get }
}

extension BrightnessProvider {
    func saveSettings() -> Bool { false }
    var supportsSave: Bool { false }
}

struct NativeBrightnessProvider: BrightnessProvider {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetLevel = @convention(c) (UInt32, Float) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    let display: Display

    func read() -> Double? {
        guard let lib = Self.library, let sym = dlsym(lib, "DisplayServicesGetBrightness"),
              dlsym(lib, "DisplayServicesSetBrightness") != nil, Hardware.stillActive(display) else { return nil }
        var value: Float = 0
        guard unsafeBitCast(sym, to: Get.self)(display.id, &value) == 0, (0...1).contains(value) else { return nil }
        return Double(value)
    }

    func write(_ fraction: Double) -> Bool {
        guard let lib = Self.library, let sym = dlsym(lib, "DisplayServicesSetBrightness"),
              (0...1).contains(fraction), Hardware.stillActive(display) else { return false }
        return unsafeBitCast(sym, to: SetLevel.self)(display.id, Float(fraction)) == 0
    }
}

enum DDC {
    // I²C destination 0x37, host 0x51. Include both in the checksum even
    // when the Apple Silicon driver transmits the host byte separately.
    static func packet(_ body: [UInt8]) -> [UInt8] {
        let bytes: [UInt8] = [0x51, 0x80 | UInt8(body.count)] + body
        return bytes + [bytes.reduce(0x6e, ^)]
    }

    static func luminance(_ reply: [UInt8]) -> (value: Int, maximum: Int)? {
        guard reply.count == 11, reply.starts(with: [0x6e, 0x88, 0x02, 0, 0x10]),
              reply.reduce(0x50, ^) == 0 else { return nil }
        let maximum = Int(reply[6]) * 256 + Int(reply[7])
        let value = Int(reply[8]) * 256 + Int(reply[9])
        return maximum > 0 && value <= maximum ? (value, maximum) : nil
    }

    static func setBrightness(_ fraction: Double, maximum: Int) -> [UInt8] {
        let value = Int((fraction * Double(maximum)).rounded())
        return packet([0x03, 0x10, UInt8(value >> 8), UInt8(value & 255)])
    }

    static func port(_ path: String) -> String? {
        for part in path.split(separator: "/") {
            let name = part.prefix { $0 != "@" && $0 != ":" }
            if name.hasPrefix("dispext"), Int(name.dropFirst(7)) != nil { return String(name) }
        }
        return nil
    }
}

final class DDCBrightnessProvider: BrightnessProvider {
    typealias Exchange = (_ packet: [UInt8], _ read: Bool) -> [UInt8]?
    private let exchange: Exchange
    private var maximum: Int?
    var supportsSave: Bool { true }

    init(exchange: @escaping Exchange) { self.exchange = exchange }

    convenience init?(display: Display) {
        guard !display.builtin, let path = display.identity?.path, Hardware.stillActive(display) else { return nil }
        #if arch(arm64)
        guard let bus = AppleSiliconBus(path: path) else { return nil }
        #else
        guard let bus = IntelBus(path: path) else { return nil }
        #endif
        self.init { packet, read in
            guard Hardware.stillActive(display) else { return nil }
            return bus.transfer(packet, read: read)
        }
    }

    func read() -> Double? {
        for attempt in 0..<3 {
            if attempt > 0 { usleep(120_000) }
            guard let reply = exchange(DDC.packet([0x01, 0x10]), true),
                  let result = DDC.luminance(reply) else { continue }
            maximum = result.maximum
            // Leave the bus idle before the caller's final cancellation and
            // consent checks, instead of sleeping after the checks.
            usleep(50_000)
            return Double(result.value) / Double(result.maximum)
        }
        return nil
    }

    func write(_ fraction: Double) -> Bool {
        guard let maximum, (0...1).contains(fraction) else { return false }
        return exchange(DDC.setBrightness(fraction, maximum: maximum), false) != nil
    }

    func saveSettings() -> Bool {
        return exchange(DDC.packet([0x0c]), false) != nil
    }
}

#if arch(arm64)
private final class AppleSiliconBus {
    typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    static let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
    let device: CFTypeRef
    let send: Transfer
    let receive: Transfer

    init?(path: String) {
        guard let port = DDC.port(path), let lib = Self.library,
              let create = dlsym(lib, "IOAVServiceCreateWithService"),
              let write = dlsym(lib, "IOAVServiceWriteI2C"),
              let read = dlsym(lib, "IOAVServiceReadI2C") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var matches: [io_service_t] = []
        defer { for entry in matches { IOObjectRelease(entry) } }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, nil, 0)?
                .takeRetainedValue() as? String
            if location == "External", let route = Hardware.path(entry), DDC.port(route) == port {
                matches.append(entry)
            } else { IOObjectRelease(entry) }
        }
        guard matches.count == 1,
              let service = unsafeBitCast(create, to: Create.self)(nil, matches[0]) else { return nil }
        device = service.takeRetainedValue()
        send = unsafeBitCast(write, to: Transfer.self)
        receive = unsafeBitCast(read, to: Transfer.self)
    }

    func transfer(_ packet: [UInt8], read: Bool) -> [UInt8]? {
        var bytes = Array(packet.dropFirst())
        guard bytes.withUnsafeMutableBytes({ send(device, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }) == 0 else { return nil }
        guard read else { return [] }
        usleep(80_000)
        var reply = [UInt8](repeating: 0, count: 11)
        let result = reply.withUnsafeMutableBytes { receive(device, 0x37, 0, $0.baseAddress!, UInt32($0.count)) }
        return result == 0 ? reply : nil
    }
}
#else
private final class IntelBus {
    let connection: IOI2CConnectRef

    init?(path: String) {
        // A display location on Intel is a descendant of its framebuffer.
        // Refuse ambiguous buses instead of sending a write to every bus.
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOFramebuffer"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var buses: [io_service_t] = []
        defer { for bus in buses { IOObjectRelease(bus) } }
        while case let fb = IOIteratorNext(iterator), fb != 0 {
            defer { IOObjectRelease(fb) }
            guard let root = Hardware.path(fb), path == root || path.hasPrefix(root + "/") else { continue }
            var count: IOItemCount = 0
            guard IOFBGetI2CInterfaceCount(fb, &count) == 0 else { continue }
            for index in 0..<count {
                var bus: io_service_t = 0
                if IOFBCopyI2CInterfaceForBus(fb, index, &bus) == 0 { buses.append(bus) }
            }
        }
        var handle: IOI2CConnectRef?
        guard buses.count == 1, IOI2CInterfaceOpen(buses[0], 0, &handle) == 0, let handle else { return nil }
        connection = handle
    }

    deinit { IOI2CInterfaceClose(connection, 0) }

    func transfer(_ packet: [UInt8], read: Bool) -> [UInt8]? {
        var reply = [UInt8](repeating: 0, count: 11)
        var request = IOI2CRequest()
        request.sendAddress = 0x6e
        request.sendTransactionType = UInt32(kIOI2CSimpleTransactionType)
        request.sendBytes = UInt32(packet.count)
        if read {
            request.replyAddress = 0x6f
            request.replyTransactionType = UInt32(kIOI2CDDCciReplyTransactionType)
            request.replyBytes = 11
            request.minReplyDelay = 80_000_000
        }
        let result = packet.withUnsafeBytes { payload in
            reply.withUnsafeMutableBytes { response in
                request.sendBuffer = UInt(bitPattern: payload.baseAddress!)
                if read { request.replyBuffer = UInt(bitPattern: response.baseAddress!) }
                return IOI2CSendRequest(connection, 0, &request)
            }
        }
        guard result == 0, request.result == 0, !read || request.replyBytes == 11 else { return nil }
        return read ? reply : []
    }
}
#endif
