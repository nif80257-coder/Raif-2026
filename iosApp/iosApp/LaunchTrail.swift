import Foundation

/// The trail a launch leaves on disk, in the app's Documents folder.
///
/// The report the app can show is written while the launch runs, so a launch that ends before the
/// gate is drawn takes its own report with it: the only way to read it would be to start the app
/// that just failed. This writes the same trail to a file the Files app can open even when the app
/// closes first — the previous launch's stage and crash are copied from the defaults the Kotlin
/// side keeps, and this launch's breadcrumbs are appended after them, so the file is a record of
/// several attempts rather than of one.
enum LaunchTrail {
    private static let fileName = "raif-launch.txt"

    /// Larger than any trail needs, small enough to open on a phone; the oldest part is dropped.
    private static let limit = 64 * 1024

    static var fileURL: URL? {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent(fileName)
    }

    /// Records what the previous launch left, then this launch's first breadcrumb.
    static func begin() {
        let defaults = UserDefaults.standard
        let stage = defaults.string(forKey: "raif.diagnostics.stage")
        let crash = defaults.string(forKey: "raif.diagnostics.crash")

        var lines = ["", "— launch \(stamp()) —"]
        lines.append("previous stage: \(stage ?? "none")")
        if let crash, !crash.isEmpty {
            lines.append("previous crash:")
            lines.append(crash)
        }
        append(lines.joined(separator: "\n"))
        append("swift: init")
    }

    /// Records an Objective-C exception, which the Kotlin hook cannot see.
    ///
    /// A UIKit or Foundation crash — a notification centre that refuses a request, a session that is
    /// already registered, a file manager that throws — is not a Kotlin exception: the Kotlin hook
    /// never runs for it, the trail stopped at its last stage, and the cause stayed a guess. This
    /// writes the name, the reason and the backtrace to the same file and to the defaults the app
    /// reads, so the next launch can show what ended the previous one.
    static func installExceptionHandler() {
        NSSetUncaughtExceptionHandler { exception in
            var lines = ["", "— uncaught exception —"]
            lines.append("name: \(exception.name.rawValue)")
            lines.append("reason: \(exception.reason ?? "none")")
            lines.append(contentsOf: exception.callStackSymbols)
            let text = lines.joined(separator: "\n")
            LaunchTrail.append(text)
            UserDefaults.standard.set(String(text.prefix(8_000)), forKey: "raif.diagnostics.crash")
        }
    }

    static func append(_ line: String) {
        guard let url = fileURL else { return }
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        var next = existing + "\(stamp()) \(line)\n"
        if next.count > limit {
            next = String(next.suffix(limit / 2))
        }
        try? next.write(to: url, atomically: true, encoding: .utf8)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    private static func stamp() -> String {
        formatter.string(from: Date())
    }
}
