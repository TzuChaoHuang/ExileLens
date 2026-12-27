import AppKit

final class OverlayPanelController: NSObject, NSWindowDelegate {
    let panel: NSPanel
    private let itemView = ItemCheckView()
    private let priceService = PriceCheckService()
    private var copyHotkeyName = "⌃⌥C"
    private var toggleHotkeyName = "⌃⌥P"
    private var clickThroughHotkeyName = "⌃⌥T"
    private var currentItem: ParsedItemResult?
    private var currentClipboard = ""
    private var lastParseError: (code: String, clipboardPresent: Bool)?
    private var filterOverrides: [String: Bool] = [:]
    private var priceFilters: [PriceFilterRow] = []
    private var pricePhase: PriceCheckPhase = .idle
    private var priceGeneration = 0
    private var matchMode: PriceMatchMode = .quick
    private var highTierOnly = false
    private var fixtureNote: String?
    private var collapsedWidth: CGFloat = 440
    private var resultsStale = false
    private var comparisonWidened = false
    private var mouseInside = false
    private var quickMonitor: Any?
    private var quickGlobalMonitor: Any?
    private var edgeMonitor: Any?
    private var resizingEdges: ResizeEdges = []
    private var resizeStartFrame = NSRect.zero
    private var resizeStartMouse = NSPoint.zero
    private var movingWindow = false
    private var moveStartFrame = NSRect.zero
    private var moveStartMouse = NSPoint.zero
    private var searchedOverrides: [String: Bool] = [:]
    private var searchedMode: PriceMatchMode = .quick
    private var loadingMore = false
    private var loadMoreGeneration = 0

