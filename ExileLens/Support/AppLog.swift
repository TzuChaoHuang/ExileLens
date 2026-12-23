import Foundation

final class AppLog {
    static let shared = AppLog()

    let directory: URL
    let fileURL: URL

    private init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        directory = base.appendingPathComponent("POE2NativeOverlay", isDirectory: true)
        fileURL = directory.appendingPathComponent("session.log")
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func write(_ line: String) {
        let stamped = "[\(Self.timestamp(Date()))] \(line)\n"
        guard let data = stamped.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let handle = try FileHandle(forWritingTo: fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } catch {
                let existing = (try? Data(contentsOf: fileURL)) ?? Data()
                try? (existing + data).write(to: fileURL, options: .atomic)
            }
        } else {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: date)
    }
}
