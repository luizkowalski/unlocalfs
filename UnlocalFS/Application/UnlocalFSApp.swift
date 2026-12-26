import AppKit
import Network
import OSLog
import SwiftUI
import UnlocalFSDomain
import UnlocalFSFinderLink
import UnlocalFSPresentation
import UserNotifications

@main struct UnlocalFSApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.isEditingSearch) private var isEditingSearch
    @AppStorage(AppDelegate.showsMenuBarExtraKey) private var showsMenuBarExtra = true

    private var model: AppViewModel { delegate.model }

    var body: some Scene {
        Window("UnlocalFS", id: "main") {
            MainView().environment(delegate.model).environment(delegate.viewModels)
        }
        .defaultSize(width: 860, height: 680)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About UnlocalFS") {
                    let version = Bundle.main.object(forInfoDictionaryKey: "RcloneVersion") as? String ?? ""
                    let credits = NSAttributedString(string: "rclone \(version)", attributes: [
                        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                        .foregroundColor: NSColor.labelColor,
                    ])
                    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Connection…") { model.edit(Connection()) }
                    .keyboardShortcut("n")
                    .disabled(!model.ready)
                Button("Edit Connection…") { selected(model.edit) }
                    .keyboardShortcut("i")
                    .disabled(!selectedAllows(model.canEdit))
                Button("Duplicate Connection…") { selected(model.duplicate) }
                    .keyboardShortcut("d")
                    .disabled(model.selected == nil)
                Button("Delete Connection…", role: .destructive) { model.deleting = model.selected }
                    .keyboardShortcut(.delete)
                    .disabled(model.editor != nil || isEditingSearch != nil || !selectedAllows(model.canEdit))
            }
            CommandGroup(after: .textEditing) {
                Button("Find Drive…") { model.openSearch() }
                    .keyboardShortcut("f")
                    .disabled(!model.ready || model.editor != nil)
            }
            CommandGroup(replacing: .help) {
                Button("UnlocalFS Help") { NSWorkspace.shared.open(URL(string: "https://unlocalfs.com")!) }
            }
            SidebarCommands()
            InspectorCommands()
            CommandMenu("Drive") { driveCommands }
        }
        .onChange(of: showsMenuBarExtra, initial: true) {
            if showsMenuBarExtra {
                delegate.menuBar = DriveMenuBar(model: model, openWindow: openWindow)
            } else {
                delegate.menuBar = nil
                NSApp.setActivationPolicy(.regular)
            }
        }
        Settings {
            SettingsView().environment(delegate.model)
        }
    }

    @ViewBuilder private var driveCommands: some View {
        Button("Connect") { selected { await model.activate($0) } }
            .keyboardShortcut("k")
            .disabled(!selectedAllows(model.canConnect))
        Button("Disconnect") { selected { await model.disconnect($0) } }
            .keyboardShortcut("e")
            .disabled(isEditingSearch != nil || !selectedAllows(model.canDisconnect))
        Button("Reconnect") { selected { await model.reconnect($0) } }
            .disabled(!selectedAllows(model.canReconnect))
        Button("Disconnect All") { Task { await model.disconnectAll() } }
            .disabled(!model.canDisconnectAll)
        Divider()
        Button("Open in Finder") { selected(model.openDrive) }
            .keyboardShortcut("o")
            .disabled(!selectedAllows(model.canOpen))
        Button("Refresh Files") { selected { await model.refreshFiles($0) } }
            .keyboardShortcut("r")
            .disabled(!selectedAllows(model.canOpen))
        Divider()
        Button("Export rclone Config…") { selected { await model.exportRcloneConfig($0) } }
            .disabled(!selectedAllows(\.exportsRcloneConfig))
        Button("Clean Up Unfinished Uploads…") { selected { await model.reviewUnfinishedUploads($0) } }
            .disabled(!selectedAllows(model.canCleanUpUploads))
        Button("Show Log") { selected(model.openLog) }
            .disabled(model.selected == nil)
    }

    private func selected(_ action: (Connection) -> Void) {
        if let connection = model.selected { action(connection) }
    }

    private func selected(_ action: @escaping (Connection) async -> Void) {
        guard let connection = model.selected else { return }
        Task { await action(connection) }
    }

    private func selectedAllows(_ rule: (Connection) -> Bool) -> Bool {
        model.selected.map(rule) ?? false
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    static let showsMenuBarExtraKey = "showsMenuBarExtra"
    static let showsMenuBarSpeedsKey = "showsMenuBarSpeeds"
    static let notifiesUploadsKey = "notifiesUploads"
    let dependencies = AppDependencies.live()
    var model: AppViewModel { dependencies.model }
    var viewModels: ViewModelFactory { dependencies.viewModels }
    var menuBar: DriveMenuBar?
    private var checkingQuit = false
    private let pathMonitor = NWPathMonitor()
    private var finderPort: FinderSyncPort?
    private let foregroundNotifications = ForegroundNotifications()

    func applicationDidFinishLaunching(_: Notification) {
        UNUserNotificationCenter.current().delegate = foregroundNotifications
        Task { await model.run() }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let available = path.status == .satisfied
            Task { @MainActor [weak self] in await self?.model.networkChanged(available: available) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "net.luizkowalski.unlocalfs.network"))
        do {
            finderPort = try FinderSyncPort { [finder = dependencies.finder] in finder.reply(to: $0) }
        } catch {
            Logger().error("Finder extension unavailable: \(error.localizedDescription, privacy: .public)")
        }
    }

    func applicationDidBecomeActive(_: Notification) { model.syncOpensAtLogin() }

    @objc private func willSleep(_: Notification) { model.willSleep() }

    @objc private func didWake(_: Notification) {
        Task { await model.didWake() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let showsMenuBarExtra = UserDefaults.standard.object(forKey: Self.showsMenuBarExtraKey) as? Bool ?? true
        sender.setActivationPolicy(showsMenuBarExtra ? .accessory : .regular)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !checkingQuit else { return .terminateCancel }
        checkingQuit = true
        Task {
            var allowed: Bool
            switch await model.quitDecision() {
            case .quit:
                allowed = true
            case let .disconnect(active):
                sender.activate()
                let alert = NSAlert()
                alert.messageText = String(localized: "Disconnect all drives before quitting?")
                alert.addButton(withTitle: String(localized: "Disconnect All and Quit"))
                alert.addButton(withTitle: String(localized: "Cancel"))
                allowed = alert.runModal() == .alertFirstButtonReturn
                if allowed, let failure = await model.disconnectForQuit(active) {
                    let alert = NSAlert()
                    alert.messageText = String(localized: "“\(failure.connection.name)” couldn’t be disconnected.")
                    alert.informativeText = failure.error.localizedDescription
                    alert.runModal()
                    allowed = false
                }
            case let .wait(message):
                sender.activate()
                let alert = NSAlert()
                alert.messageText = String(localized: "UnlocalFS is still running")
                alert.informativeText = message
                alert.runModal()
                allowed = false
            }
            if allowed { await model.stopSignInsForQuit() } else { model.cancelQuit() }
            sender.reply(toApplicationShouldTerminate: allowed)
            checkingQuit = false
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        sender.setActivationPolicy(.regular)
        if !flag { sender.windows.first?.makeKeyAndOrderFront(nil) }
        return true
    }
}
