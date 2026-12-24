import Foundation

struct UpstreamManifest: Codable {
    struct Overlay: Codable {
        var repo: String
        var commit: String
        var version: String
    }

    struct EE2: Codable {
        var repo: String
        var commit: String
        var languages: [String]
        var indexFormat: String
        var indexReason: String
    }

    struct Counts: Codable {
        var items: Int
        var stats: Int
        var itemNames: Int
        var itemRefs: Int
        var statRefs: Int
        var statMatchers: Int
    }

    var overlay: Overlay
    var ee2: EE2
    var counts: [String: Counts]
}

struct BundledDataReport {
    var manifest: UpstreamManifest
    var overlayFiles: [String]
    var chineseItemClass: String
    var chineseRarity: String
    var wisdomScrollName: String
    var wisdomScrollRef: String
    var wisdomScrollLine: Int
}

enum BundledDataError: LocalizedError {
    case missingRoot
    case missingFile(String)
    case invalidJSON(String)
    case missingIndex(String)
    case missingRecord(String)

    var errorDescription: String? {
        switch self {
        case .missingRoot:
            return UIStrings.text(.bundledDataMissingRoot)
        case .missingFile(let name):
            return UIStrings.format(.bundledDataMissingFile, name)
        case .invalidJSON(let name):
            return UIStrings.format(.bundledDataInvalidJSON, name)
        case .missingIndex(let key):
            return UIStrings.format(.bundledDataMissingIndex, key)
        case .missingRecord(let detail):
            return UIStrings.format(.bundledDataMissingRecord, detail)
        }
    }
}

final class BundledDataStore {
    static let shared = BundledDataStore()

    let root: URL

    private init(bundle: Bundle = .main) {
        if let url = bundle.url(forResource: "UpstreamData", withExtension: nil) {
            root = url
        } else if let resource = bundle.resourceURL {
            root = resource.appendingPathComponent("UpstreamData", isDirectory: true)
        } else {
            root = URL(fileURLWithPath: "/missing-UpstreamData")
        }
    }

    func loadManifest() throws -> UpstreamManifest {
        let data = try read("UPSTREAM.json")
        return try JSONDecoder().decode(UpstreamManifest.self, from: data)
    }

    func loadJSONObject(_ relativePath: String) throws -> Any {
        let data = try read(relativePath)
        do {
            return try JSONSerialization.jsonObject(with: data)
        } catch {
            throw BundledDataError.invalidJSON(relativePath)
        }
    }

    func lookupItem(language: String, nameKey: String) throws -> (line: Int, record: [String: Any]) {
        let indexPath = "ee2/\(language)/items-name.index.json"
        guard let index = try loadJSONObject(indexPath) as? [String: Any] else {
            throw BundledDataError.invalidJSON(indexPath)
        }
        guard let line = intValue(index[nameKey]) else {
            throw BundledDataError.missingIndex(nameKey)
        }
        let record = try ndjsonRecord(relativePath: "ee2/\(language)/items.ndjson", line: line)
        return (line, record)
    }

    func clientString(language: String, key: String) throws -> String {
        let path = "ee2/\(language)/client_strings.json"
        guard let object = try loadJSONObject(path) as? [String: Any],
              let value = object[key] as? String else {
            throw BundledDataError.missingRecord("\(path)#\(key)")
        }
        return value
    }

    func verify() throws -> BundledDataReport {
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw BundledDataError.missingRoot
        }
        let manifest = try loadManifest()
        let overlayFiles = [
            "overlay/cx-catalog.json",
            "overlay/cx-map.json",
            "overlay/mod-ranges.json",
            "overlay/desecration-pool.json",
            "overlay/bonded-rune-ids.json",
            "overlay/pools-data.json",
            "overlay/trade-map.json",
        ]
        for file in overlayFiles {
            _ = try loadJSONObject(file)
        }
        let itemClass = try clientString(language: "cmn-Hant", key: "ITEM_CLASS")
        let rarity = try clientString(language: "cmn-Hant", key: "RARITY")
        let lookup = try lookupItem(language: "cmn-Hant", nameKey: "ITEM::知識卷軸")
        let name = lookup.record["name"] as? String ?? ""
        let ref = lookup.record["refName"] as? String ?? ""
        return BundledDataReport(
            manifest: manifest,
            overlayFiles: overlayFiles,
            chineseItemClass: itemClass,
            chineseRarity: rarity,
            wisdomScrollName: name,
            wisdomScrollRef: ref,
            wisdomScrollLine: lookup.line
        )
    }

    private func read(_ relativePath: String) throws -> Data {
        let url = root.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw BundledDataError.missingFile(relativePath)
        }
        return try Data(contentsOf: url)
    }

    private func ndjsonRecord(relativePath: String, line: Int) throws -> [String: Any] {
        let text = String(decoding: try read(relativePath), as: UTF8.self)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard line >= 0, line < lines.count else {
            throw BundledDataError.missingRecord("\(relativePath):\(line)")
        }
        let raw = lines[line].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = raw.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BundledDataError.invalidJSON("\(relativePath):\(line)")
        }
        return object
    }

    private func intValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }
}
