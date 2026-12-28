import AppKit
import OSLog
import ServiceManagement
import UnlocalFSDomain
import UnlocalFSFinderLink
import UnlocalFSInfrastructure
import UnlocalFSPresentation
import UserNotifications

@MainActor struct MacOSDesktopServices: DesktopServices {
    let paths: AppPaths
    let versionsWindows: VersionsWindows
    private let transferSleep = TransferSleepAssertion()

    func renewTransferSleepAssertion() { transferSleep.renew() }

    var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }
    var notifiesUploads: Bool { UserDefaults.standard.object(forKey: AppDelegate.notifiesUploadsKey) as? Bool ?? true }

    var pinnedDriveIDs: Set<UUID> {
        get { Set((UserDefaults.standard.stringArray(forKey: "pinnedDriveIDs") ?? []).compactMap(UUID.init(uuidString:))) }
        nonmutating set { UserDefaults.standard.set(newValue.map(\.uuidString), forKey: "pinnedDriveIDs") }
    }

    func setOpensAtLogin(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    func mountLocation(_ connection: Connection) -> URL { paths.mount(connection) }
    func openDrive(_ connection: Connection) { NSWorkspace.shared.open(paths.mount(connection)) }
    func openLog(_ connection: Connection) { NSWorkspace.shared.open(paths.log(connection)) }

    func copyShareLinks(_ links: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(links.map(\.absoluteString).joined(separator: "\n"), forType: .string)
    }

    func chooseRcloneConfigDestination(for connection: Connection) -> RcloneConfigDestination? {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export rclone Config")
        panel.message = String(localized: "Use this file with rclone to read \(connection.name) without UnlocalFS.")
        panel.nameFieldStringValue = "\(connection.name) rclone.conf"
        let includesSecrets = NSButton(checkboxWithTitle: Self.secretsTitle(for: connection), target: nil, action: nil)
        let caption = NSTextField(wrappingLabelWithString: Self.exportCaption(for: connection))
        caption.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        caption.textColor = .secondaryLabelColor
        caption.preferredMaxLayoutWidth = 360
        let accessory = NSStackView(views: [includesSecrets, caption])
        accessory.orientation = .vertical
        accessory.alignment = .leading
        accessory.edgeInsets = NSEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
        accessory.setFrameSize(accessory.fittingSize)
        panel.accessoryView = accessory
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return RcloneConfigDestination(url: url, includesSecrets: includesSecrets.state == .on)
    }

    private static func secretsTitle(for connection: Connection) -> String {
        switch connection.backend {
        case .s3Compatible: String(localized: "Include keys and password")
        case .sftp: String(localized: "Include saved passwords")
        case .gcs where connection.usesGoogleSignIn, .googleDrive: String(localized: "Include Google sign-in")
        case .gcs: String(localized: "Include service-account key")
        }
    }

    private static func exportCaption(for connection: Connection) -> String {
        switch connection.backend {
        case .s3Compatible:
            return String(localized: "Anyone with the file can read this drive. The password is only obscured, not encrypted.")
        case .gcs:
            return connection.usesGoogleSignIn
                ? String(localized: "Anyone with the file can read this drive with your Google account. The password is only obscured, not encrypted.")
                : String(localized: "Anyone with the file can read this drive and use its service-account key. The password is only obscured, not encrypted.")
        case .googleDrive:
            return String(
                localized: """
                Anyone with the file can read this drive with your Google account. Without the sign-in, the file still holds the UnlocalFS \
                Google client; run rclone config reconnect on the other Mac. The password is only obscured, not encrypted.
                """,
            )
        case .sftp:
            return connection.sftp.authentication == .agent
                ? String(
                    localized: """
                    Anyone with the file can read this drive. Passwords are only obscured, not encrypted. The file points to your \
                    trusted-hosts file and needs a running ssh-agent. Copy the trusted-hosts file to the other Mac and adjust the path.
                    """,
                )
                : String(
                    localized: """
                    Anyone with the file can read this drive. Passwords are only obscured, not encrypted. The file points to your \
                    trusted-hosts file and private key file. Copy them to the other Mac and adjust the paths.
                    """,
                )
        }
    }

    func showVersions(_ target: VersionsTarget) {
        versionsWindows.show(target)
    }

    func announceFinderChange() {
        FinderSyncPort.announceChange()
    }

    func notify(id: String, title: String, body: String, fallbackToAlert: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        Task {
            let center = UNUserNotificationCenter.current()
            do {
                if try await Self.isAuthorized(center) {
                    try await center.add(request)
                    return
                }
            } catch {
                Logger().error("Could not show a notification: \(error, privacy: .public)")
            }
            if fallbackToAlert {
                NSApp.activate()
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = body
                alert.runModal()
            }
        }
    }

    private static func isAuthorized(_ center: UNUserNotificationCenter) async throws -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: try await center.requestAuthorization(options: [.alert])
        case .authorized, .provisional: true
        default: false
        }
    }
}

final class ForegroundNotifications: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
