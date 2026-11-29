import AppKit

let args = CommandLine.arguments

if args.contains("--selftest") {
    exit(SelfTest.run() ? 0 : 1)
}

if let i = args.firstIndex(of: "--render"), i + 1 < args.count {
    MainActor.assumeIsolated { Previews.render(to: URL(fileURLWithPath: args[i + 1])) }
    exit(0)
}

#if DEBUG
if let i = args.firstIndex(of: "--debug-set-pin"), i + 1 < args.count {
    PinStore.shared.setPin(args[i + 1])   // ONELOCK_SUPPORT_DIR test folder only; not in release builds
    exit(0)
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
