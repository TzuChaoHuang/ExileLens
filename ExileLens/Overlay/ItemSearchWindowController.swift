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
    private let statLogicPopup = NSPopUpButton()
    private let statTargetPopup = NSPopUpButton()
    private let statField = NSTextField()
    private let statMinField = NSTextField()
    private let statMaxField = NSTextField()
    private let statWeightField = NSTextField()
    private let statThresholdField = NSTextField()
    private let searchButton = NSButton()
    private let pasteButton = NSButton()
    private let tradeButton = NSButton()
    private let clearButton = NSButton()
    private let addStatButton = NSButton()
    private let addGroupButton = NSButton()
    private let chipStack = NSStackView()
    private let groupStack = NSStackView()
    private let suggestionScroll = NSScrollView()
    private let chipScroll = NSScrollView()
    private let statEditorBody = NSStackView()
    private let statEditorButton = NSButton()
    private let priceService = PriceCheckService()

    private var minFields: [String: NSTextField] = [:]
    private var maxFields: [String: NSTextField] = [:]
    private var optionPopups: [String: NSPopUpButton] = [:]
    private var textFields: [String: NSTextField] = [:]
    private var fieldLabels: [String: NSTextField] = [:]
    private var fieldFilters: [String: (String, String)] = [:]
    private let categoryLabel = NSTextField(labelWithString: "")
    private let rarityLabel = NSTextField(labelWithString: "")
    private var groupBodies: [String: NSView] = [:]
    private var groupButtons: [String: NSButton] = [:]
    private var equipmentRows: [String: NSView] = [:]
    private var miscRows: [String: NSView] = [:]
    private var expandedGroups = Set<String>()
    private var suggestionHeight: NSLayoutConstraint?
    private var chipHeight: NSLayoutConstraint?
    private var statSuggestionHeight: NSLayoutConstraint?
    private var groupHeight: NSLayoutConstraint?

    private var suggestions: [ItemSuggestion] = []
    private var statSuggestions: [StatSuggestion] = []
    private var selectedSuggestion: ItemSuggestion?
    private var selectedStat: StatSuggestion?
    private var statGroups: [ItemSearchStatGroup] = [ItemSearchStatGroup()]
    private var pastedItem: ParsedItemResult?
    private var baseRestriction: String?
    private var baseDisplay: String?
    private var listings: [TradeListing] = []
    private var tradeURL: URL?
    private var searchGeneration = 0
    private var suggestionGeneration = 0
    private var statSuggestionGeneration = 0
    private var suggestionWork: DispatchWorkItem?
    private var statSuggestionWork: DispatchWorkItem?
    private var loading = false
    private var resultsStale = false
    private var searchStarted = false
    private var selectionLocked = false
    private var statEditorExpanded = false
    private var searchStatus: SearchStatus = .hint

    private enum SearchStatus {
        case hint
        case locked
        case choose
        case noMatch
        case pasted
        case changed
        case searching
        case needSelection
        case needStat
        case pasteLocked
        case validation
        case found(Int, Int)
        case noListings
        case failed(PriceCheckFailure)
        case quote(Double)
    }

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 940, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        configureWindow()
        buildContent()
        setStatus(.hint)
        refreshActionButtons()
    }

    func refreshLanguage() {
        window.title = UIStrings.text(.searchWindowTitle)
        queryField.placeholderString = UIStrings.text(.itemName)
        statField.placeholderString = UIStrings.text(.groupStats)
        configureIconButton(clearButton, symbol: "xmark.circle", label: UIStrings.text(.clearSelection), action: #selector(clearSelectionAction))
        configureIconButton(pasteButton, symbol: "doc.on.clipboard", label: UIStrings.text(.pasteItem), action: #selector(pasteClipboard))
        configureTextButton(searchButton, title: UIStrings.text(.search), action: #selector(runSearch))
        configureTextButton(tradeButton, title: UIStrings.text(.goTrade), action: #selector(openTrade))
        configureIconButton(addStatButton, symbol: "plus.circle", label: UIStrings.text(.addStat), action: #selector(addStatAction))
        configureTextButton(addGroupButton, title: UIStrings.text(.addStatGroup), action: #selector(addStatGroup))
        categoryLabel.stringValue = UIStrings.text(.category)
        rarityLabel.stringValue = UIStrings.text(.rarity)
        categoryPopup.toolTip = UIStrings.text(.category)
        rarityPopup.toolTip = UIStrings.text(.rarity)
        currencyPopup.toolTip = UIStrings.text(.price)
        priceMinField.toolTip = UIStrings.text(.price)
        priceMaxField.toolTip = UIStrings.text(.price)
        statMinField.toolTip = UIStrings.text(.groupStats)
        statMaxField.toolTip = UIStrings.text(.groupStats)
        statWeightField.placeholderString = UIStrings.text(.statWeight)
        statWeightField.toolTip = UIStrings.text(.statWeight)
        statThresholdField.placeholderString = UIStrings.text(.groupThreshold)
        statThresholdField.toolTip = UIStrings.text(.groupThreshold)
        if suggestionTable.tableColumns.count >= 2 {
            suggestionTable.tableColumns[0].title = UIStrings.text(.nameColumn)
            suggestionTable.tableColumns[1].title = UIStrings.text(.kindColumn)
        }
        if !statSuggestionTable.tableColumns.isEmpty {
            statSuggestionTable.tableColumns[0].title = UIStrings.text(.groupStats)
        }
        if resultTable.tableColumns.count >= 3 {
            resultTable.tableColumns[0].title = UIStrings.text(.itemName)
            resultTable.tableColumns[1].title = UIStrings.text(.priceColumn)
            resultTable.tableColumns[2].title = UIStrings.text(.levelColumn)
        }
        rebuildLocalizedPopups()
        for (key, label) in fieldLabels {
            if let filter = fieldFilters[key] {
                label.stringValue = fieldTitle(group: filter.0, id: filter.1)
            }
        }
        if let selectedSuggestion {
            queryField.stringValue = selectedSuggestion.displayName
            if selectedSuggestion.usesNameQuery {
                baseDisplay = DisplayLanguage.current == .zhHant ? selectedSuggestion.zhBase : selectedSuggestion.enBase
            }
        } else if let pastedItem {
            queryField.stringValue = ItemTranslator.displayedItemName(pastedItem)
            if baseRestriction != nil {
                baseDisplay = localizedBase(pastedItem)
            }
        }
        if let selectedStat {
            let title = StatNameIndex.shared.displayTitle(tradeId: selectedStat.tradeId, fallback: selectedStat.displayText)
            if let refreshed = StatNameIndex.shared.suggestion(tradeId: selectedStat.tradeId) {
                self.selectedStat = refreshed
            }
            statField.stringValue = title
        }
        for groupIndex in statGroups.indices {
            for statIndex in statGroups[groupIndex].stats.indices {
                let tradeId = statGroups[groupIndex].stats[statIndex].tradeId
                let fallback = statGroups[groupIndex].stats[statIndex].title
                statGroups[groupIndex].stats[statIndex].title = StatNameIndex.shared.displayTitle(tradeId: tradeId, fallback: fallback)
            }
        }
        let selectedGroup = statTargetPopup.selectedItem?.representedObject as? String
        let selectedLogic = statLogicPopup.selectedItem?.representedObject as? String
        let pendingThreshold = statThresholdField.stringValue
        let pendingStat = statField.stringValue
        let pendingMin = statMinField.stringValue
        let pendingMax = statMaxField.stringValue
        let pendingWeight = statWeightField.stringValue
        refreshStatTargetPopup()
        if let selectedGroup {
            selectPopup(statTargetPopup, value: selectedGroup)
        }
        if let selectedLogic {
            selectPopup(statLogicPopup, value: selectedLogic)
        }
        statThresholdField.stringValue = pendingThreshold
        statField.stringValue = pendingStat
        statMinField.stringValue = pendingMin
        statMaxField.stringValue = pendingMax
        statWeightField.stringValue = pendingWeight
        refreshGroupVisibility()
        refreshStatEditorVisibility()
        if !selectionLocked, !queryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            refreshSuggestions(updateStatus: false)
        } else {
            suggestionTable.reloadData()
        }
        if !statField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            refreshStatSuggestions()
        } else {
            statSuggestionTable.reloadData()
        }
        resultTable.reloadData()
        refreshChips()
        renderStatus()
        refreshActionButtons()
    }

    private func rebuildLocalizedPopups() {
        let category = categoryPopup.selectedItem?.representedObject as? String
        let rarity = rarityPopup.selectedItem?.representedObject as? String
        let currency = currencyPopup.selectedItem?.representedObject as? String
        let statGroup = statGroupPopup.selectedItem?.representedObject as? String
        let statLogic = statLogicPopup.selectedItem?.representedObject as? String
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
        configurePopup(statLogicPopup, items: [
            (StatGroupKind.and.rawValue, UIStrings.text(.statGroupAnd)),
            (StatGroupKind.not.rawValue, UIStrings.text(.statGroupNot)),
            (StatGroupKind.count.rawValue, UIStrings.text(.statGroupCount)),
            (StatGroupKind.weight.rawValue, UIStrings.text(.statGroupWeight)),
        ])
        selectPopup(categoryPopup, value: category)
        selectPopup(rarityPopup, value: rarity)
        selectPopup(currencyPopup, value: currency)
        selectPopup(statGroupPopup, value: statGroup)
        selectPopup(statLogicPopup, value: statLogic)
        for (key, popup) in optionPopups {
            let selected = popup.selectedItem?.representedObject as? String
            guard let filter = fieldFilters[key] else { continue }
            let options = OfficialTradeData.options(group: filter.0, id: filter.1)
            configurePopup(popup, items: options.isEmpty ? [("", UIStrings.text(.any))] : options.map { ($0.0, $0.0.isEmpty ? UIStrings.text(.any) : $0.1) })
            selectPopup(popup, value: selected)
        }
    }

    private func groupTitle(for id: String) -> String {
        switch id {
        case "type": return UIStrings.text(.groupType)
        case "equipment": return UIStrings.text(.groupEquipment)
        case "requirements": return UIStrings.text(.groupRequirements)
        case "endgame": return UIStrings.text(.groupEndgame)
        case "misc": return UIStrings.text(.groupMisc)
        case "trade": return UIStrings.text(.groupTrade)
        default: return id
        }
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeFirstResponder(queryField)
        refreshActionButtons()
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
        applyCategoryChange()
        refreshChips()
        setStatus(.hint)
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
        statEditorExpanded = true
        if let stat = StatNameIndex.shared.suggest("最大生命", group: "explicit").first ?? StatNameIndex.shared.suggest("生命").first {
            selectedStat = stat
            statField.stringValue = stat.displayText
            statMinField.stringValue = "80"
            addSelectedStat()
        }
        refreshStatEditorVisibility()
        refreshChips()
        setStatus(.changed)
    }

    func windowWillClose(_ notification: Notification) {
        searchGeneration += 1
        suggestionGeneration += 1
        loading = false
        refreshActionButtons()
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
            suggestions = []
            suggestionTable.reloadData()
            scheduleSuggestionRefresh()
            conditionsEdited()
            return
        }
        if field === statField {
            selectedStat = nil
            statSuggestions = []
            statSuggestionTable.reloadData()
            scheduleStatSuggestionRefresh()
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
                refreshSuggestionsNow()
                if let selectedSuggestion {
                    selectSuggestion(selectedSuggestion)
                } else if suggestions.count == 1 {
                    selectSuggestion(suggestions[0])
                }
                return true
            }
        }
        if control === statField, commandSelector == #selector(NSResponder.insertNewline(_:)) {
            refreshStatSuggestionsNow()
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
                text = ItemTranslator.listingTitle(name: listing.itemName, baseType: listing.baseType)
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
        window.title = UIStrings.text(.searchWindowTitle)
        window.minSize = NSSize(width: 820, height: 720)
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
        queryField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        queryField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureIconButton(clearButton, symbol: "xmark.circle", label: UIStrings.text(.clearSelection), action: #selector(clearSelectionAction))
        configureIconButton(pasteButton, symbol: "doc.on.clipboard", label: UIStrings.text(.pasteItem), action: #selector(pasteClipboard))
        configureTextButton(searchButton, title: UIStrings.text(.search), action: #selector(runSearch))
        configureTextButton(tradeButton, title: UIStrings.text(.goTrade), action: #selector(openTrade))
        configureIconButton(addStatButton, symbol: "plus.circle", label: UIStrings.text(.addStat), action: #selector(addStatAction))
        configureTextButton(addGroupButton, title: UIStrings.text(.addStatGroup), action: #selector(addStatGroup))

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
        configurePopup(statLogicPopup, items: [
            (StatGroupKind.and.rawValue, UIStrings.text(.statGroupAnd)),
            (StatGroupKind.not.rawValue, UIStrings.text(.statGroupNot)),
            (StatGroupKind.count.rawValue, UIStrings.text(.statGroupCount)),
            (StatGroupKind.weight.rawValue, UIStrings.text(.statGroupWeight)),
        ])
        refreshStatTargetPopup()
        selectDefaultOption(currencyPopup)
        categoryPopup.target = self
        categoryPopup.action = #selector(categoryChanged)
        rarityPopup.target = self
        rarityPopup.action = #selector(filtersChanged)
        currencyPopup.target = self
        currencyPopup.action = #selector(filtersChanged)
        statGroupPopup.target = self
        statGroupPopup.action = #selector(statGroupChanged)
        statLogicPopup.target = self
        statLogicPopup.action = #selector(statLogicChanged)
        statTargetPopup.target = self
        statTargetPopup.action = #selector(statTargetChanged)
        categoryPopup.toolTip = UIStrings.text(.category)
        rarityPopup.toolTip = UIStrings.text(.rarity)
        currencyPopup.toolTip = UIStrings.text(.price)
        categoryPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        categoryPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 210).isActive = true
        rarityPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 140).isActive = true
        currencyPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 190).isActive = true
        categoryPopup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        rarityPopup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        currencyPopup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureNumberField(priceMinField, placeholder: "≥", tip: UIStrings.text(.price))
        configureNumberField(priceMaxField, placeholder: "≤", tip: UIStrings.text(.price))
        configureNumberField(statMinField, placeholder: "≥", tip: UIStrings.text(.groupStats))
        configureNumberField(statMaxField, placeholder: "≤", tip: UIStrings.text(.groupStats))
        configureNumberField(statWeightField, placeholder: UIStrings.text(.statWeight), tip: UIStrings.text(.statWeight))
        configureNumberField(statThresholdField, placeholder: UIStrings.text(.groupThreshold), tip: UIStrings.text(.groupThreshold), width: 96)
        statWeightField.stringValue = "1"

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
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        chipStack.orientation = .vertical
        chipStack.alignment = .leading
        chipStack.spacing = 4
        chipStack.translatesAutoresizingMaskIntoConstraints = false

        groupStack.orientation = .vertical
        groupStack.alignment = .leading
        groupStack.spacing = 6
        groupStack.translatesAutoresizingMaskIntoConstraints = false
        buildGroups()

        statEditorButton.title = "▸ \(UIStrings.text(.groupStats))"
        statEditorButton.bezelStyle = .inline
        statEditorButton.isBordered = false
        statEditorButton.alignment = .left
        statEditorButton.contentTintColor = ItemCheckStyle.goldSoft
        statEditorButton.target = self
        statEditorButton.action = #selector(toggleStatEditor)
        statEditorButton.translatesAutoresizingMaskIntoConstraints = false

        let queryRow = NSStackView(views: [queryField, clearButton, pasteButton])
        queryRow.orientation = .horizontal
        queryRow.distribution = .fill
        queryRow.spacing = 8
        queryRow.translatesAutoresizingMaskIntoConstraints = false

        categoryLabel.font = .systemFont(ofSize: 12)
        categoryLabel.textColor = ItemCheckStyle.muted
        rarityLabel.font = .systemFont(ofSize: 12)
        rarityLabel.textColor = ItemCheckStyle.muted
        categoryLabel.stringValue = UIStrings.text(.category)
        rarityLabel.stringValue = UIStrings.text(.rarity)
        let commonRow = NSStackView(views: [categoryLabel, categoryPopup, rarityLabel, rarityPopup, priceMinField, priceMaxField, currencyPopup])
        commonRow.orientation = .horizontal
        commonRow.spacing = 8
        commonRow.translatesAutoresizingMaskIntoConstraints = false

        let statRow = NSStackView(views: [statGroupPopup, statField, statMinField, statMaxField, statWeightField, addStatButton])
        statRow.orientation = .horizontal
        statRow.spacing = 8
        statRow.translatesAutoresizingMaskIntoConstraints = false
        let groupRow = NSStackView(views: [statTargetPopup, statLogicPopup, statThresholdField, addGroupButton])
        groupRow.orientation = .horizontal
        groupRow.spacing = 8
        groupRow.translatesAutoresizingMaskIntoConstraints = false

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

        let chipDocument = FlippedView()
        chipDocument.translatesAutoresizingMaskIntoConstraints = false
        chipDocument.addSubview(chipStack)
        chipScroll.documentView = chipDocument
        chipScroll.hasVerticalScroller = true
        chipScroll.drawsBackground = false
        chipScroll.translatesAutoresizingMaskIntoConstraints = false

        statEditorBody.orientation = .vertical
        statEditorBody.alignment = .leading
        statEditorBody.spacing = 6
        statEditorBody.translatesAutoresizingMaskIntoConstraints = false
        statEditorBody.addArrangedSubview(statRow)
        statEditorBody.addArrangedSubview(groupRow)
        statEditorBody.addArrangedSubview(statScroll)

        suggestionScroll.translatesAutoresizingMaskIntoConstraints = false
        statScroll.translatesAutoresizingMaskIntoConstraints = false
        resultScroll.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let resultRow = NSStackView(views: [statusLabel, spacer, searchButton, tradeButton])
        resultRow.orientation = .horizontal
        resultRow.alignment = .centerY
        resultRow.spacing = 8
        resultRow.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(queryRow)
        root.addSubview(suggestionScroll)
        root.addSubview(commonRow)
        root.addSubview(chipScroll)
        root.addSubview(groupScroll)
        root.addSubview(statEditorButton)
        root.addSubview(statEditorBody)
        root.addSubview(resultRow)
        root.addSubview(resultScroll)

        let suggestionHeight = suggestionScroll.heightAnchor.constraint(equalToConstant: 0)
        let chipHeight = chipScroll.heightAnchor.constraint(equalToConstant: 0)
        let statSuggestionHeight = statScroll.heightAnchor.constraint(equalToConstant: 0)
        let groupHeight = groupScroll.heightAnchor.constraint(equalToConstant: 132)
        self.suggestionHeight = suggestionHeight
        self.chipHeight = chipHeight
        self.statSuggestionHeight = statSuggestionHeight
        self.groupHeight = groupHeight

        NSLayoutConstraint.activate([
            queryRow.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            queryRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            queryRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            queryField.heightAnchor.constraint(equalToConstant: 28),
            queryField.widthAnchor.constraint(greaterThanOrEqualToConstant: 280),
            statField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),

            suggestionScroll.topAnchor.constraint(equalTo: queryRow.bottomAnchor, constant: 8),
            suggestionScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            suggestionScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            suggestionHeight,

            commonRow.topAnchor.constraint(equalTo: suggestionScroll.bottomAnchor, constant: 10),
            commonRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            commonRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            chipScroll.topAnchor.constraint(equalTo: commonRow.bottomAnchor, constant: 8),
            chipScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            chipScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            chipHeight,
            chipDocument.widthAnchor.constraint(equalTo: chipScroll.widthAnchor, constant: -16),
            chipStack.topAnchor.constraint(equalTo: chipDocument.topAnchor),
            chipStack.leadingAnchor.constraint(equalTo: chipDocument.leadingAnchor),
            chipStack.trailingAnchor.constraint(equalTo: chipDocument.trailingAnchor),
            chipStack.bottomAnchor.constraint(equalTo: chipDocument.bottomAnchor),

            groupScroll.topAnchor.constraint(equalTo: chipScroll.bottomAnchor, constant: 8),
            groupScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            groupScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            groupHeight,
            groupDocument.widthAnchor.constraint(equalTo: groupScroll.widthAnchor, constant: -16),
            groupStack.topAnchor.constraint(equalTo: groupDocument.topAnchor),
            groupStack.leadingAnchor.constraint(equalTo: groupDocument.leadingAnchor),
            groupStack.trailingAnchor.constraint(equalTo: groupDocument.trailingAnchor),
            groupStack.bottomAnchor.constraint(equalTo: groupDocument.bottomAnchor),

            statEditorButton.topAnchor.constraint(equalTo: groupScroll.bottomAnchor, constant: 8),
            statEditorButton.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statEditorButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            statEditorBody.topAnchor.constraint(equalTo: statEditorButton.bottomAnchor, constant: 6),
            statEditorBody.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            statEditorBody.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            statSuggestionHeight,

            resultRow.topAnchor.constraint(equalTo: statEditorBody.bottomAnchor, constant: 8),
            resultRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            resultRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            resultScroll.topAnchor.constraint(equalTo: resultRow.bottomAnchor, constant: 8),
            resultScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            resultScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            resultScroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            resultScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 160),
        ])
        refreshGroupVisibility()
        refreshStatEditorVisibility()
        updateSuggestionSpace()
        updateChipSpace()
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
            if id == "misc" { miscRows[range.0] = row }
        }
        for option in options {
            let row = optionRow(key: option.0, group: option.1, filter: option.2)
            body.addArrangedSubview(row)
            if id == "misc" { miscRows[option.0] = row }
        }
        for text in texts {
            body.addArrangedSubview(textRow(key: text.0, group: text.1, filter: text.2))
        }
        groupBodies[id] = body
        groupStack.addArrangedSubview(button)
        groupStack.addArrangedSubview(body)
    }

    private func rangeRow(key: String, group: String, filter: String) -> NSView {
        let label = fieldLabel(fieldTitle(group: group, id: filter))
        fieldLabels[key] = label
        fieldFilters[key] = (group, filter)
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
        let label = fieldLabel(fieldTitle(group: group, id: filter))
        fieldLabels[key] = label
        fieldFilters[key] = (group, filter)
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
        let label = fieldLabel(fieldTitle(group: group, id: filter))
        fieldLabels[key] = label
        fieldFilters[key] = (group, filter)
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

    private func fieldLabel(_ title: String) -> NSTextField {
        let label = ItemCheckStyle.label(title, font: .systemFont(ofSize: 12), color: ItemCheckStyle.text, wrap: true)
        label.maximumNumberOfLines = 2
        label.widthAnchor.constraint(equalToConstant: 176).isActive = true
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func fieldTitle(group: String, id: String) -> String {
        if group == "status_filters", id == "status" {
            return OfficialTradeData.filterText(group: group, id: id) ?? UIStrings.text(.statusFilter)
        }
        return OfficialTradeData.filterText(group: group, id: id) ?? id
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

    private func configureTextButton(_ button: NSButton, title: String, action: Selector) {
        button.title = title
        button.bezelStyle = .rounded
        button.isBordered = true
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 72).isActive = true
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

    private func configureNumberField(_ field: NSTextField, placeholder: String, tip: String, width: CGFloat = 64) {
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 12)
        field.delegate = self
        field.toolTip = tip
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: width).isActive = true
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

    private func scheduleSuggestionRefresh() {
        suggestionGeneration += 1
        let generation = suggestionGeneration
        suggestionWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, generation == self.suggestionGeneration else { return }
            self.refreshSuggestions()
        }
        suggestionWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
    }

    private func scheduleStatSuggestionRefresh() {
        statSuggestionGeneration += 1
        let generation = statSuggestionGeneration
        statSuggestionWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, generation == self.statSuggestionGeneration else { return }
            self.refreshStatSuggestions()
        }
        statSuggestionWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
    }

    private func refreshSuggestionsNow() {
        suggestionWork?.cancel()
        suggestionGeneration += 1
        refreshSuggestions(updateStatus: false)
    }

    private func refreshStatSuggestionsNow() {
        statSuggestionWork?.cancel()
        statSuggestionGeneration += 1
        refreshStatSuggestions()
    }

    private func refreshSuggestions(updateStatus: Bool = true) {
        let generation = suggestionGeneration
        let query = queryField.stringValue
        let found = ItemNameIndex.shared.suggest(query)
        guard generation == suggestionGeneration else { return }
        suggestions = found
        suggestionTable.reloadData()
        updateSuggestionSpace()
        guard updateStatus else { return }
        if selectionLocked {
            setStatus(.locked)
        } else if suggestions.isEmpty {
            setStatus(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .hint : .noMatch)
        } else {
            setStatus(.choose)
        }
    }

    private func refreshStatSuggestions() {
        let generation = statSuggestionGeneration
        let group = statGroupPopup.selectedItem?.representedObject as? String
        let found = StatNameIndex.shared.suggest(statField.stringValue, group: group)
        guard generation == statSuggestionGeneration else { return }
        statSuggestions = found
        statSuggestionTable.reloadData()
        updateStatSuggestionSpace()
    }

    private func updateStatSuggestionSpace() {
        let visible = statEditorExpanded && !statSuggestions.isEmpty
        statSuggestionTable.enclosingScrollView?.isHidden = !visible
        statSuggestionHeight?.constant = visible ? 64 : 0
    }

    private func updateSuggestionSpace() {
        let visible = !selectionLocked && !suggestions.isEmpty
        suggestionScroll.isHidden = !visible
        suggestionHeight?.constant = visible ? 108 : 0
    }

    private func updateChipSpace() {
        let visible = !chipStack.arrangedSubviews.isEmpty
        chipScroll.isHidden = !visible
        let rows = chipStack.arrangedSubviews.count
        chipHeight?.constant = visible ? min(84, CGFloat(rows) * 24) : 0
    }

    private func selectSuggestion(_ suggestion: ItemSuggestion) {
        suggestionGeneration += 1
        suggestionWork?.cancel()
        selectedSuggestion = suggestion
        pastedItem = nil
        selectionLocked = true
        queryField.stringValue = suggestion.displayName
        queryField.isEditable = false
        suggestions = []
        suggestionTable.reloadData()
        updateSuggestionSpace()
        if suggestion.usesNameQuery {
            baseRestriction = suggestion.enBase ?? suggestion.uniqueBase
            baseDisplay = DisplayLanguage.current == .zhHant ? suggestion.zhBase : suggestion.enBase
        } else {
            baseRestriction = nil
            baseDisplay = nil
        }
        if let category = suggestion.category.flatMap({ TradeQueryBuilder.categoryId(for: $0) }) {
            selectPopup(categoryPopup, value: category)
        }
        applyCategoryChange()
        refreshChips()
        setStatus(.locked)
        conditionsEdited()
    }

    private func lockStat(_ stat: StatSuggestion) {
        selectedStat = stat
        statField.stringValue = stat.displayText
        statSuggestions = []
        statSuggestionTable.reloadData()
        statSuggestionHeight?.constant = 0
    }

    private func clearSelection() {
        suggestionGeneration += 1
        suggestionWork?.cancel()
        selectedSuggestion = nil
        pastedItem = nil
        selectionLocked = false
        baseRestriction = nil
        baseDisplay = nil
        queryField.isEditable = true
        queryField.stringValue = ""
        suggestions = []
        suggestionTable.reloadData()
        updateSuggestionSpace()
        selectPopup(optionPopups["misc.identified"] ?? NSPopUpButton(), value: nil)
        minFields["misc.unidentified_tier"]?.stringValue = ""
        maxFields["misc.unidentified_tier"]?.stringValue = ""
        refreshChips()
        setStatus(.hint)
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
        statGroups = [ItemSearchStatGroup()]
        refreshStatTargetPopup()
        expandedGroups.removeAll()
        statEditorExpanded = false
        refreshGroupVisibility()
        refreshStatEditorVisibility()
        refreshChips()
    }

    private func lockedDisplayName() -> String {
        if let selectedSuggestion { return selectedSuggestion.displayName }
        if let pastedItem { return ItemTranslator.displayedItemName(pastedItem) }
        return queryField.stringValue
    }

    private func currentCategory() -> String? {
        emptyToNil(categoryPopup.selectedItem?.representedObject as? String)
    }

    private func currentFilters() -> ItemSearchFilters? {
        commitDisplayedGroupEdits()
        if validationError() != nil {
            setStatus(.validation)
            return nil
        }
        var filters = ItemSearchFilters()
        filters.status = optionValue("status.status") ?? "securable"
        filters.rarity = emptyToNil(rarityPopup.selectedItem?.representedObject as? String)
        filters.category = currentCategory()
        filters.itemLevelMin = intValue("type.ilvl", max: false)
        filters.itemLevelMax = intValue("type.ilvl", max: true)
        filters.qualityMin = intValue("type.quality", max: false)
        filters.qualityMax = intValue("type.quality", max: true)
        filters.priceMin = SearchNumber.parse(priceMinField.stringValue)
        filters.priceMax = SearchNumber.parse(priceMaxField.stringValue)
        filters.priceCurrency = emptyToNil(currencyPopup.selectedItem?.representedObject as? String)
        let visible = Set(SearchApplicability.groups(for: filters.category))
        if visible.contains("equipment") {
            filters.equipment = ranges(prefix: "equipment.", allowed: SearchApplicability.equipmentKeys(for: filters.category))
        }
        if visible.contains("requirements") {
            filters.requirements = ranges(prefix: "req.", allowed: nil)
        }
        if visible.contains("endgame") {
            filters.map = ranges(prefix: "map.", allowed: nil)
            filters.ultimatumHint = optionValue("map.ultimatum_hint")
        }
        if visible.contains("misc") {
            filters.miscNumbers = ranges(prefix: "misc.", allowed: SearchApplicability.miscNumberKeys(for: filters.category))
            for key in optionPopups.keys where key.hasPrefix("misc.") {
                let name = String(key.dropFirst(5))
                guard SearchApplicability.miscFlagKeys(for: filters.category).contains(name) else { continue }
                if let value = optionValue(key) { filters.miscFlags[name] = value }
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
        filters.statGroups = statGroups.filter { !$0.stats.isEmpty }
        filters.stats = filters.statGroups.flatMap(\.stats)
        filters.baseName = baseRestriction
        return filters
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
        let category = currentCategory()
        let visible = Set(SearchApplicability.groups(for: category))
        var pairs = [(priceMinField.stringValue, priceMaxField.stringValue), (statMinField.stringValue, statMaxField.stringValue)]
        for key in minFields.keys {
            guard fieldIsApplicable(key, category: category, groups: visible) else { continue }
            pairs.append((minFields[key]?.stringValue ?? "", maxFields[key]?.stringValue ?? ""))
        }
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

    private func fieldIsApplicable(_ key: String, category: String?, groups: Set<String>) -> Bool {
        if key.hasPrefix("type.") { return groups.contains("type") }
        if key.hasPrefix("equipment.") {
            return groups.contains("equipment") && SearchApplicability.equipmentKeys(for: category).contains(String(key.dropFirst("equipment.".count)))
        }
        if key.hasPrefix("req.") { return groups.contains("requirements") }
        if key.hasPrefix("map.") { return groups.contains("endgame") }
        if key.hasPrefix("misc.") {
            let name = String(key.dropFirst(5))
            return groups.contains("misc") && (SearchApplicability.miscNumberKeys(for: category).contains(name) || SearchApplicability.miscFlagKeys(for: category).contains(name))
        }
        if key.hasPrefix("trade.") || key.hasPrefix("status.") { return groups.contains("trade") }
        return true
    }

    private func emptyToNil(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private func conditionsEdited() {
        if loading {
            searchGeneration += 1
            loading = false
        }
        if searchStarted || tradeURL != nil || !listings.isEmpty {
            resultsStale = true
            tradeURL = nil
            setStatus(.changed)
        }
        refreshActionButtons()
    }

    private func refreshActionButtons() {
        searchButton.isEnabled = !loading
        tradeButton.isEnabled = tradeURL != nil && !resultsStale && !loading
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
        var imported = ItemSearchStatGroup()
        var extras: [ItemSearchStatGroup] = []
        for row in TradeQueryBuilder.filterRows(for: item, matchMode: .quick) where row.enabled {
            if row.id.hasPrefix("equipment.") || row.id.hasPrefix("type.") { continue }
            if row.id.hasPrefix("count:") {
                let ids = row.id.dropFirst(6).split(separator: ",").map(String.init)
                extras.append(ItemSearchStatGroup(kind: .count, min: 1, stats: [
                    ItemSearchStatFilter(tradeId: row.id, title: row.title, min: nil, max: nil, countIds: ids),
                ]))
                continue
            }
            guard row.modifierIndex != nil || row.id.hasPrefix("pseudo.") else { continue }
            imported.stats.append(ItemSearchStatFilter(
                tradeId: row.id,
                title: row.title,
                min: row.searchMin,
                max: row.searchMax,
                calculatedAggregate: row.id == "pseudo.pseudo_total_resistance"
            ))
        }
        statGroups = [imported] + extras
        recomputeCalculatedResistance()
        refreshStatTargetPopup()
        if item.isUnidentified {
            selectPopup(optionPopups["misc.identified"] ?? NSPopUpButton(), value: "false")
            if let tier = item.unidentifiedTier, tier >= 5 {
                minFields["misc.unidentified_tier"]?.stringValue = String(tier)
                maxFields["misc.unidentified_tier"]?.stringValue = String(tier)
            } else {
                minFields["misc.unidentified_tier"]?.stringValue = ""
                maxFields["misc.unidentified_tier"]?.stringValue = ""
            }
        } else {
            selectPopup(optionPopups["misc.identified"] ?? NSPopUpButton(), value: nil)
            minFields["misc.unidentified_tier"]?.stringValue = ""
            maxFields["misc.unidentified_tier"]?.stringValue = ""
        }
        if item.rarity == "Unique" {
            baseRestriction = TradeQueryBuilder.englishBase(for: item)
            baseDisplay = localizedBase(item)
        } else if TradeQueryBuilder.pinsBaseType(item: item, matchMode: .quick) {
            baseRestriction = TradeQueryBuilder.englishBase(for: item)
            baseDisplay = localizedBase(item)
        } else {
            baseRestriction = nil
            baseDisplay = nil
        }
        applyCategoryChange()
        refreshChips()
    }

    private func localizedBase(_ item: ParsedItemResult) -> String? {
        let base = ItemTranslator.displayedBase(item)
        return base.isEmpty ? (item.baseType ?? item.infoRef) : base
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
        let category = currentCategory()
        let visible = Set(SearchApplicability.groups(for: category))
        var chips: [(String, String)] = []
        if let baseDisplay, baseRestriction != nil {
            chips.append(("base", UIStrings.format(.baseRestriction, baseDisplay)))
        }
        if let rarity = emptyToNil(rarityPopup.selectedItem?.representedObject as? String) {
            chips.append(("rarity", "\(UIStrings.text(.rarity)) \(rarityPopup.titleOfSelectedItem ?? rarity)"))
        }
        if let category {
            chips.append(("category", "\(UIStrings.text(.category)) \(categoryPopup.titleOfSelectedItem ?? category)"))
        }
        appendRangeChip(&chips, key: "price", title: UIStrings.text(.price), min: priceMinField.stringValue, max: priceMaxField.stringValue)
        for key in minFields.keys.sorted() where fieldIsApplicable(key, category: category, groups: visible) {
            appendRangeChip(&chips, key: key, title: chipTitle(key), min: minFields[key]?.stringValue ?? "", max: maxFields[key]?.stringValue ?? "")
        }
        for key in optionPopups.keys.sorted() where fieldIsApplicable(key, category: category, groups: visible) {
            if let value = optionValue(key), !(key == "status.status" && value == "securable") {
                chips.append((key, "\(chipTitle(key)) \(optionPopups[key]?.titleOfSelectedItem ?? value)"))
            }
        }
        if visible.contains("trade"), let seller = emptyToNil(textFields["trade.account"]?.stringValue) {
            chips.append(("trade.account", seller))
        }
        for (groupIndex, group) in statGroups.enumerated() {
            for (statIndex, stat) in group.stats.enumerated() {
                let bounds = [
                    stat.min.map { "≥ \(PriceFormat.amount($0))" },
                    stat.max.map { "≤ \(PriceFormat.amount($0))" },
                ].compactMap { $0 }.joined(separator: " ")
                let prefix = group.kind == .and ? "" : "\(groupTitle(group.kind)) "
                chips.append(("stat.\(groupIndex).\(statIndex)", "\(prefix)\(stat.title) \(bounds)"))
            }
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
        updateChipSpace()
    }

    private func groupTitle(_ kind: StatGroupKind) -> String {
        switch kind {
        case .and: return UIStrings.text(.statGroupAnd)
        case .not: return UIStrings.text(.statGroupNot)
        case .count: return UIStrings.text(.statGroupCount)
        case .weight: return UIStrings.text(.statGroupWeight)
        }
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

    private func refreshGroupVisibility() {
        let visible = Set(SearchApplicability.groups(for: currentCategory()))
        for (id, button) in groupButtons {
            let shown = visible.contains(id)
            button.isHidden = !shown
            let expanded = shown && expandedGroups.contains(id)
            groupBodies[id]?.isHidden = !expanded
            button.title = "\(expanded ? "▾" : "▸") \(groupTitle(for: id))"
        }
        let equipmentKeys = SearchApplicability.equipmentKeys(for: currentCategory())
        for (key, row) in equipmentRows {
            let name = String(key.dropFirst("equipment.".count))
            row.isHidden = !visible.contains("equipment") || !equipmentKeys.contains(name)
        }
        let miscNumbers = SearchApplicability.miscNumberKeys(for: currentCategory())
        let miscFlags = SearchApplicability.miscFlagKeys(for: currentCategory())
        for (key, row) in miscRows {
            let name = String(key.dropFirst("misc.".count))
            row.isHidden = !visible.contains("misc") || !(miscNumbers.contains(name) || miscFlags.contains(name))
        }
        groupHeight?.constant = expandedGroups.isEmpty ? 132 : 248
    }

    private func refreshStatEditorVisibility() {
        statEditorButton.title = "\(statEditorExpanded ? "▾" : "▸") \(UIStrings.text(.groupStats))"
        statEditorBody.isHidden = !statEditorExpanded
        updateStatSuggestionSpace()
    }

    private func applyCategoryChange() {
        let category = currentCategory()
        let groups = Set(SearchApplicability.groups(for: category))
        for key in minFields.keys where !fieldIsApplicable(key, category: category, groups: groups) {
            minFields[key]?.stringValue = ""
            maxFields[key]?.stringValue = ""
        }
        for key in optionPopups.keys where !fieldIsApplicable(key, category: category, groups: groups) {
            selectDefaultOption(optionPopups[key] ?? NSPopUpButton())
            if key == "status.status" { selectPopup(optionPopups[key] ?? NSPopUpButton(), value: "securable") }
        }
        if !groups.contains("trade") {
            textFields["trade.account"]?.stringValue = ""
        }
        refreshGroupVisibility()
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

    @objc private func toggleStatEditor() {
        statEditorExpanded.toggle()
        refreshStatEditorVisibility()
    }

    @objc private func categoryChanged() {
        applyCategoryChange()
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

    @objc private func statLogicChanged() {
        let index = currentStatGroupIndex()
        guard statGroups.indices.contains(index) else { return }
        let raw = statLogicPopup.selectedItem?.representedObject as? String ?? StatGroupKind.and.rawValue
        statGroups[index].kind = StatGroupKind(rawValue: raw) ?? .and
        statGroups[index].min = SearchNumber.parse(statThresholdField.stringValue)
        refreshStatTargetPopup()
        refreshChips()
        conditionsEdited()
    }

    @objc private func statTargetChanged() {
        let index = currentStatGroupIndex()
        guard statGroups.indices.contains(index) else { return }
        selectPopup(statLogicPopup, value: statGroups[index].kind.rawValue)
        statThresholdField.stringValue = statGroups[index].min.map { SafeNumber.display($0) } ?? ""
    }

    @objc private func clearSelectionAction() {
        clearSelection()
        conditionsEdited()
        window.makeFirstResponder(queryField)
    }

    @objc private func addStatAction() {
        addSelectedStat()
    }

    @objc private func addStatGroup() {
        statGroups.append(ItemSearchStatGroup())
        refreshStatTargetPopup()
        statTargetPopup.selectItem(at: statGroups.count - 1)
        statTargetChanged()
        conditionsEdited()
    }

    private func currentStatGroupIndex() -> Int {
        let raw = statTargetPopup.selectedItem?.representedObject as? String ?? "0"
        return Int(raw) ?? 0
    }

    private func commitDisplayedGroupEdits() {
        let index = currentStatGroupIndex()
        guard statGroups.indices.contains(index) else { return }
        let raw = statThresholdField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            if statGroups[index].kind == .count || statGroups[index].kind == .weight {
                statGroups[index].min = nil
            }
            return
        }
        if let value = SearchNumber.parse(raw) {
            statGroups[index].min = value
        }
    }

    private func refreshStatTargetPopup() {
        let selected = statTargetPopup.selectedItem?.representedObject as? String
        let items = statGroups.enumerated().map { index, group in
            ("\(index)", "\(index + 1) · \(groupTitle(group.kind))")
        }
        configurePopup(statTargetPopup, items: items.isEmpty ? [("0", "1 · \(UIStrings.text(.statGroupAnd))")] : items)
        if let selected, statTargetPopup.itemArray.contains(where: { ($0.representedObject as? String) == selected }) {
            selectPopup(statTargetPopup, value: selected)
        }
    }

    private func addSelectedStat() {
        guard let selectedStat else {
            setStatus(.needStat)
            return
        }
        if SearchNumber.invalidReason(minText: statMinField.stringValue, maxText: statMaxField.stringValue) != nil {
            setStatus(.validation)
            return
        }
        let index = currentStatGroupIndex()
        guard statGroups.indices.contains(index) else { return }
        statGroups[index].min = SearchNumber.parse(statThresholdField.stringValue) ?? statGroups[index].min
        statGroups[index].stats.append(ItemSearchStatFilter(
            tradeId: selectedStat.tradeId,
            title: selectedStat.displayText,
            min: SearchNumber.parse(statMinField.stringValue),
            max: SearchNumber.parse(statMaxField.stringValue),
            weight: SearchNumber.parse(statWeightField.stringValue) ?? 1,
            calculatedAggregate: false
        ))
        self.selectedStat = nil
        statField.stringValue = ""
        statMinField.stringValue = ""
        statMaxField.stringValue = ""
        statSuggestions = []
        statSuggestionTable.reloadData()
        statSuggestionHeight?.constant = 0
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
            applyCategoryChange()
        } else if key == "price" {
            priceMinField.stringValue = ""
            priceMaxField.stringValue = ""
        } else if key.hasPrefix("stat.") {
            let parts = key.split(separator: ".").compactMap { Int($0) }
            if parts.count == 2, statGroups.indices.contains(parts[0]), statGroups[parts[0]].stats.indices.contains(parts[1]) {
                statGroups[parts[0]].stats.remove(at: parts[1])
                recomputeCalculatedResistance()
            }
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

    private func recomputeCalculatedResistance() {
        for groupIndex in statGroups.indices {
            guard let index = statGroups[groupIndex].stats.firstIndex(where: { $0.calculatedAggregate && $0.tradeId == "pseudo.pseudo_total_resistance" }) else { continue }
            let total = statGroups[groupIndex].stats
                .filter { ResistanceMath.isResistance($0.tradeId) }
                .map { ResistanceMath.contribution(tradeId: $0.tradeId, minimum: $0.min) }
                .reduce(0, +)
            if total <= 0 {
                statGroups[groupIndex].stats.remove(at: index)
            } else {
                statGroups[groupIndex].stats[index].min = total
                statGroups[groupIndex].stats[index].title = "\(UIStrings.text(.calculatedResistance)) \(PriceFormat.amount(total))%"
            }
        }
    }

    @objc private func pasteClipboard() {
        if selectionLocked {
            setStatus(.pasteLocked)
            return
        }
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            pastedItem = item
            selectedSuggestion = nil
            selectionLocked = true
            queryField.stringValue = ItemTranslator.displayedItemName(item)
            queryField.isEditable = false
            suggestions = []
            suggestionTable.reloadData()
            updateSuggestionSpace()
            populateFromPaste(item)
            setStatus(.pasted)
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
                if pastedItem.isUnidentified {
                    filters.uniqueName = TradeQueryBuilder.unidentifiedUniqueName(for: pastedItem)
                } else {
                    filters.uniqueName = TradeQueryBuilder.englishName(for: pastedItem)
                }
            }
            filters.baseName = baseRestriction
        } else if let selection = selectedSuggestion, selectionLocked {
            if selection.usesNameQuery {
                filters.uniqueName = selection.enName
                filters.uniqueLegacy = selection.legacy
                filters.baseName = baseRestriction
            } else {
                filters.uniqueName = nil
                filters.uniqueLegacy = selection.legacy
                filters.baseName = selection.enName
            }
        } else if typed.isEmpty, filters.hasAnyCondition || !(filters.category ?? "").isEmpty {
            filters.uniqueName = nil
        } else {
            setStatus(.needSelection)
            return
        }
        let body = ItemSearchQuery.body(filters: filters)
        loading = true
        searchStarted = true
        tradeURL = nil
        listings = []
        resultTable.reloadData()
        resultsStale = false
        setStatus(.searching)
        refreshActionButtons()
        searchGeneration += 1
        let generation = searchGeneration
        Task { [weak self] in
            guard let self else { return }
            let phase = await self.priceService.search(body: body)
            await MainActor.run {
                guard generation == self.searchGeneration, !self.resultsStale else { return }
                self.loading = false
                self.apply(phase)
            }
        }
    }

    private func apply(_ phase: PriceCheckPhase) {
        switch phase {
        case .listings(let result):
            listings = result.listings
            tradeURL = result.tradeURL
            resultTable.reloadData()
            if result.total == 0 {
                setStatus(.noListings)
            } else {
                setStatus(.found(result.total, result.listings.count))
            }
        case .failed(let failure):
            listings = []
            tradeURL = nil
            resultTable.reloadData()
            setStatus(.failed(failure))
        case .currency(let quote):
            listings = []
            tradeURL = nil
            resultTable.reloadData()
            setStatus(.quote(quote.unitExalted))
        case .idle, .loading:
            break
        }
        refreshActionButtons()
    }

    @objc private func openTrade() {
        guard !resultsStale, !loading, let tradeURL else { return }
        NSWorkspace.shared.open(tradeURL)
    }

    private func setStatus(_ status: SearchStatus) {
        searchStatus = status
        renderStatus()
    }

    private func renderStatus() {
        switch searchStatus {
        case .hint:
            statusLabel.stringValue = UIStrings.text(.searchHint)
        case .locked:
            statusLabel.stringValue = UIStrings.format(.searchLocked, lockedDisplayName())
        case .choose:
            statusLabel.stringValue = UIStrings.text(.searchChoose)
        case .noMatch:
            statusLabel.stringValue = UIStrings.text(.searchNoMatch)
        case .pasted:
            statusLabel.stringValue = UIStrings.format(.pastedItem, pastedItem.map(ItemTranslator.displayedItemName) ?? lockedDisplayName())
        case .changed:
            statusLabel.stringValue = UIStrings.text(.conditionsChanged)
        case .searching:
            statusLabel.stringValue = UIStrings.text(.searching)
        case .needSelection:
            statusLabel.stringValue = UIStrings.text(.searchNeedSelection)
        case .needStat:
            statusLabel.stringValue = UIStrings.text(.searchNeedStat)
        case .pasteLocked:
            statusLabel.stringValue = UIStrings.text(.pasteLocked)
        case .validation:
            statusLabel.stringValue = validationError()
                ?? SearchNumber.invalidReason(minText: statMinField.stringValue, maxText: statMaxField.stringValue)
                ?? UIStrings.text(.invalidNumber)
        case .found(let total, let shown):
            statusLabel.stringValue = UIStrings.format(.searchFound, total, shown)
        case .noListings:
            statusLabel.stringValue = UIStrings.text(.noListingsShort)
        case .failed(let failure):
            let separator = DisplayLanguage.current == .english ? ". " : "。"
            statusLabel.stringValue = "\(failure.title)\(separator)\(failure.detail)"
        case .quote(let amount):
            statusLabel.stringValue = "\(PriceFormat.amount(amount)) \(UIStrings.text(.exalted))"
        }
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
