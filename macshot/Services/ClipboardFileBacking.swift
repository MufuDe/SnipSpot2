import Foundation

/// Backing store for the file URLs that 「拷贝文件」 puts on the pasteboard.
///
/// `TmpScratchDirectory` exists for drag-to-Finder / share-sheet scratch files and is
/// swept 5 minutes after launch (see `LaunchCleanup`). That is fine for a drag the user
/// performs immediately, but a pasted file URL has no such deadline: the user copies a
/// screenshot, keeps working, and pastes it twenty minutes — or two relaunches — later.
/// Backing that with the 5-minute scratch folder is how you get "拷了文件，过一会儿粘不出来".
///
/// So clipboard files get their own folder under Caches with a multi-day retention:
/// long enough that a copy survives an afternoon of normal use, short enough that it
/// can't pile up forever.
enum ClipboardFileBacking {

    /// How long a copied file stays valid. Matches the retention the old
    /// clipboard-backing folder used, so clipboard-history entries keep resolving.
    static let retention: TimeInterval = 7 * 24 * 60 * 60

    /// `~/Library/Caches/<bundle-id>/clipboard`, created lazily.
    static let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let bundleID = Bundle.main.bundleIdentifier ?? "io.github.mufude.snipspot2"
        let dir = base
            .appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("clipboard", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }()

    /// Write `data` as `<filename>` in its own subfolder, so two copies of the same
    /// name can never overwrite each other, and return the file URL to paste.
    static func write(_ data: Data, filename: String) -> URL? {
        let safeName = filename.isEmpty ? "Screenshot.png" : filename
        let container = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)) != nil else {
            return nil
        }
        let url = container.appendingPathComponent(safeName)
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}
