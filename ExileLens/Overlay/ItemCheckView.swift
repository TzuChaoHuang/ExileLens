import AppKit

final class ItemCheckView: NSView {
    private let stack = NSStackView()
    private var hotkeyHint = UIStrings.text(.copyHintDefault)
    private var permissionNote: String?
    private var presentation: Presentation = .empty
    private var pricePhase: PriceCheckPhase = .idle
    private var filters: [PriceFilterRow] = []
    private var quickMode = false
    private var matchMode: PriceMatchMode = .quick
    private var selectedListing: Int?
    private var selectedListingID: String?
    private var history: [PriceHistoryEntry] = []
    private var fixtureNote: String?
    private var resultsStale = false
    private var highTierOnly = false
    private var resistanceFoldOpen = false
    private var listingIconCache: [String: NSImage] = [:]
    private var listingIconWaiters: [String: [NSImageView]] = [:]
    private var listingIconLoading: Set<String> = []

    var onToggleFilters: (([String]) -> Void)?
    var onResearch: (() -> Void)?
    var onToggleQuickMode: (() -> Void)?
    var onMatchMode: ((PriceMatchMode) -> Void)?
    var onToggleHighTier: (() -> Void)?
    var onOpenTrade: (() -> Void)?
    var onLogin: (() -> Void)?
    var onOpenHistory: ((PriceHistoryEntry) -> Void)?
    var onSelectListing: ((Int?) -> Void)?
    var onPreferredWidth: ((CGFloat) -> Void)?
    var onLoadMore: (() -> Void)?
    var onCopyWhisper: ((String) -> Void)?

