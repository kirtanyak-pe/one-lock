import Foundation

struct LockedApp: Codable, Identifiable, Hashable {
    var id: String { bundleID }
    let bundleID: String
    let name: String
    let path: String
}

enum Relock: Int, CaseIterable, Codable, Identifiable {
    case leave = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case sleep = -1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .leave: return "When I leave the app"
        case .oneMinute: return "1 minute after I leave"
        case .fiveMinutes: return "5 minutes after I leave"
        case .sleep: return "Only when the Mac sleeps"
        }
    }

    /// Seconds spent away from an unlocked app before it asks again.
    /// "When I leave" keeps a 3 s grace so a system dialog or the menu bar
    /// doesn't relock it.
    func shouldRelock(after away: TimeInterval) -> Bool {
        switch self {
        case .sleep: return false
        case .leave: return away > 3
        default: return away > Double(rawValue)
        }
    }
}

final class Config: ObservableObject {
    static let shared = Config()

    private let defaults = UserDefaults.standard

    @Published var apps: [LockedApp] { didSet { save() } }
    @Published var relock: Relock { didSet { save() } }
    @Published var enabled: Bool { didSet { save() } }

    private init() {
        if let data = defaults.data(forKey: "apps"),
           let decoded = try? JSONDecoder().decode([LockedApp].self, from: data) {
            apps = decoded
        } else {
            apps = []
        }
        relock = Relock(rawValue: defaults.integer(forKey: "relock")) ?? .leave
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true

        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["ONELOCK_TEST_LOCK"], !isLocked(id) {
            apps.append(LockedApp(bundleID: id, name: id, path: ""))
        }
        #endif
    }

    func isLocked(_ bundleID: String) -> Bool {
        apps.contains { $0.bundleID == bundleID }
    }

    func add(_ app: LockedApp) {
        guard !isLocked(app.bundleID) else { return }
        apps.append(app)
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func remove(_ app: LockedApp) {
        apps.removeAll { $0.bundleID == app.bundleID }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(apps) { defaults.set(data, forKey: "apps") }
        defaults.set(relock.rawValue, forKey: "relock")
        defaults.set(enabled, forKey: "enabled")
    }
}
