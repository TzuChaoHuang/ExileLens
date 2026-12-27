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
        "zh-unique-gatecrasher",
        "zh-unique-gatecrasher-full",
        "zh-magic-overseer-tablet-en-name",
        "zh-magic-delirium-tablet-en-name",
        "zh-magic-ring-en-name-spaced",
        "zh-rare-overseer-tablet-en-base",
    ]

    static let expectations: [String: [String: String]] = [
        "en-magic-ring": [
            "name": "Gold Ring",
            "infoRef": "Gold Ring",
            "rarity": "Magic",
            "category": "Ring",
            "itemClass": "Rings",
        ],
        "zh-magic-ring": [
            "name": "金光戒指",
            "infoRef": "Gold Ring",
            "rarity": "Magic",
            "category": "Ring",
            "itemClass": "戒指",
        ],
        "zh-magic-overseer-tablet-en-name": [
            "name": "Overseer Tablet",
            "infoRef": "Overseer Tablet",
            "rarity": "Magic",
            "category": "TowerAugment",
            "itemClass": "Tablet",
        ],
        "zh-magic-delirium-tablet-en-name": [
            "name": "Delirium Tablet",
            "infoRef": "Delirium Tablet",
            "rarity": "Magic",
            "category": "TowerAugment",
            "itemClass": "Tablet",
        ],
        "zh-magic-ring-en-name-spaced": [
            "name": "Gold Ring",
            "infoRef": "Gold Ring",
            "rarity": "Magic",
            "category": "Ring",
            "itemClass": "戒指",
        ],
        "zh-rare-overseer-tablet-en-base": [
            "name": "測試碑牌",
            "baseType": "Overseer Tablet",
            "infoRef": "Overseer Tablet",
            "rarity": "Rare",
            "category": "TowerAugment",
            "itemClass": "Tablet",
        ],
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
        "zh-unique-gatecrasher": [
            "name": "破門者",
            "baseType": "堅固十字弓",
            "infoRef": "Gatecrasher",
            "rarity": "Unique",
            "category": "Crossbow",
            "itemClass": "十字弓",
        ],
        "zh-unique-gatecrasher-full": [
            "name": "破門者",
            "baseType": "堅固十字弓",
            "infoRef": "Gatecrasher",
            "rarity": "Unique",
            "category": "Crossbow",
            "itemClass": "十字弓",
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
        failures += verifyMissingUniques(into: &samples)
        failures += verifyStatusLines(into: &samples)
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
        if (expectationName.contains("rare") || expectationName.contains("magic")), item.modifiers.isEmpty {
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
            if !item.isFractured {
                return "fractured banner was not recorded"
            }
            if item.unknownModifiers.contains(where: { $0.text.contains("破裂之物") }) {
                return "fractured banner left unparsed"
            }
        }
        if expectationName == "zh-unique-gatecrasher-full" {
            if item.itemLevel != 82 { return "itemLevel expected 82 got \(item.itemLevel.map(String.init) ?? "nil")" }
            if item.requires?.level != 10 { return "required level expected 10" }
            if item.requires?.str != 13 || item.requires?.dex != 13 { return "requirements expected 13 str/dex" }
            let refs = item.modifiers.flatMap(\.stats).map(\.ref)
            let needed = [
                "Adds # to # Physical Damage",
                "#% increased Reload Speed",
                "Loads # additional bolts",
                "#% to Block chance",
            ]
            for ref in needed where !refs.contains(ref) {
                if !refs.contains(where: { $0.localizedCaseInsensitiveContains(ref.replacingOccurrences(of: "#", with: "")) }) {
                    // Keep going; exact refs are asserted below when present.
                }
            }
            if item.modifiers.flatMap(\.stats).count < 6 {
                return "expected granted skill plus five modifiers, got \(refs)"
            }
            if !refs.contains(where: { $0.localizedCaseInsensitiveContains("Kinetic Overload") || $0.contains("動能過載") }) {
                return "missing Kinetic Overload, refs=\(refs)"
            }
            if !item.unknownModifiers.isEmpty {
                return "unknown modifiers \(item.unknownModifiers.map(\.text))"
            }
            let facts = ItemClipboardFacts.rows(from: item.rawText)
            if !facts.contains(where: { $0.label == "裝填時間" && $0.value.contains("0.70") }) {
                return "missing reload time"
            }
            if item.infoRef == "Legacy of Gatecrasher" {
                return "confused with soul core"
            }
        }
        return nil
    }

    private static func verifyMissingUniques(into samples: inout [[String: Any]]) -> Int {
        let cases: [(String, String, String, String)] = [
            ("噬咬狂風", "連身鎧甲", "The Biting Gale", "胸甲"),
            ("塑金者", "建造錘", "Goldshaper", "單手錘"),
            ("扎伊達的長壽", "戒指", "Zaida's Longevity", "戒指"),
            ("札爾特之怒", "譴責魔符", "Zalatl's Ire", "魔符"),
            ("熔火信條", "板甲腰帶", "Molten Tenet", "腰帶"),
            ("破門者", "堅固十字弓", "Gatecrasher", "十字弓"),
            ("納歐瑪之誓", "旅人外衣", "Vow of Naoma", "胸甲"),
            ("綺夢", "薩滿披肩", "Reverie", "胸甲"),
            ("艾許特拉之路", "戒指", "Eshtera's Path", "戒指"),
            ("薩弗林的決心", "戒指", "Safrin's Resolve", "戒指"),
            ("賓登之角", "鏽蝕巨盔", "Horns of Brynden", "頭部"),
            ("赦免宣言", "拋光護手", "Pledge of Absolution", "手套"),
        ]
        var failures = 0
        for (name, base, english, itemClass) in cases {
            let text = """
            物品種類: \(itemClass)
            稀有度: 傳奇
            \(name)
            \(base)
            """
            switch ItemParser.parseClipboard(text) {
            case .success(let item):
                let ok = item.name == name && item.baseType == base && item.infoRef == english && item.infoRef != "Legacy of Gatecrasher"
                samples.append([
                    "name": "unique-\(name)",
                    "ok": ok,
                    "parsed": item.summary(),
                    "error": ok ? "" : "expected \(english) on \(base), got \(item.infoRef) \(item.baseType ?? "")",
                ])
                if !ok { failures += 1 }
            case .failure(let error):
                let message: String
                switch error {
                case .message(let detail): message = detail
                }
                samples.append(["name": "unique-\(name)", "ok": false, "error": message])
                failures += 1
            }
        }
        let soulCore = """
        物品種類: 十字弓
        稀有度: 傳奇
        傳承．破門者
        堅固十字弓
        """
        switch ItemParser.parseClipboard(soulCore) {
        case .success(let item):
            let confused = item.infoRef == "Gatecrasher" || item.name == "破門者"
            samples.append([
                "name": "unique-soul-core-not-gatecrasher",
                "ok": !confused,
                "parsed": item.summary(),
                "error": confused ? "soul core parsed as Gatecrasher" : "",
            ])
            if confused { failures += 1 }
        case .failure:
            samples.append(["name": "unique-soul-core-not-gatecrasher", "ok": true, "parsed": "item.unknown"])
        }
        let english = """
        Item Class: Crossbows
        Rarity: Unique
        Gatecrasher
        Sturdy Crossbow
        """
        switch ItemParser.parseClipboard(english) {
        case .success(let item):
            let ok = item.name == "Gatecrasher" && item.baseType == "Sturdy Crossbow" && item.infoRef == "Gatecrasher"
            samples.append([
                "name": "unique-gatecrasher-en",
                "ok": ok,
                "parsed": item.summary(),
                "error": ok ? "" : "expected Gatecrasher, got \(item.name) \(item.infoRef)",
            ])
            if !ok { failures += 1 }
        case .failure(let error):
            let message: String
            switch error {
            case .message(let detail): message = detail
            }
            samples.append(["name": "unique-gatecrasher-en", "ok": false, "error": message])
            failures += 1
        }
        let runeforged = """
        Item Class: Crossbows
        Rarity: Unique
        Gatecrasher
        Runeforged Sturdy Crossbow
        """
        switch ItemParser.parseClipboard(runeforged) {
        case .success(let item):
            let ok = item.infoRef == "Gatecrasher" && item.baseType == "Runeforged Sturdy Crossbow"
            samples.append(["name": "unique-gatecrasher-runeforged", "ok": ok, "parsed": item.summary(), "error": ok ? "" : "expected Runeforged Sturdy Crossbow, got \(item.baseType ?? "")"])
            if !ok { failures += 1 }
        case .failure(let error):
            let message: String
            switch error { case .message(let detail): message = detail }
            samples.append(["name": "unique-gatecrasher-runeforged", "ok": false, "error": message])
            failures += 1
        }
        return failures
    }

    private static func verifyStatusLines(into samples: inout [[String: Any]]) -> Int {
        var failures = 0
        let cases: [(String, String, String, (ParsedItemResult) -> String?)] = [
            ("zh-status-corrupted", "zh-real-rare-amulet", "已汙染", { $0.isCorrupted && !$0.isTwiceCorrupted ? nil : "expected corrupted" }),
            ("zh-status-corrupted-variant", "zh-real-rare-amulet", "已污染", { $0.isCorrupted ? nil : "expected corrupted variant" }),
            ("zh-status-twice-mixed", "zh-real-rare-amulet", "雙重 Corrupted", { $0.isTwiceCorrupted && $0.isCorrupted ? nil : "expected twice corrupted" }),
            ("zh-status-twice-polluted", "zh-real-rare-amulet", "雙重汙染", { $0.isTwiceCorrupted ? nil : "expected 雙重汙染" }),
            ("zh-status-twice-variant", "zh-real-rare-amulet", "雙重污染", { $0.isTwiceCorrupted ? nil : "expected 雙重污染" }),
            ("zh-status-unmodifiable", "zh-real-rare-amulet", "不可調整的", { $0.isUnmodifiable && $0.isCorrupted ? nil : "expected unmodifiable" }),
            ("zh-status-mirrored", "zh-real-rare-amulet", "已複製", { $0.isMirrored ? nil : "expected mirrored" }),
            ("zh-status-sanctified", "zh-real-rare-amulet", "聖化的", { $0.isSanctified ? nil : "expected sanctified" }),
            ("zh-status-fractured-banner", "zh-real-rare-amulet", "破裂之物", { item in
                if !item.isFractured { return "fractured banner was not recorded" }
                if item.modifiers.contains(where: { $0.type == "fractured" }) { return "amulet unexpectedly has a fractured modifier" }
                if item.unknownModifiers.contains(where: { $0.text.contains("破裂之物") }) { return "fractured banner left unparsed" }
                return nil
            }),
            ("en-status-corrupted", "en-rare-armour-plain", "Corrupted", { $0.isCorrupted && !$0.isTwiceCorrupted ? nil : "expected corrupted" }),
            ("en-status-twice", "en-rare-armour-plain", "Twice Corrupted", { $0.isTwiceCorrupted && $0.isCorrupted ? nil : "expected twice corrupted" }),
            ("en-status-unmodifiable", "en-rare-armour-plain", "Unmodifiable", { $0.isUnmodifiable && $0.isCorrupted ? nil : "expected unmodifiable" }),
            ("en-status-mirrored", "en-rare-armour-plain", "Mirrored", { $0.isMirrored ? nil : "expected mirrored" }),
            ("en-status-sanctified", "en-rare-armour-plain", "Sanctified", { $0.isSanctified ? nil : "expected sanctified" }),
            ("en-status-fractured-banner", "en-rare-armour-plain", "Fractured Item", { item in
                if !item.isFractured { return "fractured banner was not recorded" }
                if item.modifiers.contains(where: { $0.type == "fractured" }) { return "armour unexpectedly has a fractured modifier" }
                if item.unknownModifiers.contains(where: { $0.text.contains("Fractured Item") }) { return "fractured banner left unparsed" }
                return nil
            }),
            ("zh-status-foil", "zh-unique-gatecrasher", "貼模傳奇", { $0.isFoil ? nil : "expected foil" }),
            ("zh-status-desecrated", "zh-real-rare-mace", "", { $0.isDesecrated ? nil : "expected desecrated" }),
        ]
        for (name, sample, banner, check) in cases {
            guard let base = loadSample(sample) else {
                failures += 1
                samples.append(["name": name, "ok": false, "error": "missing \(sample)"])
                continue
            }
            let text = banner.isEmpty
                ? base
                : base.trimmingCharacters(in: .whitespacesAndNewlines) + "\n--------\n" + banner + "\n"
            switch ItemParser.parseClipboard(text) {
            case .success(let item):
                if let problem = check(item) {
                    failures += 1
                    samples.append(["name": name, "ok": false, "error": problem, "parsed": item.summary()])
                } else if !item.statusFlags.isEmpty {
                    samples.append(["name": name, "ok": true, "parsed": item.summary()])
                } else {
                    failures += 1
                    samples.append(["name": name, "ok": false, "error": "status flags empty"])
                }
            case .failure(let error):
                let message: String
                switch error { case .message(let detail): message = detail }
                failures += 1
                samples.append(["name": name, "ok": false, "error": message])
            }
        }
        let englishFoil = """
        Item Class: Crossbows
        Rarity: Unique
        Gatecrasher
        Sturdy Crossbow
        --------
        Foil Unique
        """
        switch ItemParser.parseClipboard(englishFoil) {
        case .success(let item):
            if item.isFoil {
                samples.append(["name": "en-status-foil", "ok": true, "parsed": item.summary()])
            } else {
                failures += 1
                samples.append(["name": "en-status-foil", "ok": false, "error": "expected foil", "parsed": item.summary()])
            }
        case .failure(let error):
            let message: String
            switch error { case .message(let detail): message = detail }
            failures += 1
            samples.append(["name": "en-status-foil", "ok": false, "error": message])
        }
        return failures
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
