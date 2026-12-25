import AppKit
import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

@MainActor final class DriveMenuBar: NSObject, NSMenuDelegate, NSSearchFieldDelegate {
    private let model: AppViewModel
    private let showMain: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let field = DriveSearchField(frame: .zero)
    private let noMatches = NSMenuItem(title: String(localized: "No matching drives"), action: nil, keyEquivalent: "")
    private let disconnect = NSMenuItem(title: String(localized: "Disconnect All Drives"), action: #selector(disconnectAll), keyEquivalent: "")
    private var drives: [UUID: NSMenuItem] = [:]
    private var observingStatuses = false

    init(model: AppViewModel, openWindow: OpenWindowAction) {
        self.model = model
        showMain = {
            openWindow(id: "main")
            NSApp.bringToFront()
        }
        super.init()
        field.placeholderString = String(localized: "Search drives")
        field.autoresizingMask = [.width]
        field.delegate = self
        disconnect.target = self
        if let button = item.button {
            let icon = MenuBarIconView(rootView: MenuBarIcon(model: model, button: button))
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
        menu.addItem(disconnect)
        updateStatuses()
        menu.addItem(.separator())
        model.syncOpensAtLogin()
        let login = menu.addItem(withTitle: String(localized: "Open at Login"), action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = model.opensAtLogin ? .on : .off
        menu.addItem(withTitle: String(localized: "Quit UnlocalFS"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }

    private func addDrives(to menu: NSMenu) {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 34))
        container.autoresizingMask = [.width]
        field.frame = container.bounds.insetBy(dx: 8, dy: 5)
        field.stringValue = ""
        container.addSubview(field)
        let search = NSMenuItem()
        search.view = container
        menu.addItem(search)

        var logos: [Provider: NSImage] = [:]
        for connection in model.orderedConnections {
            let row = menu.addItem(withTitle: connection.name, action: nil, keyEquivalent: "")
            if logos[connection.provider] == nil {
                let logo = ImageRenderer(content: ProviderIcon(provider: connection.provider, size: 16))
                logo.scale = 2
                logos[connection.provider] = logo.nsImage
                logos[connection.provider]?.isTemplate = true
            }
            row.image = logos[connection.provider]
            if #available(macOS 27, *) { row.preferredImageVisibility = .visible }
            row.submenu = NSHostingMenu(rootView: DriveCommands(model: model, connection: connection, openMain: showMain))
            drives[connection.id] = row
        }
        noMatches.isEnabled = false
        noMatches.isHidden = true
        menu.addItem(noMatches)
    }

    private func updateStatuses() {
        if observingStatuses { return renderStatuses() }
        observingStatuses = true
        withObservationTracking(renderStatuses) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.observingStatuses = false
                if self.field.window != nil { self.updateStatuses() }
            }
        }
    }

    private func renderStatuses() {
        disconnect.isEnabled = model.canDisconnectAll
        let titles = model.connections.map { DriveMenuTitle(name: $0.name, condition: model.driveStatus($0), pinned: model.isPinned($0)) }
        let width = max(235, titles.map(\.width).max() ?? 0)
        for (connection, title) in zip(model.connections, titles) {
            guard let row = drives[connection.id] else { continue }
            let aligned = title.aligned(to: width)
            if row.attributedTitle == aligned { continue }
            row.attributedTitle = aligned
            row.toolTip = title.toolTip
            row.setAccessibilityLabel(title.accessibilityLabel)
        }
    }

    func controlTextDidChange(_: Notification) {
        let matches = Set(model.connections(matching: field.stringValue).map(\.id))
        for (id, row) in drives { row.isHidden = !matches.contains(id) }
        noMatches.isHidden = !matches.isEmpty
    }

    func control(_ control: NSControl, textView _: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline(_:)):
            guard let connection = model.menuSearchResult(matching: field.stringValue) else { return true }
            item.menu?.cancelTracking()
            if model.canOpen(connection) {
                model.openDrive(connection)
            } else {
                Task { [model, showMain] in
                    await model.activate(connection)
                    if model.needsMainWindow(connection) { showMain() }
                }
            }
            return true
        case #selector(NSResponder.moveDown(_:)):
            if noMatches.isHidden { control.window?.makeFirstResponder(nil) }
            return true
        default:
            return false
        }
    }

    @objc private func openMain() { showMain() }

    @objc private func toggleLogin() { model.setOpensAtLogin(!model.opensAtLogin) }

    @objc private func disconnectAll() {
        Task { [model, showMain] in
            await model.disconnectAll()
            if model.connections.contains(where: model.needsMainWindow) { showMain() }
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
        Divider()
        PinDriveButton(model: model, connection: connection)
    }
}
