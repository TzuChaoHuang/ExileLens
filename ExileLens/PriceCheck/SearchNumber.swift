import Foundation

enum SearchNumber {
    static let limit = 1_000_000_000.0

    static func parse(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil else { return nil }
        guard let value = Double(text), value.isFinite, abs(value) <= limit else { return nil }
        return value
    }

    static func parseInt(_ raw: String) -> Int? {
        guard let value = parse(raw), value.rounded() == value, value >= Double(Int.min), value <= Double(Int.max) else { return nil }
        return Int(value)
    }

    static func invalidReason(minText: String, maxText: String) -> String? {
        let minRaw = minText.trimmingCharacters(in: .whitespacesAndNewlines)
        let maxRaw = maxText.trimmingCharacters(in: .whitespacesAndNewlines)
        let min = minRaw.isEmpty ? nil : parse(minRaw)
        let max = maxRaw.isEmpty ? nil : parse(maxRaw)
        if !minRaw.isEmpty && min == nil { return UIStrings.text(.invalidNumber) }
        if !maxRaw.isEmpty && max == nil { return UIStrings.text(.invalidNumber) }
        if let min, let max, min > max { return UIStrings.text(.invertedRange) }
        return nil
    }
}