    var onOpenSettings: (() -> Void)?
    var onRequestPermission: (() -> Void)?
    var onTestCopy: (() -> Void)?
    var onHide: (() -> Void)?
    var onShow: (() -> Void)?
    var onFrameChanged: ((NSRect) -> Void)?
    var onLogin: (() -> Void)?

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 720),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        panel.contentView = makeResizeContainer()
        if var frame = AppSettings.shared.overlayFrame {
            frame.size.width = max(frame.width, 520)
            frame.size.height = max(frame.height, 360)
            panel.setFrame(frame, display: false)
        } else {
            panel.center()
        }
        apply(settings: AppSettings.shared)
        refreshHint()
        wirePriceActions()
        itemView.showEmpty()
    }

    var isVisible: Bool { panel.isVisible }

    func show(reason: String) {
        panel.orderFrontRegardless()
        mouseInside = panel.frame.contains(NSEvent.mouseLocation)
        installQuickModeMonitor()
        installEdgeMonitor()
        AppLog.shared.write("overlay show reason=\(reason) visible=\(panel.isVisible)")
        onShow?()
    }

    func hide(reason: String) {
        persistFrame()
        removeQuickModeMonitor()
        removeEdgeMonitor()
        panel.orderOut(nil)
        AppLog.shared.write("overlay hide reason=\(reason) visible=\(panel.isVisible)")
    }

    func toggle(reason: String) {
        if panel.isVisible {
            hide(reason: reason)
        } else {
            show(reason: reason)
        }
    }

    func apply(settings: AppSettings) {
        panel.alphaValue = CGFloat(settings.overlayOpacity)
        panel.ignoresMouseEvents = settings.clickThrough
    }

    func updatePermission(trusted: Bool) {
        itemView.updatePermission(trusted: trusted)
    }

    func updateHotkeys(toggle: HotkeyChord, copy: HotkeyChord, clickThrough: HotkeyChord) {
        toggleHotkeyName = toggle.displayName
        copyHotkeyName = copy.displayName
        clickThroughHotkeyName = clickThrough.displayName
        refreshHint()
    }

    func showCopyResult(_ result: ItemCopyResult) {
        if result.changed {
            return
        }
        let message = result.notes.isEmpty ? UIStrings.text(.copyNoNewText) : result.notes
        itemView.showStatus(message)
        resizePanel(expanded: false)
    }

    @discardableResult
    func showParseResult(_ text: String) -> Bool {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            currentItem = item
            currentClipboard = text
            lastParseError = nil
            filterOverrides = [:]
            priceFilters = []
            fixtureNote = nil
            resultsStale = false
            priceGeneration += 1
            pricePhase = .idle
            itemView.show(item: item)
            rebuildDisplayedFilters()
            refreshPriceView()
            resizePanel(expanded: false)
            return true
        case .failure(let error):
            currentItem = nil
            priceGeneration += 1
            let code: String
            switch error {
            case .message(let detail): code = detail
            }
            lastParseError = (code, !text.isEmpty)
            itemView.showError(code: code, clipboardPresent: !text.isEmpty)
            resizePanel(expanded: false)
            return false
        }
    }

    func showCopiedItem(_ text: String) {
        guard showParseResult(text) else { return }
        startPriceCheck()
    }

    func showCopyError(_ message: String) {
        itemView.showStatus(message)
        resizePanel(expanded: false)
    }

    func showEmpty() {
        currentItem = nil
        lastParseError = nil
        priceGeneration += 1
        fixtureNote = nil
        resultsStale = false
        itemView.showEmpty()
        resizePanel(expanded: false)
    }

    func showFixtureListings(_ text: String, select index: Int?) {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            currentItem = item
            currentClipboard = text
            lastParseError = nil
            filterOverrides = [:]
            priceGeneration += 1
            fixtureNote = UIStrings.text(.fixtureNote)
            let filters = TradeQueryBuilder.filterRows(for: item, matchMode: matchMode, highTierOnly: highTierOnly)
            priceFilters = filters
            let waystone = item.mapTier != nil || item.infoRef.localizedCaseInsensitiveContains("Waystone")
            pricePhase = .listings(waystone ? PriceFixture.waystoneListings() : PriceFixture.maceListings())
            resultsStale = false
            itemView.show(item: item)
            refreshPriceView()
            if let index {
                itemView.selectListing(index)
                resizePanel(expanded: true)
            } else {
                resizePanel(expanded: false)
            }
        case .failure(let error):
            currentItem = nil
            let code: String
            switch error {
            case .message(let detail): code = detail
            }
            lastParseError = (code, false)
            itemView.showError(code: code, clipboardPresent: false)
        }
    }

    func priceCheckFinished() -> Bool {
        switch pricePhase {
        case .loading, .idle:
            return currentItem == nil
        default:
            return true
        }
    }

    var priceCheckGeneration: Int { priceGeneration }
    var currentPricePhase: PriceCheckPhase { pricePhase }
    var priceResultsStale: Bool { resultsStale }
    var currentMatchMode: PriceMatchMode { matchMode }
    var displayedFilterCount: Int { priceFilters.count }

    func toggleFirstEnabledFilter() -> String? {
        guard let row = priceFilters.first(where: \.enabled) ?? priceFilters.first else { return nil }
        toggleFilters([row.rowId])
        return row.rowId
    }

    func pricePhaseSummary() -> String {
        priceSummary(pricePhase)
    }

    private func toggleFilters(_ ids: [String]) {
        let turningOff = ids.contains { id in
            priceFilters.first(where: { $0.rowId == id })?.enabled ?? true
        }
        for id in ids {
            filterOverrides[id] = !turningOff
        }
        rebuildDisplayedFilters()
        resultsStale = pricePhaseHasResult()
        refreshPriceView()
    }

    private func chooseMatchMode(_ mode: PriceMatchMode) {
        guard mode != matchMode else { return }
        matchMode = mode
        rebuildDisplayedFilters()
        resultsStale = pricePhaseHasResult()
        refreshPriceView()
    }

    func chooseMatchModeForCheck(_ mode: PriceMatchMode) {
        chooseMatchMode(mode)
    }

    private func pressSearch() {
        if case .loading = pricePhase { return }
        if fixtureNote != nil {
            resultsStale = false
            refreshPriceView()
            return
        }
        startPriceCheck()
    }

    func pressSearchForCheck() {
        pressSearch()
    }

    func persistFrame() {
        var stored = panel.frame
        if comparisonWidened {
            stored.size.width = collapsedWidth
        }
        AppSettings.shared.overlayFrame = stored
        onFrameChanged?(panel.frame)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide(reason: "close-button")
        onHide?()
        return false
    }

    func windowDidMove(_ notification: Notification) {
        persistFrame()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        persistFrame()
    }

    private func makeResizeContainer() -> NSView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.documentView = itemView
        itemView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            itemView.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            itemView.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            itemView.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            itemView.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            itemView.heightAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.heightAnchor),
        ])
        let chrome = OverlayResizeView(scrollView: scroll)
        chrome.onResizeEnded = { [weak self] in
            self?.finishResize()
        }
        return chrome
    }

    private func wirePriceActions() {
        itemView.onToggleFilters = { [weak self] ids in
            self?.toggleFilters(ids)
        }
        itemView.onResearch = { [weak self] in
            self?.pressSearch()
        }
        itemView.onMatchMode = { [weak self] mode in
            self?.chooseMatchMode(mode)
        }
        itemView.onToggleHighTier = { [weak self] in
            guard let self else { return }
            self.highTierOnly.toggle()
            self.rebuildDisplayedFilters()
            self.resultsStale = self.pricePhaseHasResult()
            self.refreshPriceView()
        }
        itemView.onToggleQuickMode = { [weak self] in
            AppSettings.shared.priceCheckQuickMode.toggle()
            self?.refreshPriceView()
        }
        itemView.onOpenTrade = { [weak self] in
            guard let self, !self.resultsStale, case .listings(let result) = self.pricePhase, let url = result.tradeURL else { return }
            NSWorkspace.shared.open(url)
        }
        itemView.onLogin = { [weak self] in self?.onLogin?() }
        itemView.onSelectListing = { [weak self] index in
            self?.itemView.selectListing(index)
            self?.resizePanel(expanded: index != nil)
        }
        itemView.onLoadMore = { [weak self] in
            self?.loadMoreListings()
        }
        itemView.onCopyWhisper = { whisper in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(whisper, forType: .string)
        }
        itemView.onPreferredWidth = { [weak self] width in
            guard let self else { return }
            if width > 600 {
                self.resizePanel(expanded: true)
            }
        }
        itemView.onOpenHistory = { [weak self] entry in
            self?.showParseResult(entry.clipboard)
        }
    }

    private func loadMoreListings() {
        guard !resultsStale, !loadingMore, case .listings(let result) = pricePhase, result.remainingCount > 0 else { return }
        let item = currentItem
        let filters = priceFilters
        let generation = priceGeneration
        loadMoreGeneration += 1
        let loadGeneration = loadMoreGeneration
        loadingMore = true
        Task { [weak self] in
            guard let self else { return }
            let phase = await self.priceService.loadMore(result: result, item: item, filters: filters)
            await MainActor.run {
                guard generation == self.priceGeneration, loadGeneration == self.loadMoreGeneration else { return }
                self.loadingMore = false
                if case .listings = phase {
                    self.pricePhase = phase
                }
                self.refreshPriceView()
            }
        }
    }

    private func startPriceCheck() {
        guard let item = currentItem else { return }
        priceGeneration += 1
        let generation = priceGeneration
        loadingMore = false
        resultsStale = false
        pricePhase = .loading(UIStrings.text(.priceLoading))
        refreshPriceView()
        let overrides = filterOverrides
        let mode = matchMode
        let highTier = highTierOnly
        searchedOverrides = overrides
        searchedMode = mode
        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.priceService.check(item: item, overrides: overrides, matchMode: mode, highTierOnly: highTier)
            await MainActor.run {
                guard generation == self.priceGeneration else { return }
                self.pricePhase = outcome.0
                let edited = self.filterOverrides != self.searchedOverrides || self.matchMode != self.searchedMode || self.highTierOnly != highTier
                if edited {
                    self.rebuildDisplayedFilters()
                    self.resultsStale = self.pricePhaseHasResult()
                } else {
                    self.priceFilters = outcome.1
                    self.resultsStale = false
                }
                self.rememberHistory(item: item, phase: outcome.0)
                self.refreshPriceView()
                AppLog.shared.write("price check finished \(self.priceSummary(outcome.0))")
            }
        }
    }

    private func rememberHistory(item: ParsedItemResult, phase: PriceCheckPhase) {
        let summary: String
        switch phase {
        case .currency(let quote):
            summary = "\(PriceFormat.amount(quote.unitExalted)) \(UIStrings.text(.exalted))"
        case .listings(let result):
            if let suggestion = result.suggestion {
                summary = UIStrings.format(.suggestedPrice, PriceFormat.amount(suggestion.amount), PriceFormat.currencyName(suggestion.currency))
            } else if result.total == 0 {
                summary = UIStrings.text(.noListingSummary)
            } else {
                summary = UIStrings.format(.listingCount, result.total)
            }
        case .failed(let failure):
            summary = failure.title
        case .idle, .loading:
            return
        }
        PriceHistoryStore.shared.remember(title: item.name, summary: summary, clipboard: currentClipboard)
    }

    private func priceSummary(_ phase: PriceCheckPhase) -> String {
        switch phase {
        case .currency(let quote):
            return "currency \(quote.apiId) \(quote.unitExalted) \(quote.source)"
        case .listings(let result):
            return "listings total=\(result.total) shown=\(result.listings.count)"
        case .failed(let failure):
            return "failed \(failure.title)"
        case .loading(let message):
            return message
        case .idle:
            return "idle"
        }
    }

    private func refreshPriceView() {
        itemView.showPrice(
            pricePhase,
            filters: priceFilters,
            quickMode: AppSettings.shared.priceCheckQuickMode,
            matchMode: matchMode,
            fixtureNote: fixtureNote,
            resultsStale: resultsStale,
            highTierOnly: highTierOnly
        )
        if comparisonWidened, !itemView.hasSelectedListing {
            switch pricePhase {
            case .loading, .idle:
                break
            default:
                resizePanel(expanded: false)
            }
        }
    }

    private func rebuildDisplayedFilters() {
        guard let item = currentItem else { return }
        priceFilters = TradeQueryBuilder.build(
            item: item,
            overrides: filterOverrides,
            weightedMode: "client",
            matchMode: matchMode,
            highTierOnly: highTierOnly
        ).filters
    }

    private func pricePhaseHasResult() -> Bool {
        switch pricePhase {
        case .listings, .currency, .failed:
            return true
        case .idle, .loading:
            return false
        }
    }

    private func resizePanel(expanded: Bool) {
        var frame = panel.frame
        let height = frame.height
        if expanded {
            if !comparisonWidened {
                collapsedWidth = frame.width
                comparisonWidened = true
            }
            if frame.width < 900 {
                frame.size.width = 900
            }
            panel.minSize = NSSize(width: 900, height: 360)
        } else if comparisonWidened {
            frame.size.width = collapsedWidth
            comparisonWidened = false
            panel.minSize = NSSize(width: 520, height: 360)
        }
        frame.size.height = height
        panel.setFrame(frame, display: true)
        persistFrame()
    }

    private func finishResize() {
        if !comparisonWidened {
            collapsedWidth = panel.frame.width
        }
        persistFrame()
    }

    private func configurePanel() {
        panel.title = "ExileLens"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.minSize = NSSize(width: 520, height: 360)
        panel.maxSize = NSSize(width: 2400, height: 1800)
        panel.isMovableByWindowBackground = true
        panel.isMovable = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.acceptsMouseMovedEvents = true
    }

    func installQuickModeMonitor() {
        removeQuickModeMonitor()
        quickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.handleQuickModeMouse()
            return event
        }
        quickGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.handleQuickModeMouse()
        }
    }

    func removeQuickModeMonitor() {
        if let quickMonitor {
            NSEvent.removeMonitor(quickMonitor)
            self.quickMonitor = nil
        }
        if let quickGlobalMonitor {
            NSEvent.removeMonitor(quickGlobalMonitor)
            self.quickGlobalMonitor = nil
        }
    }

    private func installEdgeMonitor() {
        removeEdgeMonitor()
        edgeMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            self?.handleEdgeResize(event) ?? event
        }
    }

    private func removeEdgeMonitor() {
        if let edgeMonitor {
            NSEvent.removeMonitor(edgeMonitor)
            self.edgeMonitor = nil
        }
        resizingEdges = []
        movingWindow = false
    }

    private func handleEdgeResize(_ event: NSEvent) -> NSEvent? {
        guard panel.isVisible, !AppSettings.shared.clickThrough else { return event }
        switch event.type {
        case .leftMouseDown:
            guard event.window === panel else { return event }
            let edges = panelEdges(at: NSEvent.mouseLocation)
            if !edges.isEmpty {
                resizingEdges = edges
                resizeStartFrame = panel.frame
                resizeStartMouse = NSEvent.mouseLocation
                panel.isMovableByWindowBackground = false
                return nil
            }
            if interactiveHit(event) {
                return event
            }
            movingWindow = true
            moveStartFrame = panel.frame
            moveStartMouse = NSEvent.mouseLocation
            return nil
        case .leftMouseDragged:
            if !resizingEdges.isEmpty {
                applyEdgeResize()
                return nil
            }
            if movingWindow {
                applyWindowMove()
                return nil
            }
            return event
        case .leftMouseUp:
            if !resizingEdges.isEmpty {
                applyEdgeResize()
                resizingEdges = []
                panel.isMovableByWindowBackground = true
                finishResize()
                return nil
            }
            if movingWindow {
                applyWindowMove()
                movingWindow = false
                persistFrame()
                return nil
            }
            return event
        default:
            return event
        }
    }

    private func applyEdgeResize() {
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - resizeStartMouse.x
        let dy = mouse.y - resizeStartMouse.y
        var frame = resizeStartFrame
        let minSize = panel.minSize
        let maxSize = panel.maxSize
        if resizingEdges.contains(.right) {
            frame.size.width = min(maxSize.width, max(minSize.width, resizeStartFrame.width + dx))
        }
        if resizingEdges.contains(.left) {
            let width = min(maxSize.width, max(minSize.width, resizeStartFrame.width - dx))
            frame.origin.x = resizeStartFrame.maxX - width
            frame.size.width = width
        }
        if resizingEdges.contains(.top) {
            frame.size.height = min(maxSize.height, max(minSize.height, resizeStartFrame.height + dy))
        }
        if resizingEdges.contains(.bottom) {
            let height = min(maxSize.height, max(minSize.height, resizeStartFrame.height - dy))
            frame.origin.y = resizeStartFrame.maxY - height
            frame.size.height = height
        }
        panel.setFrame(frame, display: true)
    }

    private func applyWindowMove() {
        let mouse = NSEvent.mouseLocation
        var frame = moveStartFrame
        frame.origin.x += mouse.x - moveStartMouse.x
        frame.origin.y += mouse.y - moveStartMouse.y
        panel.setFrame(frame, display: true)
    }

    private func interactiveHit(_ event: NSEvent) -> Bool {
        var view = panel.contentView?.hitTest(event.locationInWindow)
        while let current = view {
            if current is NSButton || current is NSScroller || current is NSSlider {
                return true
            }
            if let row = current as? ClickRow, row.onClick != nil {
                return true
            }
            view = current.superview
        }
        return false
    }

    private func panelEdges(at screenPoint: NSPoint) -> ResizeEdges {
        let frame = panel.frame
        let margin: CGFloat = 14
        guard frame.insetBy(dx: -2, dy: -2).contains(screenPoint) else { return [] }
        var edges: ResizeEdges = []
        if screenPoint.x <= frame.minX + margin { edges.insert(.left) }
        if screenPoint.x >= frame.maxX - margin { edges.insert(.right) }
        if screenPoint.y <= frame.minY + margin { edges.insert(.bottom) }
        if screenPoint.y >= frame.maxY - margin { edges.insert(.top) }
        return edges
    }

    private func handleQuickModeMouse() {
        guard AppSettings.shared.priceCheckQuickMode, panel.isVisible, !AppSettings.shared.clickThrough else { return }
        if NSEvent.pressedMouseButtons != 0 { return }
        let inside = panel.frame.contains(NSEvent.mouseLocation)
        if inside {
            mouseInside = true
            return
        }
        guard mouseInside else { return }
        mouseInside = false
        hide(reason: "quick-price-check")
        onHide?()
    }

    func refreshLanguage() {
        refreshHint()
        if fixtureNote != nil {
            fixtureNote = UIStrings.text(.fixtureNote)
            let waystone = currentItem?.mapTier != nil || currentItem?.infoRef.localizedCaseInsensitiveContains("Waystone") == true
            pricePhase = .listings(waystone ? PriceFixture.waystoneListings() : PriceFixture.maceListings())
        }
        if case .loading = pricePhase {
            pricePhase = .loading(UIStrings.text(.priceLoading))
        }
        if case .listings(var result) = pricePhase, fixtureNote == nil, let item = currentItem {
            result.note = TradeQueryBuilder.build(
                item: item,
                overrides: filterOverrides,
                weightedMode: "client",
                matchMode: matchMode,
                highTierOnly: highTierOnly
            ).note
            pricePhase = .listings(result)
        }
        if currentItem != nil {
            rebuildDisplayedFilters()
            refreshPriceView()
        } else if let lastParseError {
            itemView.showError(code: lastParseError.code, clipboardPresent: lastParseError.clipboardPresent)
        } else {
            itemView.refreshLanguage()
        }
        itemView.updatePermission(trusted: AccessibilityPermission.isTrusted)
    }

    private func refreshHint() {
        itemView.updateHotkeyHint(UIStrings.format(.overlayHotkeyHint, copyHotkeyName, toggleHotkeyName, clickThroughHotkeyName))
    }
}

