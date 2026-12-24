import Foundation

enum SafeNumber {
    static func integerText(_ value: Double) -> String? {
        guard value.isFinite, value.rounded() == value else { return nil }
        guard value >= Double(Int.min), value <= Double(Int.max) else { return nil }
        return String(Int(value))
    }

    static func display(_ value: Double) -> String {
        if let text = integerText(value) { return text }
        guard value.isFinite else { return "—" }
        return String(format: "%g", value)
    }
}
