import Foundation
import UnlocalFSDomain

struct FinishedUploadCounter {
    private var counted: Set<FinishedTransfer> = []
    private var total = FinishedUploads()

    mutating func read(_ snapshot: ControlSnapshot) -> FinishedUploads {
        let uploads = snapshot.finished.filter(\.isFinishedUpload)
        let new = uploads.filter { !counted.contains($0) }
        counted = Set(uploads)
        total.count += new.count
        if let latest = new.last { total.lastName = (latest.name as NSString).lastPathComponent }
        return total
    }
}

extension FinishedTransfer {
    var isFinishedUpload: Bool { isUpload && !isServerSide && error.isEmpty && !isMacMetadata }

    private var isMacMetadata: Bool {
        let file = (name as NSString).lastPathComponent
        return file == ".DS_Store" || file.hasPrefix("._")
    }
}

extension MountService {
    func countFinishedUploads(_ snapshot: ControlSnapshot, for connection: Connection) -> FinishedUploads {
        var counter = finishedUploadCounters[connection.id, default: FinishedUploadCounter()]
        defer { finishedUploadCounters[connection.id] = counter }
        return counter.read(snapshot)
    }
}
