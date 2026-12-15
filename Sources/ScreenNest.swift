import Foundation

enum ScreenNest {
    static let name = "屏栖 · ScreenNest"
    static let identifier = "com.seaworld008.ScreenNest"
    static let upstream = URL(string: "https://github.com/iltekin/unplug")!
    static let legacyDomain = "com.iltekin.Unplug"
}

extension BrightnessStore {
    /// One-way import, invoked only by a confirmed menu action. Never attach
    /// the old domain as a suite or copy hardware-write consent or routing IDs.
    func importBrightness(from legacy: [String: Any]) -> Int {
        let prefix = "brightness.v1."
        var imported = 0
        for (name, raw) in legacy where name.hasPrefix(prefix) {
            let key = String(name.dropFirst(prefix.count))
            guard key == "builtin" || Self.isExternalKey(key),
                  defaults.object(forKey: name) == nil,
                  let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.doubleValue > 0, number.doubleValue <= 1 else { continue }
            remember(number.doubleValue, for: key)
            imported += 1
        }
        return imported
    }

    private static func isExternalKey(_ key: String) -> Bool {
        let fields = key.split(separator: "-", maxSplits: 3, omittingEmptySubsequences: false)
        return fields.count == 4 && UInt32(fields[0]) != nil && UInt32(fields[1]) != nil
            && ["serial", "id", "port", "uuid"].contains(String(fields[2])) && !fields[3].isEmpty
    }
}
