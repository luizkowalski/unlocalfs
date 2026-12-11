import Foundation
import UnlocalFSDomain

struct UploadRun {
    private var names: Set<String> = []
    var hasNotified = false

    mutating func add(_ finished: some Sequence<String>) -> Bool {
        let before = names.count
        names.formUnion(finished)
        return names.count > before
    }

    var summary: String {
        switch names.count {
        case 1: String(localized: .finishedUploading(((names.first ?? "") as NSString).lastPathComponent))
        case FinishedUploads.recentLimit...: String(localized: .manyFilesFinishedUploading)
        default: String(localized: .filesFinishedUploading(names.count))
        }
    }
}
