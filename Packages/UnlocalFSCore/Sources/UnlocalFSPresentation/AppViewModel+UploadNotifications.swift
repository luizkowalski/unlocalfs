import Foundation
import UnlocalFSDomain

extension AppViewModel {
    func notifyFinishedUploads(_ status: MountStatus, for connection: Connection) {
        let id = "uploads-\(connection.id)"
        let grew = recordFinishedUploads(status, for: connection)
        if status.uploadsSettled {
            let run = uploadRuns.removeValue(forKey: connection.id)
            let waiting = waitingToDisconnect.remove(connection.id) != nil
            if let run, desktop.notifiesUploads {
                desktop.notify(
                    id: id, title: run.summary, body: String(localized: .canDisconnectDrive(connection.name)), isQuiet: !waiting, fallbackToAlert: false,
                )
            } else if waiting {
                desktop.notify(
                    id: id, title: String(localized: .finishedUploading(connection.name)), body: String(localized: .canDisconnectNow), fallbackToAlert: false,
                )
            }
        } else if grew, desktop.notifiesUploads, var run = uploadRuns[connection.id] {
            desktop.notify(id: id, title: run.summary, body: connection.name, isQuiet: run.hasNotified, fallbackToAlert: false)
            run.hasNotified = true
            uploadRuns[connection.id] = run
        }
    }

    private func recordFinishedUploads(_ status: MountStatus, for connection: Connection) -> Bool {
        guard status.isServing else {
            uploadRuns[connection.id] = nil
            return false
        }
        let finished = status.finishedUploads
        let seen = finishedUploadsSeen.updateValue(finished.count, forKey: connection.id)
        guard let seen, finished.count > seen else { return false }
        uploadRuns[connection.id, default: UploadRun()].add(finished.count - seen, lastName: finished.lastName)
        return true
    }
}
