import Foundation
import UnlocalFSDomain

extension AppViewModel {
    func notifyFinishedUploads(_ status: MountStatus, for connection: Connection) {
        recordFinishedUploads(status, for: connection)
        guard status.isServing, status.activeUploads == 0 else { return }
        let run = uploadRuns.removeValue(forKey: connection.id)
        let waiting = status.uploadsSettled && waitingToDisconnect.remove(connection.id) != nil
        let summary = desktop.notifiesUploads ? run?.summary : nil
        guard waiting || summary != nil else { return }
        desktop.notify(
            id: "uploads-\(connection.id)", title: summary ?? String(localized: .finishedUploading(connection.name)),
            body: waiting ? String(localized: .canDisconnectDrive(connection.name)) : connection.name, fallbackToAlert: false,
        )
    }

    private func recordFinishedUploads(_ status: MountStatus, for connection: Connection) {
        guard status.isServing else {
            if !status.isRunning { forgetUploads(of: connection) }
            return
        }
        let finished = status.finishedUploads
        let seen = finishedUploadsSeen.updateValue(finished.count, forKey: connection.id)
        guard let seen, finished.count > seen else { return }
        uploadRuns[connection.id, default: UploadRun()].add(finished.recentNames.suffix(finished.count - seen))
    }

    private func forgetUploads(of connection: Connection) {
        uploadRuns[connection.id] = nil
        finishedUploadsSeen[connection.id] = nil
        waitingToDisconnect.remove(connection.id)
    }
}
