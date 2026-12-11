import Foundation

struct UploadRun {
    private static let manyFiles = 100
    private(set) var count = 0
    private var lastName = ""
    var hasNotified = false

    mutating func add(_ finished: Int, lastName: String) {
        count += finished
        self.lastName = lastName
    }

    var summary: String {
        switch count {
        case 1: String(localized: .finishedUploading(lastName))
        case Self.manyFiles...: String(localized: .manyFilesFinishedUploading)
        default: String(localized: .filesFinishedUploading(count))
        }
    }
}
