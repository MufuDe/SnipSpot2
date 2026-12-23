import Foundation

/// 下 DMG 的搬运工。
///
/// 直连 GitHub Releases 在国内经常只有几百 B/s（实测 379 B/s，12MB 要下几个小时），
/// 所以这里带一个「速度太慢就换镜像」的兜底：先直连，9 秒内拿不到 200KB 就依次试镜像，
/// 用户不会对着一个空转的圈干等。
final class UpdateDownloader: NSObject, URLSessionDownloadDelegate {

    enum Failure: Error {
        case allAttemptsFailed(String)
        case cancelled
    }

    private let original: URL
    private let mirrors = ["https://gh-proxy.com/", "https://ghproxy.net/"]
    private var attempt = 0
    private var session: URLSession!
    private var task: URLSessionDownloadTask?
    private var completion: ((Result<URL, Error>) -> Void)?
    private var onProgress: ((Double, String) -> Void)?
    private var watchdog: Timer?
    private let lock = NSLock()
    private var received: Int64 = 0
    private var total: Int64 = 0
    private var settled = false
    private var switching = false
    private var lastErrorText = ""

    init(url: URL) {
        original = url
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 600
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func start(onProgress: @escaping (Double, String) -> Void,
               completion: @escaping (Result<URL, Error>) -> Void) {
        self.onProgress = onProgress
        self.completion = completion
        begin(attempt: 0)
    }

    func cancel() {
        settled = true
        watchdog?.invalidate()
        task?.cancel()
        session.invalidateAndCancel()
        completion?(.failure(Failure.cancelled))
        completion = nil
    }

    private func urlForAttempt(_ index: Int) -> URL? {
        guard index > 0 else { return original }
        let host = mirrors[index - 1]
        return URL(string: host + original.absoluteString)
    }

    private func begin(attempt index: Int) {
        guard !settled else { return }
        guard let url = urlForAttempt(index) else {
            settle(.failure(Failure.allAttemptsFailed(lastErrorText)))
            return
        }
        attempt = index
        received = 0
        lastHighWater = 0
        let isMirror = index > 0
        onProgress?(0, isMirror ? L("Downloading update (mirror)…") : L("Downloading update…"))

        let request = URLRequest(url: url)
        task = session.downloadTask(with: request)
        task?.resume()

        // 直连才设看门狗，镜像本身就是兜底了，给它跑完的时间
        watchdog?.invalidate()
        guard !isMirror else { return }
        var elapsed: Double = 0
        watchdog = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            elapsed += 3
            self.lock.lock()
            let now = self.received
            let gained = now - self.lastHighWater
            self.lastHighWater = now
            self.lock.unlock()
            if (elapsed >= 9 && now < 200_000) || (elapsed >= 6 && gained == 0 && self.attempt == 0) {
                timer.invalidate()
                self.lastErrorText = L("The direct connection was too slow")
                self.switching = true
                self.task?.cancel()
                self.beganNextAttempt()
            }
        }
    }

    private var lastHighWater: Int64 = 0

    private func beganNextAttempt() {
        guard !settled else { return }
        session.invalidateAndCancel()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 600
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            self.begin(attempt: self.attempt + 1)
        }
    }

    private func settle(_ result: Result<URL, Error>) {
        guard !settled else { return }
        settled = true
        watchdog?.invalidate()
        session.finishTasksAndInvalidate()
        completion?(result)
        completion = nil
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        lock.lock()
        received = totalBytesWritten
        lastHighWater = max(lastHighWater, totalBytesWritten)
        lock.unlock()
        total = totalBytesExpectedToWrite
        let fraction = total > 0 ? Double(totalBytesWritten) / Double(total) : 0
        let text = fraction > 0
            ? String(format: L("Downloading update… %d%%"), Int(fraction * 100))
            : L("Downloading update…")
        onProgress?(fraction, text)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // location 回到主线程前会被删掉，先搬到临时文件
        let keep = FileManager.default.temporaryDirectory
            .appendingPathComponent("SnipSpot2-update-\(UUID().uuidString).dmg")
        do {
            try FileManager.default.moveItem(at: location, to: keep)
            settle(.success(keep))
        } catch {
            settle(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !settled, let error else { return }
        // 看门狗主动放弃的这一路，切换逻辑已经在 timer 里走了
        if switching { switching = false; return }
        lastErrorText = error.localizedDescription
        if attempt + 1 < mirrors.count + 1 {
            beganNextAttempt()
        } else {
            settle(.failure(Failure.allAttemptsFailed(error.localizedDescription)))
        }
    }
}
