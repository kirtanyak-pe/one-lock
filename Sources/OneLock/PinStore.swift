import CommonCrypto
import Foundation
import Security

/// Stores a salted PBKDF2 hash of the PIN (never the PIN itself) and the
/// wrong-try throttle, in ~/Library/Application Support/One Lock (0600).
final class PinStore {
    static let shared = PinStore(directory: PinStore.defaultDirectory())

    enum Result: Equatable {
        case ok
        case wrong(triesLeft: Int)
        case coolingDown(until: Date)
    }

    static let minLength = 4
    static let maxLength = 8
    static let freeTries = 5
    static let firstPause: TimeInterval = 30
    static let maxPause: TimeInterval = 15 * 60

    private struct Record: Codable {
        var salt: Data
        var hash: Data
        var length: Int
        var rounds: Int
    }

    private struct Throttle: Codable {
        var failures = 0
        var pausedUntil: Date?
    }

    private let pinURL: URL
    private let throttleURL: URL
    private var record: Record?
    private var throttle = Throttle()

    init(directory: URL) {
        try? FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        pinURL = directory.appendingPathComponent("pin.json")
        throttleURL = directory.appendingPathComponent("throttle.json")
        record = Self.load(Record.self, from: pinURL)
        throttle = Self.load(Throttle.self, from: throttleURL) ?? Throttle()
    }

    static func defaultDirectory() -> URL {
        #if DEBUG
        if let dir = ProcessInfo.processInfo.environment["ONELOCK_SUPPORT_DIR"] {
            return URL(fileURLWithPath: dir)
        }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("One Lock", isDirectory: true)
    }

    var hasPin: Bool { record != nil }
    var pinLength: Int { record?.length ?? Self.minLength }

    var pausedUntil: Date? {
        guard let until = throttle.pausedUntil, until > Date() else { return nil }
        return until
    }

    func setPin(_ pin: String) {
        precondition(Self.isValid(pin))
        let salt = Self.randomBytes(16)
        let rounds = 200_000
        record = Record(salt: salt, hash: Self.derive(pin, salt: salt, rounds: rounds),
                        length: pin.count, rounds: rounds)
        throttle = Throttle()
        Self.save(record, to: pinURL)
        Self.save(throttle, to: throttleURL)
    }

    func verify(_ pin: String) -> Result {
        if let until = pausedUntil { return .coolingDown(until: until) }
        guard let record else { return .wrong(triesLeft: 0) }
        let candidate = Self.derive(pin, salt: record.salt, rounds: record.rounds)
        if Self.constantTimeEqual(candidate, record.hash) {
            throttle = Throttle()
            Self.save(throttle, to: throttleURL)
            return .ok
        }
        throttle.failures += 1
        let over = throttle.failures - Self.freeTries
        var result = Result.wrong(triesLeft: max(0, -over))
        if over >= 0 {
            // 30 s, 60 s, 120 s ... capped at 15 min.
            let pause = min(Self.maxPause, Self.firstPause * pow(2, Double(over)))
            let until = Date().addingTimeInterval(pause)
            throttle.pausedUntil = until
            result = .coolingDown(until: until)
        }
        Self.save(throttle, to: throttleURL)
        return result
    }

    static func isValid(_ pin: String) -> Bool {
        (minLength...maxLength).contains(pin.count) && pin.allSatisfy(\.isASCII) && pin.allSatisfy(\.isNumber)
    }

    // MARK: - Crypto

    private static func derive(_ pin: String, salt: Data, rounds: Int) -> Data {
        var out = Data(count: 32)
        let password = Array(pin.utf8CString.dropLast())
        out.withUnsafeMutableBytes { outBytes in
            salt.withUnsafeBytes { saltBytes in
                _ = CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password, password.count,
                    saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds),
                    outBytes.bindMemory(to: UInt8.self).baseAddress, 32)
            }
        }
        return out
    }

    private static func randomBytes(_ count: Int) -> Data {
        var data = Data(count: count)
        _ = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!) }
        return data
    }

    private static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }

    // MARK: - Files

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T?, to url: URL) {
        guard let value, let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
