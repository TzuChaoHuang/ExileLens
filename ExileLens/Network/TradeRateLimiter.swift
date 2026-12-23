import Foundation

actor TradeRateLimiter {
    struct Rule {
        var max: Int
        var window: TimeInterval
    }

    private struct Bucket {
        var rules: [Rule]
        var hits: [Date] = []
        var bannedUntil: Date = .distantPast
        var learnedRules: String?
        var learnedState: String?
        var learnedPolicy: String?
    }

    static let shared = TradeRateLimiter()

    // Overlay defaults after the one-request margin: 4/10s, 12/60s, 25/300s.
    private let defaultRules = [
        Rule(max: 4, window: 10),
        Rule(max: 12, window: 60),
        Rule(max: 25, window: 300),
    ]

    private var buckets: [String: Bucket] = [:]

    func waitForSlot(policy: String) async {
        while true {
            var bucket = buckets[policy] ?? Bucket(rules: defaultRules)
            let now = Date()
            if bucket.bannedUntil > now {
                let wait = bucket.bannedUntil.timeIntervalSince(now) + 0.05
                buckets[policy] = bucket
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                continue
            }

            let maxWindow = bucket.rules.map(\.window).max() ?? 0
            if maxWindow > 0 {
                bucket.hits.removeAll { now.timeIntervalSince($0) >= maxWindow }
            }

            var wait: TimeInterval = 0
            for rule in bucket.rules {
                let inWindow = bucket.hits.filter { now.timeIntervalSince($0) < rule.window }
                if inWindow.count >= rule.max, let oldestNeeded = inWindow.dropLast(rule.max - 1).first {
                    wait = max(wait, rule.window - now.timeIntervalSince(oldestNeeded) + 0.05)
                }
            }

            if wait <= 0 {
                bucket.hits.append(now)
                buckets[policy] = bucket
                return
            }

            buckets[policy] = bucket
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        }
    }

    @discardableResult
    func ingest(fallbackPolicy: String, headers: [String: String]) -> String {
        let policy = headers["x-rate-limit-policy"] ?? fallbackPolicy
        var bucket = buckets[policy] ?? Bucket(rules: defaultRules)
        bucket.learnedPolicy = headers["x-rate-limit-policy"]
        if let ruleText = headers["x-rate-limit-ip"], !ruleText.isEmpty {
            bucket.rules = parseRules(ruleText)
            bucket.learnedRules = ruleText
        }
        if let state = headers["x-rate-limit-ip-state"], !state.isEmpty {
            bucket.learnedState = state
            let now = Date()
            for part in state.split(separator: ",") {
                let fields = part.split(separator: ":")
                if fields.count >= 3, let ban = Double(fields[2]), ban > 0 {
                    bucket.bannedUntil = max(bucket.bannedUntil, now.addingTimeInterval(ban))
                }
            }
        }
        buckets[policy] = bucket
        return policy
    }

    func noteRetryAfter(policy: String, headers: [String: String]) {
        let retry = Double(headers["retry-after"] ?? "") ?? 5
        var bucket = buckets[policy] ?? Bucket(rules: defaultRules)
        bucket.bannedUntil = max(bucket.bannedUntil, Date().addingTimeInterval(retry))
        buckets[policy] = bucket
    }

    func snapshot(policy: String) -> [String: String] {
        let bucket = buckets[policy]
        return [
            "policy": bucket?.learnedPolicy ?? policy,
            "rules": bucket?.learnedRules ?? "",
            "state": bucket?.learnedState ?? "",
        ]
    }

    private func parseRules(_ text: String) -> [Rule] {
        text.split(separator: ",").compactMap { part in
            let fields = part.split(separator: ":")
            guard fields.count >= 2, let max = Int(fields[0]), let window = Double(fields[1]) else {
                return nil
            }
            return Rule(max: Swift.max(1, max - 1), window: window)
        }
    }
}
