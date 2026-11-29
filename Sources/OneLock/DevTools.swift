import AppKit
import SwiftUI

/// `OneLock --selftest`: PIN store checks in a throwaway folder (never touches the real PIN).
enum SelfTest {
    static func run() -> Bool {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("onelock-selftest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var ok = true
        func check(_ name: String, _ cond: Bool) {
            print(cond ? "pass" : "FAIL", name)
            ok = ok && cond
        }

        let store = PinStore(directory: dir)
        check("no PIN at start", !store.hasPin)
        check("rejects 3 digits", !PinStore.isValid("123"))
        check("rejects 9 digits", !PinStore.isValid("123456789"))
        check("rejects letters", !PinStore.isValid("12a4"))
        check("accepts 6 digits", PinStore.isValid("246810"))

        store.setPin("2468")
        check("has PIN", store.hasPin && store.pinLength == 4)
        let raw = (try? String(contentsOf: dir.appendingPathComponent("pin.json"), encoding: .utf8)) ?? ""
        check("PIN not stored in clear", !raw.contains("2468"))
        let perms = (try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("pin.json").path)[.posixPermissions]) as? Int
        check("pin file is 0600", perms == 0o600)
        check("right PIN opens", store.verify("2468") == .ok)
        check("wrong PIN refused", store.verify("1111") == .wrong(triesLeft: 4))

        for _ in 0..<3 { _ = store.verify("0000") }
        if case .coolingDown = store.verify("0000") { check("5th wrong try pauses", true) } else { check("5th wrong try pauses", false) }
        if case .coolingDown = store.verify("2468") { check("right PIN waits out the pause", true) } else { check("right PIN waits out the pause", false) }

        let reloaded = PinStore(directory: dir)
        check("pause survives a restart", reloaded.pausedUntil != nil)

        reloaded.setPin("97531086")
        check("new PIN clears pause", reloaded.pausedUntil == nil && reloaded.pinLength == 8)
        check("new PIN opens", reloaded.verify("97531086") == .ok)
        check("old PIN refused", reloaded.verify("2468") != .ok)

        check("relock: leave after 5 s", Relock.leave.shouldRelock(after: 5))
        check("relock: leave grace 2 s", !Relock.leave.shouldRelock(after: 2))
        check("relock: 1 min not at 30 s", !Relock.oneMinute.shouldRelock(after: 30))
        check("relock: sleep never by time", !Relock.sleep.shouldRelock(after: 99_999))
        return ok
    }
}

/// `OneLock --render <dir>`: renders the screens to PNG in light and dark, offline,
/// using a throwaway PIN store. Nothing of the real screen is captured.
@MainActor
enum Previews {
    static func render(to dir: URL) {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("onelock-render-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = PinStore(directory: tmp)
        store.setPin("123456")

        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .light ? "light" : "dark"
            let cover = CoverModel(appName: "WhatsApp", store: store)
            for d in ["1", "2", "3"] { cover.press(d) }
            save(CoverView(model: cover, cornerRadius: Cover.cornerRadius)
                    .frame(width: 900, height: 620), scheme, dir.appendingPathComponent("cover-\(suffix).png"))

            let prompt = LockModel(purpose: .settings, store: store)
            prompt.press("1"); prompt.press("2")
            save(LockView(model: prompt), scheme, dir.appendingPathComponent("prompt-\(suffix).png"))

            let setup = SetPinModel(isFirstRun: true, store: store)
            for d in ["4", "8", "1", "5", "1"] { setup.press(d) }
            save(SetPinView(model: setup), scheme, dir.appendingPathComponent("setpin-\(suffix).png"))
        }
        print("rendered to \(dir.path)")
    }

    private static func save<V: View>(_ view: V, _ scheme: ColorScheme, _ url: URL) {
        let bg = scheme == .dark ? Color(white: 0.16) : Color(white: 0.96)
        let root = view.background(bg).environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: root)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            print("could not render \(url.lastPathComponent)")
            return
        }
        try? png.write(to: url)
    }
}
