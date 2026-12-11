import Foundation
import UnlocalFSDomain

struct UploadRun {
    private var names: Set<String> = []
    private var announced = 0
    private var lastWasBanner = false

    var hasNotified: Bool { announced > 0 }
    var hasNews: Bool { names.count > announced }
    var needsClosingBanner: Bool { hasNews || !lastWasBanner }

    mutating func add(_ finished: some Sequence<String>) { names.formUnion(finished) }
    mutating func announce(quietly: Bool) {
        announced = names.count
        lastWasBanner = !quietly
    }

    var summary: String {
        switch names.count {
        case 1: String(localized: .finishedUploading(((names.first ?? "") as NSString).lastPathComponent))
        case FinishedUploads.recentLimit...: String(localized: .manyFilesFinishedUploading)
        default: String(localized: .filesFinishedUploading(names.count))
        }
    }
}
