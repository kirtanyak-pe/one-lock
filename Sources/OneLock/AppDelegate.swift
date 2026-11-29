import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let config = Config.shared
    private let cover = Cover()
    private let prompt = PinPrompt()
    private var monitor: AppMonitor!
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var setPinWindow: NSWindow?
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor = AppMonitor(config: config, cover: cover)
        monitor.onLockAll = { [weak self] in self?.settingsWindow?.close() }
        prompt.requestNewPin = { [weak self] done in self?.showSetPin(firstRun: false, done: done) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        config.$enabled.sink { [weak self] on in self?.updateIcon(on) }.store(in: &bag)

        #if DEBUG
        if let look = ProcessInfo.processInfo.environment["ONELOCK_APPEARANCE"] {
            NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua)
        }
        if CommandLine.arguments.contains("--debug-open-settings") { openSettings(verified: true); return }
        #endif

        if !PinStore.shared.hasPin {
            showSetPin(firstRun: true) { [weak self] saved in
                if saved { self?.openSettings(verified: true) }
            }
        }
    }

    // MARK: - Menu bar

    private func updateIcon(_ on: Bool) {
        let image = NSImage(systemSymbolName: on ? "lock.fill" : "lock.open", accessibilityDescription: "One Lock")
        image?.isTemplate = true
        statusItem?.button?.image = image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let lockNow = NSMenuItem(title: "Lock all apps now", action: #selector(lockNow), keyEquivalent: "")
        lockNow.isEnabled = PinStore.shared.hasPin && config.enabled && !config.apps.isEmpty
        menu.addItem(lockNow)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(settings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Forgot PIN…", action: #selector(forgotPin), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit One Lock", action: #selector(quit), keyEquivalent: "q"))
        for item in menu.items { item.target = self }
    }

    @objc private func lockNow() { monitor.lockAll() }

    @objc private func settings() { openSettings(verified: false) }

    @objc private func forgotPin() {
        PinPrompt.resetWithOwnerCheck(requestNewPin: prompt.requestNewPin)
    }

    @objc private func quit() {
        guard PinStore.shared.hasPin else { NSApp.terminate(nil); return }
        prompt.present(.quit) { NSApp.terminate(nil) }
    }

    // MARK: - Windows

    private func openSettings(verified: Bool) {
        if let settingsWindow, settingsWindow.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }
        guard verified || !PinStore.shared.hasPin else {
            prompt.present(.settings) { [weak self] in self?.openSettings(verified: true) }
            return
        }
        let view = SettingsView(
            config: config,
            onChangePin: { [weak self] in self?.showSetPin(firstRun: false) { _ in } },
            onChanged: { [weak self] in self?.monitor.recheck() })
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.title = "One Lock"
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: view)
        window.center()
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func showSetPin(firstRun: Bool, done: @escaping (Bool) -> Void) {
        setPinWindow?.close()
        let model = SetPinModel(isFirstRun: firstRun)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: SetPinView(model: model))
        window.center()

        var finished = false
        model.done = { [weak self, weak window] in
            finished = true
            if let window { KeyRouter.shared.unregister(window); window.close() }
            self?.setPinWindow = nil
            self?.monitor.recheck()
            done(true)
        }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            KeyRouter.shared.unregister(window)
            if !finished { finished = true; done(false) }
        }
        KeyRouter.shared.register(window) { event in
            switch event.keyCode {
            case 51, 117: model.delete(); return true
            case 36, 76: model.next(); return true
            default: break
            }
            guard let digit = KeyRouter.digit(event) else { return false }
            model.press(digit)
            return true
        }
        setPinWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