    private enum Presentation {
        case empty
        case status(String)
        case error(code: String, clipboardPresent: Bool)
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
        stack.distribution = .gravityAreas
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 12, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        stack.setHuggingPriority(.required, for: .vertical)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualTo: stack.heightAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 430),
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
        let note = trusted ? nil : UIStrings.text(.permissionNote)
        guard permissionNote != note else { return }
        permissionNote = note
        render()
    }

    func refreshLanguage() {
        if permissionNote != nil {
            permissionNote = UIStrings.text(.permissionNote)
        }
        history = PriceHistoryStore.shared.entries()
        render()
    }

    func showEmpty() {
        presentation = .empty
        pricePhase = .idle
        filters = []
        selectedListing = nil
        selectedListingID = nil
        fixtureNote = nil
        history = PriceHistoryStore.shared.entries()
        render()
    }

    func showStatus(_ message: String) {
        presentation = .status(message)
        selectedListing = nil
        selectedListingID = nil
        render()
    }

    func showError(code: String, clipboardPresent: Bool) {
        presentation = .error(code: code, clipboardPresent: clipboardPresent)
        selectedListing = nil
        selectedListingID = nil
        render()
    }

    func show(item: ParsedItemResult) {
        presentation = .item(item)
        pricePhase = .idle
        filters = []
        selectedListing = nil
        selectedListingID = nil
        fixtureNote = nil
        resultsStale = false
        resistanceFoldOpen = false
        render()
    }

    func showPrice(
        _ phase: PriceCheckPhase,
        filters: [PriceFilterRow],
        quickMode: Bool,
        matchMode: PriceMatchMode,
        fixtureNote: String? = nil,
        resultsStale: Bool = false,
        highTierOnly: Bool = false
    ) {
        pricePhase = phase
        self.filters = filters
        self.quickMode = quickMode
        self.matchMode = matchMode
        self.fixtureNote = fixtureNote
        self.resultsStale = resultsStale
        self.highTierOnly = highTierOnly
        if case .listings(let result) = phase {
            if let selectedListingID, let index = result.listings.firstIndex(where: { $0.id == selectedListingID }) {
                selectedListing = index
            } else if selectedListingID != nil || selectedListing != nil {
                selectedListing = nil
                selectedListingID = nil
            }
        } else if case .loading = phase {
            // Keep the compared listing while a refresh is in flight.
        } else if selectedListingID != nil {
            selectedListing = nil
            selectedListingID = nil
        }
        render()
    }

    func selectListing(_ index: Int?) {
        selectedListing = index
        if let index, case .listings(let result) = pricePhase, result.listings.indices.contains(index) {
            selectedListingID = result.listings[index].id
        } else {
            selectedListingID = nil
        }
        render()
    }

    var hasSelectedListing: Bool { selectedListingValue() != nil }

    private func render() {
        switch presentation {
        case .empty:
            rebuild {
                addBody(ItemCheckStyle.label(UIStrings.text(.emptyTitle), font: .systemFont(ofSize: 13), color: ItemCheckStyle.muted, wrap: true))
                addBody(ItemCheckStyle.label(UIStrings.text(.emptyHint), font: .systemFont(ofSize: 12), color: ItemCheckStyle.faint, wrap: true))
                if !history.isEmpty {
                    addBody(sectionLabel(UIStrings.text(.recent)))
                    for entry in history.prefix(6) {
                        addBody(historyButton(entry))
                    }
                }
            }
            onPreferredWidth?(420)
        case .status(let message):
            rebuild {
                addBody(ItemCheckStyle.label(message, font: .systemFont(ofSize: 13), color: ItemCheckStyle.muted, wrap: true))
            }
            onPreferredWidth?(420)
        case .error(let code, let clipboardPresent):
            rebuild {
                addBody(ItemCheckStyle.label(UIStrings.text(.parseFailed), font: .systemFont(ofSize: 14, weight: .medium), color: ItemCheckStyle.negative, wrap: true))
                addBody(ItemCheckStyle.label(UIStrings.parseMessage(code), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
                if clipboardPresent {
                    addBody(ItemCheckStyle.label(UIStrings.text(.clipboardNoParse), font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
                }
            }
            onPreferredWidth?(420)
        case .item(let item):
            rebuild {
                let columns = NSStackView()
                columns.orientation = .horizontal
                columns.alignment = .top
                columns.spacing = 10
                columns.translatesAutoresizingMaskIntoConstraints = false
                let left = itemCard(item, listing: selectedListingValue())
                columns.addArrangedSubview(left)
                left.translatesAutoresizingMaskIntoConstraints = false
                left.widthAnchor.constraint(greaterThanOrEqualToConstant: selectedListingValue() == nil ? 430 : 860).isActive = true
                stack.addArrangedSubview(columns)
                pinWidth(columns)
            }
            onPreferredWidth?(selectedListingValue() == nil ? 470 : 900)
        }
    }

    private func selectedListingValue() -> TradeListing? {
        guard case .listings(let result) = pricePhase, let selectedListingID else { return nil }
        return result.listings.first(where: { $0.id == selectedListingID })
    }

    private func rebuild(body: () -> Void) {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 8
        let title = ItemCheckStyle.label(UIStrings.text(.appName), font: ItemCheckStyle.serif(18), color: ItemCheckStyle.text)
        header.addArrangedSubview(title)
        header.addArrangedSubview(NSView())
        if case .item = presentation {
            if case .failed(let failure) = pricePhase, failure.needsLogin {
                header.addArrangedSubview(iconButton("person.crop.circle", label: UIStrings.text(.login), action: #selector(loginTrade)))
            }
            let stay = iconButton(quickMode ? "pin" : "pin.slash", label: UIStrings.text(quickMode ? .stay : .quickHide), action: #selector(toggleQuick))
            header.addArrangedSubview(stay)
        }
        stack.addArrangedSubview(header)
        pinWidth(header)

        body()

        if let permissionNote {
            let note = ItemCheckStyle.label(permissionNote, font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft, wrap: true)
            stack.addArrangedSubview(note)
            pinWidth(note)
        }

        let footer = ItemCheckStyle.label(hotkeyHint, font: .systemFont(ofSize: 10), color: ItemCheckStyle.faint, wrap: true)
        stack.addArrangedSubview(footer)
        pinWidth(footer)
    }

    private func addBody(_ view: NSView) {
        stack.addArrangedSubview(view)
        pinWidth(view)
    }

    private func pinWidth(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
    }

    private func itemCard(_ item: ParsedItemResult, listing: TradeListing?) -> NSView {
        let card = cardShell()
        let content = cardContent(card)

        if let fixtureNote {
            addFull(ItemCheckStyle.label(fixtureNote, font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft, wrap: true), to: content)
        }
        if let listing {
            addFull(compareHeader(item: item, listing: listing), to: content)
            if let price = listing.price {
                let priceRow = comparePriceRow(price)
                addFull(priceRow, to: content)
            }
            for row in ItemCompare.rows(item: item, listing: listing, filters: filters) {
                addFull(compareRow(row), to: content)
            }
        } else {
            let name = ItemCheckStyle.label(ItemTranslator.displayedItemName(item), font: ItemCheckStyle.serif(18), color: ItemCheckStyle.gold, wrap: true)
            let badge = rarityBadge(item.rarity)
            let header = NSStackView(views: [name, NSView(), badge])
            header.orientation = .horizontal
            header.alignment = .top
            header.spacing = 8
            addFull(header, to: content)
            name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let displayedName = ItemTranslator.displayedItemName(item)
            let base = ItemTranslator.displayedBase(item)
            if base != displayedName {
                addFull(ItemCheckStyle.label(base, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true), to: content)
            }

            addFact(UIStrings.text(.rarity), ItemCheckStyle.rarityTitle(item.rarity), to: content)
            if let statuses = itemStatusRow(item) {
                addFull(statuses, to: content)
            }
            if let itemLevel = item.itemLevel { addFact(UIStrings.text(.itemLevel), String(itemLevel), to: content) }
            if let requires = item.requires {
                addFact(UIStrings.text(.requiredLevel), String(requires.level), to: content)
                if requires.str > 0 { addFact(UIStrings.text(.strength), String(requires.str), to: content) }
                if requires.dex > 0 { addFact(UIStrings.text(.dexterity), String(requires.dex), to: content) }
                if requires.int > 0 { addFact(UIStrings.text(.intelligence), String(requires.int), to: content) }
            }
            for property in ItemClipboardFacts.rows(from: item.rawText) {
                let identity = PropertyIdentity.id(for: property.label)
                if identity == "itemLevel" || identity == "quality" || property.label.hasPrefix("Quality") || property.label.hasPrefix("品質") { continue }
                let gemLevel = (item.category == "Gem" || item.category == "Support Gem" || item.category == "Meta Gem" || item.category == "UncutSkillGem") && (property.label == "Level" || property.label == "等級")
                let label = gemLevel ? PropertyIdentity.label("gemLevel") : ItemTranslator.propertyLabel(property.label)
                addFact(label, ItemClipboardFacts.displayedValue(property.value), to: content)
            }
            if let quality = item.quality { addFact(UIStrings.text(.quality), "\(quality)%", to: content) }
            if let stackSize = item.stackSize { addFact(UIStrings.text(.stack), "\(stackSize.value) / \(stackSize.max)", to: content) }
            for row in filters where row.modifierIndex == nil && (row.id.hasPrefix("equipment.") || row.id.hasPrefix("type.")) {
                addFull(conditionRow(row), to: content)
            }

            let foldedKeys = resistanceStatKeys()
            if item.modifiers.isEmpty {
                addFull(ItemCheckStyle.label(UIStrings.text(.noModifiers), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted), to: content)
            } else {
                for (modifierIndex, modifier) in item.modifiers.enumerated() {
                    if modifier.stats.isEmpty {
                        addFull(modifierFallback(modifier), to: content)
                    }
                    for (statIndex, stat) in modifier.stats.enumerated() {
                        if foldedKeys.contains("\(modifierIndex).\(statIndex)") { continue }
                        addFull(attributeRow(modifier: modifier, stat: stat, modifierIndex: modifierIndex, statIndex: statIndex), to: content)
                    }
                }
            }

            if !item.unknownModifiers.isEmpty {
                for unknown in item.unknownModifiers {
                    addFull(ItemCheckStyle.label(ItemTranslator.displayedUnknown(unknown.text), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true), to: content)
                }
            }

            for view in resistanceGroupViews(item: item) {
                addFull(view, to: content)
            }
        }

        for view in priceViews() {
            addFull(view, to: content)
        }
        return card
    }

    private func compareHeader(item: ParsedItemResult, listing: TradeListing) -> NSView {
        let leftName = ItemCheckStyle.label(ItemTranslator.displayedItemName(item), font: ItemCheckStyle.serif(16), color: ItemCheckStyle.gold, wrap: true)
        let rightTitle = ItemTranslator.listingTitle(
            name: listing.itemName.isEmpty ? listing.name : listing.itemName,
            baseType: listing.itemName.isEmpty ? (listing.baseType ?? listing.name) : listing.baseType
        )
        let rightName = ItemCheckStyle.label(rightTitle, font: ItemCheckStyle.serif(16), color: ItemCheckStyle.gold, wrap: true)
        let close = iconButton("xmark", label: UIStrings.text(.closeListing), action: #selector(closeListing))
        let leftBits: [NSView]
        if let statuses = itemStatusRow(item) {
            let leftColumn = NSStackView(views: [leftName, statuses])
            leftColumn.orientation = .vertical
            leftColumn.alignment = .leading
            leftColumn.spacing = 2
            leftBits = [leftColumn, NSView(), rarityBadge(item.rarity)]
        } else {
            leftBits = [leftName, NSView(), rarityBadge(item.rarity)]
        }
        let left = NSStackView(views: leftBits)
        let right = NSStackView(views: [rightName, NSView(), close])
        left.orientation = .horizontal
        right.orientation = .horizontal
        left.alignment = .centerY
        right.alignment = .centerY
        leftName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        rightName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return pairedRow(left: left, arrow: nil, right: right)
    }

    private func comparePriceRow(_ price: TradeListingPrice) -> NSView {
        let blank = NSView()
        let label = ItemCheckStyle.label(
            "\(PriceFormat.amount(price.amount)) \(PriceFormat.currencyName(price.currency))",
            font: .systemFont(ofSize: 12),
            color: ItemCheckStyle.gold
        )
        label.alignment = .right
        let right = NSStackView(views: [ItemCheckStyle.label(UIStrings.text(.price), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted), NSView(), label])
        right.orientation = .horizontal
        return pairedRow(left: blank, arrow: nil, right: right)
    }

    private func compareRow(_ row: CompareRow) -> NSView {
        let left = row.left.map { sideView($0, showsBound: true) } ?? blankSide()
        let right = row.right.map { sideView($0, showsBound: false) } ?? blankSide()
        return pairedRow(left: left, arrow: row.direction, right: right)
    }

    private func pairedRow(left: NSView, arrow: CompareDirection?, right: NSView) -> NSView {
        let arrowView: NSView
        if let arrow {
            let up = arrow == .leftBetter
            let button = NSImageView()
            button.image = NSImage(systemSymbolName: up ? "arrow.up" : "arrow.down", accessibilityDescription: UIStrings.text(up ? .leftBetter : .rightBetter))
            button.contentTintColor = up ? ItemCheckStyle.positive : ItemCheckStyle.goldSoft
            button.toolTip = UIStrings.text(up ? .leftBetter : .rightBetter)
            button.setAccessibilityLabel(UIStrings.text(up ? .leftBetter : .rightBetter))
            arrowView = button
        } else {
            arrowView = NSView()
        }
        arrowView.translatesAutoresizingMaskIntoConstraints = false
        arrowView.widthAnchor.constraint(equalToConstant: 22).isActive = true
        left.translatesAutoresizingMaskIntoConstraints = false
        right.translatesAutoresizingMaskIntoConstraints = false
        left.widthAnchor.constraint(equalToConstant: 400).isActive = true
        right.widthAnchor.constraint(equalToConstant: 360).isActive = true
        let row = NSStackView(views: [left, arrowView, right])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 22).isActive = true
        return row
    }

    private func sideView(_ side: CompareSide, showsBound: Bool) -> NSView {
        let tier = ItemCheckStyle.label(side.tier, font: .systemFont(ofSize: 11, weight: .semibold), color: side.enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        tier.alignment = .center
        let tierWidth = side.tier == UIStrings.text(.statPseudo) ? ItemCheckStyle.pseudoMarkWidth : 28
        tier.widthAnchor.constraint(equalToConstant: tierWidth).isActive = true
        let text = ItemCheckStyle.label(side.text, font: .systemFont(ofSize: 12), color: side.enabled ? ItemCheckStyle.text : ItemCheckStyle.faint, wrap: true)
        text.alignment = .center
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let value = ItemCheckStyle.label(side.value, font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: ItemCheckStyle.muted)
        value.alignment = .right
        value.widthAnchor.constraint(equalToConstant: 78).isActive = true
        value.setContentHuggingPriority(.required, for: .horizontal)
        var views: [NSView] = [tier, text, value]
        if showsBound {
            let bound = ItemCheckStyle.label(side.bound, font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: side.enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
            bound.alignment = .right
            bound.widthAnchor.constraint(equalToConstant: 58).isActive = true
            views.append(bound)
        }
        let row = ClickRow(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.distribution = .fill
        row.enabledLook = side.enabled
        if !side.filterIds.isEmpty {
            row.toolTip = side.enabled ? UIStrings.text(.disableFilter) : UIStrings.text(.enableFilter)
            row.setAccessibilityLabel(side.text)
            row.onClick = { [weak self] in
                self?.onToggleFilters?(side.filterIds)
            }
        }
        return row
    }

    private func blankSide() -> NSView {
        let blank = NSView()
        blank.heightAnchor.constraint(greaterThanOrEqualToConstant: 22).isActive = true
        return blank
    }

    private func priceViews() -> [NSView] {
        var views: [NSView] = []
        switch pricePhase {
        case .idle:
            views.append(ItemCheckStyle.label(UIStrings.text(.priceIdle), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            views.append(matchModeRow())
            views.append(resultActionRow())
        case .loading(let message):
            views.append(ItemCheckStyle.label(message, font: .systemFont(ofSize: 12), color: ItemCheckStyle.goldSoft, wrap: true))
            views.append(matchModeRow())
            views.append(resultActionRow())
        case .failed(let failure):
            views.append(ItemCheckStyle.label(failure.title, font: .systemFont(ofSize: 13, weight: .medium), color: ItemCheckStyle.negative, wrap: true))
            views.append(ItemCheckStyle.label(failure.detail, font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            views.append(matchModeRow())
            views.append(resultActionRow())
        case .currency(let quote):
            views.append(ItemCheckStyle.label(
                "\(PriceFormat.amount(quote.unitExalted)) \(UIStrings.text(.exalted))",
                font: ItemCheckStyle.serif(20),
                color: ItemCheckStyle.gold
            ))
            views.append(ItemCheckStyle.label("\(quote.league) · \(quote.source)", font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            if quote.stackCount > 1 {
                let total = quote.unitExalted * Double(quote.stackCount)
                views.append(ItemCheckStyle.label(
                    UIStrings.format(.stackApprox, quote.stackCount, PriceFormat.amount(total), UIStrings.text(.exalted)),
                    font: .systemFont(ofSize: 12),
                    color: ItemCheckStyle.text,
                    wrap: true
                ))
            }
            if let divine = quote.divineExalted, divine > 0 {
                views.append(ItemCheckStyle.label(
                    UIStrings.format(.divineApprox, PriceFormat.amount(quote.unitExalted / divine), UIStrings.text(.divine)),
                    font: .systemFont(ofSize: 12),
                    color: ItemCheckStyle.text,
                    wrap: true
                ))
            }
            if let note = quote.note {
                views.append(ItemCheckStyle.label(note, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            }
            views.append(matchModeRow())
            views.append(resultActionRow())
        case .listings(let result):
            views.append(matchModeRow())
            views.append(resultActionRow())
            if let suggestion = result.suggestion {
                views.append(ItemCheckStyle.label(
                    "\(PriceFormat.amount(suggestion.amount)) \(PriceFormat.currencyName(suggestion.currency))",
                    font: ItemCheckStyle.serif(20),
                    color: ItemCheckStyle.gold,
                    wrap: true
                ))
                views.append(ItemCheckStyle.label(suggestion.basis, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            } else if result.total == 0 {
                views.append(ItemCheckStyle.label(UIStrings.text(.noListings), font: .systemFont(ofSize: 13, weight: .medium), color: ItemCheckStyle.negative, wrap: true))
            } else {
                views.append(ItemCheckStyle.label(UIStrings.format(.unpricedListings, result.total), font: .systemFont(ofSize: 12), color: ItemCheckStyle.muted, wrap: true))
            }
            views.append(ItemCheckStyle.label(result.league, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint))
            if let note = result.note {
                views.append(ItemCheckStyle.label(note, font: .systemFont(ofSize: 11), color: ItemCheckStyle.faint, wrap: true))
            }
            if let loadMoreError = result.loadMoreError {
                views.append(ItemCheckStyle.label(loadMoreError, font: .systemFont(ofSize: 11), color: ItemCheckStyle.negative, wrap: true))
            }
            if !result.listings.isEmpty || result.remainingCount > 0 {
                let item: ParsedItemResult? = {
                    if case .item(let current) = presentation { return current }
                    return nil
                }()
                let groups = ListingMarket.grouped(item: item, listings: result.listings, filters: filters)
                if groups.highly.isEmpty && groups.similar.isEmpty {
                    for listing in groups.plain {
                        views.append(listingRow(listing, index: result.listings.firstIndex(where: { $0.id == listing.id }) ?? 0))
                    }
                } else {
                    if !groups.highly.isEmpty {
                        views.append(listingGroupHeader(UIStrings.text(.groupHighlySimilar), count: groups.highly.count))
                        for listing in groups.highly {
                            views.append(listingRow(listing, index: result.listings.firstIndex(where: { $0.id == listing.id }) ?? 0))
                        }
                    }
                    if !groups.similar.isEmpty {
                        views.append(listingGroupHeader(UIStrings.text(.groupSimilar), count: groups.similar.count))
                        for listing in groups.similar {
                            views.append(listingRow(listing, index: result.listings.firstIndex(where: { $0.id == listing.id }) ?? 0))
                        }
                    }
                }
                if result.remainingCount > 0 {
                    let more = textButton(UIStrings.format(.loadMoreResults, result.remainingCount), action: #selector(loadMore))
                    styleTextButton(more)
                    views.append(more)
                }
            }
        }
        return views
    }

    private func matchModeRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 6
        for mode in [PriceMatchMode.quick, .exact, .loose] {
            let button = NSButton(title: mode.title, target: self, action: #selector(chooseMatchMode(_:)))
            button.isBordered = false
            button.font = .systemFont(ofSize: 11, weight: mode == matchMode ? .semibold : .regular)
            button.contentTintColor = mode == matchMode ? ItemCheckStyle.gold : ItemCheckStyle.muted
            button.toolTip = mode.tooltip
            button.setAccessibilityLabel(mode.tooltip)
            button.identifier = NSUserInterfaceItemIdentifier(mode.rawValue)
            row.addArrangedSubview(button)
        }
        let highTier = NSButton(title: UIStrings.text(.highTier), target: self, action: #selector(toggleHighTier))
        highTier.isBordered = false
        highTier.font = .systemFont(ofSize: 11, weight: highTierOnly ? .semibold : .regular)
        highTier.contentTintColor = highTierOnly ? ItemCheckStyle.gold : ItemCheckStyle.muted
        highTier.toolTip = UIStrings.text(.highTierTip)
        highTier.setAccessibilityLabel(UIStrings.text(.highTierTip))
        row.addArrangedSubview(highTier)
        return row
    }

    private func resultActionRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        let stale = ItemCheckStyle.label(resultsStale ? UIStrings.text(.staleResult) : "", font: .systemFont(ofSize: 11), color: ItemCheckStyle.goldSoft)
        row.addArrangedSubview(stale)
        row.addArrangedSubview(NSView())
        let search = textButton(UIStrings.text(.search), action: #selector(research))
        if case .loading = pricePhase {
            search.isEnabled = false
        }
        let trade = textButton(UIStrings.text(.goTrade), action: #selector(openTrade))
        trade.isEnabled = canOpenTrade()
        styleTextButton(search)
        styleTextButton(trade)
        row.addArrangedSubview(search)
        row.addArrangedSubview(trade)
        return row
    }

    private func canOpenTrade() -> Bool {
        guard !resultsStale, case .listings(let result) = pricePhase else { return false }
        return result.tradeURL != nil
    }

    private func textButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.isBordered = true
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.toolTip = title
        button.setAccessibilityLabel(title)
        return button
    }

    private func styleTextButton(_ button: NSButton) {
        let title = button.title
        button.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: button.isEnabled ? ItemCheckStyle.text : ItemCheckStyle.faint,
            ]
        )
    }

    private func resistanceStatKeys() -> Set<String> {
        Set(filters.compactMap { row -> String? in
            guard TradeQueryBuilder.isResistance(row), let modifierIndex = row.modifierIndex, let statIndex = row.statIndex else { return nil }
            if case .item(let item) = presentation,
               item.modifiers.indices.contains(modifierIndex) {
                let type = item.modifiers[modifierIndex].type
                if type == "rune" || type == "added-rune" { return nil }
            }
            return "\(modifierIndex).\(statIndex)"
        })
    }

    private func resistanceGroupViews(item: ParsedItemResult) -> [NSView] {
        guard let total = filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" }) else { return [] }
        let folded = filters.filter { row in
            guard TradeQueryBuilder.isResistance(row), let modifierIndex = row.modifierIndex else { return false }
            guard item.modifiers.indices.contains(modifierIndex) else { return false }
            let type = item.modifiers[modifierIndex].type
            return type != "rune" && type != "added-rune"
        }
        var views: [NSView] = [pseudoResistanceRow(item: item, filter: total, foldedCount: folded.count)]
        if let chaos = filters.first(where: { $0.rowId == "pseudo.pseudo_total_chaos_resistance" }) {
            views.append(pseudoChaosRow(chaos))
        }
        if resistanceFoldOpen {
            for row in folded {
                guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                      item.modifiers.indices.contains(modifierIndex),
                      item.modifiers[modifierIndex].stats.indices.contains(statIndex) else { continue }
                let modifier = item.modifiers[modifierIndex]
                let stat = modifier.stats[statIndex]
                views.append(indented(attributeRow(modifier: modifier, stat: stat, modifierIndex: modifierIndex, statIndex: statIndex)))
            }
        }
        return views
    }

    private func pseudoResistanceRow(item: ParsedItemResult, filter: PriceFilterRow, foldedCount: Int) -> NSView {
        let total = ResistanceMath.searchTotal(item: item, filters: filters) ?? 0
        let title = UIStrings.format(.pseudoTotalResistanceTitle, ItemCheckStyle.format(total))
        let mark = ItemCheckStyle.label(UIStrings.text(.statPseudo), font: .systemFont(ofSize: 11, weight: .semibold), color: filter.enabled ? ItemCheckStyle.pseudo : ItemCheckStyle.faint)
        mark.alignment = .center
        mark.widthAnchor.constraint(equalToConstant: ItemCheckStyle.pseudoMarkWidth).isActive = true
        let text = ItemCheckStyle.label(title, font: .systemFont(ofSize: 12), color: filter.enabled ? ItemCheckStyle.text : ItemCheckStyle.faint, wrap: true)
        text.alignment = .center
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let value = ItemCheckStyle.label("\(ItemCheckStyle.format(total))%", font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: ItemCheckStyle.muted)
        value.alignment = .right
        value.widthAnchor.constraint(equalToConstant: 86).isActive = true
        let bound = ItemCheckStyle.label(boundText(filter), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: filter.enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        bound.alignment = .right
        bound.widthAnchor.constraint(equalToConstant: 62).isActive = true
        let row = ClickRow(views: [mark, text, value, bound])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.distribution = .fill
        row.enabledLook = filter.enabled
        row.pseudoLook = true
        row.toolTip = filter.enabled ? UIStrings.text(.disableFilter) : UIStrings.text(.enableFilter)
        row.setAccessibilityLabel(title)
        row.onClick = { [weak self] in
            self?.onToggleFilters?([filter.rowId])
        }
        guard foldedCount > 0 else { return row }
        let wrap = NSStackView(views: [row, foldButton(count: foldedCount)])
        wrap.orientation = .horizontal
        wrap.alignment = .centerY
        wrap.spacing = 6
        row.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return wrap
    }

    private func pseudoChaosRow(_ filter: PriceFilterRow) -> NSView {
        let title = UIStrings.text(.pseudoChaosResistanceTitle)
        let mark = ItemCheckStyle.label(UIStrings.text(.statPseudo), font: .systemFont(ofSize: 11, weight: .semibold), color: filter.enabled ? ItemCheckStyle.pseudo : ItemCheckStyle.faint)
        mark.alignment = .center
        mark.widthAnchor.constraint(equalToConstant: ItemCheckStyle.pseudoMarkWidth).isActive = true
        let text = ItemCheckStyle.label(title, font: .systemFont(ofSize: 12), color: filter.enabled ? ItemCheckStyle.text : ItemCheckStyle.faint, wrap: true)
        text.alignment = .center
        let bound = ItemCheckStyle.label(boundText(filter), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: filter.enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        bound.alignment = .right
        let row = ClickRow(views: [mark, text, NSView(), bound])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.enabledLook = filter.enabled
        row.pseudoLook = true
        row.toolTip = filter.enabled ? UIStrings.text(.disableFilter) : UIStrings.text(.enableFilter)
        row.setAccessibilityLabel(title)
        row.onClick = { [weak self] in
            self?.onToggleFilters?([filter.rowId])
        }
        return row
    }

    private func foldButton(count: Int) -> NSButton {
        let title = count == 1
            ? UIStrings.format(.foldedResistanceLine, count)
            : UIStrings.format(.foldedResistanceLines, count)
        let button = NSButton(title: resistanceFoldOpen ? "\(title) ▴" : "\(title) ▾", target: self, action: #selector(toggleResistanceFold))
        button.isBordered = false
        button.font = .systemFont(ofSize: 11)
        button.contentTintColor = ItemCheckStyle.pseudo
        button.toolTip = UIStrings.text(resistanceFoldOpen ? .foldResistancesHide : .foldResistancesShow)
        button.setAccessibilityLabel(button.toolTip ?? title)
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    private func indented(_ view: NSView) -> NSView {
        let wrap = NSStackView(views: [view])
        wrap.orientation = .vertical
        wrap.alignment = .leading
        wrap.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: wrap.widthAnchor, constant: -16).isActive = true
        return wrap
    }

    @objc private func toggleResistanceFold() {
        resistanceFoldOpen.toggle()
        render()
    }

    private func conditionRow(_ filter: PriceFilterRow) -> NSView {
        let text = ItemCheckStyle.label(filter.title, font: .systemFont(ofSize: 12), color: filter.enabled ? ItemCheckStyle.text : ItemCheckStyle.faint, wrap: true)
        let bound = ItemCheckStyle.label(boundText(filter), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: filter.enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        bound.alignment = .right
        let row = ClickRow(views: [text, NSView(), bound])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.enabledLook = filter.enabled
        row.toolTip = filter.enabled ? UIStrings.text(.disableFilter) : UIStrings.text(.enableFilter)
        row.setAccessibilityLabel(filter.title)
        row.onClick = { [weak self] in
            self?.onToggleFilters?([filter.rowId])
        }
        return row
    }

    private func listingGroupHeader(_ title: String, count: Int) -> NSView {
        let label = ItemCheckStyle.label("\(title)  \(count)", font: .systemFont(ofSize: 10, weight: .semibold), color: ItemCheckStyle.faint)
        return label
    }

    private func listingRow(_ listing: TradeListing, index: Int) -> NSView {
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 28).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 28).isActive = true
        if let raw = listing.icon, let url = URL(string: raw) {
            if let cached = listingIconCache[raw] {
                icon.image = cached
            } else {
                listingIconWaiters[raw, default: []].append(icon)
                if listingIconLoading.insert(raw).inserted {
                    URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                        let image = data.flatMap(NSImage.init(data:))
                        DispatchQueue.main.async {
                            guard let self else { return }
                            self.listingIconLoading.remove(raw)
                            let waiters = self.listingIconWaiters.removeValue(forKey: raw) ?? []
                            guard let image else { return }
                            self.listingIconCache[raw] = image
                            for waiter in waiters {
                                waiter.image = image
                            }
                        }
                    }.resume()
                }
            }
        }

        let priceText: String
        if let listingPrice = listing.price {
            priceText = "\(PriceFormat.amount(listingPrice.amount)) \(PriceFormat.currencyName(listingPrice.currency))"
        } else {
            priceText = "—"
        }
        let price = ItemCheckStyle.label(priceText, font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        price.widthAnchor.constraint(equalToConstant: 88).isActive = true

        let rowName = listing.itemName.isEmpty ? listing.name : listing.itemName
        let title = rowName
        let name = ItemCheckStyle.label(ItemTranslator.listingTitle(name: listing.itemName, baseType: listing.itemName.isEmpty ? (listing.baseType ?? listing.name) : listing.baseType), font: .systemFont(ofSize: 12), color: ItemCheckStyle.text)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var nameBits: [NSView] = [name]
        if let itemLevel = listing.itemLevel {
            nameBits.append(ItemCheckStyle.label("i\(itemLevel)", font: .systemFont(ofSize: 10, weight: .semibold), color: ItemCheckStyle.goldSoft))
        }
        for flag in listing.flags {
            nameBits.append(ItemCheckStyle.label(flagTitle(flag), font: .systemFont(ofSize: 9, weight: .semibold), color: ItemCheckStyle.muted))
        }
        let nameLine = NSStackView(views: nameBits)
        nameLine.orientation = .horizontal
        nameLine.spacing = 6
        nameLine.alignment = .centerY

        var facts: [String] = []
        if let quality = listing.quality {
            var qualityText = "q\(quality)"
            if let kind = listing.qualityKind, !kind.isEmpty {
                qualityText += " \(kind)"
            }
            facts.append(qualityText)
        }
        let factLine = ItemCheckStyle.label(facts.joined(separator: " · "), font: .systemFont(ofSize: 10), color: ItemCheckStyle.faint)
        let center = NSStackView(views: [nameLine, factLine])
        center.orientation = .vertical
        center.alignment = .leading
        center.spacing = 1

        let age = ItemCheckStyle.label(ListingMarket.listedAge(listing.listed) ?? "", font: .systemFont(ofSize: 10), color: ItemCheckStyle.faint)
        age.widthAnchor.constraint(equalToConstant: 52).isActive = true

        let row = ClickRow(views: [icon, price, center, age])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.toolTip = title
        row.setAccessibilityLabel(title)
        row.selected = selectedListingID == listing.id
        row.onClick = { [weak self] in
            self?.onSelectListing?(index)
        }
        guard let whisper = listing.whisper, !whisper.isEmpty else { return row }
        let button = NSButton(title: UIStrings.text(.whisperListing), target: self, action: #selector(copyWhisper(_:)))
        button.isBordered = false
        button.font = .systemFont(ofSize: 10)
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.identifier = NSUserInterfaceItemIdentifier(whisper)
        button.toolTip = UIStrings.text(.whisperListing)
        let wrap = NSStackView(views: [row, button])
        wrap.orientation = .horizontal
        wrap.alignment = .centerY
        wrap.spacing = 6
        row.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return wrap
    }

    private func itemStatusRow(_ item: ParsedItemResult) -> NSView? {
        let flags = item.statusFlags
        guard !flags.isEmpty else { return nil }
        let labels = flags.map { flag in
            ItemCheckStyle.label(flagTitle(flag), font: .systemFont(ofSize: 10, weight: .semibold), color: ItemCheckStyle.goldSoft)
        }
        let row = NSStackView(views: labels)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func flagTitle(_ flag: String) -> String {
        switch flag {
        case "corrupted": return UIStrings.text(.flagCorrupted)
        case "twice-corrupted": return UIStrings.text(.flagTwiceCorrupted)
        case "desecrated": return UIStrings.text(.flagDesecrated)
        case "fractured": return UIStrings.text(.flagFractured)
        case "mirrored": return UIStrings.text(.flagMirrored)
        case "sanctified": return UIStrings.text(.flagSanctified)
        case "split": return UIStrings.text(.flagSplit)
        case "unmodifiable": return UIStrings.text(.flagUnmodifiable)
        case "unidentified": return UIStrings.text(.flagUnidentified)
        case "foil": return UIStrings.text(.flagFoil)
        default: return flag
        }
    }

    private func attributeRow(
        modifier: ParsedModifierLine,
        stat: ParsedStatLine,
        modifierIndex: Int,
        statIndex: Int
    ) -> NSView {
        let filter = filter(forModifier: modifierIndex, statIndex: statIndex)
        let enabled = filter?.enabled ?? false
        let tier = ItemCheckStyle.label(ItemCheckStyle.tierLabel(modifier), font: .systemFont(ofSize: 11, weight: .semibold), color: enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        tier.alignment = .center
        tier.widthAnchor.constraint(equalToConstant: 28).isActive = true

        let clipboardLanguage: String? = {
            if case .item(let item) = presentation { return item.language }
            return nil
        }()
        let statLabel = ItemTranslator.displayedStat(stat, clipboardLanguage: clipboardLanguage)
        let text = ItemCheckStyle.label(statLabel, font: .systemFont(ofSize: 12), color: enabled ? ItemCheckStyle.text : ItemCheckStyle.faint, wrap: true)
        text.alignment = .center
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let rangeText: String
        if let roll = stat.roll, let range = ItemCheckStyle.rangeText(roll, matcher: stat.matcher) {
            rangeText = range
        } else if let roll = stat.roll {
            rangeText = ItemCheckStyle.format(ItemCheckStyle.displayValue(roll.value, matcher: stat.matcher))
        } else {
            rangeText = ""
        }
        let range = ItemCheckStyle.label(rangeText, font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: ItemCheckStyle.muted)
        range.alignment = .right
        range.lineBreakMode = .byClipping
        range.widthAnchor.constraint(equalToConstant: 86).isActive = true

        let bound = ItemCheckStyle.label(boundText(filter), font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular), color: enabled ? ItemCheckStyle.goldSoft : ItemCheckStyle.faint)
        bound.alignment = .right
        bound.widthAnchor.constraint(equalToConstant: 62).isActive = true

        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        range.setContentHuggingPriority(.required, for: .horizontal)
        bound.setContentHuggingPriority(.required, for: .horizontal)
        let row = ClickRow(views: [tier, text, range, bound])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.distribution = .fill
        row.enabledLook = enabled
        let ids = toggleIds(forModifier: modifierIndex, statIndex: statIndex)
        row.toolTip = ids.isEmpty ? statLabel : UIStrings.text(enabled ? .disableFilter : .enableFilter)
        row.setAccessibilityLabel("\(ItemCheckStyle.tierLabel(modifier)) \(statLabel)")
        if !ids.isEmpty {
            row.onClick = { [weak self] in
                self?.onToggleFilters?(ids)
            }
        }
        return row
    }

    private func filter(forModifier modifierIndex: Int, statIndex: Int) -> PriceFilterRow? {
        filters.first(where: { $0.modifierIndex == modifierIndex && $0.statIndex == statIndex })
    }

    private func toggleIds(forModifier modifierIndex: Int, statIndex: Int) -> [String] {
        if let direct = filters.first(where: { $0.modifierIndex == modifierIndex && $0.statIndex == statIndex }) {
            return [direct.rowId]
        }
        return []
    }

    private func boundText(_ filter: PriceFilterRow?) -> String {
        guard let filter else { return "" }
        if let max = filter.searchMax {
            if max < 0 {
                return "≥ \(PriceFormat.amount(abs(max)))"
            }
            return "≤ \(PriceFormat.amount(max))"
        }
        if let min = filter.searchMin {
            return "≥ \(PriceFormat.amount(min))"
        }
        return filter.enabled ? UIStrings.text(.present) : ""
    }

    private func modifierFallback(_ modifier: ParsedModifierLine) -> NSView {
        ItemCheckStyle.label(
            "\(ItemCheckStyle.tierLabel(modifier))  \(ItemCheckStyle.modifierKind(modifier))",
            font: .systemFont(ofSize: 12),
            color: ItemCheckStyle.muted,
            wrap: true
        )
    }

    private func historyButton(_ entry: PriceHistoryEntry) -> NSButton {
        let title = historyTitle(entry)
        let button = NSButton(title: "\(title)  \(UIStrings.historySummary(entry.summary))", target: self, action: #selector(openHistory(_:)))
        button.isBordered = false
        button.font = .systemFont(ofSize: 12)
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.alignment = .left
        button.identifier = NSUserInterfaceItemIdentifier(entry.id)
        button.toolTip = title
        button.setAccessibilityLabel(UIStrings.format(.openHistory, title))
        return button
    }

    private func historyTitle(_ entry: PriceHistoryEntry) -> String {
        if case .success(let item) = ItemParser.parseClipboard(entry.clipboard) {
            return ItemTranslator.displayedItemName(item)
        }
        return ItemTranslator.localizedName(entry.title)
    }

    private func iconButton(_ symbol: String, label: String, action: Selector) -> NSButton {
        let button = NSButton(title: "", target: self, action: action)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imagePosition = .imageOnly
        button.contentTintColor = ItemCheckStyle.goldSoft
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        button.heightAnchor.constraint(equalToConstant: 22).isActive = true
        return button
    }

    @objc private func research() { onResearch?() }
    @objc private func loadMore() { onLoadMore?() }
    @objc private func copyWhisper(_ sender: NSButton) {
        guard let whisper = sender.identifier?.rawValue, !whisper.isEmpty else { return }
        onCopyWhisper?(whisper)
    }
    @objc private func toggleHighTier() { onToggleHighTier?() }
    @objc private func toggleQuick() { onToggleQuickMode?() }
    @objc private func openTrade() { onOpenTrade?() }
    @objc private func loginTrade() { onLogin?() }
    @objc private func closeListing() { onSelectListing?(nil) }

    @objc private func chooseMatchMode(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let mode = PriceMatchMode(rawValue: raw) else { return }
        guard mode != matchMode else { return }
        onMatchMode?(mode)
    }

    @objc private func openHistory(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let entry = history.first(where: { $0.id == id }) else { return }
        onOpenHistory?(entry)
    }

    private func cardShell() -> NSView {
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = ItemCheckStyle.cardBackground.cgColor
        card.layer?.cornerRadius = 10
        card.layer?.borderWidth = 1
        card.layer?.borderColor = ItemCheckStyle.border.cgColor
        return card
    }

    private func cardContent(_ card: NSView) -> NSStackView {
        let content = NSStackView()
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 6
        content.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])
        return content
    }

    private func addFull(_ view: NSView, to content: NSStackView) {
        content.addArrangedSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -24).isActive = true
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
        let right = ItemCheckStyle.label(value, font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular), color: ItemCheckStyle.text)
        right.alignment = .right
        let row = NSView()
        left.translatesAutoresizingMaskIntoConstraints = false
        right.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(left)
        row.addSubview(right)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            left.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            right.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            right.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            right.widthAnchor.constraint(equalToConstant: 108),
            left.trailingAnchor.constraint(lessThanOrEqualTo: right.leadingAnchor, constant: -8),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 18),
        ])
        addFull(row, to: stack)
    }
}

final class ClickRow: NSStackView {
    var onClick: (() -> Void)?
    var selected = false {
        didSet { refreshBackground() }
    }
    var enabledLook = true {
        didSet { refreshBackground() }
    }
    var pseudoLook = false {
        didSet { refreshBackground() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        refreshBackground()
    }

    convenience init(views: [NSView]) {
        self.init(frame: .zero)
        views.forEach { addArrangedSubview($0) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func resetCursorRects() {
        if onClick != nil {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    private func refreshBackground() {
        layer?.cornerRadius = 4
        if selected {
            layer?.backgroundColor = ItemCheckStyle.gold.withAlphaComponent(0.16).cgColor
        } else if pseudoLook {
            layer?.backgroundColor = ItemCheckStyle.pseudo.withAlphaComponent(enabledLook ? 0.08 : 0.03).cgColor
        } else if !enabledLook {
            layer?.backgroundColor = NSColor.clear.cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
        if pseudoLook {
            layer?.borderWidth = 0
            addPseudoEdge()
        } else {
            layer?.sublayers?.removeAll(where: { $0.name == "pseudo-edge" })
        }
    }

    private func addPseudoEdge() {
        layer?.sublayers?.removeAll(where: { $0.name == "pseudo-edge" })
        let edge = CALayer()
        edge.name = "pseudo-edge"
        edge.backgroundColor = ItemCheckStyle.pseudo.withAlphaComponent(enabledLook ? 0.85 : 0.35).cgColor
        edge.frame = CGRect(x: 0, y: 0, width: 2, height: max(bounds.height, 22))
        layer?.addSublayer(edge)
    }

    override func layout() {
        super.layout()
        if pseudoLook {
            layer?.sublayers?.first(where: { $0.name == "pseudo-edge" })?.frame = CGRect(x: 0, y: 0, width: 2, height: bounds.height)
        }
    }
}
