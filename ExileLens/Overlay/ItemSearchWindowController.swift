import AppKit

final class ItemSearchWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private let window: NSWindow
    private let queryField = NSTextField()
    private let suggestionTable = NSTableView()
    private let resultTable = NSTableView()
    private let statSuggestionTable = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "輸入名稱，從建議清單選擇後再搜尋。")
    private let rarityPopup = NSPopUpButton()
    private let categoryPopup = NSPopUpButton()
    private let itemLevelField = NSTextField()
    private let qualityField = NSTextField()
    private let sortPopup = NSPopUpButton()
    private let armourField = NSTextField()
    private let evasionField = NSTextField()
    private let energyField = NSTextField()
    private let dpsField = NSTextField()
    private let blockField = NSTextField()
    private let priceMinField = NSTextField()
    private let priceMaxField = NSTextField()
    private let statField = NSTextField()
    private let statMinField = NSTextField()
    private let statMaxField = NSTextField()
    private let addedStatsStack = NSStackView()
    private let searchButton = NSButton()
    private let pasteButton = NSButton()
    private let tradeButton = NSButton()
    private let clearButton = NSButton()
    private let addStatButton = NSButton()
    private let priceService = PriceCheckService()

    private var suggestions: [ItemSuggestion] = []
    private var statSuggestions: [StatSuggestion] = []
    private var selectedSuggestion: ItemSuggestion?
    private var selectedStat: StatSuggestion?
    private var addedStats: [ItemSearchStatFilter] = []
    private var pastedItem: ParsedItemResult?
    private var listings: [TradeListing] = []
    private var tradeURL: URL?
    private var searchGeneration = 0
    private var loading = false
    private var resultsStale = false
    private var selectionLocked = false

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        configureWindow()
        buildContent()
    }

    func show() {
        loading = false
        searchButton.isEnabled = true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeFirstResponder(queryField)
    }

    func showPreview(query: String) {
        show()
        clearSelection()
        queryField.stringValue = query
        refreshSuggestions()
    }

    func showPreviewSelection(name: String) {
        show()
        if let match = ItemNameIndex.shared.exactMatch(name) ?? ItemNameIndex.shared.suggest(name).first {
            selectSuggestion(match)
        } else {
            showPreview(query: name)
        }
    }

    func showPreviewFilters() {
        show()
        clearSelection()
        selectPopup(categoryPopup, value: "weapon.onemace")
        armourField.stringValue = "200"
        dpsField.stringValue = "150"
        if let stat = StatNameIndex.shared.suggest("最大生命").first ?? StatNameIndex.shared.suggest("生命").first {
            selectedStat = stat
            statField.stringValue = stat.displayText
            statMinField.stringValue = "80"
            addSelectedStat()
        }
        statusLabel.stringValue = "已加入品類、裝備與詞綴條件。按下搜尋後才會查詢。"
    }

    func windowWillClose(_ notification: Notification) {
        searchGeneration += 1
        loading = false
        searchButton.isEnabled = true
    }

    func controlTextDidChange(_ obj: Notification) {
        let field = obj.object as? NSTextField
        if field === queryField {
            if selectionLocked {
                queryField.stringValue = selectedSuggestion?.displayName ?? queryField.stringValue
                return
            }
            pastedItem = nil
            selectedSuggestion = nil
            refreshSuggestions()
            invalidateInFlightIfNeeded()
            markStaleIfNeeded()
            return
        }
        if field === statField {
            selectedStat = nil
            refreshStatSuggestions()
            invalidateInFlightIfNeeded()
            markStaleIfNeeded()
            return
        }
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if control === queryField {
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
        }
        if control === statField, commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if let selectedStat {
                lockStat(selectedStat)
            } else if statSuggestions.count == 1 {
                lockStat(statSuggestions[0])
            }
            return true
        }
        return false
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === suggestionTable { return suggestions.count }
        if tableView === statSuggestionTable { return statSuggestions.count }
        return listings.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = tableColumn?.identifier.rawValue ?? "name"
        let text: String
        if tableView === suggestionTable {
            let item = suggestions[row]
            text = id == "kind" ? item.kindTitle : item.displayName
        } else if tableView === statSuggestionTable {
            text = statSuggestions[row].displayText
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
        guard let table = notification.object as? NSTableView else { return }
        if table === suggestionTable {
            let row = suggestionTable.selectedRow
            guard suggestions.indices.contains(row) else { return }
            selectSuggestion(suggestions[row])
        } else if table === statSuggestionTable {
            let row = statSuggestionTable.selectedRow
            guard statSuggestions.indices.contains(row) else { return }
            lockStat(statSuggestions[row])
        }
    }

    private func configureWindow() {
        window.title = "搜尋物品"
        window.minSize = NSSize(width: 760, height: 640)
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

        queryField.placeholderString = "物品名稱"
        queryField.font = .systemFont(ofSize: 14)
        queryField.delegate = self
        queryField.focusRingType = .none
        queryField.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(clearButton, symbol: "xmark.circle", label: "清除已選物品", action: #selector(clearSelectionAction))
        configureIconButton(pasteButton, symbol: "doc.on.clipboard", label: "貼上物品文字", action: #selector(pasteClipboard))
        configureIconButton(searchButton, symbol: "magnifyingglass", label: "搜尋", action: #selector(runSearch))
        configureIconButton(tradeButton, symbol: "arrow.up.right.square", label: "開啟交易搜尋", action: #selector(openTrade))
        configureIconButton(addStatButton, symbol: "plus.circle", label: "加入詞綴條件", action: #selector(addStatAction))
        tradeButton.isEnabled = false

        configurePopup(rarityPopup, items: [
            ("", "不限"),
            ("normal", "普通"),
            ("magic", "魔法"),
            ("rare", "稀有"),
            ("unique", "傳奇"),
            ("nonunique", "非傳奇"),
        ])
        var categories: [(String, String)] = [("", "不限品類")]
        for option in TradeCategoryCatalog.options {
            categories.append((option.id, TradeCategoryCatalog.label(option.id)))
        }
        configurePopup(categoryPopup, items: categories)
        configurePopup(sortPopup, items: [
            (ItemSearchSort.priceAsc.rawValue, "價↑"),
            (ItemSearchSort.priceDesc.rawValue, "價↓"),
        ])
        rarityPopup.target = self
        rarityPopup.action = #selector(filtersChanged)
        categoryPopup.target = self
        categoryPopup.action = #selector(filtersChanged)
        sortPopup.target = self
        sortPopup.action = #selector(filtersChanged)
        rarityPopup.toolTip = "稀有度"
        categoryPopup.toolTip = "物品種類"
        categoryPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 168).isActive = true
        sortPopup.toolTip = "價格排序"

        configureNumberField(itemLevelField, placeholder: "等級", tip: "最低物品等級")
        configureNumberField(qualityField, placeholder: "品質", tip: "最低品質")
        configureNumberField(armourField, placeholder: "甲", tip: "最低護甲")
        configureNumberField(evasionField, placeholder: "閃", tip: "最低閃避")
        configureNumberField(energyField, placeholder: "能", tip: "最低能量護盾")
        configureNumberField(dpsField, placeholder: "DPS", tip: "最低每秒傷害")
        configureNumberField(blockField, placeholder: "格", tip: "最低格擋")
        configureNumberField(priceMinField, placeholder: "價≥", tip: "最低價格")
        configureNumberField(priceMaxField, placeholder: "價≤", tip: "最高價格")
        configureNumberField(statMinField, placeholder: "≥", tip: "詞綴最小值")
        configureNumberField(statMaxField, placeholder: "≤", tip: "詞綴最大值")

        statField.placeholderString = "詞綴"
        statField.font = .systemFont(ofSize: 12)
        statField.delegate = self
        statField.translatesAutoresizingMaskIntoConstraints = false
        statField.toolTip = "輸入詞綴，從建議清單選擇"

        configureTable(suggestionTable, columns: [
            ("name", "名稱", 420),
            ("kind", "種類", 70),
        ])
        configureTable(statSuggestionTable, columns: [
            ("stat", "詞綴", 520),
        ])
        configureTable(resultTable, columns: [
            ("name", "物品", 420),
            ("price", "價格", 140),
            ("ilvl", "等級", 70),
        ])

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = ItemCheckStyle.muted
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        addedStatsStack.orientation = .vertical
        addedStatsStack.alignment = .leading
        addedStatsStack.spacing = 4
        addedStatsStack.translatesAutoresizingMaskIntoConstraints = false

        let queryRow = NSStackView(views: [queryField, clearButton, pasteButton, searchButton, tradeButton])
        queryRow.orientation = .horizontal
        queryRow.spacing = 8
        queryRow.translatesAutoresizingMaskIntoConstraints = false

        let filterRow = NSStackView(views: [rarityPopup, categoryPopup, itemLevelField, qualityField, sortPopup])
        filterRow.orientation = .horizontal
        filterRow.spacing = 8
        filterRow.translatesAutoresizingMaskIntoConstraints = false

        let equipmentRow = NSStackView(views: [armourField, evasionField, energyField, dpsField, blockField, priceMinField, priceMaxField])
        equipmentRow.orientation = .horizontal
        equipmentRow.spacing = 8
        equipmentRow.translatesAutoresizingMaskIntoConstraints = false

        let statRow = NSStackView(views: [statField, statMinField, statMaxField, addStatButton])
        statRow.orientation = .horizontal
        statRow.spacing = 8
        statRow.translatesAutoresizingMaskIntoConstraints = false

        let suggestionScroll = scroll(for: suggestionTable)
        let statScroll = scroll(for: statSuggestionTable)
        let resultScroll = scroll(for: resultTable)
        suggestionScroll.translatesAutoresizingMaskIntoConstraints = false
        statScroll.translatesAutoresizingMaskIntoConstraints = false
        resultScroll.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(queryRow)
        root.addSubview(suggestionScroll)
        root.addSubview(filterRow)
        root.addSubview(equipmentRow)
        root.addSubview(statRow)
        root.addSubview(statScroll)
        root.addSubview(addedStatsStack)
        root.addSubview(statusLabel)
        root.addSubview(resultScroll)

        NSLayoutConstraint.activate([
            queryRow.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            queryRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            queryRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            queryField.heightAnchor.constraint(equalToConstant: 28),
            statField.widthAnchor.constraint(greaterThanOrEqualToConstant: 280),

            suggestionScroll.topAnchor.constraint(equalTo: queryRow.bottomAnchor, constant: 8),
            suggestionScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            suggestionScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            suggestionScroll.heightAnchor.constraint(equalToConstant: 120),

            filterRow.topAnchor.constraint(equalTo: suggestionScroll.bottomAnchor, constant: 10),
            filterRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            filterRow.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -16),

            equipmentRow.topAnchor.constraint(equalTo: filterRow.bottomAnchor, constant: 8),
            equipmentRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            equipmentRow.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -16),

            statRow.topAnchor.constraint(equalTo: equipmentRow.bottomAnchor, constant: 8),
            statRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            statScroll.topAnchor.constraint(equalTo: statRow.bottomAnchor, constant: 6),
            statScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            statScroll.heightAnchor.constraint(equalToConstant: 72),

            addedStatsStack.topAnchor.constraint(equalTo: statScroll.bottomAnchor, constant: 6),
            addedStatsStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            addedStatsStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            statusLabel.topAnchor.constraint(equalTo: addedStatsStack.bottomAnchor, constant: 8),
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

    private func configureNumberField(_ field: NSTextField, placeholder: String, tip: String) {
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 12)
        field.delegate = self
        field.toolTip = tip
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 64).isActive = true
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
        if selectionLocked, let selectedSuggestion {
            statusLabel.stringValue = "已鎖定 \(selectedSuggestion.displayName)。要更換請先清除。"
        } else if suggestions.isEmpty {
            statusLabel.stringValue = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "輸入名稱，從建議清單選擇後再搜尋。也可以只選品類或詞綴。"
                : "沒有符合的物品名稱。請改幾個字，或貼上完整物品文字。"
        } else if selectedSuggestion == nil && pastedItem == nil {
            statusLabel.stringValue = "從建議清單選擇一件物品。搜尋會使用該物品的英文名稱或基底。"
        }
    }

    private func refreshStatSuggestions() {
        statSuggestions = StatNameIndex.shared.suggest(statField.stringValue)
        statSuggestionTable.reloadData()
    }

    private func selectSuggestion(_ suggestion: ItemSuggestion) {
        selectedSuggestion = suggestion
        pastedItem = nil
        selectionLocked = true
        queryField.stringValue = suggestion.displayName
        queryField.isEditable = false
        suggestions = []
        suggestionTable.reloadData()
        statusLabel.stringValue = "已鎖定 \(suggestion.displayName)。搜尋會使用 \(suggestion.enName)。要更換請先清除。"
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
    }

    private func lockStat(_ stat: StatSuggestion) {
        selectedStat = stat
        statField.stringValue = stat.displayText
        statSuggestions = []
        statSuggestionTable.reloadData()
    }

    private func clearSelection() {
        selectedSuggestion = nil
        pastedItem = nil
        selectionLocked = false
        queryField.isEditable = true
        queryField.stringValue = ""
        suggestions = []
        suggestionTable.reloadData()
        statusLabel.stringValue = "輸入名稱，從建議清單選擇後再搜尋。也可以只選品類或詞綴。"
    }

    private func currentFilters() -> ItemSearchFilters {
        ItemSearchFilters(
            rarity: emptyToNil(rarityPopup.selectedItem?.representedObject as? String),
            category: emptyToNil(categoryPopup.selectedItem?.representedObject as? String),
            itemLevelMin: Int(itemLevelField.stringValue),
            qualityMin: Int(qualityField.stringValue),
            sort: ItemSearchSort(rawValue: sortPopup.selectedItem?.representedObject as? String ?? "") ?? .priceAsc,
            armourMin: Int(armourField.stringValue),
            evasionMin: Int(evasionField.stringValue),
            energyShieldMin: Int(energyField.stringValue),
            dpsMin: Int(dpsField.stringValue),
            blockMin: Int(blockField.stringValue),
            priceMin: Double(priceMinField.stringValue),
            priceMax: Double(priceMaxField.stringValue),
            stats: addedStats
        )
    }

    private func emptyToNil(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private func markStaleIfNeeded() {
        guard !listings.isEmpty || tradeURL != nil else { return }
        resultsStale = true
        statusLabel.stringValue = "條件已改。按下搜尋後才會重新查詢。"
    }

    private func invalidateInFlightIfNeeded() {
        guard loading else { return }
        searchGeneration += 1
        loading = false
        searchButton.isEnabled = true
        resultsStale = true
        statusLabel.stringValue = "條件已改。按下搜尋後才會重新查詢。"
    }

    private func selectPopup(_ popup: NSPopUpButton, value: String?) {
        guard let value else {
            popup.selectItem(at: 0)
            return
        }
        if let index = popup.itemArray.firstIndex(where: { ($0.representedObject as? String) == value }) {
            popup.selectItem(at: index)
        }
    }

    private func populateFromPaste(_ item: ParsedItemResult) {
        selectPopup(rarityPopup, value: tradeRarity(item.rarity))
        selectPopup(categoryPopup, value: item.category.flatMap { TradeQueryBuilder.categoryId(for: $0) })
        itemLevelField.stringValue = item.itemLevel.map(String.init) ?? ""
        qualityField.stringValue = item.quality.map(String.init) ?? ""
        armourField.stringValue = item.armourAR.map(String.init) ?? ""
        evasionField.stringValue = item.armourEV.map(String.init) ?? ""
        energyField.stringValue = item.armourES.map(String.init) ?? ""
        addedStats = TradeQueryBuilder.filterRows(for: item, matchMode: .quick).compactMap { row in
            guard row.enabled, row.modifierIndex != nil, !row.id.hasPrefix("count:"), !row.id.hasPrefix("equipment."), !row.id.hasPrefix("type.") else { return nil }
            return ItemSearchStatFilter(tradeId: row.id, title: row.title, min: row.searchMin, max: row.searchMax)
        }
        reloadAddedStats()
    }

    private func tradeRarity(_ rarity: String?) -> String? {
        switch rarity {
        case "Normal": return "normal"
        case "Magic": return "magic"
        case "Rare": return "rare"
        case "Unique": return "unique"
        default: return nil
        }
    }

    private func reloadAddedStats() {
        addedStatsStack.arrangedSubviews.forEach {
            addedStatsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for (index, stat) in addedStats.enumerated() {
            let bounds = [
                stat.min.map { "≥ \(PriceFormat.amount($0))" },
                stat.max.map { "≤ \(PriceFormat.amount($0))" },
            ].compactMap { $0 }.joined(separator: " ")
            let label = ItemCheckStyle.label("\(stat.title) \(bounds)", font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
            let remove = NSButton(title: "", target: self, action: #selector(removeStat(_:)))
            remove.image = NSImage(systemSymbolName: "minus.circle", accessibilityDescription: "移除詞綴")
            remove.isBordered = false
            remove.imagePosition = .imageOnly
            remove.tag = index
            remove.toolTip = "移除詞綴"
            let row = NSStackView(views: [label, remove])
            row.orientation = .horizontal
            row.spacing = 6
            addedStatsStack.addArrangedSubview(row)
        }
    }

    @objc private func filtersChanged() {
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
    }

    @objc private func clearSelectionAction() {
        clearSelection()
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
        window.makeFirstResponder(queryField)
    }

    @objc private func addStatAction() {
        addSelectedStat()
    }

    private func addSelectedStat() {
        guard let selectedStat else {
            statusLabel.stringValue = "請先從詞綴建議清單選擇一條詞綴。"
            return
        }
        let min = Double(statMinField.stringValue)
        let max = Double(statMaxField.stringValue)
        addedStats.append(ItemSearchStatFilter(tradeId: selectedStat.tradeId, title: selectedStat.displayText, min: min, max: max))
        reloadAddedStats()
        self.selectedStat = nil
        statField.stringValue = ""
        statMinField.stringValue = ""
        statMaxField.stringValue = ""
        statSuggestions = []
        statSuggestionTable.reloadData()
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
    }

    @objc private func removeStat(_ sender: NSButton) {
        guard addedStats.indices.contains(sender.tag) else { return }
        addedStats.remove(at: sender.tag)
        reloadAddedStats()
        invalidateInFlightIfNeeded()
        markStaleIfNeeded()
    }

    @objc private func pasteClipboard() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            pastedItem = item
            selectedSuggestion = nil
            selectionLocked = true
            queryField.stringValue = item.name
            queryField.isEditable = false
            suggestions = []
            suggestionTable.reloadData()
            populateFromPaste(item)
            statusLabel.stringValue = "已貼上 \(item.name)，條件已顯示在下方。按下搜尋後才會查詢。"
            invalidateInFlightIfNeeded()
            markStaleIfNeeded()
        case .failure:
            pastedItem = nil
            selectionLocked = false
            queryField.isEditable = true
            queryField.stringValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
            refreshSuggestions()
            invalidateInFlightIfNeeded()
        }
    }

    @objc private func runSearch() {
        guard !loading else { return }
        let filters = currentFilters()
        let typed = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any]
        if let pastedItem, selectionLocked {
            body = ItemSearchQuery.body(item: pastedItem, filters: filters)
        } else if let selection = selectedSuggestion, selectionLocked {
            body = ItemSearchQuery.body(selection: selection, filters: filters)
        } else if typed.isEmpty, filters.hasAnyCondition {
            body = ItemSearchQuery.body(filters: filters)
        } else {
            statusLabel.stringValue = "請先從建議清單選擇物品，或清空名稱後只用品類與詞綴搜尋。部分名稱不會直接送到交易市集。"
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
                guard generation == self.searchGeneration, !self.resultsStale else { return }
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
