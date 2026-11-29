import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var config: Config
    var onChangePin: () -> Void
    var onChanged: () -> Void

    @StateObject private var login = LoginItem()

    var body: some View {
        Form {
            Section {
                if config.apps.isEmpty {
                    VStack(spacing: T.s) {
                        Image(systemName: "lock")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(.secondary)
                        Text("No apps locked yet")
                            .font(T.label)
                        Text("A locked app looks like it couldn't load until you type your PIN.")
                            .font(T.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, T.l)
                } else {
                    ForEach(config.apps) { app in
                        HStack(spacing: T.m) {
                            Image(nsImage: icon(for: app))
                                .resizable()
                                .frame(width: T.rowIcon, height: T.rowIcon)
                            Text(app.name)
                                .font(T.body)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button {
                                config.remove(app)
                                onChanged()
                            } label: {
                                Image(systemName: "minus.circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Stop locking \(app.name)")
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Add apps…", action: addApps)
                        .buttonStyle(InkButtonStyle())
                }
            } header: {
                Text("Locked apps")
            }

            Section {
                Picker("Lock again", selection: $config.relock) {
                    ForEach(Relock.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Locking on", isOn: Binding(
                    get: { config.enabled },
                    set: { config.enabled = $0; onChanged() }))
                Toggle("Open at login", isOn: Binding(get: { login.on }, set: login.set))
                if let error = login.error {
                    Text(error).font(T.body).foregroundStyle(T.error)
                }
            } footer: {
                Text("Everything relocks when the Mac sleeps or the screen locks.")
                    .font(T.body)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Change PIN", action: onChangePin)
                    .buttonStyle(.link)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .frame(minHeight: 520)
    }

    private func icon(for app: LockedApp) -> NSImage {
        if !app.path.isEmpty { return NSWorkspace.shared.icon(forFile: app.path) }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .application)
    }

    private func addApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Lock"
        panel.message = "Choose apps that should ask for your PIN"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier,
                  id != AppMonitor.ownID, id != "com.apple.finder" else { continue }
            let name = FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "")
            config.add(LockedApp(bundleID: id, name: name, path: url.path))
        }
        onChanged()
    }
}

/// "Open at login" through ServiceManagement (no helper, no admin).
final class LoginItem: ObservableObject {
    @Published private(set) var on = SMAppService.mainApp.status == .enabled
    @Published private(set) var error: String?

    func set(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = "Couldn't change this: \(error.localizedDescription)"
        }
        on = SMAppService.mainApp.status == .enabled
    }
}
