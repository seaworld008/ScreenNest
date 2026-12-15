import Foundation
import CoreGraphics
import IOKit
import IOKit.graphics
import ColorSync

enum Hardware {
    private typealias Info = @convention(c) (UInt32) -> Unmanaged<CFDictionary>?
    private static let info: Info? = {
        guard let library = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY),
              let symbol = dlsym(library, "CoreDisplay_DisplayCreateInfoDictionary") else { return nil }
        return unsafeBitCast(symbol, to: Info.self)
    }()

    static func location(_ id: UInt32) -> String? {
        let dict = info?(id)?.takeRetainedValue() as? [String: Any]
        return dict?[kIODisplayLocationKey] as? String
    }

    static func uuid(_ id: UInt32) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }

    static func path(_ entry: io_service_t) -> String? {
        var path = [CChar](repeating: 0, count: 4096)
        guard IORegistryEntryGetPath(entry, kIOServicePlane, &path) == KERN_SUCCESS else { return nil }
        return String(cString: path)
    }

    static func stillActive(_ display: Display) -> Bool {
        CGDisplayIsActive(display.id) != 0 && stillAttached(display)
    }

    // During a failed mode preview an attached screen can stop being drawable.
    // Only allow rollback to that same physical output, never to a reused ID.
    static func stillAttached(_ display: Display) -> Bool {
        guard let identity = display.identity,
              (CGDisplayIsBuiltin(display.id) != 0) == display.builtin,
              CGDisplayVendorNumber(display.id) == display.monitor.vendor,
              CGDisplayModelNumber(display.id) == display.monitor.product else { return false }
        if let current = uuid(display.id) {
            guard current == identity.uuid else { return false }
        } else if identity.path == nil || display.location == nil { return false }
        if display.builtin { return true }
        let live = Monitor(vendor: display.monitor.vendor, product: display.monitor.product,
                           serial: CGDisplaySerialNumber(display.id))
        guard live.matches(display.monitor), location(display.id) == display.location else { return false }
        let devices = attachedHardware()
        let matching = devices.filter { $0.monitor.matches(display.monitor) && $0.path == identity.path }
        guard matching.count == 1 else { return false }
        return DisplayIdentity.resolve(display, device: matching[0], devices: devices) == identity
    }

    /// Kabloyla bağlı ekranların üretici/model kimlikleri. Apple Silicon'da her ekran çıkışının
    /// bir framebuffer'ı vardır ve yalnızca bağlı bir ekran varken "DisplayAttributes" taşır;
    /// Intel Mac'lerde bağlı her ekran için bir IODisplayConnect bulunur.
    static func attachedHardware() -> [AttachedHardware] {
        var mobile: [AttachedHardware] = []
        var legacy: [AttachedHardware] = []
        for serviceClass in ["IOMobileFramebuffer", "IODisplayConnect"] {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(serviceClass), &iterator) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }
            while case let service = IOIteratorNext(iterator), service != 0 {
                defer { IOObjectRelease(service) }
                if serviceClass == "IOMobileFramebuffer",
                   let attributes = IORegistryEntryCreateCFProperty(service, "DisplayAttributes" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any],
                   let product = attributes["ProductAttributes"] as? [String: Any],
                   let vendor = (product["LegacyManufacturerID"] as? NSNumber)?.uint32Value {
                    let monitor = Monitor(vendor: vendor, product: (product["ProductID"] as? NSNumber)?.uint32Value,
                                          serial: (product["SerialNumber"] as? NSNumber)?.uint32Value)
                    mobile.append(AttachedHardware(monitor: monitor, name: product["ProductName"] as? String,
                                                   path: path(service), serialText: product["AlphanumericSerialNumber"] as? String))
                } else if serviceClass == "IODisplayConnect",
                          let info = IODisplayCreateInfoDictionary(service, 0)?.takeRetainedValue() as? [String: Any],
                          let vendor = (info[kDisplayVendorID] as? NSNumber)?.uint32Value {
                    let monitor = Monitor(vendor: vendor, product: (info[kDisplayProductID] as? NSNumber)?.uint32Value,
                                          serial: (info[kDisplaySerialNumber] as? NSNumber)?.uint32Value)
                    legacy.append(AttachedHardware(monitor: monitor, path: info[kIODisplayLocationKey] as? String ?? path(service)))
                }
            }
        }
        // Both services can describe the same output. Preserve multiplicity within each source.
        var unmatched = mobile
        return mobile + legacy.filter { device in
            guard let index = unmatched.firstIndex(where: { $0.monitor.matches(device.monitor) }) else { return true }
            unmatched.remove(at: index)
            return false
        }
    }

}
