import AppKit
import Foundation

struct ClipboardRead {
    var changeCount: Int
    var text: String
    var types: [String]
}

enum ClipboardCapture {
    static let pollInterval: TimeInterval = 0.025
    static let defaultTimeout: TimeInterval = 1.0

    static func current() -> ClipboardRead {
        let pasteboard = NSPasteboard.general
        let text = pasteboard.string(forType: .string) ?? ""
        let types = (pasteboard.types ?? []).map(\.rawValue)
        return ClipboardRead(changeCount: pasteboard.changeCount, text: text, types: types)
    }

    /// Writes a unique sentinel so a later copy is visible even if the item text is unchanged.
    static func seedSentinel() -> (sentinel: String, changeCount: Int) {
        let sentinel = "POE2CopyProbe-sentinel-\(UUID().uuidString)"
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(sentinel, forType: .string)
        return (sentinel, pasteboard.changeCount)
    }

    static func waitForChange(
        after changeCount: Int,
        timeout: TimeInterval = defaultTimeout,
        completion: @escaping (ClipboardRead, Bool) -> Void
    ) {
        let deadline = Date().addingTimeInterval(timeout)

        func tick() {
            let snapshot = current()
            if snapshot.changeCount != changeCount {
                completion(snapshot, true)
                return
            }
            if Date() >= deadline {
                completion(snapshot, false)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + pollInterval, execute: tick)
        }

        tick()
    }
}
