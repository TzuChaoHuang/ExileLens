import Foundation

enum CopyPriceVerifier {
    static var reportURL: URL {
        AppLog.shared.directory.appendingPathComponent("copy-price-check.json")
    }

    @MainActor
    static func run(overlay: OverlayPanelController) async -> Bool {
        var checks: [[String: Any]] = []
        var failed = false

        func record(_ name: String, _ ok: Bool, _ detail: String) {
            checks.append(["name": name, "ok": ok, "detail": detail])
            if !ok { failed = true }
            AppLog.shared.write("copy price verify \(name) \(ok ? "ok" : "FAIL") \(detail)")
        }

        guard let sample = Phase3Verifier.loadSample("zh-real-rare-mace") else {
            record("sample", false, "missing zh-real-rare-mace")
            write(checks, failed: true)
            return false
        }

        let parsedOnly = overlay.showParseResult(sample)
        record(
            "manual-parse-stays-idle",
            parsedOnly && isIdle(overlay.currentPricePhase),
            "parsed=\(parsedOnly) phase=\(overlay.pricePhaseSummary()) generation=\(overlay.priceCheckGeneration)"
        )

        overlay.showCopiedItem(sample)
        let started = !isIdle(overlay.currentPricePhase)
        record(
            "copy-parse-starts-check",
            started,
            "phase=\(overlay.pricePhaseSummary()) generation=\(overlay.priceCheckGeneration)"
        )

        let firstFinished = await waitUntilSettled(overlay, timeout: 90)
        record(
            "copy-parse-check-finished",
            firstFinished && !isIdle(overlay.currentPricePhase) && !isLoading(overlay.currentPricePhase),
            "phase=\(overlay.pricePhaseSummary()) generation=\(overlay.priceCheckGeneration)"
        )

        let afterFirst = overlay.priceCheckGeneration
        let toggled = overlay.toggleFirstEnabledFilter()
        record(
            "filter-change-no-search",
            toggled != nil && overlay.priceCheckGeneration == afterFirst && !isLoading(overlay.currentPricePhase),
            "filter=\(toggled ?? "nil") generation=\(overlay.priceCheckGeneration) stale=\(overlay.priceResultsStale) phase=\(overlay.pricePhaseSummary())"
        )

        overlay.chooseMatchModeForCheck(.exact)
        record(
            "match-mode-no-search",
            overlay.currentMatchMode == .exact && overlay.priceCheckGeneration == afterFirst && !isLoading(overlay.currentPricePhase),
            "mode=\(overlay.currentMatchMode.rawValue) generation=\(overlay.priceCheckGeneration) stale=\(overlay.priceResultsStale) phase=\(overlay.pricePhaseSummary())"
        )

        overlay.pressSearchForCheck()
        let searched = overlay.priceCheckGeneration == afterFirst + 1 && isLoading(overlay.currentPricePhase)
        record(
            "search-starts-one-check",
            searched,
            "generation=\(overlay.priceCheckGeneration) expected=\(afterFirst + 1) phase=\(overlay.pricePhaseSummary())"
        )

        let secondFinished = await waitUntilSettled(overlay, timeout: 90)
        record(
            "search-check-finished",
            secondFinished && overlay.priceCheckGeneration == afterFirst + 1 && !isLoading(overlay.currentPricePhase),
            "phase=\(overlay.pricePhaseSummary()) generation=\(overlay.priceCheckGeneration)"
        )

        write(checks, failed: failed)
        return !failed
    }

    private static func isIdle(_ phase: PriceCheckPhase) -> Bool {
        if case .idle = phase { return true }
        return false
    }

    private static func isLoading(_ phase: PriceCheckPhase) -> Bool {
        if case .loading = phase { return true }
        return false
    }

    @MainActor
    private static func waitUntilSettled(_ overlay: OverlayPanelController, timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if overlay.priceCheckFinished() && !isLoading(overlay.currentPricePhase) && !isIdle(overlay.currentPricePhase) {
                return true
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return false
    }

    private static func write(_ checks: [[String: Any]], failed: Bool) {
        let report: [String: Any] = ["ok": !failed, "checks": checks]
        guard let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: reportURL, options: .atomic)
    }
}
