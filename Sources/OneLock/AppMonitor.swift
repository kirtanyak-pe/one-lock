import AppKit

/// Watches which app is in front. A locked app that isn't unlocked right now gets the
/// disguised cover over its windows; when you switch away from it while it's still
/// locked, it is hidden so nothing of it shows behind other windows.
final class AppMonitor {
    static let ownID = Bundle.main.bundleIdentifier ?? "zero.one.two.onelock"
    private static let neverLock: Set<String> = [ownID, "com.apple.finder", "com.apple.loginwindow"]

    private let config: Config
    private let cover: Cover
    private var unlocked: Set<String> = []
    private var leftAt: [String: Date] = [:]

    /// Called when everything relocks (sleep, screen lock, "Lock all now").
    var onLockAll: () -> Void = {}

    init(config: Config, cover: Cover) {
        self.config = config
        self.cover = cover

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = Self.app(note) else { return }
            self?.activated(app)
        }
        ws.addObserver(forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = Self.app(note) else { return }
            self?.deactivated(app)
        }
        ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let id = Self.app(note)?.bundleIdentifier else { return }
            self?.unlocked.remove(id)
            self?.leftAt[id] = nil
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.lockAll() }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in self?.lockAll() }

        if let front = NSWorkspace.shared.frontmostApplication { activated(front) }
    }

    func lockAll() {
        unlocked.removeAll()
        leftAt.removeAll()
        onLockAll()
        if let front = NSWorkspace.shared.frontmostApplication { activated(front) }
    }

    /// Re-check the front app (after the PIN is set, locking turned on, or an app added).
    func recheck() {
        if let front = NSWorkspace.shared.frontmostApplication { activated(front) }
        if let app = cover.app, !shouldLock(app.bundleIdentifier) { cover.dismiss() }
    }

    private func shouldLock(_ id: String?) -> Bool {
        guard config.enabled, PinStore.shared.hasPin, let id, !Self.neverLock.contains(id) else { return false }
        return config.isLocked(id)
    }

    private func activated(_ app: NSRunningApplication) {
        debugLog("activated \(app.bundleIdentifier ?? "?")")
        guard let id = app.bundleIdentifier, shouldLock(id) else { return }

        if unlocked.contains(id) {
            let away = leftAt[id].map { Date().timeIntervalSince($0) } ?? 0
            guard config.relock.shouldRelock(after: away) else {
                leftAt[id] = nil
                return
            }
            unlocked.remove(id)
        }
        leftAt[id] = nil
        cover.show(app) { [weak self] in
            self?.unlocked.insert(id)
        }
    }

    private func deactivated(_ app: NSRunningApplication) {
        debugLog("deactivated \(app.bundleIdentifier ?? "?") covering=\(cover.app?.bundleIdentifier ?? "-")")
        guard let id = app.bundleIdentifier else { return }
        if cover.app?.processIdentifier == app.processIdentifier {
            cover.dismiss()
            app.hide()
        } else if unlocked.contains(id) {
            leftAt[id] = Date()
        }
    }

    private static func app(_ note: Notification) -> NSRunningApplication? {
        note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    }
}

func debugLog(_ text: @autoclosure () -> String) {
    #if DEBUG
    print("[\(Date().timeIntervalSince1970)] \(text())")
    fflush(stdout)
    #endif
}
