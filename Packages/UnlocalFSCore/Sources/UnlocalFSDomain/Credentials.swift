import Foundation

public struct Credentials: Codable, Equatable, Sendable {
    public var accessKey: String
    public var secretKey: String
    public var sessionToken: String
    public var encryptionPassword: String {
        didSet {
            if encryptionPassword != oldValue { obscuredEncryptionPassword = "" }
        }
    }

    public var obscuredEncryptionPassword = ""
    public var password: String {
        didSet {
            if password != oldValue { obscuredPassword = "" }
        }
    }

    public var obscuredPassword = ""
    public var keyPassphrase: String {
        didSet {
            if keyPassphrase != oldValue { obscuredKeyPassphrase = "" }
        }
    }

    public var obscuredKeyPassphrase = ""
    public var serviceAccountKey: String
    public var serviceAccountEmail: String? { ServiceAccountKey(json: serviceAccountKey)?.email }
    public var googleToken: String
    public var googleAccountID: String
    public var isSignedInToGoogle: Bool { GoogleToken(json: googleToken) != nil }

    public var googleSignIn: GoogleSignIn {
        get { GoogleSignIn(token: googleToken, accountID: googleAccountID) }
        set {
            googleToken = newValue.token
            googleAccountID = newValue.accountID
        }
    }

    public func requireSameGoogleAccount(as signIn: GoogleSignIn) throws {
        guard googleAccountID.isEmpty || googleAccountID == signIn.accountID else { throw GoogleAccountChanged() }
    }

    public var secrets: [String] {
        [
            accessKey, secretKey, sessionToken, encryptionPassword, obscuredEncryptionPassword,
            password, obscuredPassword, keyPassphrase, obscuredKeyPassphrase, serviceAccountKey, googleToken,
        ] + (GoogleToken(json: googleToken).map { [$0.accessToken, $0.refreshToken] } ?? [])
    }

    public init(
        accessKey: String = "", secretKey: String = "", sessionToken: String = "", encryptionPassword: String = "",
        password: String = "", keyPassphrase: String = "", serviceAccountKey: String = "", googleToken: String = "", googleAccountID: String = "",
    ) {
        self.accessKey = accessKey
        self.secretKey = secretKey
        self.sessionToken = sessionToken
        self.encryptionPassword = encryptionPassword
        self.password = password
        self.keyPassphrase = keyPassphrase
        self.serviceAccountKey = serviceAccountKey
        self.googleToken = googleToken
        self.googleAccountID = googleAccountID
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessKey = try container.decode(String.self, forKey: .accessKey)
        secretKey = try container.decode(String.self, forKey: .secretKey)
        sessionToken = try container.decode(String.self, forKey: .sessionToken)
        encryptionPassword = try container.decodeIfPresent(String.self, forKey: .encryptionPassword) ?? ""
        obscuredEncryptionPassword = try container.decodeIfPresent(String.self, forKey: .obscuredEncryptionPassword) ?? ""
        password = try container.decodeIfPresent(String.self, forKey: .password) ?? ""
        obscuredPassword = try container.decodeIfPresent(String.self, forKey: .obscuredPassword) ?? ""
        keyPassphrase = try container.decodeIfPresent(String.self, forKey: .keyPassphrase) ?? ""
        obscuredKeyPassphrase = try container.decodeIfPresent(String.self, forKey: .obscuredKeyPassphrase) ?? ""
        serviceAccountKey = try container.decodeIfPresent(String.self, forKey: .serviceAccountKey) ?? ""
        googleToken = try container.decodeIfPresent(String.self, forKey: .googleToken) ?? ""
        googleAccountID = try container.decodeIfPresent(String.self, forKey: .googleAccountID) ?? ""
    }

    public func pruned(for connection: Connection) -> Credentials {
        var credentials = self
        switch connection.backend {
        case .s3Compatible:
            credentials.password = ""
            credentials.keyPassphrase = ""
            credentials.serviceAccountKey = ""
            credentials.googleSignIn = GoogleSignIn()
        case .sftp:
            credentials.accessKey = ""
            credentials.secretKey = ""
            credentials.sessionToken = ""
            credentials.serviceAccountKey = ""
            credentials.googleSignIn = GoogleSignIn()
            if connection.sftp.authentication != .password { credentials.password = "" }
            if connection.sftp.authentication != .privateKey { credentials.keyPassphrase = "" }
        case .gcs, .googleDrive:
            credentials.accessKey = ""
            credentials.secretKey = ""
            credentials.sessionToken = ""
            credentials.password = ""
            credentials.keyPassphrase = ""
            if connection.usesGoogleSignIn {
                credentials.serviceAccountKey = ""
            } else {
                credentials.googleSignIn = GoogleSignIn()
            }
        }
        return credentials
    }

    public func validate(for connection: Connection) -> ValidationResult {
        var result = ValidationResult()
        switch connection.backend {
        case .s3Compatible:
            result.check(!accessKey.isBlank, field: .accessKey, message: String(localized: .accessKeyEmpty))
            result.check(!secretKey.isBlank, field: .secretKey, message: String(localized: .secretKeyEmpty))
        case .sftp:
            result.check(
                connection.sftp.authentication != .password || !password.isEmpty,
                field: .password, message: String(localized: .passwordEmpty),
            )
        case .gcs, .googleDrive:
            if connection.usesGoogleSignIn {
                result.check(isSignedInToGoogle, field: .googleAccount, message: String(localized: .signInWithGoogleFirst))
            } else {
                result.check(!serviceAccountKey.isBlank, field: .serviceAccountKey, message: String(localized: .importServiceAccountKey))
            }
        }
        if connection.encrypted {
            result.check(!encryptionPassword.isBlank, field: .encryptionPassword, message: String(localized: .encryptionPasswordEmpty))
        }
        return result
    }
}
