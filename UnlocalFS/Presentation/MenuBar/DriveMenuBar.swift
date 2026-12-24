import AppKit
import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

@MainActor final class DriveMenuBar: NSObject, NSMenuDelegate, NSSearchFieldDelegate {
    private let model: AppViewModel
    private let openWindow: OpenWindowAction
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let noMatches = NSMenuItem(title: String(localized: "No matching drives"), action: nil, keyEquivalent: "")
    private var drives: [UUID: NSMenuItem] = [:]

    init(model: AppViewModel, openWindow: OpenWindowAction) {
        self.model = model
        self.openWindow = openWindow
        super.init()
        if let button = item.button {
            let icon = MenuBarIconView(rootView: MenuBarIcon(model: model))
            icon.frame = button.bounds
            icon.autoresizingMask = [.width, .height]
            button.addSubview(icon)
            button.setAccessibilityLabel("UnlocalFS")
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        drives.removeAll()
        menu.addItem(withTitle: String(localized: "Open UnlocalFS"), action: #selector(openMain), keyEquivalent: "").target = self
        menu.addItem(.separator())
        if model.connections.isEmpty {
            menu.addItem(withTitle: String(localized: "No drives yet"), action: nil, keyEquivalent: "").isEnabled = false
        } else {
            addDrives(to: menu)
        }
        menu.addItem(.separator())
        let disconnect = menu.addItem(withTitle: String(localized: "Disconnect All Drives"), action: #selector(disconnectAll), keyEquivalent: "")
        disconnect.target = self
        disconnect.isEnabled = model.canDisconnectAll
        menu.addItem(.separator())
        model.syncOpensAtLogin()
        let login = menu.addItem(withTitle: String(localized: "Open at Login"), action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = model.opensAtLogin ? .on : .off
        menu.addItem(withTitle: String(localized: "Quit UnlocalFS"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }

    private func addDrives(to menu: NSMenu) {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 34))
        let field = DriveSearchField(frame: container.bounds.insetBy(dx: 8, dy: 5))
        field.placeholderString = String(localized: "Search drives")
        field.autoresizingMask = [.width]
        field.delegate = self
        container.addSubview(field)
        let search = NSMenuItem()
        search.view = container
        menu.addItem(search)

        for connection in model.connections {
            let row = menu.addItem(withTitle: connection.name, action: nil, keyEquivalent: "")
            let logo = ImageRenderer(content: ProviderIcon(provider: connection.provider, size: 16))
            logo.scale = 2
            row.image = logo.nsImage
            row.image?.isTemplate = true
            row.submenu = NSHostingMenu(rootView: DriveCommands(model: model, connection: connection, openMain: { [weak self] in self?.openMain() }))
            drives[connection.id] = row
        }
        noMatches.isEnabled = false
        noMatches.isHidden = true
        menu.addItem(noMatches)
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        let matches = Set(model.connections(matching: field.stringValue).map(\.id))
        for (id, row) in drives { row.isHidden = !matches.contains(id) }
        noMatches.isHidden = !matches.isEmpty
    }

    @objc private func openMain() {
        openWindow(id: "main")
        NSApp.bringToFront()
    }

    @objc private func toggleLogin() { model.setOpensAtLogin(!model.opensAtLogin) }

    @objc private func disconnectAll() {
        Task {
            await model.disconnectAll()
            if model.connections.contains(where: model.needsMainWindow) { openMain() }
        }
    }
}

private final class DriveSearchField: NSSearchField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }
}

private struct DriveCommands: View {
    let model: AppViewModel
    let connection: Connection
    let openMain: () -> Void

    var body: some View {
        Text(model.driveStatus(connection).text)
        if connection.encrypted {
            Label("Encrypted drive", systemImage: "lock.fill")
        }
        Divider()
        Button(model.toggleTitle(connection)) {
            Task {
                await model.toggle(connection, opensFinder: true)
                if model.needsMainWindow(connection) { openMain() }
            }
        }
        .disabled(!model.canToggle(connection))
        Button("Open in Finder") { model.openDrive(connection) }
            .disabled(!model.canOpen(connection))
        Button("Refresh Files") { Task { await model.refreshFiles(connection) } }
            .disabled(!model.canOpen(connection))
    }
}
