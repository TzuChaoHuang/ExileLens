import Foundation

struct CaptureRecord {
    var timestamp: Date
    var source: String
    var shortcut: String
    var fileToken: String
    var frontmost: FrontmostAppInfo
    var liveFrontmost: FrontmostAppInfo
    var clipboardChanged: Bool
    var changeCountBefore: Int
    var changeCountAfter: Int
    var accessibilityTrusted: Bool
    var modifiersBefore: String
    var notes: String
    var text: String
}

final class CaptureStore {
    let rootDirectory: URL
    let capturesDirectory: URL
    let sessionLogURL: URL

    init(fileManager: FileManager = .default) {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents")
        rootDirectory = documents.appendingPathComponent("POE2CopyProbe", isDirectory: true)
        capturesDirectory = rootDirectory.appendingPathComponent("captures", isDirectory: true)
        sessionLogURL = rootDirectory.appendingPathComponent("session.log")
        try? fileManager.createDirectory(at: capturesDirectory, withIntermediateDirectories: true)
    }

    var displayPath: String {
        capturesDirectory.path
    }

    func save(_ record: CaptureRecord) throws -> URL {
        let stamp = Self.fileTimestamp(record.timestamp)
        let appToken = Self.sanitize(record.frontmost.bundleIdentifier.isEmpty ? record.frontmost.name : record.frontmost.bundleIdentifier)
        let filename = "\(stamp)_\(record.fileToken)_\(appToken).txt"
        let url = capturesDirectory.appendingPathComponent(filename)
        let body = Self.render(record)
        try body.write(to: url, atomically: true, encoding: .utf8)

        let latest = rootDirectory.appendingPathComponent("latest.txt")
        try body.write(to: latest, atomically: true, encoding: .utf8)

        appendLog(Self.logLine(record, file: url.lastPathComponent))
        return url
    }

    func appendLog(_ line: String) {
        let stamped = "[\(Self.logTimestamp(Date()))] \(line)\n"
        guard let data = stamped.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: sessionLogURL.path) {
            do {
                let handle = try FileHandle(forWritingTo: sessionLogURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } catch {
                let existing = (try? Data(contentsOf: sessionLogURL)) ?? Data()
                try? (existing + data).write(to: sessionLogURL, options: .atomic)
            }
        } else {
            try? data.write(to: sessionLogURL, options: .atomic)
        }
    }

    private static func render(_ record: CaptureRecord) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var lines: [String] = []
        lines.append("# POE2 Copy Probe capture")
        lines.append("timestamp: \(iso.string(from: record.timestamp))")
        lines.append("source: \(record.source)")
        lines.append("shortcut: \(record.shortcut)")
        lines.append("frontmost_name: \(record.frontmost.name)")
        lines.append("frontmost_bundle_id: \(record.frontmost.bundleIdentifier)")
        lines.append("frontmost_pid: \(record.frontmost.processIdentifier)")
        lines.append("live_frontmost_name: \(record.liveFrontmost.name)")
        lines.append("live_frontmost_bundle_id: \(record.liveFrontmost.bundleIdentifier)")
        lines.append("clipboard_changed: \(record.clipboardChanged)")
        lines.append("change_count_before: \(record.changeCountBefore)")
        lines.append("change_count_after: \(record.changeCountAfter)")
        lines.append("accessibility_trusted: \(record.accessibilityTrusted)")
        lines.append("modifiers_before: \(record.modifiersBefore)")
        lines.append("character_count: \(record.text.count)")
        if !record.notes.isEmpty {
            lines.append("notes: \(record.notes)")
        }
        lines.append("-----BEGIN CLIPBOARD-----")
        lines.append(record.text)
        lines.append("-----END CLIPBOARD-----")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func logLine(_ record: CaptureRecord, file: String) -> String {
        "saved \(file) source=\(record.source) shortcut=\(record.shortcut) app=\(record.frontmost.name) bundle=\(record.frontmost.bundleIdentifier) changed=\(record.clipboardChanged) chars=\(record.text.count)"
    }

    static func fileTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss-SSS"
        return formatter.string(from: date)
    }

    static func logTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: date)
    }

    static func sanitize(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let mapped = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(mapped)
            .replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "unknown" : String(collapsed.prefix(80))
    }
}
