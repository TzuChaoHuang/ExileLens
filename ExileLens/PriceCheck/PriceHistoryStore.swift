import Foundation

final class PriceHistoryStore {
    static let shared = PriceHistoryStore()
    private let key = "exilelens.priceHistory"
    private let defaults = UserDefaults.standard

    func entries() -> [PriceHistoryEntry] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([PriceHistoryEntry].self, from: data)) ?? []
    }

    func remember(title: String, summary: String, clipboard: String) {
        var rows = entries().filter { $0.clipboard != clipboard }
        rows.insert(
            PriceHistoryEntry(
                id: UUID().uuidString,
                title: title,
                summary: summary,
                clipboard: clipboard,
                savedAt: Date()
            ),
            at: 0
        )
        if rows.count > 20 { rows = Array(rows.prefix(20)) }
        if let data = try? JSONEncoder().encode(rows) {
            defaults.set(data, forKey: key)
        }
    }
}
