import Foundation

enum Phase3Verifier {
    static var reportURL: URL {
        AppLog.shared.directory.appendingPathComponent("phase3-parser.json")
    }

    static let sampleNames = [
        "en-currency",
        "en-magic-ring",
        "en-rare-armour-advanced",
        "en-rare-armour-plain",
        "zh-currency",
        "zh-magic-ring",
        "zh-rare-armour-advanced",
        "zh-rare-armour-plain",
        "en-real-regal-orb",
        "zh-real-regal-orb",
        "zh-real-rare-mace",
        "zh-real-rare-ring",
        "zh-real-rare-amulet",
        "zh-real-rare-shield",
    ]

    static let expectations: [String: [String: String]] = [
        "en-real-regal-orb": [
            "name": "Regal Orb",
            "infoRef": "Regal Orb",
            "rarity": "Currency",
            "category": "Currency",
            "itemClass": "Stackable Currency",
        ],
        "zh-real-regal-orb": [
            "name": "富豪石",
            "infoRef": "Regal Orb",
            "rarity": "Currency",
            "category": "Currency",
            "itemClass": "可堆疊通貨",
        ],
        "zh-real-rare-mace": [
            "name": "凋落 之星",
            "baseType": "鬥爭鎬",
            "infoRef": "Strife Pick",
            "rarity": "Rare",
            "category": "One Hand Mace",
            "itemClass": "單手錘",
        ],
        "zh-real-rare-ring": [
            "name": "猛攻 魔語",
            "baseType": "黃玉戒指",
            "infoRef": "Topaz Ring",
            "rarity": "Rare",
            "category": "Ring",
            "itemClass": "戒指",
        ],
        "zh-real-rare-amulet": [
            "name": "疫源 護心符",
            "baseType": "帝金護身符",
            "infoRef": "Gold Amulet",
            "rarity": "Rare",
            "category": "Amulet",
            "itemClass": "項鍊",
        ],
        "zh-real-rare-shield": [
            "name": "心靈 榮耀之紋",
            "baseType": "塔赫亞塔盾",
            "infoRef": "Tawhoan Tower Shield",
            "rarity": "Rare",
            "category": "Shield",
            "itemClass": "塔盾",
        ],
    ]

    static func run() -> [String: Any] {
        var samples: [[String: Any]] = []
        var failures = 0
        for name in sampleNames {
            guard let text = loadSample(name) else {
                failures += 1
                samples.append(["name": name, "ok": false, "error": "missing sample"])
                continue
            }
            failures += record(name: name, text: text, into: &samples)
            if expectations[name] != nil {
                let crlf = text.replacingOccurrences(of: "\n", with: "\r\n")
                failures += record(name: "\(name)-crlf", text: crlf, into: &samples, expectationName: name)
                let cr = text.replacingOccurrences(of: "\n", with: "\r")
                failures += record(name: "\(name)-cr", text: cr, into: &samples, expectationName: name)
            }
        }
        let report: [String: Any] = [
            "ok": failures == 0,
            "failures": failures,
            "samples": samples,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: reportURL)
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
        return report
    }

    private static func record(name: String, text: String, into samples: inout [[String: Any]], expectationName: String? = nil) -> Int {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            var row: [String: Any] = ["name": name, "ok": true, "parsed": item.summary()]
            if let problem = mismatch(item, expectationName: expectationName ?? name) {
                row["ok"] = false
                row["error"] = problem
                samples.append(row)
                return 1
            }
            samples.append(row)
            return 0
        case .failure(let error):
            let message: String
            switch error {
            case .message(let text): message = text
            }
            samples.append(["name": name, "ok": false, "error": message])
            return 1
        }
    }

    private static func mismatch(_ item: ParsedItemResult, expectationName: String) -> String? {
        guard let expected = expectations[expectationName] else {
            if item.modifiers.isEmpty && (expectationName.contains("rare") || expectationName.contains("magic")) {
                return "expected modifiers"
            }
            return nil
        }
        let actual: [String: String] = [
            "name": item.name,
            "baseType": item.baseType ?? "",
            "infoRef": item.infoRef,
            "rarity": item.rarity ?? "",
            "category": item.category ?? "",
            "itemClass": item.itemClass ?? "",
        ]
        for (key, value) in expected where actual[key] != value {
            return "\(key) expected \(value) got \(actual[key] ?? "")"
        }
        if expectationName.contains("rare"), item.modifiers.isEmpty {
            return "expected modifiers"
        }
        if expectationName == "zh-real-rare-mace" {
            let types = Set(item.modifiers.map(\.type))
            for needed in ["rune", "implicit", "crafted", "desecrated", "explicit"] where !types.contains(needed) {
                return "missing modifier type \(needed)"
            }
        }
        if expectationName == "zh-real-rare-ring" {
            if !item.modifiers.contains(where: { $0.type == "fractured" }) {
                return "missing fractured modifier"
            }
        }
        return nil
    }

    static func loadSample(_ name: String) -> String? {
        let bundle = Bundle.main
        if let url = bundle.url(forResource: name, withExtension: "txt", subdirectory: "ParserSamples") {
            return try? String(contentsOf: url, encoding: .utf8)
        }
        if let root = bundle.resourceURL?.appendingPathComponent("ParserSamples/\(name).txt"),
           let text = try? String(contentsOf: root, encoding: .utf8) {
            return text
        }
        return nil
    }
}
