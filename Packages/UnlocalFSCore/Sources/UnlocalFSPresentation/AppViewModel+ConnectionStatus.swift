import Foundation
import UnlocalFSDomain

public struct MenuBarSpeed: Equatable, Sendable {
    public enum Direction: Sendable { case upload, download }
    public let direction: Direction
    public let bytesPerSecond: Int64
}

public extension AppViewModel {
    var menuBarSpeeds: [MenuBarSpeed] {
        var upload = 0.0
        var download = 0.0
        for (id, status) in statuses where status.isServing {
            guard let latest = speeds[id]?.last else { continue }
            upload += latest.upload > 0 ? latest.upload : status.intervalUploadSpeed
            download += latest.download > 0 ? latest.download : status.intervalDownloadSpeed
        }
        var rates: [MenuBarSpeed] = []
        if let rate = Int64(exactly: upload.rounded()), rate > 0 {
            rates.append(MenuBarSpeed(direction: .upload, bytesPerSecond: rate))
        }
        if let rate = Int64(exactly: download.rounded()), rate > 0 {
            rates.append(MenuBarSpeed(direction: .download, bytesPerSecond: rate))
        }
        return rates
    }

    var activity: Activity {
        if statuses.values.contains(where: { $0.pendingUploads > 0 }) { return .uploading }
        if statuses.values.contains(where: \.isDownloading) { return .downloading }
        return statuses.values.contains(where: \.isMounted) ? .connected : .idle
    }

    func isActive(_ connection: Connection) -> Bool {
        statuses[connection.id]?.isActive == true
    }

    func isDisconnected(_ connection: Connection) -> Bool {
        statuses[connection.id].map { !$0.isActive } ?? false
    }

    func servingStatus(_ connection: Connection) -> MountStatus? {
        guard let status = statuses[connection.id], status.isServing else { return nil }
        return status
    }

    func uploadFailure(_ connection: Connection) -> MountStatus? {
        guard !busy.contains(connection.id), !isOffline(connection),
              let status = servingStatus(connection), status.failedUploads > 0 else { return nil }
        return status
    }

    func problem(_ connection: Connection) -> String? {
        errors[connection.id] ?? statuses[connection.id]?.controlError
    }

    func canToggle(_ connection: Connection) -> Bool {
        !busy.contains(connection.id) && statuses[connection.id] != nil && editor?.id != connection.id
    }

    func canConnect(_ connection: Connection) -> Bool {
        canToggle(connection) && !isActive(connection)
    }

    func canDisconnect(_ connection: Connection) -> Bool {
        canToggle(connection) && isActive(connection) && !needsReconnect(connection)
    }

    func canReconnect(_ connection: Connection) -> Bool {
        canToggle(connection) && needsReconnect(connection)
    }

    var canDisconnectAll: Bool { !disconnectingAll && connections.contains(where: canDisconnect) }

    func canOpen(_ connection: Connection) -> Bool {
        statuses[connection.id]?.isMounted == true && !needsReconnect(connection)
    }

    func canEdit(_ connection: Connection) -> Bool {
        canToggle(connection) && !isActive(connection)
    }

    func driveStatus(_ connection: Connection) -> DriveCondition {
        DriveCondition(
            statuses[connection.id], busy: busy.contains(connection.id), hasError: errors[connection.id] != nil,
            offline: isOffline(connection),
        )
    }

    func needsReconnect(_ connection: Connection) -> Bool {
        statuses[connection.id]?.needsReconnect == true
    }

    func toggleTitle(_ connection: Connection) -> String {
        if needsReconnect(connection) { return String(localized: .reconnect) }
        return isActive(connection) ? String(localized: .disconnect) : String(localized: .connect)
    }

    func uploadsBlockingMessage(_ connection: Connection) -> String {
        canOpen(connection) ? String(localized: .uploadsPendingDriveStaysConnected) : String(localized: .uploadsPendingKeepAppRunning)
    }

    func needsMainWindow(_ connection: Connection) -> Bool {
        serverTrust(for: connection) != nil || disconnectFailure?.id == connection.id || uploadsBlockingDisconnect?.id == connection.id
    }
}
