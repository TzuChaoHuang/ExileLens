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
    private var filterOverrides: [String: Bool] = [:]
    private var priceFilters: [PriceFilterRow] = []
    private var pricePhase: PriceCheckPhase = .idle
    private var priceGeneration = 0
    private var mouseInside = false
    private var quickMonitor: Any?
    private var quickGlobalMonitor: Any?

    var onOpenSettings: (() -> Void)?
    var onRequestPermission: (() -> Void)?
    var onTestCopy: (() -> Void)?
    var onHide: (() -> Void)?
    var onShow: (() -> Void)?
    var onFrameChanged: ((NSRect) -> Void)?
    var onLogin: (() -> Void)?

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 392, height: 680),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        panel.contentView = makeScrollContainer()
        if let frame = AppSettings.shared.overlayFrame {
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
        AppLog.shared.write("overlay show reason=\(reason) visible=\(panel.isVisible)")
        onShow?()
    }

    func hide(reason: String) {
        persistFrame()
        removeQuickModeMonitor()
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
        let message = result.notes.isEmpty ? "沒有複製到新的物品文字。" : result.notes
        itemView.showStatus(message)
    }

    func showParseResult(_ text: String) {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            currentItem = item
            currentClipboard = text
            filterOverrides = [:]
            priceFilters = []
            itemView.show(item: item)
            startPriceCheck()
        case .failure(let error):
            currentItem = nil
            priceGeneration += 1
            let message: String
            switch error {
            case .message(let detail): message = detail
            }
            itemView.showError(message, detail: text.isEmpty ? nil : "剪貼簿沒有可顯示的解析結果。")
        }
    }

    func showCopyError(_ message: String) {
        itemView.showStatus(message)
    }

    func showEmpty() {
        currentItem = nil
        priceGeneration += 1
        itemView.showEmpty()
    }

    func priceCheckFinished() -> Bool {
        switch pricePhase {
        case .loading, .idle:
            return currentItem == nil
        default:
            return true
        }
    }

    func persistFrame() {
        AppSettings.shared.overlayFrame = panel.frame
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

    private func makeScrollContainer() -> NSView {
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
        ])
        return scroll
    }

    private func wirePriceActions() {
        itemView.onToggleFilter = { [weak self] id in
            guard let self else { return }
            let current = self.priceFilters.first(where: { $0.id == id })?.enabled ?? true
            self.filterOverrides[id] = !current
            self.startPriceCheck()
        }
        itemView.onResearch = { [weak self] in self?.startPriceCheck() }
        itemView.onToggleQuickMode = { [weak self] in
            AppSettings.shared.priceCheckQuickMode.toggle()
            self?.refreshPriceView()
        }
        itemView.onOpenTrade = { [weak self] in
            guard case .listings(let result) = self?.pricePhase, let url = result.tradeURL else { return }
            NSWorkspace.shared.open(url)
        }
        itemView.onLogin = { [weak self] in self?.onLogin?() }
        itemView.onSelectListing = { [weak self] index in
            self?.itemView.selectListing(index)
        }
        itemView.onOpenHistory = { [weak self] entry in
            self?.showParseResult(entry.clipboard)
        }
    }

    private func startPriceCheck() {
        guard let item = currentItem else { return }
        priceGeneration += 1
        let generation = priceGeneration
        pricePhase = .loading("正在查價…")
        refreshPriceView()
        let overrides = filterOverrides
        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.priceService.check(item: item, overrides: overrides)
            await MainActor.run {
                guard generation == self.priceGeneration else { return }
                self.pricePhase = outcome.0
                self.priceFilters = outcome.1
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
            summary = "\(PriceFormat.amount(quote.unitExalted)) 崇高石"
        case .listings(let result):
            if let suggestion = result.suggestion {
                summary = "建議 \(PriceFormat.amount(suggestion.amount)) \(PriceFormat.currencyName(suggestion.currency))"
            } else if result.total == 0 {
                summary = "沒有掛單"
            } else {
                summary = "\(result.total) 筆掛單"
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
        itemView.showPrice(pricePhase, filters: priceFilters, quickMode: AppSettings.shared.priceCheckQuickMode)
    }

    private func configurePanel() {
        panel.title = "ExileLens"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.minSize = NSSize(width: 340, height: 520)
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

    private func handleQuickModeMouse() {
        guard AppSettings.shared.priceCheckQuickMode, panel.isVisible, !AppSettings.shared.clickThrough else { return }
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

    private func refreshHint() {
        itemView.updateHotkeyHint("\(copyHotkeyName) 複製物品。\(toggleHotkeyName) 顯示或隱藏。\(clickThroughHotkeyName) 切換穿透。Esc 關閉。")
    }
}
