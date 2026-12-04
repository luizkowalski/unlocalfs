import AppKit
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
            notices
            if status != nil {
                ActivityView(connection: connection)
            } else if model.isDisconnected(connection) {
                disconnected
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .inspector(isPresented: $showsInfo) {
            info(status).inspectorColumnWidth(min: 220, ideal: 260, max: 360)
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
            Text("The drive opens at **\(tildePath(model.mountLocation(connection)))**.")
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

    private func info(_ status: MountStatus?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                infoSection("Drive")
                detail("Mount point") { Text(tildePath(model.mountLocation(connection))) }
                Divider()
                detail("Read-only") { connection.readOnly ? Text("On") : Text("Off") }
                Divider()
                if let status {
                    detail("Cache") { cacheUse(status) }
                } else {
                    detail("Cache limit") { Text(connection.cacheLimit, format: .size) }
                }
                Divider()
                detail("Keep free on disk") {
                    connection.minimumFreeSpace > 0
                        ? Text(connection.minimumFreeSpace, format: .size)
                        : Text("Not set")
                }
                infoSection("Storage")
                switch connection.backend {
                case .gcs:
                    bucketDetail
                case .googleDrive:
                    detail("Folder") { Text(connection.storageName) }
                case .s3Compatible:
                    bucketDetail
                    Divider()
                    detail("Endpoint") { copyable(connection.endpoint) }
                    Divider()
                    detail("Region") { connection.region.isEmpty ? Text("Default") : Text(connection.region) }
                    if connection.provider.hasAWSSettings { awsDetails }
                case .sftp:
                    sftpDetails
                }
                Divider()
                detail("Encryption") { connection.encrypted ? Text("On") : Text("Off") }
            }
            .padding(16)
        }
    }

    private func infoSection(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 12)
            .padding(.bottom, 2)
    }

    private func cacheUse(_ status: MountStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: Double(min(status.bytesCached, connection.cacheLimit)), total: Double(connection.cacheLimit))
            Text("\(status.bytesCached, format: .size) of \(connection.cacheLimit, format: .size)").monospacedDigit()
        }
        .help("When the cache is full, the oldest copies are cleared.")
    }

    private var bucketDetail: some View {
        detail("Bucket") { Text(connection.bucketPath) }
    }

    @ViewBuilder private var sftpDetails: some View {
        let sftp = connection.sftp
        let server = "\(sftp.username)@\(sftp.host):\(sftp.port)"
        detail("Server") { copyable(server) }
        Divider()
        detail("Folder") { sftp.remotePath.isEmpty ? Text("Home folder") : Text(verbatim: sftp.remotePath) }
        Divider()
        detail("Sign in with") { Text(sftp.authentication.title) }
    }

    @ViewBuilder private var awsDetails: some View {
        let aws = connection.aws
        Divider()
        detail("Storage class") { Text(aws.storageClass.title) }
        Divider()
        detail("Server-side encryption") {
            if let key = aws.customKMSKey {
                copyable(key)
            } else {
                aws.serverSideEncryption.map { Text($0.title) } ?? Text("Bucket default")
            }
        }
    }

    private func detail(_ label: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            value()
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private func copyable(_ value: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: value).help(value)
            CopyButton(value: value)
        }
    }

    @ViewBuilder private var notices: some View {
        let problem = model.problem(connection)
        let failure = model.uploadFailure(connection)
        let isOffline = model.isOffline(connection)
        let signingIn = model.isSigningIn(connection)
        if problem != nil || failure != nil || isOffline || signingIn {
            FittedScrollView {
                if signingIn {
                    notice("Signing in to Google", systemImage: "person.badge.key") {
                        Text("Finish signing in in your browser.")
                    } actions: {
                        Button("Cancel Sign-In") { model.cancelSignIn(connection) }
                    }
                }
                if let problem {
                    problemNotice(problem)
                }
                if let failure {
                    uploadFailureNotice(failure.uploadError)
                }
                if isOffline {
                    Label("Network unavailable. Cached files are kept.", systemImage: "wifi.slash")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func problemNotice(_ problem: String) -> some View {
        notice("Connection needs attention", systemImage: "exclamationmark.triangle") {
            Text(problem).textSelection(.enabled)
        } actions: {
            if model.needsSignIn(connection) { signInAgainButton }
            Button("Check Again") { Task { await model.checkAgain(connection) } }
        }
    }

    private func uploadFailureNotice(_ error: String?) -> some View {
        notice("Uploads are failing", systemImage: "exclamationmark.triangle") {
            if let error {
                Text(error).textSelection(.enabled)
            } else {
                Text("rclone did not report a reason. The log has the details.")
            }
            Text("UnlocalFS tries again on its own, up to every 5 minutes, while the drive stays connected.")
        } actions: {
            if model.needsSignIn(connection) { signInAgainButton }
            if error == nil {
                Button("Show Log") { model.openLog(connection) }
            }
        }
    }

    private var signInAgainButton: some View {
        GoogleSignInButton(title: Text("Sign In Again…")) { await model.signInAgain(connection) }
    }

    private func notice(
        _ title: LocalizedStringKey, systemImage: String, @ViewBuilder message: () -> some View, @ViewBuilder actions: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Label(title, systemImage: systemImage)
                .font(.headline)
            VStack(alignment: .leading, spacing: 12) { message() }.font(.callout).foregroundStyle(.secondary)
            actions()
            Divider()
        }
    }

    private func tildePath(_ url: URL) -> String {
        (url.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }
}

private struct FittedScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: height)
    }
}

private struct CopyButton: View {
    let value: String
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            copied = true
        } label: {
            Label("Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .labelStyle(.iconOnly)
                .frame(width: 20, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .contentTransition(.symbolEffect(.replace, options: .speed(2.5)))
        .help("Copy")
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1))
            copied = false
        }
    }
}
