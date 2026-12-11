import Foundation
import UnlocalFSDomain

extension AppViewModel {
    func notifyFinishedUploads(_ status: MountStatus, for connection: Connection) {
        recordFinishedUploads(status, for: connection)
        guard status.isServing else { return }
        if status.activeUploads == 0 {
            finishUploadRun(status, for: connection)
        } else if desktop.notifiesUploads, let run = uploadRuns[connection.id], run.hasNews {
            let quietly = run.hasNotified
            desktop.notify(
                id: uploadsNotificationID(connection), title: run.summary, body: connection.name, isQuiet: quietly, fallbackToAlert: false,
            )
            uploadRuns[connection.id]?.announce(quietly: quietly)
        }
    }

    private func finishUploadRun(_ status: MountStatus, for connection: Connection) {
        let run = uploadRuns.removeValue(forKey: connection.id)
        let waiting = status.uploadsSettled && waitingToDisconnect.remove(connection.id) != nil
        if let run, desktop.notifiesUploads, run.needsClosingBanner || waiting {
            desktop.notify(
                id: uploadsNotificationID(connection), title: run.summary,
                body: waiting ? String(localized: .canDisconnectDrive(connection.name)) : connection.name,
                fallbackToAlert: false,
            )
        } else if waiting {
            desktop.notify(
                id: uploadsNotificationID(connection), title: String(localized: .finishedUploading(connection.name)),
                body: String(localized: .canDisconnectDrive(connection.name)), fallbackToAlert: false,
            )
        }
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

    private func uploadsNotificationID(_ connection: Connection) -> String { "uploads-\(connection.id)" }
}
