// Purpose: Field diagnostics for import/launch problems.
//
// OSLog output from a sideloaded app never reaches the console capture we can
// read over CoreDevice, so failures in the import path were invisible. This
// writes a small rolling text log inside the app sandbox, which can be read
// back with `cdtk-fs app cat`. It stays in Release: it is a handful of lines
// per launch, and without it a broken import is undebuggable on device.

import Foundation

/// Free space on the device, for the import/open failure lines. A refused
/// write is the most common silent import failure and looks identical to a
/// corrupt file in the log without this number.
enum FreeSpace {
    static func mb() -> Int {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let bytes = values?.volumeAvailableCapacityForImportantUsage else { return -1 }
        return Int(bytes / 1_048_576)
    }
}

enum DiagLog {
    private static let queue = DispatchQueue(label: "com.vreader.app.diag")
    private static let maxBytes = 200_000

    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("diag.log", isDirectory: false)
    }

    @discardableResult
    static func write(_ message: String) -> Bool {
        queue.async {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss.SSS"
            let line = "\(formatter.string(from: Date())) \(message)\n"
            guard let data = line.data(using: .utf8) else { return }

            let fileManager = FileManager.default
            if let size = try? fileManager.attributesOfItem(atPath: fileURL.path)[.size] as? Int,
               size > maxBytes {
                try? fileManager.removeItem(at: fileURL)
            }

            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: fileURL)
            }
        }
        return true
    }
}
