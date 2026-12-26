import Foundation

public struct Connection: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name = ""
    public var provider = Provider.other
    public var endpoint = ""
    public var region = "auto"
    public var bucket = ""
    public var folder = ""
    public var cacheLimit: Int64 = 1_000_000_000
    public var minimumFreeSpace: Int64 = 0
    public var bandwidthLimit: Int64 = 0
    public var transfers = 4
    public var connectsAutomatically = false
    public var readOnly = false
    public var prefersUploadTimes = false
    public var multiThreadUploads = false
    public var encrypted = false
    public var sftp = SFTPSettings()
    public var aws = AWSSettings()
    public var gcs = GCSSettings()

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        provider = try container.decode(Provider.self, forKey: .provider)
        endpoint = try container.decode(String.self, forKey: .endpoint)
        region = try container.decode(String.self, forKey: .region)
        bucket = try container.decode(String.self, forKey: .bucket)
        folder = try container.decodeIfPresent(String.self, forKey: .folder) ?? folder
        cacheLimit = try container.decodeIfPresent(Int64.self, forKey: .cacheLimit) ?? cacheLimit
        minimumFreeSpace = try container.decodeIfPresent(Int64.self, forKey: .minimumFreeSpace) ?? minimumFreeSpace
        bandwidthLimit = try container.decodeIfPresent(Int64.self, forKey: .bandwidthLimit) ?? bandwidthLimit
        transfers = try container.decodeIfPresent(Int.self, forKey: .transfers) ?? transfers
        readOnly = try container.decodeIfPresent(Bool.self, forKey: .readOnly) ?? readOnly
        prefersUploadTimes = try container.decodeIfPresent(Bool.self, forKey: .prefersUploadTimes) ?? prefersUploadTimes
        multiThreadUploads = try container.decodeIfPresent(Bool.self, forKey: .multiThreadUploads) ?? multiThreadUploads
        encrypted = try container.decodeIfPresent(Bool.self, forKey: .encrypted) ?? encrypted
        connectsAutomatically = try container.decodeIfPresent(Bool.self, forKey: .connectsAutomatically) ?? connectsAutomatically
        sftp = try container.decodeIfPresent(SFTPSettings.self, forKey: .sftp) ?? sftp
        aws = try container.decodeIfPresent(AWSSettings.self, forKey: .aws) ?? aws
        gcs = try container.decodeIfPresent(GCSSettings.self, forKey: .gcs) ?? GCSSettings(authentication: .serviceAccount)
    }

    public var backend: Backend { provider.backend }

    public var usesUploadTimes: Bool { backend.supportsUploadTimes && (readOnly || prefersUploadTimes) }

    public var usesGoogleSignIn: Bool {
        switch backend {
        case .googleDrive: true
        case .gcs: gcs.authentication == .googleAccount
        case .s3Compatible, .sftp: false
        }
    }

    public var exportsRcloneConfig: Bool { encrypted }

    public var shareLinkRefusal: String? {
        if !backend.supportsShareLinks { return String(localized: .linksUnavailable(provider.title)) }
        if encrypted { return String(localized: .linksUnavailableEncrypted) }
        return nil
    }

    public var versionsRefusal: String? {
        backend.supportsVersions ? nil : String(localized: .versionsUnavailable(provider.title))
    }

    public var versionRestoreRefusal: String? {
        versionsRefusal ?? serverCopyRefusal
    }

    public var serverCopyRefusal: String? {
        if !backend.supportsServerCopy { return String(localized: .serverCopyUnavailable(provider.title)) }
        if readOnly { return String(localized: .driveIsReadOnly) }
        return nil
    }

    public var bucketPath: String { folder.isEmpty ? bucket : "\(bucket)/\(folder)" }

    public var storageName: String {
        switch backend {
        case .s3Compatible, .gcs: bucket
        case .googleDrive: folder.isEmpty ? String(localized: .myDrive) : folder
        case .sftp: sftp.host
        }
    }

    public func shouldConnectAutomatically(status: MountStatus) -> Bool {
        connectsAutomatically && !status.isActive
    }

    private static let forbiddenNameCharacters = CharacterSet(charactersIn: "/:").union(.controlCharacters)

    public func validate() -> ValidationResult {
        var result = ValidationResult()
        result.check(!name.isBlank, field: .name, message: String(localized: .nameEmpty))
        result.check(
            name != "." && name != ".." && name.rangeOfCharacter(from: Self.forbiddenNameCharacters) == nil,
            field: .name, message: String(localized: .nameHasForbiddenCharacters),
        )
        result.check(name.utf8.count <= 120, field: .name, message: String(localized: .nameTooLong))
        switch backend {
        case .s3Compatible:
            result.issues += validateEndpoint().issues + validateBucket().issues
            if provider.hasAWSSettings { result.issues += aws.validate().issues }
        case .gcs: result.issues += validateBucket().issues
        case .googleDrive: result.issues += validateFolder().issues
        case .sftp: result.issues += sftp.validate().issues
        }
        return result
    }

    private func validateEndpoint() -> ValidationResult {
        var result = ValidationResult()
        let url = URL(string: endpoint)
        result.check(url?.scheme?.isEmpty == false && url?.host != nil, field: .endpoint, message: String(localized: .endpointInvalidURL))
        let validEndpoint = URLComponents(string: endpoint).map { url in
            ["http", "https"].contains(url.scheme) &&
                url.host?.isEmpty == false && url.user == nil && url.password == nil &&
                url.query == nil && url.fragment == nil && (url.path.isEmpty || url.path == "/")
        } ?? false
        result.check(
            validEndpoint, field: .endpoint,
            message: String(localized: .endpointNotDirect),
        )
        return result
    }

    private func validateBucket() -> ValidationResult {
        var result = ValidationResult()
        result.check(!bucket.isBlank, field: .bucket, message: String(localized: .bucketEmpty))
        result.check(
            bucket != "." && bucket != ".." &&
                bucket.rangeOfCharacter(from: Self.forbiddenNameCharacters.union(.whitespacesAndNewlines)) == nil,
            field: .bucket, message: String(localized: .bucketHasPath),
        )
        result.issues += validateFolder().issues
        return result
    }

    private func validateFolder() -> ValidationResult {
        var result = ValidationResult()
        result.check(
            (folder.isEmpty || folder.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { !["", ".", ".."].contains($0) }) &&
                folder.rangeOfCharacter(from: .controlCharacters) == nil,
            field: .folder, message: String(localized: .folderPathInvalid),
        )
        return result
    }

    public func validate(against connections: [Connection]) -> ValidationResult {
        var result = validate()
        result.check(
            !connections.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }),
            field: .name, message: String(localized: .nameAlreadyExists),
        )
        return result
    }

    public func validate(credentials: Credentials, confirmation: String, against connections: [Connection]) -> ValidationResult {
        var result = validate(against: connections)
        result.issues += credentials.validate(for: self).issues
        if encrypted, !connections.contains(where: { $0.id == id }) {
            result.check(confirmation == credentials.encryptionPassword, field: .confirmation, message: String(localized: .passwordsDoNotMatch))
        }
        return result
    }
}
