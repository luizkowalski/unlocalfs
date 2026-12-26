import Foundation
import UnlocalFSDomain

extension ControlSnapshot {
    var activity: [FileActivity] {
        let active = activeFiles
        let finishedFiles = finished
            .filter { $0.error.isEmpty && ($0.isUpload || $0.bytes >= $0.size) }
            .map {
                FileActivity(path: $0.name, size: $0.size, state: $0.isUpload ? .uploaded($0.completedAt) : .downloaded($0.completedAt), bytesTransferred: $0.bytes)
            }
        let activeIDs = Set(active.map(\.id))
        let latestFinished = Dictionary(finishedFiles.map { ($0.id, $0) }) { _, later in later }.values.filter { !activeIDs.contains($0.id) }
        return active + latestFinished
    }

    private var activeFiles: [FileActivity] {
        let queuedPaths = Set(queue.map(\.name))
        let uploadErrors = Dictionary(finished.filter { $0.isUpload && !$0.error.isEmpty }.map { ($0.name, $0.error) }) { _, later in later }
        let queued = queue.map { item in
            let state: FileActivity.State = item.uploading ? .uploading : item.hasFailedAttempt ? .failed(nextAttempt: .now + item.expiry) : .queued
            let transfer = item.uploading ? transfers.first { $0.isUpload && $0.name == item.name } : nil
            return FileActivity(
                path: item.name, size: item.size, state: state, bytesTransferred: transfer?.bytes,
                uploadError: item.hasFailedAttempt ? uploadErrors[item.name] : nil,
            )
        }
        let transferring = transfers.filter { !$0.isUpload || !queuedPaths.contains($0.name) }.map {
            FileActivity(path: $0.name, size: $0.size, state: $0.isUpload ? .uploading : .downloading, bytesTransferred: $0.bytes)
        }
        return queued + transferring
    }
}
