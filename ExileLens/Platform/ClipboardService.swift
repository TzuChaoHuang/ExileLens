import AppKit
import Foundation

struct ClipboardSnapshot {
    var changeCount: Int
    var text: String
    var items: [[String: Data]]
}

enum ClipboardService {
    static let pollInterval: TimeInterval = 0.025
    static let defaultTimeout: TimeInterval = 1.0

    static func current() -> ClipboardSnapshot {
        let pasteboard = NSPasteboard.general
        return ClipboardSnapshot(
            changeCount: pasteboard.changeCount,
            text: pasteboard.string(forType: .string) ?? "",
            items: snapshotItems(from: pasteboard)
        )
    }

    static func seedSentinel() -> (sentinel: String, changeCount: Int) {
        let sentinel = "POE2NativeOverlay-sentinel-\(UUID().uuidString)"
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(sentinel, forType: .string)
        return (sentinel, pasteboard.changeCount)
    }

    static func restore(_ snapshot: ClipboardSnapshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return }
        let restored: [NSPasteboardItem] = snapshot.items.map { stored in
            let item = NSPasteboardItem()
            for (type, data) in stored {
                item.setData(data, forType: NSPasteboard.PasteboardType(type))
            }
            return item
        }
        pasteboard.writeObjects(restored)
    }

    static func waitForChange(
        after changeCount: Int,
        timeout: TimeInterval = defaultTimeout,
        completion: @escaping (ClipboardSnapshot, Bool) -> Void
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

    private static func snapshotItems(from pasteboard: NSPasteboard) -> [[String: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var stored: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    stored[type.rawValue] = data
                }
            }
            return stored
        }
    }
}
