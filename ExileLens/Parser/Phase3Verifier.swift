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
            switch ItemParser.parseClipboard(text) {
            case .success(let item):
                samples.append(["name": name, "ok": true, "parsed": item.summary()])
            case .failure(let error):
                failures += 1
                let message: String
                switch error {
                case .message(let text): message = text
                }
                samples.append(["name": name, "ok": false, "error": message])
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
