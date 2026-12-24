import Foundation

enum SafeNumber {
    static func exactInt(_ value: Double) -> Int? {
        guard value.isFinite, value.rounded() == value else { return nil }
        // Double(Int.max) rounds to 2^63, which is outside Int and traps on conversion.
        guard value >= Double(Int.min), value < Double(Int.max) else { return nil }
        return Int(value)
    }

    static func exactInt(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let value = Int(trimmed) { return value }
        guard let number = Double(trimmed) else { return nil }
        return exactInt(number)
    }

    static func integerText(_ value: Double) -> String? {
        guard let integer = exactInt(value) else { return nil }
        return String(integer)
    }

    static func display(_ value: Double) -> String {
        if let text = integerText(value) { return text }
        guard value.isFinite else { return "—" }
        return String(format: "%g", value)
    }
}
