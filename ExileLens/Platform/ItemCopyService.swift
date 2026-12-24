import Foundation

struct ItemCopyResult {
    var text: String
    var changed: Bool
    var restoredClipboard: Bool
    var target: FrontmostAppInfo
    var modifiersBefore: String
    var notes: String
}

final class ItemCopyService {
    private let frontmost: FrontmostTracker
    private var busy = false

    init(frontmost: FrontmostTracker) {
        self.frontmost = frontmost
    }

    var isBusy: Bool { busy }

    func copyItem(using shortcut: GameCopyShortcut, completion: @escaping (Result<ItemCopyResult, Error>) -> Void) {
        guard !busy else {
            completion(.failure(NSError(domain: "ItemCopyService", code: 1, userInfo: [
                NSLocalizedDescriptionKey: UIStrings.text(.copyInProgress)
            ])))
            return
        }
        busy = true

        let target = frontmost.snapshotForCopy()
        let modifiers = KeystrokeSender.currentModifiers()
        let previous = ClipboardService.current()

        AppLog.shared.write("copy start shortcut=\(shortcut.rawValue) target=\(target.bundleIdentifier) mods=\(modifiers) changeCount=\(previous.changeCount)")

        guard AccessibilityPermission.isTrusted else {
            busy = false
            completion(.failure(KeystrokeSenderError.accessibilityDenied))
            return
        }

        let seeded = ClipboardService.seedSentinel()

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try KeystrokeSender.sendCopy(shortcut)
            } catch {
                DispatchQueue.main.async {
                    ClipboardService.restore(previous)
                    self.busy = false
                    AppLog.shared.write("copy failed and clipboard restored: \(error.localizedDescription)")
                    completion(.failure(error))
                }
                return
            }

            DispatchQueue.main.async {
                ClipboardService.waitForChange(after: seeded.changeCount, timeout: 1.0) { snapshot, changed in
                    var text = snapshot.text
                    var notes = ""
                    var didChange = changed

                    if !changed || text == seeded.sentinel {
                        didChange = false
                        text = ""
                        notes = UIStrings.text(.copyTimeout)
                    }

                    ClipboardService.restore(previous)
                    self.busy = false

                    let result = ItemCopyResult(
                        text: text,
                        changed: didChange,
                        restoredClipboard: true,
                        target: target,
                        modifiersBefore: modifiers.description,
                        notes: notes
                    )
                    AppLog.shared.write("copy done changed=\(didChange) chars=\(text.count) restored=true target=\(target.bundleIdentifier)")
                    completion(.success(result))
                }
            }
        }
    }
}
