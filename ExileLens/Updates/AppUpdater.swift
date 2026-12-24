import AppKit
import Sparkle

enum UpdateChannel: String {
    case develop
    case release

    static var current: UpdateChannel {
        let raw = Bundle.main.object(forInfoDictionaryKey: "ExileLensUpdateChannel") as? String ?? UpdateChannel.release.rawValue
        return UpdateChannel(rawValue: raw) ?? .release
    }

    var feedURL: String {
        switch self {
        case .develop:
            return "https://github.com/TzuChaoHuang/ExileLens/releases/download/appcast-develop/appcast.xml"
        case .release:
            return "https://github.com/TzuChaoHuang/ExileLens/releases/download/appcast-release/appcast.xml"
        }
    }
}

final class AppUpdater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = AppUpdater()

    private(set) var controller: SPUStandardUpdaterController!
    private var postponedInstall: (() -> Void)?
    private var postponeTimer: Timer?

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    }

    private var started = false

    func start() {
        guard !started else { return }
        started = true
        controller.startUpdater()
        AppLog.shared.write("updater start channel=\(UpdateChannel.current.rawValue) feed=\(UpdateChannel.current.feedURL)")
    }

    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    func checkForUpdates(_ sender: Any?) {
        controller.checkForUpdates(sender)
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        UpdateChannel.current.feedURL
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        !Self.gameIsFrontmost
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate {
            AppLog.shared.write("updater deferred scheduled update while game is frontmost version=\(update.displayVersionString)")
        }
    }

    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard Self.gameIsFrontmost else { return false }
        postponedInstall = installHandler
        postponeTimer?.invalidate()
        postponeTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            if !Self.gameIsFrontmost {
                timer.invalidate()
                self.postponeTimer = nil
                let handler = self.postponedInstall
                self.postponedInstall = nil
                AppLog.shared.write("updater relaunching after game left foreground")
                handler?()
            }
        }
        AppLog.shared.write("updater postponed relaunch while game is frontmost")
        return true
    }

    static var gameIsFrontmost: Bool {
        let app = FrontmostApp.current()
        let bundle = app.bundleIdentifier.lowercased()
        let name = app.name.lowercased()
        return bundle.contains("pathofexile") || name.contains("path of exile")
    }
}
