import AppKit
import LocalAuthentication
import SwiftUI

/// The explicit PIN screen, used only for the owner's own actions
/// (opening settings, quitting). Locked apps get the disguised cover instead.
enum PromptPurpose {
    case settings
    case quit

    var subtitle: String {
        switch self {
        case .settings: return "Enter your PIN to open settings"
        case .quit: return "Enter your PIN to quit One Lock"
        }
    }
}

final class LockModel: ObservableObject {
    @Published private(set) var entered = ""
    @Published private(set) var message: String?
    @Published private(set) var isError = false
    @Published private(set) var shakes: CGFloat = 0
    @Published private(set) var paused = false

    let purpose: PromptPurpose
    let length: Int
    var finish: (Bool) -> Void = { _ in }
    var forgot: () -> Void = {}
    private var timer: Timer?
    private let store: PinStore

    init(purpose: PromptPurpose, store: PinStore = .shared) {
        self.purpose = purpose
        self.store = store
        self.length = store.pinLength
        refreshPause()
    }

    func press(_ digit: String) {
        guard !paused, entered.count < length else { return }
        entered.append(digit)
        if isError { message = nil; isError = false }
        if entered.count == length {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.submit() }
        }
    }

    func delete() {
        guard !entered.isEmpty else { return }
        entered.removeLast()
    }

    private func submit() {
        switch store.verify(entered) {
        case .ok:
            finish(true)
        case .wrong(let left):
            fail(left <= 2 ? "Wrong PIN. \(left) \(left == 1 ? "try" : "tries") left before a pause." : "Wrong PIN")
        case .coolingDown:
            fail(nil)
            refreshPause()
        }
    }

    private func fail(_ text: String?) {
        entered = ""
        message = text
        isError = text != nil
        withAnimation(.linear(duration: 0.36)) { shakes += 1 }
    }

    private func refreshPause() {
        timer?.invalidate()
        guard let until = store.pausedUntil else {
            if paused { paused = false; message = nil; isError = false }
            return
        }
        paused = true
        isError = false
        let left = Int(until.timeIntervalSinceNow.rounded(.up))
        message = String(format: "Too many tries. Try again in %d:%02d", left / 60, left % 60)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in self?.refreshPause() }
    }

    deinit { timer?.invalidate() }
}

struct LockView: View {
    @ObservedObject var model: LockModel

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: T.heroIcon, height: T.heroIcon)

            Text("One Lock")
                .font(T.title)
                .padding(.top, T.edge)
            Text(model.purpose.subtitle)
                .font(T.body)
                .foregroundStyle(.secondary)
                .padding(.top, T.xs)

            PinDots(count: model.length, filled: model.entered.count)
                .modifier(Shake(shakes: model.shakes))
                .padding(.top, T.xl)

            Text(model.message ?? " ")
                .font(T.body)
                .foregroundStyle(model.isError ? T.error : .secondary)
                .monospacedDigit()
                .frame(height: 20)
                .padding(.top, T.m)

            Keypad(onDigit: model.press, onDelete: model.delete)
                .disabled(model.paused)
                .opacity(model.paused ? 0.35 : 1)
                .animation(.easeOut(duration: T.mid), value: model.paused)
                .padding(.top, T.l)

            HStack {
                Button("Forgot PIN") { model.forgot() }
                Spacer()
                Button("Cancel") { model.finish(false) }
            }
            .buttonStyle(QuietButtonStyle())
            .frame(width: Keypad.width)
            .padding(.top, T.l)
        }
        .padding(.horizontal, T.xl)
        .padding(.top, T.l)
        .padding(.bottom, T.l)
        .frame(width: 380)
    }
}

/// A small centred window with the keypad. Shown from the menu bar only.
final class PinPrompt {
    private var window: NSWindow?

    /// Shows the new-PIN window after a Touch ID / Mac password check.
    var requestNewPin: (@escaping (Bool) -> Void) -> Void = { $0(false) }

    func present(_ purpose: PromptPurpose, onSuccess: @escaping () -> Void) {
        window?.close()
        let model = LockModel(purpose: purpose)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: LockView(model: model))
        window.center()
        model.finish = { [weak self, weak window] ok in
            guard let window else { return }
            KeyRouter.shared.unregister(window)
            window.close()
            self?.window = nil
            if ok { onSuccess() }
        }
        model.forgot = { [weak self] in
            guard let self else { return }
            self.window?.close()
            self.window = nil
            Self.resetWithOwnerCheck(requestNewPin: self.requestNewPin, then: onSuccess)
        }
        KeyRouter.shared.register(window) { event in Self.route(event, to: model) }
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Touch ID or the Mac's login password (handled by macOS), then a new PIN.
    static func resetWithOwnerCheck(requestNewPin: @escaping (@escaping (Bool) -> Void) -> Void,
                                    then done: @escaping () -> Void = {}) {
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "reset your One Lock PIN") { ok, _ in
            DispatchQueue.main.async {
                guard ok else { return }
                requestNewPin { saved in if saved { done() } }
            }
        }
    }

    private static func route(_ event: NSEvent, to model: LockModel) -> Bool {
        switch event.keyCode {
        case 51, 117: model.delete(); return true
        case 53: model.finish(false); return true
        default: break
        }
        guard let digit = KeyRouter.digit(event) else { return false }
        model.press(digit)
        return true
    }
}

/// One local key monitor; each window that wants typed digits registers a handler.
final class KeyRouter {
    static let shared = KeyRouter()
    private var handlers: [ObjectIdentifier: (NSEvent) -> Bool] = [:]
    private var monitor: Any?

    func register(_ window: NSWindow, handler: @escaping (NSEvent) -> Bool) {
        handlers[ObjectIdentifier(window)] = handler
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let window = event.window ?? NSApp.keyWindow,
                      let handler = self?.handlers[ObjectIdentifier(window)],
                      event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                      handler(event) else { return event }
                return nil
            }
        }
    }

    func unregister(_ window: NSWindow) { handlers[ObjectIdentifier(window)] = nil }

    static func digit(_ event: NSEvent) -> String? {
        guard let chars = event.charactersIgnoringModifiers, chars.count == 1,
              let ch = chars.first, ch.isASCII, ch.isNumber else { return nil }
        return String(ch)
    }
}