private struct ResizeEdges: OptionSet {
    let rawValue: Int
    static let left = ResizeEdges(rawValue: 1 << 0)
    static let right = ResizeEdges(rawValue: 1 << 1)
    static let bottom = ResizeEdges(rawValue: 1 << 2)
    static let top = ResizeEdges(rawValue: 1 << 3)
}

private final class OverlayResizeView: NSView {
    var onResizeEnded: (() -> Void)?
    private let scrollView: NSScrollView
    private let margin: CGFloat = 14
    private var activeEdges: ResizeEdges = []
    private var startFrame = NSRect.zero
    private var startMouse = NSPoint.zero

    init(scrollView: NSScrollView) {
        self.scrollView = scrollView
        super.init(frame: .zero)
        wantsLayer = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !edges(at: local).isEmpty { return self }
        return super.hitTest(point)
    }

    override func resetCursorRects() {
        let bounds = bounds
        addCursorRect(NSRect(x: 0, y: 0, width: margin, height: bounds.height), cursor: .resizeLeftRight)
        addCursorRect(NSRect(x: bounds.width - margin, y: 0, width: margin, height: bounds.height), cursor: .resizeLeftRight)
        addCursorRect(NSRect(x: 0, y: 0, width: bounds.width, height: margin), cursor: .resizeUpDown)
        addCursorRect(NSRect(x: 0, y: bounds.height - margin, width: bounds.width, height: margin), cursor: .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        activeEdges = edges(at: local)
        startFrame = window?.frame ?? .zero
        startMouse = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, !activeEdges.isEmpty else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - startMouse.x
        let dy = mouse.y - startMouse.y
        var frame = startFrame
        let minSize = window.minSize
        let maxSize = window.maxSize
        if activeEdges.contains(.right) {
            frame.size.width = min(maxSize.width, max(minSize.width, startFrame.width + dx))
        }
        if activeEdges.contains(.left) {
            let width = min(maxSize.width, max(minSize.width, startFrame.width - dx))
            frame.origin.x = startFrame.maxX - width
            frame.size.width = width
        }
        if activeEdges.contains(.top) {
            frame.size.height = min(maxSize.height, max(minSize.height, startFrame.height + dy))
        }
        if activeEdges.contains(.bottom) {
            let height = min(maxSize.height, max(minSize.height, startFrame.height - dy))
            frame.origin.y = startFrame.maxY - height
            frame.size.height = height
        }
        window.setFrame(frame, display: true)
    }

    override func mouseUp(with event: NSEvent) {
        if !activeEdges.isEmpty {
            onResizeEnded?()
        }
        activeEdges = []
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let mark = ItemCheckStyle.gold.withAlphaComponent(0.45)
        mark.setStroke()
        let inset: CGFloat = 5
        let length: CGFloat = 10
        let corners = [
            (NSPoint(x: inset, y: inset), NSPoint(x: inset + length, y: inset), NSPoint(x: inset, y: inset + length)),
            (NSPoint(x: bounds.width - inset, y: inset), NSPoint(x: bounds.width - inset - length, y: inset), NSPoint(x: bounds.width - inset, y: inset + length)),
            (NSPoint(x: inset, y: bounds.height - inset), NSPoint(x: inset + length, y: bounds.height - inset), NSPoint(x: inset, y: bounds.height - inset - length)),
            (NSPoint(x: bounds.width - inset, y: bounds.height - inset), NSPoint(x: bounds.width - inset - length, y: bounds.height - inset), NSPoint(x: bounds.width - inset, y: bounds.height - inset - length)),
        ]
        for corner in corners {
            let path = NSBezierPath()
            path.move(to: corner.1)
            path.line(to: corner.0)
            path.line(to: corner.2)
            path.lineWidth = 1
            path.stroke()
        }
    }

    private func edges(at point: NSPoint) -> ResizeEdges {
        var edges: ResizeEdges = []
        if point.x <= margin { edges.insert(.left) }
        if point.x >= bounds.width - margin { edges.insert(.right) }
        if point.y <= margin { edges.insert(.bottom) }
        if point.y >= bounds.height - margin { edges.insert(.top) }
        return edges
    }
}
