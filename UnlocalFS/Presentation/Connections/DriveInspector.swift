import AppKit
import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

struct DriveInspector: View {
    @Environment(AppViewModel.self) private var model
    let connection: Connection
    let status: MountStatus?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                infoSection("Drive")
                detail("Mount point") { Text(model.mountLocation(connection).tildePath) }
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
