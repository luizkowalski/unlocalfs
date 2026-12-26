import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

struct ConnectionDetail: View {
    @Environment(AppViewModel.self) private var model
    @AppStorage("showsDriveInfo") private var showsInfo = false
    let connection: Connection

    var body: some View {
        let status = model.servingStatus(connection)
        VStack(alignment: .leading, spacing: 20) {
            header
            DriveNotices(connection: connection)
            if status != nil {
                ActivityView(connection: connection)
            } else if model.isDisconnected(connection) {
                disconnected
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .inspector(isPresented: $showsInfo) {
            DriveInspector(connection: connection, status: status).inspectorColumnWidth(min: 220, ideal: 260, max: 360)
        }
        .toolbar { actions }
        .toolbar(removing: .title)
        .navigationTitle(connection.name)
        .sheet(item: Binding(get: { model.serverTrust(for: connection) }, set: { _ in })) { challenge in
            ServerTrustView(challenge: challenge,
                            onTrust: { Task { await model.trustServer(connection) } },
                            onCancel: { Task { await model.cancelServerTrust(connection) } })
                .frame(width: 520)
        }
    }

    @ToolbarContentBuilder private var actions: some ToolbarContent {
        ToolbarItemGroup {
            Button(model.toggleTitle(connection), systemImage: toggleSymbol) {
                Task { await model.toggle(connection, opensFinder: true) }
            }
            .disabled(!model.canToggle(connection))
            .help(model.toggleTitle(connection))
            Button("Open", systemImage: "folder") { model.openDrive(connection) }
                .disabled(!model.canOpen(connection))
                .help("Open in Finder")
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refreshFiles(connection) } }
                .disabled(!model.canOpen(connection))
                .help("Show changes made to this drive from other apps or Macs")
        }
        if #available(macOS 26, *) {
            ToolbarSpacer(.flexible)
        }
        ToolbarItem {
            Menu("More", systemImage: "ellipsis") { DriveManagementItems(connection: connection) }
                .menuIndicator(.hidden)
                .help("More")
        }
        ToolbarItem {
            Button(showsInfo ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.trailing") { showsInfo.toggle() }
                .help(showsInfo ? "Hide Inspector" : "Show Inspector")
        }
    }

    private var toggleSymbol: String {
        if model.needsReconnect(connection) { return "arrow.triangle.2.circlepath" }
        return model.isActive(connection) ? "eject" : "externaldrive.connected.to.line.below"
    }

    private var header: some View {
        let status = model.driveStatus(connection)
        return HStack(spacing: 16) {
            logo
                .frame(width: 34, height: 34)
                .foregroundStyle(.secondary)
                .frame(width: 56, height: 56)
                .background(.fill.quaternary, in: .rect(cornerRadius: 12))
                .accessibilityLabel(connection.provider.title)
            VStack(alignment: .leading, spacing: 3) {
                Text(connection.name).font(.title2.weight(.semibold))
                Text(verbatim: "\(connection.provider.title) · \(connection.storageName)").foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    StatusIndicator(indicator: status.indicator)
                    Text(status.text).foregroundStyle(.secondary)
                }
                .font(.callout)
            }
        }
    }

    private var disconnected: some View {
        ContentUnavailableView {
            Label("Connect to use files in Finder", systemImage: "externaldrive")
        } description: {
            Text("The drive opens at **\(model.mountLocation(connection).tildePath)**.")
        } actions: {
            VStack(spacing: 14) {
                Button("Connect", systemImage: "externaldrive.connected.to.line.below") {
                    Task { await model.toggle(connection, opensFinder: true) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!model.canConnect(connection))
                Toggle("Connect when UnlocalFS opens", isOn: Binding(
                    get: { connection.connectsAutomatically },
                    set: { model.setConnectsAutomatically($0, for: connection) },
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .foregroundStyle(.secondary)
                .disabled(!model.canEdit(connection))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var logo: some View {
        if connection.provider == .other {
            connection.provider.logo.font(.system(size: 30, weight: .light))
        } else {
            connection.provider.logo.resizable().scaledToFit()
        }
    }
}
