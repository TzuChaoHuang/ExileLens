import AppKit

struct FrontmostAppInfo: Equatable {
    var name: String
    var bundleIdentifier: String
    var processIdentifier: pid_t
    var isSelf: Bool

    static let unknown = FrontmostAppInfo(
        name: "(unknown)",
        bundleIdentifier: "(unknown)",
        processIdentifier: 0,
        isSelf: false
    )

    var summary: String {
        "\(name)  [\(bundleIdentifier)]"
    }
}

enum FrontmostApp {
    static var launchSnapshot: FrontmostAppInfo = .unknown

    static func current() -> FrontmostAppInfo {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return .unknown
        }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        return FrontmostAppInfo(
            name: app.localizedName ?? "(unnamed)",
            bundleIdentifier: app.bundleIdentifier ?? "(no bundle id)",
            processIdentifier: app.processIdentifier,
            isSelf: app.processIdentifier == selfPID
        )
    }
}

final class FrontmostTracker {
    private(set) var lastForeign: FrontmostAppInfo = .unknown
    private var observer: NSObjectProtocol?

    func start() {
        guard observer == nil else {
            refresh()
            return
        }
        if FrontmostApp.launchSnapshot.processIdentifier != 0, !FrontmostApp.launchSnapshot.isSelf {
            lastForeign = FrontmostApp.launchSnapshot
        }
        refresh()
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observer = nil
    }

    @discardableResult
    func refresh() -> FrontmostAppInfo {
        let current = FrontmostApp.current()
        if !current.isSelf {
            lastForeign = current
        }
        return current
    }

    func snapshotForCopy() -> FrontmostAppInfo {
        let current = refresh()
        if current.isSelf, lastForeign.processIdentifier != 0 {
            return lastForeign
        }
        return current
    }
}
