import AppKit

final class ItemSearchWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private let window: NSWindow
    private let queryField = NSTextField()
    private let suggestionTable = NSTableView()
    private let resultTable = NSTableView()
    private let statSuggestionTable = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let categoryPopup = NSPopUpButton()
    private let rarityPopup = NSPopUpButton()
    private let priceMinField = NSTextField()
    private let priceMaxField = NSTextField()
    private let currencyPopup = NSPopUpButton()
    private let statGroupPopup = NSPopUpButton()
    private let statField = NSTextField()
    private let statMinField = NSTextField()
    private let statMaxField = NSTextField()
    private let searchButton = NSButton()
    private let pasteButton = NSButton()
    private let tradeButton = NSButton()
    private let clearButton = NSButton()
    private let addStatButton = NSButton()
    private let chipStack = NSStackView()
    private let groupStack = NSStackView()
    private let suggestionScroll = NSScrollView()
    private let priceService = PriceCheckService()

    private var minFields: [String: NSTextField] = [:]
    private var maxFields: [String: NSTextField] = [:]
    private var optionPopups: [String: NSPopUpButton] = [:]
    private var textFields: [String: NSTextField] = [:]
    private var groupBodies: [String: NSView] = [:]
    private var groupButtons: [String: NSButton] = [:]
    private var equipmentRows: [String: NSView] = [:]
    private var expandedGroups = Set<String>()

    private var suggestions: [ItemSuggestion] = []
    private var statSuggestions: [StatSuggestion] = []
    private var selectedSuggestion: ItemSuggestion?
    private var selectedStat: StatSuggestion?
    private var addedStats: [ItemSearchStatFilter] = []
    private var pastedItem: ParsedItemResult?
    private var baseRestriction: String?
    private var baseDisplay: String?
    private var listings: [TradeListing] = []
    private var tradeURL: URL?
    private var searchGeneration = 0
    private var loading = false
    private var resultsStale = false
    private var searchStarted = false
    private var selectionLocked = false

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        configureWindow()
        buildContent()
        statusLabel.stringValue = UIStrings.text(.searchHint)
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeFirstResponder(queryField)
        searchButton.isEnabled = !loading
        tradeButton.isEnabled = tradeURL != nil && !resultsStale
    }

    func showPreviewDefault() {
        show()
        clearSelection()
        clearConditions()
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

    func showPreviewCollapsed() {
        show()
        clearSelection()
        clearConditions()
        selectPopup(categoryPopup, value: "armour.helmet")
        refreshGroupVisibility()
        refreshChips()
        statusLabel.stringValue = UIStrings.text(.searchHint)
    }

    func showPreviewExpanded() {
        showPreviewCollapsed()
        expandedGroups.insert("equipment")
        refreshGroupVisibility()
        minFields["equipment.ar"]?.stringValue = "200"
        refreshChips()
    }

    func showPreviewFilters() {
        showPreviewConditions()
    }

    func showPreviewConditions() {
        showPreviewCollapsed()
        minFields["equipment.ar"]?.stringValue = "200"
        priceMinField.stringValue = "1"
        if let stat = StatNameIndex.shared.suggest("最大生命", group: "explicit").first ?? StatNameIndex.shared.suggest("生命").first {
            selectedStat = stat
            statField.stringValue = stat.displayText
            statMinField.stringValue = "80"
            addSelectedStat()
        }
        refreshChips()
        statusLabel.stringValue = UIStrings.text(.conditionsChanged)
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
                queryField.stringValue = lockedDisplayName()
                return
            }
            pastedItem = nil
            selectedSuggestion = nil
            baseRestriction = nil
            baseDisplay = nil
            refreshSuggestions()
            conditionsEdited()
            return
        }
        if field === statField {
            selectedStat = nil
            refreshStatSuggestions()
            conditionsEdited()
            return
        }
        refreshChips()
        conditionsEdited()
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
        window.title = UIStrings.text(.search) == "Search" ? "Search Items" : "搜尋物品"
        window.minSize = NSSize(width: 780, height: 680)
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

        queryField.placeholderString = UIStrings.text(.itemName)
        queryField.font = .systemFont(ofSize: 14)
        queryField.delegate = self
        queryField.focusRingType = .none
        queryField.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(clearButton, symbol: "xmark.circle", label: UIStrings.text(.clearSelection), action: #selector(clearSelectionAction))
        configureIconButton(pasteButton, symbol: "doc.on.clipboard", label: UIStrings.text(.pasteItem), action: #selector(pasteClipboard))
        configureIconButton(searchButton, symbol: "magnifyingglass", label: UIStrings.text(.search), action: #selector(runSearch))
        configureIconButton(tradeButton, symbol: "arrow.up.right.square", label: UIStrings.text(.openTrade), action: #selector(openTrade))
        configureIconButton(addStatButton, symbol: "plus.circle", label: UIStrings.text(.addStat), action: #selector(addStatAction))
        tradeButton.isEnabled = false

        var categories: [(String, String)] = [("", UIStrings.text(.any))]
        for option in TradeCategoryCatalog.options {
            categories.append((option.id, TradeCategoryCatalog.label(option.id)))
        }
        configurePopup(categoryPopup, items: categories)
        let rarities = OfficialTradeData.options(group: "type_filters", id: "rarity")
        configurePopup(rarityPopup, items: rarities.isEmpty ? [("", UIStrings.text(.any))] : rarities.map { ($0.0, $0.0.isEmpty ? UIStrings.text(.any) : $0.1) })
        let currencies = OfficialTradeData.options(group: "trade_filters", id: "price")
        configurePopup(currencyPopup, items: currencies.isEmpty ? [("", UIStrings.text(.exalted))] : currencies)
        configurePopup(statGroupPopup, items: [
            ("explicit", UIStrings.text(.statExplicit)),
            ("pseudo", UIStrings.text(.statPseudo)),
            ("implicit", UIStrings.text(.kindImplicit)),
            ("fractured", UIStrings.text(.kindFractured)),
            ("crafted", UIStrings.text(.kindCrafted)),
            ("enchant", UIStrings.text(.kindEnchant)),
            ("rune", UIStrings.text(.kindRune)),
            ("desecrated", UIStrings.text(.kindDesecrated)),
            ("sanctum", UIStrings.text(.statSanctum)),
            ("skill", UIStrings.text(.statSkill)),
        ])
        selectDefaultOption(currencyPopup)
        categoryPopup.target = self
        categoryPopup.action = #selector(categoryChanged)
        rarityPopup.target = self
        rarityPopup.action = #selector(filtersChanged)
        currencyPopup.target = self
        currencyPopup.action = #selector(filtersChanged)
        statGroupPopup.target = self
        statGroupPopup.action = #selector(statGroupChanged)
        categoryPopup.toolTip = UIStrings.text(.category)
        rarityPopup.toolTip = UIStrings.text(.rarity)
        currencyPopup.toolTip = UIStrings.text(.price)
        categoryPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true

        configureNumberField(priceMinField, placeholder: "≥", tip: UIStrings.text(.price))
        configureNumberField(priceMaxField, placeholder: "≤", tip: UIStrings.text(.price))
        configureNumberField(statMinField, placeholder: "≥", tip: UIStrings.text(.groupStats))
        configureNumberField(statMaxField, placeholder: "≤", tip: UIStrings.text(.groupStats))

        statField.placeholderString = UIStrings.text(.groupStats)
        statField.font = .systemFont(ofSize: 12)
        statField.delegate = self
        statField.translatesAutoresizingMaskIntoConstraints = false

        configureTable(suggestionTable, columns: [
            ("name", UIStrings.text(.nameColumn), 520),
            ("kind", UIStrings.text(.kindColumn), 70),
        ])
        configureTable(statSuggestionTable, columns: [
            ("stat", UIStrings.text(.groupStats), 620),
        ])
        configureTable(resultTable, columns: [
            ("name", UIStrings.text(.itemName), 460),
            ("price", UIStrings.text(.priceColumn), 140),
            ("ilvl", UIStrings.text(.levelColumn), 70),
        ])

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = ItemCheckStyle.muted
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        chipStack.orientation = .vertical
        chipStack.alignment = .leading
        chipStack.spacing = 4
        chipStack.translatesAutoresizingMaskIntoConstraints = false

        groupStack.orientation = .vertical
        groupStack.alignment = .leading
        groupStack.spacing = 6
        groupStack.translatesAutoresizingMaskIntoConstraints = false
        buildGroups()

        let queryRow = NSStackView(views: [queryField, clearButton, pasteButton, searchButton, tradeButton])
        queryRow.orientation = .horizontal
        queryRow.spacing = 8
        queryRow.translatesAutoresizingMaskIntoConstraints = false

        let commonRow = NSStackView(views: [categoryPopup, rarityPopup, priceMinField, priceMaxField, currencyPopup])
        commonRow.orientation = .horizontal
        commonRow.spacing = 8
        commonRow.translatesAutoresizingMaskIntoConstraints = false

        let statRow = NSStackView(views: [statGroupPopup, statField, statMinField, statMaxField, addStatButton])
        statRow.orientation = .horizontal
        statRow.spacing = 8
        statRow.translatesAutoresizingMaskIntoConstraints = false

        configureScroll(suggestionScroll, table: suggestionTable)
        let statScroll = scroll(for: statSuggestionTable)
        let resultScroll = scroll(for: resultTable)
        let groupScroll = NSScrollView()
        let groupDocument = FlippedView()
        groupDocument.translatesAutoresizingMaskIntoConstraints = false
        groupDocument.addSubview(groupStack)
        groupScroll.documentView = groupDocument
        groupScroll.hasVerticalScroller = true
        groupScroll.drawsBackground = false
        groupScroll.translatesAutoresizingMaskIntoConstraints = false
        suggestionScroll.translatesAutoresizingMaskIntoConstraints = false
        statScroll.translatesAutoresizingMaskIntoConstraints = false
        resultScroll.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(queryRow)
        root.addSubview(suggestionScroll)
        root.addSubview(commonRow)
        root.addSubview(chipStack)
        root.addSubview(groupScroll)
        root.addSubview(statRow)
        root.addSubview(statScroll)
        root.addSubview(statusLabel)
        root.addSubview(resultScroll)

        NSLayoutConstraint.activate([
            queryRow.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            queryRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            queryRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            queryField.heightAnchor.constraint(equalToConstant: 28),
            statField.widthAnchor.constraint(greaterThanOrEqualToConstant: 240),

            suggestionScroll.topAnchor.constraint(equalTo: queryRow.bottomAnchor, constant: 8),
            suggestionScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            suggestionScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            suggestionScroll.heightAnchor.constraint(equalToConstant: 108),

            commonRow.topAnchor.constraint(equalTo: suggestionScroll.bottomAnchor, constant: 10),
            commonRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            commonRow.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -16),

            chipStack.topAnchor.constraint(equalTo: commonRow.bottomAnchor, constant: 8),
            chipStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            chipStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            groupScroll.topAnchor.constraint(equalTo: chipStack.bottomAnchor, constant: 8),
            groupScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            groupScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            groupScroll.heightAnchor.constraint(equalToConstant: 210),
            groupDocument.widthAnchor.constraint(equalTo: groupScroll.widthAnchor, constant: -16),
            groupStack.topAnchor.constraint(equalTo: groupDocument.topAnchor),
            groupStack.leadingAnchor.constraint(equalTo: groupDocument.leadingAnchor),
            groupStack.trailingAnchor.constraint(equalTo: groupDocument.trailingAnchor),
            groupStack.bottomAnchor.constraint(equalTo: groupDocument.bottomAnchor),

            statRow.topAnchor.constraint(equalTo: groupScroll.bottomAnchor, constant: 8),
            statRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            statScroll.topAnchor.constraint(equalTo: statRow.bottomAnchor, constant: 6),
            statScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            statScroll.heightAnchor.constraint(equalToConstant: 64),

            statusLabel.topAnchor.constraint(equalTo: statScroll.bottomAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            resultScroll.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            resultScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            resultScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            resultScroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
        ])
        refreshGroupVisibility()
    }

    private func buildGroups() {
        addGroup("type", title: UIStrings.text(.groupType), ranges: [
            ("type.ilvl", "type_filters", "ilvl"),
            ("type.quality", "type_filters", "quality"),
        ], options: [])
        addGroup("equipment", title: UIStrings.text(.groupEquipment), ranges: [
            ("equipment.damage", "equipment_filters", "damage"),
            ("equipment.aps", "equipment_filters", "aps"),
            ("equipment.crit", "equipment_filters", "crit"),
            ("equipment.dps", "equipment_filters", "dps"),
            ("equipment.pdps", "equipment_filters", "pdps"),
            ("equipment.edps", "equipment_filters", "edps"),
            ("equipment.reload_time", "equipment_filters", "reload_time"),
            ("equipment.ar", "equipment_filters", "ar"),
            ("equipment.ev", "equipment_filters", "ev"),
            ("equipment.es", "equipment_filters", "es"),
            ("equipment.ward", "equipment_filters", "ward"),
            ("equipment.block", "equipment_filters", "block"),
            ("equipment.spirit", "equipment_filters", "spirit"),
            ("equipment.rune_sockets", "equipment_filters", "rune_sockets"),
            ("equipment.total_augment_sockets", "equipment_filters", "total_augment_sockets"),
        ], options: [])
        addGroup("requirements", title: UIStrings.text(.groupRequirements), ranges: [
            ("req.lvl", "req_filters", "lvl"),
            ("req.str", "req_filters", "str"),
            ("req.dex", "req_filters", "dex"),
            ("req.int", "req_filters", "int"),
        ], options: [])
        addGroup("endgame", title: UIStrings.text(.groupEndgame), ranges: [
            ("map.map_tier", "map_filters", "map_tier"),
            ("map.map_packsize", "map_filters", "map_packsize"),
            ("map.map_magic_monsters", "map_filters", "map_magic_monsters"),
            ("map.map_iir", "map_filters", "map_iir"),
            ("map.map_rare_monsters", "map_filters", "map_rare_monsters"),
            ("map.map_revives", "map_filters", "map_revives"),
            ("map.map_bonus", "map_filters", "map_bonus"),
        ], options: [
            ("map.ultimatum_hint", "map_filters", "ultimatum_hint"),
        ])
        addGroup("misc", title: UIStrings.text(.groupMisc), ranges: [
            ("misc.gem_level", "misc_filters", "gem_level"),
            ("misc.gem_sockets", "misc_filters", "gem_sockets"),
            ("misc.area_level", "misc_filters", "area_level"),
            ("misc.stack_size", "misc_filters", "stack_size"),
            ("misc.sanctum_gold", "misc_filters", "sanctum_gold"),
            ("misc.unidentified_tier", "misc_filters", "unidentified_tier"),
        ], options: [
            ("misc.identified", "misc_filters", "identified"),
            ("misc.fractured_item", "misc_filters", "fractured_item"),
            ("misc.corrupted", "misc_filters", "corrupted"),
            ("misc.sanctified", "misc_filters", "sanctified"),
            ("misc.twice_corrupted", "misc_filters", "twice_corrupted"),
            ("misc.mutated", "misc_filters", "mutated"),
            ("misc.veiled", "misc_filters", "veiled"),
            ("misc.desecrated", "misc_filters", "desecrated"),
            ("misc.crafted", "misc_filters", "crafted"),
            ("misc.foreseeing", "misc_filters", "foreseeing"),
            ("misc.mirrored", "misc_filters", "mirrored"),
        ])
        addGroup("trade", title: UIStrings.text(.groupTrade), ranges: [
            ("trade.fee", "trade_filters", "fee"),
        ], options: [
            ("status.status", "status_filters", "status"),
            ("trade.collapse", "trade_filters", "collapse"),
            ("trade.indexed", "trade_filters", "indexed"),
            ("trade.sale_type", "trade_filters", "sale_type"),
        ], texts: [
            ("trade.account", "trade_filters", "account"),
        ])
        selectPopup(optionPopups["status.status"] ?? NSPopUpButton(), value: "securable")
    }

    private func addGroup(
        _ id: String,
        title: String,
        ranges: [(String, String, String)],
        options: [(String, String, String)],
        texts: [(String, String, String)] = []
    ) {
        let button = NSButton(title: "▸ \(title)", target: self, action: #selector(toggleGroup(_:)))
        button.bezelStyle = .inline
        button.isBordered = false
        button.alignment = .left
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.identifier = NSUserInterfaceItemIdentifier(id)
        button.translatesAutoresizingMaskIntoConstraints = false
        groupButtons[id] = button

        let body = NSStackView()
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = 4
        body.translatesAutoresizingMaskIntoConstraints = false
        for range in ranges {
            let row = rangeRow(key: range.0, group: range.1, filter: range.2)
            body.addArrangedSubview(row)
            if id == "equipment" { equipmentRows[range.0] = row }
        }
        for option in options {
            body.addArrangedSubview(optionRow(key: option.0, group: option.1, filter: option.2))
        }
        for text in texts {
            body.addArrangedSubview(textRow(key: text.0, group: text.1, filter: text.2))
        }
        groupBodies[id] = body
        groupStack.addArrangedSubview(button)
        groupStack.addArrangedSubview(body)
    }

    private func rangeRow(key: String, group: String, filter: String) -> NSView {
        let label = ItemCheckStyle.label(fieldTitle(group: group, id: filter), font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        label.widthAnchor.constraint(equalToConstant: 120).isActive = true
        let minField = NSTextField()
        let maxField = NSTextField()
        configureNumberField(minField, placeholder: "≥", tip: label.stringValue)
        configureNumberField(maxField, placeholder: "≤", tip: label.stringValue)
        minFields[key] = minField
        maxFields[key] = maxField
        let row = NSStackView(views: [label, minField, maxField])
        row.orientation = .horizontal
        row.spacing = 6
        return row
    }

    private func optionRow(key: String, group: String, filter: String) -> NSView {
        let label = ItemCheckStyle.label(fieldTitle(group: group, id: filter), font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        label.widthAnchor.constraint(equalToConstant: 120).isActive = true
        let popup = NSPopUpButton()
        let options = OfficialTradeData.options(group: group, id: filter)
        configurePopup(popup, items: options.isEmpty ? [("", UIStrings.text(.any))] : options.map { ($0.0, $0.0.isEmpty ? UIStrings.text(.any) : $0.1) })
        popup.target = self
        popup.action = #selector(filtersChanged)
        optionPopups[key] = popup
        selectDefaultOption(popup)
        let row = NSStackView(views: [label, popup])
        row.orientation = .horizontal
        row.spacing = 6
        return row
    }

    private func textRow(key: String, group: String, filter: String) -> NSView {
        let label = ItemCheckStyle.label(fieldTitle(group: group, id: filter), font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        label.widthAnchor.constraint(equalToConstant: 120).isActive = true
        let field = NSTextField()
        field.font = .systemFont(ofSize: 12)
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 180).isActive = true
        textFields[key] = field
        let row = NSStackView(views: [label, field])
        row.orientation = .horizontal
        row.spacing = 6
        return row
    }

    private func fieldTitle(group: String, id: String) -> String {
        OfficialTradeData.filterText(group: group, id: id) ?? id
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
        configureScroll(scroll, table: table)
        return scroll
    }

    private func configureScroll(_ scroll: NSScrollView, table: NSTableView) {
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .lineBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = ItemCheckStyle.cardBackground
    }

    private func refreshSuggestions() {
        suggestions = ItemNameIndex.shared.suggest(queryField.stringValue)
        suggestionTable.reloadData()
        suggestionScroll.isHidden = suggestions.isEmpty && !selectionLocked ? queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : suggestions.isEmpty
        if selectionLocked {
            statusLabel.stringValue = UIStrings.format(.searchLocked, lockedDisplayName())
        } else if suggestions.isEmpty {
            statusLabel.stringValue = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? UIStrings.text(.searchHint)
                : UIStrings.text(.searchNoMatch)
        } else {
            statusLabel.stringValue = UIStrings.text(.searchChoose)
        }
    }

    private func refreshStatSuggestions() {
        let group = statGroupPopup.selectedItem?.representedObject as? String
        statSuggestions = StatNameIndex.shared.suggest(statField.stringValue, group: group)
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
        suggestionScroll.isHidden = true
        if suggestion.usesNameQuery {
            baseRestriction = suggestion.enBase ?? suggestion.uniqueBase
            baseDisplay = suggestion.zhBase
        } else {
            baseRestriction = nil
            baseDisplay = nil
        }
        if let category = suggestion.category.flatMap({ TradeQueryBuilder.categoryId(for: $0) }) {
            selectPopup(categoryPopup, value: category)
        }
        refreshGroupVisibility()
        refreshChips()
        statusLabel.stringValue = UIStrings.format(.searchLocked, suggestion.displayName)
        conditionsEdited()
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
        baseRestriction = nil
        baseDisplay = nil
        queryField.isEditable = true
        queryField.stringValue = ""
        suggestions = []
        suggestionTable.reloadData()
        suggestionScroll.isHidden = true
        refreshChips()
        statusLabel.stringValue = UIStrings.text(.searchHint)
    }

    private func clearConditions() {
        for field in minFields.values { field.stringValue = "" }
        for field in maxFields.values { field.stringValue = "" }
        for field in textFields.values { field.stringValue = "" }
        for popup in optionPopups.values { selectDefaultOption(popup) }
        selectPopup(optionPopups["status.status"] ?? NSPopUpButton(), value: "securable")
        selectPopup(categoryPopup, value: nil)
        selectPopup(rarityPopup, value: nil)
        selectPopup(currencyPopup, value: nil)
        priceMinField.stringValue = ""
        priceMaxField.stringValue = ""
        addedStats = []
        expandedGroups.removeAll()
        refreshGroupVisibility()
        refreshChips()
    }

    private func lockedDisplayName() -> String {
        if let selectedSuggestion { return selectedSuggestion.displayName }
        if let pastedItem { return pastedItem.name }
        return queryField.stringValue
    }

    private func currentFilters() -> ItemSearchFilters? {
        if let reason = validationError() {
            statusLabel.stringValue = reason
            return nil
        }
        var filters = ItemSearchFilters()
        filters.status = optionValue("status.status") ?? "securable"
        filters.rarity = emptyToNil(rarityPopup.selectedItem?.representedObject as? String)
        filters.category = emptyToNil(categoryPopup.selectedItem?.representedObject as? String)
        filters.itemLevelMin = intValue("type.ilvl", max: false)
        filters.itemLevelMax = intValue("type.ilvl", max: true)
        filters.qualityMin = intValue("type.quality", max: false)
        filters.qualityMax = intValue("type.quality", max: true)
        filters.priceMin = SearchNumber.parse(priceMinField.stringValue)
        filters.priceMax = SearchNumber.parse(priceMaxField.stringValue)
        filters.priceCurrency = emptyToNil(currencyPopup.selectedItem?.representedObject as? String)
        let visible = Set(visibleGroups())
        if visible.contains("equipment") {
            filters.equipment = ranges(prefix: "equipment.", allowed: visibleEquipmentKeys())
        }
        if visible.contains("requirements") {
            filters.requirements = ranges(prefix: "req.", allowed: nil)
        }
        if visible.contains("endgame") {
            filters.map = ranges(prefix: "map.", allowed: nil)
            filters.ultimatumHint = optionValue("map.ultimatum_hint")
        }
        if visible.contains("misc") {
            filters.miscNumbers = ranges(prefix: "misc.", allowed: nil)
            for key in optionPopups.keys where key.hasPrefix("misc.") {
                if let value = optionValue(key) { filters.miscFlags[String(key.dropFirst(5))] = value }
            }
        }
        if visible.contains("trade") {
            filters.seller = emptyToNil(textFields["trade.account"]?.stringValue)
            filters.collapse = optionValue("trade.collapse")
            filters.listed = optionValue("trade.indexed")
            filters.saleType = optionValue("trade.sale_type")
            filters.feeMin = SearchNumber.parse(minFields["trade.fee"]?.stringValue ?? "")
            filters.feeMax = SearchNumber.parse(maxFields["trade.fee"]?.stringValue ?? "")
        }
        filters.stats = searchableStats()
        filters.baseName = baseRestriction
        return filters
    }

    private func searchableStats() -> [ItemSearchStatFilter] {
        let aggregate = addedStats.contains { $0.tradeId == "pseudo.pseudo_total_resistance" }
        return addedStats.filter { stat in
            if aggregate && isResistanceId(stat.tradeId) { return false }
            return true
        }
    }

    private func isResistanceId(_ tradeId: String) -> Bool {
        let hash = tradeId.split(separator: ".").last.map(String.init) ?? tradeId
        return ["stat_2923486259", "stat_3372524247", "stat_4220027924", "stat_1671376347", "stat_2901986750", "stat_2915988346", "stat_3441501978", "stat_4277795662", "stat_378817135", "stat_3393628375", "stat_3465022881"].contains(hash)
    }

    private func ranges(prefix: String, allowed: Set<String>?) -> [String: (min: Double?, max: Double?)] {
        var result: [String: (min: Double?, max: Double?)] = [:]
        for (key, field) in minFields where key.hasPrefix(prefix) {
            let name = String(key.dropFirst(prefix.count))
            if let allowed, !allowed.contains(name) { continue }
            let min = SearchNumber.parse(field.stringValue)
            let max = SearchNumber.parse(maxFields[key]?.stringValue ?? "")
            if min != nil || max != nil { result[name] = (min, max) }
        }
        return result
    }

    private func intValue(_ key: String, max: Bool) -> Int? {
        let text = max ? (maxFields[key]?.stringValue ?? "") : (minFields[key]?.stringValue ?? "")
        return SearchNumber.parseInt(text)
    }

    private func optionValue(_ key: String) -> String? {
        emptyToNil(optionPopups[key]?.selectedItem?.representedObject as? String)
    }

    private func validationError() -> String? {
        let pairs = [(priceMinField.stringValue, priceMaxField.stringValue)]
            + minFields.keys.map { (minFields[$0]?.stringValue ?? "", maxFields[$0]?.stringValue ?? "") }
            + [(statMinField.stringValue, statMaxField.stringValue)]
        for pair in pairs {
            if let reason = SearchNumber.invalidReason(minText: pair.0, maxText: pair.1) { return reason }
        }
        for key in ["type.ilvl", "type.quality"] {
            for text in [minFields[key]?.stringValue ?? "", maxFields[key]?.stringValue ?? ""] where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if SearchNumber.parseInt(text) == nil { return UIStrings.text(.invalidNumber) }
            }
        }
        return nil
    }

    private func emptyToNil(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private func conditionsEdited() {
        if loading {
            searchGeneration += 1
            loading = false
            searchButton.isEnabled = true
        }
        if searchStarted || tradeURL != nil || !listings.isEmpty {
            resultsStale = true
            tradeButton.isEnabled = false
            statusLabel.stringValue = UIStrings.text(.conditionsChanged)
        }
    }

    private func selectDefaultOption(_ popup: NSPopUpButton) {
        if let index = popup.itemArray.firstIndex(where: { (($0.representedObject as? String) ?? "").isEmpty }) {
            popup.selectItem(at: index)
        } else {
            popup.selectItem(at: 0)
        }
    }

    private func selectPopup(_ popup: NSPopUpButton, value: String?) {
        guard let value else {
            selectDefaultOption(popup)
            return
        }
        if let index = popup.itemArray.firstIndex(where: { ($0.representedObject as? String) == value }) {
            popup.selectItem(at: index)
        }
    }

    private func populateFromPaste(_ item: ParsedItemResult) {
        selectPopup(rarityPopup, value: tradeRarity(item.rarity))
        selectPopup(categoryPopup, value: item.category.flatMap { TradeQueryBuilder.categoryId(for: $0) })
        minFields["type.ilvl"]?.stringValue = item.itemLevel.map(String.init) ?? ""
        minFields["type.quality"]?.stringValue = item.quality.map(String.init) ?? ""
        minFields["equipment.ar"]?.stringValue = item.armourAR.map(String.init) ?? ""
        minFields["equipment.ev"]?.stringValue = item.armourEV.map(String.init) ?? ""
        minFields["equipment.es"]?.stringValue = item.armourES.map(String.init) ?? ""
        addedStats = TradeQueryBuilder.filterRows(for: item, matchMode: .quick).compactMap { row in
            guard row.enabled else { return nil }
            if row.id.hasPrefix("equipment.") || row.id.hasPrefix("type.") { return nil }
            if row.id.hasPrefix("count:") {
                let ids = row.id.dropFirst(6).split(separator: ",").map(String.init)
                return ItemSearchStatFilter(tradeId: row.id, title: row.title, min: row.searchMin, max: row.searchMax, countIds: ids)
            }
            guard row.modifierIndex != nil || row.id.hasPrefix("pseudo.") else { return nil }
            return ItemSearchStatFilter(tradeId: row.id, title: row.title, min: row.searchMin, max: row.searchMax)
        }
        if item.rarity == "Unique" {
            baseRestriction = TradeQueryBuilder.englishBase(for: item)
            baseDisplay = item.baseType
        } else if TradeQueryBuilder.pinsBaseType(item: item, matchMode: .quick) {
            baseRestriction = TradeQueryBuilder.englishBase(for: item)
            baseDisplay = item.baseType ?? item.infoRef
        } else {
            baseRestriction = nil
            baseDisplay = nil
        }
        refreshGroupVisibility()
        refreshChips()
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

    private func refreshChips() {
        chipStack.arrangedSubviews.forEach {
            chipStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        var chips: [(String, String)] = []
        if let baseDisplay, baseRestriction != nil {
            chips.append(("base", UIStrings.format(.baseRestriction, baseDisplay)))
        }
        if let rarity = emptyToNil(rarityPopup.selectedItem?.representedObject as? String) {
            chips.append(("rarity", rarityPopup.titleOfSelectedItem ?? rarity))
        }
        if let category = emptyToNil(categoryPopup.selectedItem?.representedObject as? String) {
            chips.append(("category", categoryPopup.titleOfSelectedItem ?? category))
        }
        appendRangeChip(&chips, key: "price", title: UIStrings.text(.price), min: priceMinField.stringValue, max: priceMaxField.stringValue)
        for key in minFields.keys.sorted() {
            appendRangeChip(&chips, key: key, title: chipTitle(key), min: minFields[key]?.stringValue ?? "", max: maxFields[key]?.stringValue ?? "")
        }
        for key in optionPopups.keys.sorted() {
            if let value = optionValue(key), !(key == "status.status" && value == "securable") {
                chips.append((key, "\(chipTitle(key)) \(optionPopups[key]?.titleOfSelectedItem ?? value)"))
            }
        }
        if let seller = emptyToNil(textFields["trade.account"]?.stringValue) {
            chips.append(("trade.account", seller))
        }
        for (index, stat) in addedStats.enumerated() {
            let bounds = [
                stat.min.map { "≥ \(PriceFormat.amount($0))" },
                stat.max.map { "≤ \(PriceFormat.amount($0))" },
            ].compactMap { $0 }.joined(separator: " ")
            chips.append(("stat.\(index)", "\(stat.title) \(bounds)"))
        }
        for chip in chips {
            let label = ItemCheckStyle.label(chip.1, font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
            let remove = NSButton(title: "", target: self, action: #selector(removeChip(_:)))
            remove.image = NSImage(systemSymbolName: "minus.circle", accessibilityDescription: UIStrings.text(.removeCondition))
            remove.isBordered = false
            remove.imagePosition = .imageOnly
            remove.identifier = NSUserInterfaceItemIdentifier(chip.0)
            remove.toolTip = UIStrings.text(.removeCondition)
            let row = NSStackView(views: [label, remove])
            row.orientation = .horizontal
            row.spacing = 6
            chipStack.addArrangedSubview(row)
        }
        chipStack.isHidden = chips.isEmpty
    }

    private func appendRangeChip(_ chips: inout [(String, String)], key: String, title: String, min: String, max: String) {
        let minText = min.trimmingCharacters(in: .whitespacesAndNewlines)
        let maxText = max.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !minText.isEmpty || !maxText.isEmpty else { return }
        let bounds = [minText.isEmpty ? nil : "≥ \(minText)", maxText.isEmpty ? nil : "≤ \(maxText)"].compactMap { $0 }.joined(separator: " ")
        chips.append((key, "\(title) \(bounds)"))
    }

    private func chipTitle(_ key: String) -> String {
        if key == "price" { return UIStrings.text(.price) }
        let parts = key.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return key }
        let group: String
        switch parts[0] {
        case "type": group = "type_filters"
        case "equipment": group = "equipment_filters"
        case "req": group = "req_filters"
        case "map": group = "map_filters"
        case "misc": group = "misc_filters"
        case "trade": group = "trade_filters"
        case "status": group = "status_filters"
        default: group = parts[0]
        }
        return fieldTitle(group: group, id: parts[1])
    }

    private func visibleGroups() -> [String] {
        let category = emptyToNil(categoryPopup.selectedItem?.representedObject as? String)
        guard let category else { return ["type", "equipment", "requirements", "endgame", "misc", "trade"] }
        if category.hasPrefix("map") { return ["type", "endgame", "misc", "trade"] }
        if category.hasPrefix("weapon") || category.hasPrefix("armour") || category.hasPrefix("accessory") || category == "jewel" {
            return ["type", "equipment", "requirements", "misc", "trade"]
        }
        if category.hasPrefix("gem") { return ["type", "misc", "trade"] }
        return ["type", "misc", "trade"]
    }

    private func visibleEquipmentKeys() -> Set<String> {
        let category = emptyToNil(categoryPopup.selectedItem?.representedObject as? String) ?? ""
        let weapon = ["damage", "aps", "crit", "dps", "pdps", "edps", "reload_time", "rune_sockets", "total_augment_sockets"]
        let armour = ["ar", "ev", "es", "ward", "block", "spirit", "rune_sockets", "total_augment_sockets"]
        let accessory = ["spirit", "rune_sockets", "total_augment_sockets"]
        if category.hasPrefix("weapon") { return Set(weapon) }
        if category.hasPrefix("armour") { return Set(armour) }
        if category.hasPrefix("accessory") || category == "jewel" { return Set(accessory) }
        return Set(weapon + armour)
    }

    private func refreshGroupVisibility() {
        let visible = Set(visibleGroups())
        for (id, button) in groupButtons {
            let shown = visible.contains(id)
            button.isHidden = !shown
            let expanded = shown && expandedGroups.contains(id)
            groupBodies[id]?.isHidden = !expanded
            let title = button.title.replacingOccurrences(of: "▸ ", with: "").replacingOccurrences(of: "▾ ", with: "")
            button.title = "\(expanded ? "▾" : "▸") \(title)"
        }
        let equipmentKeys = visibleEquipmentKeys()
        for (key, row) in equipmentRows {
            let name = String(key.dropFirst("equipment.".count))
            row.isHidden = !equipmentKeys.contains(name)
        }
    }

    @objc private func toggleGroup(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        if expandedGroups.contains(id) {
            expandedGroups.remove(id)
        } else {
            expandedGroups.insert(id)
        }
        refreshGroupVisibility()
    }

    @objc private func categoryChanged() {
        refreshGroupVisibility()
        refreshChips()
        conditionsEdited()
    }

    @objc private func filtersChanged() {
        refreshChips()
        conditionsEdited()
    }

    @objc private func statGroupChanged() {
        selectedStat = nil
        refreshStatSuggestions()
    }

    @objc private func clearSelectionAction() {
        clearSelection()
        conditionsEdited()
        window.makeFirstResponder(queryField)
    }

    @objc private func addStatAction() {
        addSelectedStat()
    }

    private func addSelectedStat() {
        guard let selectedStat else {
            statusLabel.stringValue = UIStrings.text(.searchNeedStat)
            return
        }
        if let reason = SearchNumber.invalidReason(minText: statMinField.stringValue, maxText: statMaxField.stringValue) {
            statusLabel.stringValue = reason
            return
        }
        addedStats.append(ItemSearchStatFilter(
            tradeId: selectedStat.tradeId,
            title: selectedStat.displayText,
            min: SearchNumber.parse(statMinField.stringValue),
            max: SearchNumber.parse(statMaxField.stringValue)
        ))
        self.selectedStat = nil
        statField.stringValue = ""
        statMinField.stringValue = ""
        statMaxField.stringValue = ""
        statSuggestions = []
        statSuggestionTable.reloadData()
        refreshChips()
        conditionsEdited()
    }

    @objc private func removeChip(_ sender: NSButton) {
        guard let key = sender.identifier?.rawValue else { return }
        if key == "base" {
            baseRestriction = nil
            baseDisplay = nil
        } else if key == "rarity" {
            selectPopup(rarityPopup, value: nil)
        } else if key == "category" {
            selectPopup(categoryPopup, value: nil)
            refreshGroupVisibility()
        } else if key == "price" {
            priceMinField.stringValue = ""
            priceMaxField.stringValue = ""
        } else if key.hasPrefix("stat."), let index = Int(key.dropFirst(5)), addedStats.indices.contains(index) {
            addedStats.remove(at: index)
            recomputeResistanceChip()
        } else if key == "trade.account" {
            textFields[key]?.stringValue = ""
        } else if optionPopups[key] != nil {
            optionPopups[key]?.selectItem(at: 0)
            if key == "status.status" { selectPopup(optionPopups[key] ?? NSPopUpButton(), value: "securable") }
            if key == "trade.sale_type" { selectDefaultOption(optionPopups[key] ?? NSPopUpButton()) }
        } else {
            minFields[key]?.stringValue = ""
            maxFields[key]?.stringValue = ""
        }
        refreshChips()
        conditionsEdited()
    }

    private func recomputeResistanceChip() {
        guard let index = addedStats.firstIndex(where: { $0.tradeId == "pseudo.pseudo_total_resistance" }) else { return }
        let total = addedStats.filter { isResistanceId($0.tradeId) }.compactMap(\.min).reduce(0, +)
        if total <= 0 {
            addedStats.remove(at: index)
        } else {
            addedStats[index].min = total
            addedStats[index].title = "總抗性 \(PriceFormat.amount(total))%"
        }
    }

    @objc private func pasteClipboard() {
        if selectionLocked {
            statusLabel.stringValue = UIStrings.text(.pasteLocked)
            return
        }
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
            suggestionScroll.isHidden = true
            populateFromPaste(item)
            statusLabel.stringValue = UIStrings.format(.pastedItem, item.name)
            conditionsEdited()
        case .failure:
            pastedItem = nil
            queryField.isEditable = true
            queryField.stringValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
            refreshSuggestions()
            conditionsEdited()
        }
    }

    @objc private func runSearch() {
        guard !loading else { return }
        guard var filters = currentFilters() else { return }
        let typed = queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let pastedItem, selectionLocked {
            if pastedItem.rarity == "Unique" {
                filters.uniqueName = TradeQueryBuilder.englishName(for: pastedItem)
            }
            filters.baseName = baseRestriction
        } else if let selection = selectedSuggestion, selectionLocked {
            if selection.usesNameQuery {
                filters.uniqueName = selection.enName
                filters.baseName = baseRestriction
            } else {
                filters.uniqueName = nil
                filters.baseName = selection.enName
            }
        } else if typed.isEmpty, filters.hasAnyCondition || !(filters.category ?? "").isEmpty {
            filters.uniqueName = nil
        } else {
            statusLabel.stringValue = UIStrings.text(.searchNeedSelection)
            return
        }
        let body = ItemSearchQuery.body(filters: filters)
        loading = true
        searchStarted = true
        searchButton.isEnabled = false
        resultsStale = false
        statusLabel.stringValue = UIStrings.text(.searching)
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
            tradeButton.isEnabled = result.tradeURL != nil && !resultsStale
            resultTable.reloadData()
            if result.total == 0 {
                statusLabel.stringValue = UIStrings.text(.noListingsShort)
            } else {
                statusLabel.stringValue = UIStrings.format(.searchFound, result.total, result.listings.count)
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
        guard !resultsStale, let tradeURL else { return }
        NSWorkspace.shared.open(tradeURL)
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
