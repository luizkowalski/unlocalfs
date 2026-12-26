import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

struct ConnectionRow: View {
    @Environment(AppViewModel.self) private var model
    let connection: Connection
    let showsShortcut: Bool

    private var icon: some View {
        ProviderIcon(provider: connection.provider, size: 20)
            .foregroundStyle(model.isActive(connection) ? .primary : .secondary)
    }

    var body: some View {
        let status = model.driveStatus(connection)
        HStack(spacing: 10) {
            icon.frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(connection.name)
                    if model.isPinned(connection) {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Pinned")
                            .accessibilityLabel("Pinned")
                    }
                    if connection.encrypted {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Encrypted drive")
                            .accessibilityLabel("Encrypted drive")
                    }
                }
                Text(status.text).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            Spacer(minLength: 0)
            Group {
                if showsShortcut, let number = model.shortcutNumber(connection) {
                    Text(verbatim: "⌘\(number)").font(.caption).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                } else {
                    StatusIndicator(indicator: status.indicator, showsIdle: false).frame(width: 12)
                }
            }
            .accessibilityHidden(true)
        }
        .tag(AppViewModel.SidebarItem.drive(connection.id))
        .contextMenu {
            if model.canConnect(connection) {
                Button("Connect") { Task { await model.activate(connection) } }
            }
            if model.canDisconnect(connection) {
                Button("Disconnect") { Task { await model.disconnect(connection) } }
            }
            if model.canReconnect(connection) {
                Button("Reconnect") { Task { await model.reconnect(connection) } }
            }
            if model.canOpen(connection) {
                Divider()
                Button("Open in Finder") { model.openDrive(connection) }
                Button("Refresh Files") { Task { await model.refreshFiles(connection) } }
            }
            Divider()
            DriveManagementItems(connection: connection, hidesUnavailable: true)
        }
    }
}
