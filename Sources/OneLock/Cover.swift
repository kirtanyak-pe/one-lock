import AppKit
import SwiftUI

/*
 * The disguised lock, same idea as the One Chat tab lock: while a locked app is in front,
 * each of its windows is covered by a panel that looks like the app failed to load. No lock,
 * no field, no hint. The PIN is typed blind; a row of faint boxes fills in, flashes red if
 * wrong, and the cover goes away by itself when right.
 *
 * The panels are non-activating, so the locked app stays the active app (its own menu bar
 * stays up) while the cover takes the keystrokes.
 */

final class CoverModel: ObservableObject {
    @Published private(set) var typedCount = 0
    @Published private(set) var bad = false

    let appName: String
    let length: Int
    var onUnlock: () -> Void = {}
    private var typed = ""
    private var busy = false
    private let store: PinStore

    init(appName: String, store: PinStore = .shared) {
        self.appName = appName
        self.store = store
        self.length = store.pinLength
    }

    func press(_ digit: String) {
        guard !busy, typed.count < length else { return }
        typed.append(digit)
        typedCount = typed.count
        if typed.count == length { attempt() }
    }

    func delete() {
        guard !busy, !typed.isEmpty else { return }
        typed.removeLast()
        typedCount = typed.count
    }

    func clear() {
        guard !busy else { return }
        typed = ""
        typedCount = 0
    }

    private func attempt() {
        busy = true
        // During a pause this is a "wrong" too: nothing to tell anyone.
        if store.verify(typed) == .ok {
            onUnlock()
            return
        }
        bad = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self else { return }
            self.typed = ""
            self.typedCount = 0
            self.bad = false
            self.busy = false
        }
    }
}

struct CoverView: View {
    @ObservedObject var model: CoverModel
    let cornerRadius: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(nsColor: .windowBackgroundColor)

            FakeTrafficLights()
                .padding(.leading, Cover.lightsLeading)
                .padding(.top, Cover.lightsTop)

            VStack(spacing: T.s) {
                Text("Unable to load \(model.appName)")
                    .font(.system(size: 17))
                    .foregroundStyle(.primary.opacity(0.85))
                Text("Check your internet connection and try again.")
                    .font(T.body)
                    .foregroundStyle(.secondary)
                HStack(spacing: T.s) {
                    ForEach(0..<model.length, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(boxColor(i))
                            .frame(width: T.dot, height: T.dot)
                    }
                }
                .padding(.top, 40 - T.s)
                .animation(.easeOut(duration: 0.12), value: model.typedCount)
                .animation(.easeOut(duration: 0.12), value: model.bad)
                .accessibilityHidden(true)
            }
            .multilineTextAlignment(.center)
            .padding(T.edge)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private func boxColor(_ i: Int) -> Color {
        if model.bad { return Cover.boxBad }
        return i < model.typedCount ? Cover.boxOn : Cover.boxOff
    }
}

/// Window buttons drawn in their active colours, so the cover reads as the app's own window.
struct FakeTrafficLights: View {
    var body: some View {
        HStack(spacing: Cover.lightsGap) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Cover.lightColors[i])
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                    .frame(width: Cover.lightSize, height: Cover.lightSize)
            }
        }
        .accessibilityHidden(true)
    }
}

final class CoverPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .floating
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Keeps one cover panel exactly on top of each on-screen window of the locked app.
final class Cover {
    // Look (measured against a macOS 26 window).
    static let cornerRadius: CGFloat = 26
    static let lightsLeading: CGFloat = 19
    static let lightsTop: CGFloat = 19
    static let lightSize: CGFloat = 14
    static let lightsGap: CGFloat = 9
    static let lightColors = [Color(red: 1, green: 0.373, blue: 0.341),
                              Color(red: 0.996, green: 0.737, blue: 0.180),
                              Color(red: 0.157, green: 0.784, blue: 0.251)]
    static let boxOff = Color.secondary.opacity(0.14)
    static let boxOn = Color.secondary.opacity(0.45)
    static let boxBad = Color.red.opacity(0.35)

    private(set) var app: NSRunningApplication?
    private var model: CoverModel?
    private var panels: [CGWindowID: CoverPanel] = [:]
    private var timer: Timer?

    var isShowing: Bool { app != nil }

    func show(_ app: NSRunningApplication, onUnlock: @escaping () -> Void) {
        if self.app?.processIdentifier == app.processIdentifier { sync(); return }
        dismiss()
        let model = CoverModel(appName: app.localizedName ?? "this app")
        model.onUnlock = { [weak self] in
            self?.dismiss()
            onUnlock()
        }
        self.app = app
        self.model = model
        sync()
        // Windows move, resize, open and close: follow them closely.
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.sync() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        for panel in panels.values {
            KeyRouter.shared.unregister(panel)
            panel.orderOut(nil)
        }
        panels.removeAll()
        app = nil
        model = nil
    }

    private func sync() {
        guard let app, let model else { return }
        if app.isTerminated { dismiss(); return }
        let windows = Self.windows(of: app.processIdentifier)
        let ids = Set(windows.map(\.id))

        for (id, panel) in panels where !ids.contains(id) {
            KeyRouter.shared.unregister(panel)
            panel.orderOut(nil)
            panels[id] = nil
        }

        var front: CoverPanel?
        for window in windows {   // front-to-back order from the window server
            let panel = panels[window.id] ?? makePanel(model)
            if panels[window.id] == nil {
                panels[window.id] = panel
                panel.setFrame(window.frame, display: true)
                panel.orderFrontRegardless()
            } else if panel.frame != window.frame {
                panel.setFrame(window.frame, display: true)
            }
            if front == nil { front = panel }
        }
        if let front, !front.isKeyWindow, !panels.values.contains(where: \.isKeyWindow) {
            front.makeKeyAndOrderFront(nil)
            debugLog("cover key=\(front.isKeyWindow) ourAppActive=\(NSApp.isActive) panels=\(panels.count)")
        }
    }

    private func makePanel(_ model: CoverModel) -> CoverPanel {
        let panel = CoverPanel()
        panel.contentView = NSHostingView(rootView: CoverView(model: model, cornerRadius: Self.cornerRadius))
        KeyRouter.shared.register(panel) { [weak model] event in
            guard let model else { return false }
            switch event.keyCode {
            case 51, 117: model.delete(); return true
            case 53: model.clear(); return true
            default: break
            }
            guard let digit = KeyRouter.digit(event) else { return true }   // swallow everything else
            model.press(digit)
            return true
        }
        return panel
    }

    struct AppWindow { let id: CGWindowID; let frame: NSRect }

    /// The app's normal on-screen windows, front to back, in Cocoa (bottom-left) coordinates.
    /// Bounds need no Screen Recording permission; titles are never read.
    static func windows(of pid: pid_t) -> [AppWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return list.compactMap { info in
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict),
                  rect.width >= 80, rect.height >= 60 else { return nil }
            let frame = NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
            return AppWindow(id: number, frame: frame)
        }
    }
}
