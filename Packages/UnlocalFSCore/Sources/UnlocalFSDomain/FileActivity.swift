import Foundation

public struct FileActivity: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case queued, uploading, downloading
        case failed(nextAttempt: Date)
        case uploaded(Date), downloaded(Date)
    }

    public let path: String
    public let size: Int64
    public let state: State
    public let bytesTransferred: Int64?
    public let uploadError: String?

    public init(path: String, size: Int64, state: State, bytesTransferred: Int64?, uploadError: String? = nil) {
        self.path = path
        self.size = size
        self.state = state
        self.bytesTransferred = bytesTransferred
        self.uploadError = uploadError
    }

    public var id: String { isUpload ? "upload:\(path)" : "download:\(path)" }

    public var isUpload: Bool {
        switch state {
        case .queued, .uploading, .failed, .uploaded: true
        case .downloading, .downloaded: false
        }
    }

    public var finishedAt: Date? {
        switch state {
        case let .uploaded(date), let .downloaded(date): date
        case .queued, .uploading, .failed, .downloading: nil
        }
    }
}
