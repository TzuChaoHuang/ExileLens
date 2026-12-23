import AppKit

final class ItemSearchWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private let window: NSWindow
    private let queryField = NSTextField()
    private let suggestionTable = NSTableView()
    private let resultTable = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "輸入中文或英文名稱，從建議清單選擇後再搜尋。")
    private let rarityPopup = NSPopUpButton()
    private let categoryPopup = NSPopUpButton()
    private let itemLevelField = NSTextField()
    private let qualityField = NSTextField()
    private let sortPopup = NSPopUpButton()
    private let searchButton = NSButton()
    private let pasteButton = NSButton()
    private let tradeButton = NSButton()
    private let priceService = PriceCheckService()

    private var suggestions: [ItemSuggestion] = []
    private var selectedSuggestion: ItemSuggestion?
    private var pastedItem: ParsedItemResult?
    private var listings: [TradeListing] = []
    private var tradeURL: URL?
    private var searchGeneration = 0
    private var loading = false
    private var resultsStale = false

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        configureWindow()
        buildContent()
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeFirstResponder(queryField)
    }

    func showPreview(query: String) {
        show()
        queryField.stringValue = query
        pastedItem = nil
        selectedSuggestion = nil
        refreshSuggestions()
    }

    func windowWillClose(_ notification: Notification) {
        searchGeneration += 1
        loading = false
    }

    func controlTextDidChange(_ obj: Notification) {
        guard (obj.object as? NSTextField) === queryField else {
            markStaleIfNeeded()
            return
        }
        pastedItem = nil
        if let selectedSuggestion {
            let text = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if text != selectedSuggestion.zhName && text.caseInsensitiveCompare(selectedSuggestion.enName) != .orderedSame {
                self.selectedSuggestion = nil
            }
        }
        refreshSuggestions()
        markStaleIfNeeded()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.moveDown(_:)), !suggestions.isEmpty {
            window.makeFirstResponder(suggestionTable)
            suggestionTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if let selectedSuggestion {
                selectSuggestion(selectedSuggestion)
            } else if suggestions.count == 1 {
                selectSuggestion(suggestions[0])
            }
            return true
        }
        return false
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === suggestionTable ? suggestions.count : listings.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = tableColumn?.identifier.rawValue ?? "name"
        let text: String
        if tableView === suggestionTable {
            let item = suggestions[row]
            switch id {
            case "kind": text = item.kindTitle
            case "english": text = item.enName
            default: text = item.zhName
            }
        } else {
            let listing = listings[row]
            switch id {
            case "price":
                if let price = listing.price {
                    text = "\(PriceFormat.amount(price.amount)) \(PriceFormat.currencyName(price.currency))"
                } else {
                    text = "—"
                }
            case "ilvl":
                text = listing.itemLevel.map(String.init) ?? "—"
            default:
                text = listing.name
            }
        }
        let label = ItemCheckStyle.label(text, font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        label.identifier = NSUserInterfaceItemIdentifier(id)
        return label
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = notification.object as? NSTableView, table === suggestionTable else { return }
        let row = suggestionTable.selectedRow
        guard suggestions.indices.contains(row) else { return }
        selectSuggestion(suggestions[row])
    }

    private func configureWindow() {
        window.title = "搜尋物品"
        window.minSize = NSSize(width: 640, height: 520)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = ItemCheckStyle.panelBackground
        window.center()
    }

    private func buildContent() {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = ItemCheckStyle.panelBackground.cgColor
        window.contentView = root

        queryField.placeholderString = "中文或英文物品名稱"
        queryField.font = .systemFont(ofSize: 14)
        queryField.delegate = self
        queryField.focusRingType = .none
        queryField.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(pasteButton, symbol: "doc.on.clipboard", label: "貼上物品文字", action: #selector(pasteClipboard))
        configureIconButton(searchButton, symbol: "magnifyingglass", label: "搜尋", action: #selector(runSearch))
        configureIconButton(tradeButton, symbol: "arrow.up.right.square", label: "開啟交易搜尋", action: #selector(openTrade))
        tradeButton.isEnabled = false

        configurePopup(rarityPopup, items: [
            ("", "不限稀有度"),
            ("normal", "普通"),
            ("magic", "魔法"),
            ("rare", "稀有"),
            ("unique", "傳奇"),
            ("nonunique", "非傳奇"),
        ])
        configurePopup(categoryPopup, items: [
            ("", "不限品類"),
            ("accessory.amulet", "項鍊"),
            ("accessory.ring", "戒指"),
            ("accessory.belt", "腰帶"),
            ("armour.chest", "胸甲"),
            ("armour.helmet", "頭盔"),
            ("armour.gloves", "手套"),
            ("armour.boots", "鞋子"),
            ("armour.shield", "盾"),
            ("armour.targe", "輕盾"),
            ("armour.crestshield", "紋章盾"),
            ("weapon.onemace", "單手錘"),
            ("weapon.trap", "陷阱"),
            ("gem", "技能寶石"),
        ])
        configurePopup(sortPopup, items: [
            (ItemSearchSort.priceAsc.rawValue, "價格由低到高"),
            (ItemSearchSort.priceDesc.rawValue, "價格由高到低"),
        ])
        rarityPopup.target = self
        rarityPopup.action = #selector(filtersChanged)
        categoryPopup.target = self
        categoryPopup.action = #selector(filtersChanged)
        sortPopup.target = self
        sortPopup.action = #selector(filtersChanged)

        configureNumberField(itemLevelField, placeholder: "物品等級")
        configureNumberField(qualityField, placeholder: "品質")

        configureTable(suggestionTable, columns: [
            ("name", "中文", 220),
            ("english", "英文", 260),
            ("kind", "種類", 70),
        ])
        configureTable(resultTable, columns: [
            ("name", "物品", 360),
            ("price", "價格", 140),
            ("ilvl", "等級", 70),
        ])

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = ItemCheckStyle.muted
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let queryRow = NSStackView(views: [queryField, pasteButton, searchButton, tradeButton])
        queryRow.orientation = .horizontal
        queryRow.spacing = 8
        queryRow.translatesAutoresizingMaskIntoConstraints = false

        let filterRow = NSStackView(views: [rarityPopup, categoryPopup, itemLevelField, qualityField, sortPopup])
        filterRow.orientation = .horizontal
        filterRow.spacing = 8
        filterRow.translatesAutoresizingMaskIntoConstraints = false

        let suggestionScroll = scroll(for: suggestionTable)
        let resultScroll = scroll(for: resultTable)
        suggestionScroll.translatesAutoresizingMaskIntoConstraints = false
        resultScroll.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(queryRow)
        root.addSubview(suggestionScroll)
        root.addSubview(filterRow)
        root.addSubview(statusLabel)
        root.addSubview(resultScroll)

        NSLayoutConstraint.activate([
            queryRow.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            queryRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            queryRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            queryField.heightAnchor.constraint(equalToConstant: 28),

            suggestionScroll.topAnchor.constraint(equalTo: queryRow.bottomAnchor, constant: 8),
            suggestionScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            suggestionScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            suggestionScroll.heightAnchor.constraint(equalToConstant: 148),

            filterRow.topAnchor.constraint(equalTo: suggestionScroll.bottomAnchor, constant: 10),
            filterRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            filterRow.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -16),

            statusLabel.topAnchor.constraint(equalTo: filterRow.bottomAnchor, constant: 10),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            resultScroll.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            resultScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            resultScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            resultScroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
        ])
    }

    private func configureIconButton(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.title = ""
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imagePosition = .imageOnly
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    private func configurePopup(_ popup: NSPopUpButton, items: [(String, String)]) {
        popup.removeAllItems()
        for item in items {
            popup.addItem(withTitle: item.1)
            popup.lastItem?.representedObject = item.0
        }
        popup.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureNumberField(_ field: NSTextField, placeholder: String) {
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 12)
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 78).isActive = true
    }

    private func configureTable(_ table: NSTableView, columns: [(String, String, CGFloat)]) {
        table.headerView = NSTableHeaderView()
        table.backgroundColor = ItemCheckStyle.cardBackground
        table.rowHeight = 22
        table.delegate = self
        table.dataSource = self
        table.allowsEmptySelection = true
        table.selectionHighlightStyle = .regular
        for column in columns {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.0))
            tableColumn.title = column.1
            tableColumn.width = column.2
            table.addTableColumn(tableColumn)
        }
    }

    private func scroll(for table: NSTableView) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .lineBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = ItemCheckStyle.cardBackground
        return scroll
    }

    private func refreshSuggestions() {
        suggestions = ItemNameIndex.shared.suggest(queryField.stringValue)
        suggestionTable.reloadData()
        if suggestions.isEmpty {
            statusLabel.stringValue = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "輸入中文或英文名稱，從建議清單選擇後再搜尋。"
                : "沒有符合的物品名稱。請改幾個字，或貼上完整物品文字。"
        } else if selectedSuggestion == nil && pastedItem == nil {
            statusLabel.stringValue = "從建議清單選擇一件物品。搜尋會使用該物品的英文名稱或基底。"
        }
    }

    private func selectSuggestion(_ suggestion: ItemSuggestion) {
        selectedSuggestion = suggestion
        pastedItem = nil
        queryField.stringValue = suggestion.zhName
        suggestions = ItemNameIndex.shared.suggest(suggestion.zhName)
        suggestionTable.reloadData()
        statusLabel.stringValue = "已選擇 \(suggestion.zhName)。搜尋會使用 \(suggestion.enName)。"
        markStaleIfNeeded()
    }

    private func currentFilters() -> ItemSearchFilters {
        ItemSearchFilters(
            rarity: rarityPopup.selectedItem?.representedObject as? String,
            category: categoryPopup.selectedItem?.representedObject as? String,
            itemLevelMin: Int(itemLevelField.stringValue),
            qualityMin: Int(qualityField.stringValue),
            sort: ItemSearchSort(rawValue: sortPopup.selectedItem?.representedObject as? String ?? "") ?? .priceAsc
        )
    }

    private func markStaleIfNeeded() {
        guard !listings.isEmpty || tradeURL != nil else { return }
        resultsStale = true
        statusLabel.stringValue = "條件已改。按下搜尋後才會重新查詢。"
    }

    @objc private func filtersChanged() {
        markStaleIfNeeded()
    }

    @objc private func pasteClipboard() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            pastedItem = item
            selectedSuggestion = nil
            queryField.stringValue = item.name
            suggestions = []
            suggestionTable.reloadData()
            statusLabel.stringValue = "已貼上 \(item.name)。按下搜尋後才會查詢。"
        case .failure:
            pastedItem = nil
            queryField.stringValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
            refreshSuggestions()
        }
    }

    @objc private func runSearch() {
        guard !loading else { return }
        let filters = currentFilters()
        let body: [String: Any]
        if let pastedItem {
            body = ItemSearchQuery.body(item: pastedItem, filters: filters)
        } else if let selection = ItemNameIndex.shared.resolvedSelection(text: queryField.stringValue, selected: selectedSuggestion) {
            selectedSuggestion = selection
            body = ItemSearchQuery.body(selection: selection, filters: filters)
        } else {
            statusLabel.stringValue = "請先從建議清單選擇物品。部分名稱不會直接送到交易市集。"
            return
        }
        loading = true
        searchButton.isEnabled = false
        resultsStale = false
        statusLabel.stringValue = "正在搜尋…"
        searchGeneration += 1
        let generation = searchGeneration
        Task { [weak self] in
            guard let self else { return }
            let phase = await self.priceService.search(body: body)
            await MainActor.run {
                guard generation == self.searchGeneration else { return }
                self.loading = false
                self.searchButton.isEnabled = true
                self.apply(phase)
            }
        }
    }

    private func apply(_ phase: PriceCheckPhase) {
        switch phase {
        case .listings(let result):
            listings = result.listings
            tradeURL = result.tradeURL
            tradeButton.isEnabled = result.tradeURL != nil
            resultTable.reloadData()
            if result.total == 0 {
                statusLabel.stringValue = "沒有符合的掛單。"
            } else {
                statusLabel.stringValue = "找到 \(result.total) 筆，顯示 \(result.listings.count) 筆。"
            }
        case .failed(let failure):
            listings = []
            tradeURL = nil
            tradeButton.isEnabled = false
            resultTable.reloadData()
            statusLabel.stringValue = "\(failure.title)。\(failure.detail)"
        case .currency(let quote):
            listings = []
            tradeURL = nil
            tradeButton.isEnabled = false
            resultTable.reloadData()
            statusLabel.stringValue = "\(PriceFormat.amount(quote.unitExalted)) \(UIStrings.text(.exalted))"
        case .idle, .loading:
            break
        }
    }

    @objc private func openTrade() {
        guard let tradeURL else { return }
        NSWorkspace.shared.open(tradeURL)
    }
}
