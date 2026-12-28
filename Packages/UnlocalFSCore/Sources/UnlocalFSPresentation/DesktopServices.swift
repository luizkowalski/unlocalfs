import Foundation
import UnlocalFSDomain

@MainActor public protocol DesktopServices {
    var pinnedDriveIDs: Set<UUID> { get nonmutating set }
    var opensAtLogin: Bool { get }
    var notifiesUploads: Bool { get }
    func renewTransferSleepAssertion()
    func setOpensAtLogin(_ enabled: Bool) throws
    func mountLocation(_ connection: Connection) -> URL
    func openDrive(_ connection: Connection)
    func openLog(_ connection: Connection)
    func copyShareLinks(_ links: [URL])
    func chooseRcloneConfigDestination(for connection: Connection) -> RcloneConfigDestination?
    func notify(id: String, title: String, body: String, fallbackToAlert: Bool)
    func showVersions(_ target: VersionsTarget)
    func announceFinderChange()
}

extension DesktopServices {
    func notify(title: String, body: String, fallbackToAlert: Bool) {
        notify(id: UUID().uuidString, title: title, body: body, fallbackToAlert: fallbackToAlert)
    }
}

public struct RcloneConfigDestination {
    public let url: URL
    public let includesSecrets: Bool

    public init(url: URL, includesSecrets: Bool) {
        self.url = url
        self.includesSecrets = includesSecrets
    }
}
