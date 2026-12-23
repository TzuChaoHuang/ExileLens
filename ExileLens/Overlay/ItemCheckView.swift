import AppKit

final class ItemCheckView: NSView {
    private let stack = NSStackView()
    private var hotkeyHint = "複製快速鍵會送出 Ctrl+C。Esc 關閉。"
    private var permissionNote: String?
    private var presentation: Presentation = .empty
    private var pricePhase: PriceCheckPhase = .idle
    private var filters: [PriceFilterRow] = []
    private var quickMode = false
    private var selectedListing: Int?
    private var history: [PriceHistoryEntry] = []

    var onToggleFilter: ((String) -> Void)?
    var onResearch: (() -> Void)?
    var onToggleQuickMode: (() -> Void)?
    var onOpenTrade: (() -> Void)?
    var onLogin: (() -> Void)?
    var onOpenHistory: ((PriceHistoryEntry) -> Void)?
    var onSelectListing: ((Int) -> Void)?

    private enum Presentation {
        case empty
        case status(String)
        case error(String, String?)
        case item(ParsedItemResult)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = ItemCheckStyle.panelBackground.cgColor
        layer?.cornerRadius = 16
        layer?.borderWidth = 1
        layer?.borderColor = ItemCheckStyle.border.cgColor
        layer?.masksToBounds = true

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 16, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 340),
        ])
        showEmpty()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateHotkeyHint(_ text: String) {
        guard hotkeyHint != text else { return }
        hotkeyHint = text
        render()
    }

    func updatePermission(trusted: Bool) {
        let note = trusted ? nil : "模擬複製需要輔助使用權限。可從選單列要求權限。"
        guard permissionNote != note else { return }
        permissionNote = note
        render()
    }

    func showEmpty() {
        presentation = .empty
        pricePhase = .idle
        filters = []
        selectedListing = nil
        history = PriceHistoryStore.shared.entries()
        render()
    }

    func showStatus(_ message: String) {
        presentation = .status(message)
        render()
    }

    func showError(_ message: String, detail: String?) {
        presentation = .error(message, detail)
        render()
    }

    func show(item: ParsedItemResult) {
        presentation = .item(item)
        pricePhase = .loading("正在查價…")
        filters = []
        selectedListing = nil
        render()
    }

    func showPrice(_ phase: PriceCheckPhase, filters: [PriceFilterRow], quickMode: Bool) {
        pricePhase = phase
        self.filters = filters
        self.quickMode = quickMode
        render()
    }

    func selectListing(_ index: Int?) {
        selectedListing = index
        render()
    }

    private func render() {
        switch presentation {
        case .empty:
            rebuild {
                addBody(ItemCheckStyle.label("尚未複製物品。", font: .systemFont(ofSize: 13), color: ItemCheckStyle.muted, wrap: true))
                addBody(ItemCheckStyle.label("把游標移到物品上，再按複製快速鍵。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.faint, wrap: true))
                if !history.isEmpty {
                    addBody(sectionLabel("最近查價"))
                    for entry in history.prefix(6) {
                        addBody(historyButton(entry))
                    }
                }
            }
        case .status(let message):
            rebuild {
                addBody(ItemCheckStyle.label(message, font: .systemFont(ofSize: 13), color: ItemCheckStyle.muted, wrap: true))
            }
        case .error(let message, let detail):
            rebuild {
                addBody(ItemCheckStyle.label("無法解析這件物品。", font: .systemFont(ofSize: 14, weight: .medium), color: ItemCheckStyle.negative, wrap: true))
                addBody(ItemCheckStyle.label(message, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
                if let detail, !detail.isEmpty {
                    addBody(ItemCheckStyle.label(detail, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
                }
            }
        case .item(let item):
            rebuild {
                stack.addArrangedSubview(itemCard(item))
                pinWidth(stack.arrangedSubviews.last!)
            }
        }
    }

    private func rebuild(body: () -> Void) {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let accent = NSView()
        accent.wantsLayer = true
        accent.layer?.backgroundColor = ItemCheckStyle.gold.cgColor
        accent.translatesAutoresizingMaskIntoConstraints = false
        accent.widthAnchor.constraint(equalToConstant: 18).isActive = true
        accent.heightAnchor.constraint(equalToConstant: 2).isActive = true
        stack.addArrangedSubview(accent)

        let title = ItemCheckStyle.label("物品檢查", font: ItemCheckStyle.serif(24), color: ItemCheckStyle.text)
        stack.addArrangedSubview(title)
        pinWidth(title)

        let subtitle = ItemCheckStyle.label("查看已複製物品，並用目前掛單或通貨價格查價。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true)
        stack.addArrangedSubview(subtitle)
        pinWidth(subtitle)

        body()

        if let permissionNote {
            let note = ItemCheckStyle.label(permissionNote, font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft, wrap: true)
            stack.addArrangedSubview(note)
            pinWidth(note)
        }

        let footer = ItemCheckStyle.label(hotkeyHint, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true)
        stack.addArrangedSubview(footer)
        pinWidth(footer)
    }

    private func addBody(_ view: NSView) {
        stack.addArrangedSubview(view)
        pinWidth(view)
    }

    private func pinWidth(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
    }

    private func itemCard(_ item: ParsedItemResult) -> NSView {
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = ItemCheckStyle.cardBackground.cgColor
        card.layer?.cornerRadius = 12
        card.layer?.borderWidth = 1
        card.layer?.borderColor = ItemCheckStyle.border.cgColor

        let content = NSStackView()
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 8
        content.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])

        let name = ItemCheckStyle.label(item.name, font: ItemCheckStyle.serif(20), color: ItemCheckStyle.gold, wrap: true)
        let badge = rarityBadge(item.rarity)
        let header = NSStackView(views: [name, NSView(), badge])
        header.orientation = .horizontal
        header.alignment = .top
        header.spacing = 8
        content.addArrangedSubview(header)
        header.translatesAutoresizingMaskIntoConstraints = false
        header.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -28).isActive = true
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let base = item.baseType ?? item.infoName
        if base != item.name {
            let baseLabel = ItemCheckStyle.label(base, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true)
            content.addArrangedSubview(baseLabel)
            baseLabel.translatesAutoresizingMaskIntoConstraints = false
            baseLabel.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -28).isActive = true
        }

        content.addArrangedSubview(sectionLabel("物品"))
        addFact("種類", item.itemClass, to: content)
        addFact("分類", ItemCheckStyle.categoryTitle(item.category), to: content)
        if let itemLevel = item.itemLevel { addFact("物品等級", String(itemLevel), to: content) }
        if let quality = item.quality { addFact("品質", "\(quality)%", to: content) }
        if let stackSize = item.stackSize { addFact("堆疊", "\(stackSize.value) / \(stackSize.max)", to: content) }
        if let requires = item.requires {
            var parts = ["等級 \(requires.level)"]
            if requires.str > 0 { parts.append("力量 \(requires.str)") }
            if requires.dex > 0 { parts.append("敏捷 \(requires.dex)") }
            if requires.int > 0 { parts.append("智慧 \(requires.int)") }
            addFact("需求", parts.joined(separator: " · "), to: content)
        }

        content.addArrangedSubview(sectionLabel("詞綴"))
        if item.modifiers.isEmpty {
            let empty = ItemCheckStyle.label("這件物品沒有詞綴。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted)
            content.addArrangedSubview(empty)
        } else {
            for modifier in item.modifiers {
                let block = modifierBlock(modifier)
                content.addArrangedSubview(block)
                block.translatesAutoresizingMaskIntoConstraints = false
                block.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -28).isActive = true
            }
        }

        if !item.unknownModifiers.isEmpty {
            content.addArrangedSubview(sectionLabel("未辨識"))
            for unknown in item.unknownModifiers {
                let line = ItemCheckStyle.label(unknown.text, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true)
                content.addArrangedSubview(line)
                line.translatesAutoresizingMaskIntoConstraints = false
                line.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -28).isActive = true
            }
        }

        content.addArrangedSubview(sectionLabel("查價"))
        for view in priceViews(width: content.widthAnchor) {
            content.addArrangedSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -28).isActive = true
        }
        return card
    }

    private func priceViews(width: NSLayoutDimension) -> [NSView] {
        var views: [NSView] = []
        let mode = textButton(quickMode ? "快速模式：滑鼠離開後隱藏" : "停留模式：結果留在面板上", action: #selector(toggleQuick))
        views.append(mode)

        switch pricePhase {
        case .idle:
            views.append(ItemCheckStyle.label("尚未開始查價。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
        case .loading(let message):
            views.append(ItemCheckStyle.label(message, font: .systemFont(ofSize: 12), color: ItemCheckStyle.goldSoft, wrap: true))
        case .failed(let failure):
            views.append(ItemCheckStyle.label(failure.title, font: .systemFont(ofSize: 13, weight: .medium), color: ItemCheckStyle.negative, wrap: true))
            views.append(ItemCheckStyle.label(failure.detail, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            if failure.needsLogin {
                views.append(textButton("登入交易市集", action: #selector(loginTrade)))
            }
            views.append(textButton("重新查價", action: #selector(research)))
            if !filters.isEmpty {
                views.append(sectionLabel("詞綴篩選"))
                for filter in filters {
                    views.append(filterButton(filter))
                }
            }
        case .currency(let quote):
            views.append(ItemCheckStyle.label(
                "\(PriceFormat.amount(quote.unitExalted)) 崇高石",
                font: ItemCheckStyle.serif(22),
                color: ItemCheckStyle.gold
            ))
            views.append(ItemCheckStyle.label("每 1 個 · \(quote.league)", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            if quote.stackCount > 1 {
                let total = quote.unitExalted * Double(quote.stackCount)
                views.append(ItemCheckStyle.label(
                    "這疊 \(quote.stackCount) 個約 \(PriceFormat.amount(total)) 崇高石",
                    font: .systemFont(ofSize: 12),
                    color: ItemCheckStyle.text,
                    wrap: true
                ))
            }
            if let divine = quote.divineExalted, divine > 0 {
                views.append(ItemCheckStyle.label(
                    "約 \(PriceFormat.amount(quote.unitExalted / divine)) 神聖石",
                    font: .systemFont(ofSize: 12),
                    color: ItemCheckStyle.text,
                    wrap: true
                ))
            }
            views.append(ItemCheckStyle.label("來源：\(quote.source)", font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            if let note = quote.note {
                views.append(ItemCheckStyle.label(note, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            }
        case .listings(let result):
            views.append(ItemCheckStyle.label(
                result.total == 0 ? "沒有符合的掛單" : "找到 \(result.total) 筆掛單",
                font: .systemFont(ofSize: 13, weight: .medium),
                color: result.total == 0 ? ItemCheckStyle.negative : ItemCheckStyle.text,
                wrap: true
            ))
            views.append(ItemCheckStyle.label(result.league, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint))
            if let suggestion = result.suggestion {
                views.append(ItemCheckStyle.label(
                    "建議下限 \(PriceFormat.amount(suggestion.amount)) \(PriceFormat.currencyName(suggestion.currency))",
                    font: ItemCheckStyle.serif(18),
                    color: ItemCheckStyle.gold,
                    wrap: true
                ))
                views.append(ItemCheckStyle.label(suggestion.basis, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            } else if result.total > 0 {
                views.append(ItemCheckStyle.label("這些掛單沒有標價，所以沒有建議下限。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            }
            if let note = result.note {
                views.append(ItemCheckStyle.label(note, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            }
            if result.tradeURL != nil {
                views.append(textButton("在交易市集開啟這次搜尋", action: #selector(openTrade)))
            }
            views.append(textButton("依目前篩選重新搜尋", action: #selector(research)))
            if !filters.isEmpty {
                views.append(sectionLabel("詞綴篩選"))
                for filter in filters {
                    views.append(filterButton(filter))
                }
            }
            for (index, listing) in result.listings.enumerated() {
                views.append(listingButton(listing, index: index))
                if selectedListing == index {
                    views.append(contentsOf: comparisonViews(listing))
                }
            }
        }
        _ = width
        return views
    }

    private func comparisonViews(_ listing: TradeListing) -> [NSView] {
        var views: [NSView] = [
            ItemCheckStyle.label("與這筆掛單逐條比較", font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft, wrap: true)
        ]
        guard case .item(let item) = presentation else { return views }
        let lines = listing.mods
        if lines.isEmpty {
            views.append(ItemCheckStyle.label("這筆掛單沒有詞綴文字，無法逐條比較。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            return views
        }
        for modifier in item.modifiers {
            for stat in modifier.stats {
                let mine = stat.roll?.value
                let matched = lines.first { line in matches(stat: stat, line: line) }
                let theirs = matched.flatMap(firstNumber)
                let text: String
                let color: NSColor
                if let mine, let theirs {
                    let delta = theirs - mine
                    let sign = delta > 0 ? "+" : ""
                    text = "\(ItemCheckStyle.statText(stat))  你 \(PriceFormat.amount(mine)) · 對方 \(PriceFormat.amount(theirs))（\(sign)\(PriceFormat.amount(delta))）"
                    color = delta > 0 ? ItemCheckStyle.positive : (delta < 0 ? ItemCheckStyle.negative : ItemCheckStyle.muted)
                } else if matched != nil {
                    text = "\(ItemCheckStyle.statText(stat))  對方有這條，但沒有可比的數值。"
                    color = ItemCheckStyle.muted
                } else {
                    text = "\(ItemCheckStyle.statText(stat))  對方沒有對上這條。"
                    color = ItemCheckStyle.faint
                }
                views.append(ItemCheckStyle.label(text, font: .systemFont(ofSize: 11), color: color, wrap: true))
            }
        }
        return views
    }

    private func matches(stat: ParsedStatLine, line: String) -> Bool {
        let matcher = englishMatcher(for: stat) ?? stat.matcher
        let pattern = NSRegularExpression.escapedPattern(for: matcher)
            .replacingOccurrences(of: "#", with: "[+-]?\\d+(?:\\.\\d+)?")
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.firstMatch(in: line, range: range) != nil
    }

    private func englishMatcher(for stat: ParsedStatLine) -> String? {
        guard let data = try? ParserDataStore.shared.languageData("en"),
              let record = data.stat(ref: stat.ref) else { return nil }
        return record.matchers.first?.string
    }

    private func firstNumber(_ text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"[+-]?\d+(?:\.\d+)?"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let range = Range(match.range, in: text) else { return nil }
        return Double(text[range])
    }

    private func filterButton(_ filter: PriceFilterRow) -> NSButton {
        let minText = filter.searchMin.map { " ≥ \(PriceFormat.amount($0))" } ?? ""
        let mark = filter.enabled ? "☑" : "☐"
        let button = textButton("\(mark) \(filter.title)\(minText)", action: #selector(toggleFilter(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(filter.id)
        button.contentTintColor = filter.enabled ? ItemCheckStyle.text : ItemCheckStyle.faint
        return button
    }

    private func listingButton(_ listing: TradeListing, index: Int) -> NSButton {
        let price: String
        if let listingPrice = listing.price {
            price = "\(PriceFormat.amount(listingPrice.amount)) \(PriceFormat.currencyName(listingPrice.currency))"
        } else {
            price = "沒有標價"
        }
        let button = textButton("\(price)  \(listing.name)", action: #selector(chooseListing(_:)))
        button.tag = index
        return button
    }

    private func historyButton(_ entry: PriceHistoryEntry) -> NSButton {
        let button = textButton("\(entry.title)  \(entry.summary)", action: #selector(openHistory(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(entry.id)
        return button
    }

    private func textButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.font = .systemFont(ofSize: 12)
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.alignment = .left
        return button
    }

    @objc private func toggleFilter(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        onToggleFilter?(id)
    }

    @objc private func research() { onResearch?() }
    @objc private func toggleQuick() { onToggleQuickMode?() }
    @objc private func openTrade() { onOpenTrade?() }
    @objc private func loginTrade() { onLogin?() }

    @objc private func chooseListing(_ sender: NSButton) {
        onSelectListing?(sender.tag)
    }

    @objc private func openHistory(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let entry = history.first(where: { $0.id == id }) else { return }
        onOpenHistory?(entry)
    }

    private func rarityBadge(_ rarity: String?) -> NSView {
        let label = ItemCheckStyle.label(ItemCheckStyle.rarityTitle(rarity), font: .systemFont(ofSize: 10, weight: .semibold), color: ItemCheckStyle.gold)
        let box = NSView()
        box.wantsLayer = true
        box.layer?.backgroundColor = ItemCheckStyle.badgeFill.cgColor
        box.layer?.cornerRadius = 4
        box.layer?.borderWidth = 1
        box.layer?.borderColor = ItemCheckStyle.gold.withAlphaComponent(0.35).cgColor
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -7),
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -3),
        ])
        return box
    }

    private func sectionLabel(_ text: String) -> NSView {
        let field = NSTextField(labelWithAttributedString: ItemCheckStyle.tracked(text))
        field.drawsBackground = false
        field.isBezeled = false
        return field
    }

    private func addFact(_ title: String, _ value: String?, to stack: NSStackView) {
        guard let value, !value.isEmpty else { return }
        let left = ItemCheckStyle.label(title, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted)
        let right = ItemCheckStyle.label(value, font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        right.alignment = .right
        let row = NSStackView(views: [left, NSView(), right])
        row.orientation = .horizontal
        row.spacing = 8
        stack.addArrangedSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
    }

    private func modifierBlock(_ modifier: ParsedModifierLine) -> NSView {
        let block = NSStackView()
        block.orientation = .vertical
        block.alignment = .leading
        block.spacing = 3

        let kind = ItemCheckStyle.label(ItemCheckStyle.modifierKind(modifier), font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft)
        block.addArrangedSubview(kind)

        if modifier.stats.isEmpty {
            let empty = ItemCheckStyle.label("沒有可顯示的數值。", font: .systemFont(ofSize: 12), color: ItemCheckStyle.faint)
            block.addArrangedSubview(empty)
        }

        for stat in modifier.stats {
            let text = ItemCheckStyle.label(ItemCheckStyle.statText(stat), font: .systemFont(ofSize: 12), color: ItemCheckStyle.text, wrap: true)
            text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let valueText: String
            if let roll = stat.roll {
                if let range = ItemCheckStyle.rangeText(roll) {
                    valueText = range
                } else if roll.parts.count == 1 {
                    valueText = ItemCheckStyle.format(roll.parts[0].value)
                } else {
                    valueText = roll.parts.map { ItemCheckStyle.format($0.value) }.joined(separator: " / ")
                }
            } else {
                valueText = ""
            }
            let value = ItemCheckStyle.label(valueText, font: .systemFont(ofSize: 12, weight: .medium), color: ItemCheckStyle.valueColor(stat.roll))
            value.alignment = .right
            value.setContentHuggingPriority(.required, for: .horizontal)
            let row = NSStackView(views: [text, value])
            row.orientation = .horizontal
            row.alignment = .top
            row.spacing = 10
            block.addArrangedSubview(row)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalTo: block.widthAnchor).isActive = true
        }

        return block
    }
}
