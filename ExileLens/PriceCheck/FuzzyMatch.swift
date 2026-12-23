import Foundation

enum FuzzyMatch {
    static func normalize(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let variants: [(String, String)] = [
            ("鏈", "鍊"),
            ("臺", "台"),
            ("裏", "裡"),
            ("爲", "為"),
            ("着", "著"),
            ("衆", "眾"),
            ("羣", "群"),
        ]
        for (from, to) in variants {
            value = value.replacingOccurrences(of: from, with: to)
        }
        return value
    }

    static func rank(query: String, candidate: String) -> Int? {
        let needle = normalize(query)
        let hay = normalize(candidate)
        guard !needle.isEmpty, !hay.isEmpty else { return nil }
        if hay == needle { return 0 }
        if hay.hasPrefix(needle) { return 1 }
        if hay.contains(needle) { return 2 }
        if needle.count >= 2, fuzzyContains(hay, needle) { return 3 }
        return nil
    }

    private static func fuzzyContains(_ hay: String, _ needle: String) -> Bool {
        let hayChars = Array(hay)
        let needleChars = Array(needle)
        guard needleChars.count <= hayChars.count + 1 else { return false }
        if needleChars.count <= hayChars.count {
            let window = needleChars.count
            if hayChars.count >= window {
                for start in 0...(hayChars.count - window) {
                    if distance(Array(hayChars[start..<(start + window)]), needleChars) <= 1 {
                        return true
                    }
                }
            }
            if window > 1, hayChars.count >= window - 1 {
                for start in 0...(hayChars.count - (window - 1)) {
                    if distance(Array(hayChars[start..<(start + window - 1)]), needleChars) <= 1 {
                        return true
                    }
                }
            }
        }
        return isSubsequence(needleChars, of: hayChars)
    }

    private static func isSubsequence(_ needle: [Character], of hay: [Character]) -> Bool {
        var index = 0
        for char in hay where index < needle.count && char == needle[index] {
            index += 1
        }
        return index == needle.count && needle.count >= 2
    }

    private static func distance(_ left: [Character], _ right: [Character]) -> Int {
        let rows = left.count
        let cols = right.count
        var previous = Array(0...cols)
        for i in 1...max(rows, 1) where rows > 0 {
            var current = [i] + Array(repeating: 0, count: cols)
            for j in 1...max(cols, 1) where cols > 0 {
                let cost = left[i - 1] == right[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return previous[cols]
    }
}
