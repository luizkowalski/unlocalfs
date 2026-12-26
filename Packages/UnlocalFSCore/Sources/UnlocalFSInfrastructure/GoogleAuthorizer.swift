import Foundation
import UnlocalFSDomain

public struct GoogleClient: Sendable {
    public let id: String
    public let secret: String

    public init(id: String, secret: String) {
        self.id = id
        self.secret = secret
    }

    func requireConfigured() throws {
        guard !id.isEmpty, !secret.isEmpty else { throw AppError(String(localized: .googleSignInUnavailable)) }
    }
}

actor GoogleAuthorizer {
    private static let signInTimeout = Duration.seconds(300)
    private static let tokenStart = "Paste the following into your remote machine --->\n"
    private static let tokenEnd = "\n<---End paste"
    private static let driveAbout = URL(string: "https://www.googleapis.com/drive/v3/about?fields=user(permissionId)")!

    private let rclone: Rclone
    private let client: GoogleClient
    private var runs: Set<Task<Data, any Error>> = []

    init(rclone: Rclone, client: GoogleClient) {
        self.rclone = rclone
        self.client = client
    }

    func signIn(for backend: Backend) async throws -> GoogleSignIn {
        try client.requireConfigured()
        guard runs.isEmpty else { throw AppError(String(localized: .googleSignInInProgress)) }
        let page = Bundle.module.url(forResource: "GoogleSignIn", withExtension: "html")!.path
        let prefix = "RCLONE_\(backend.rcloneType.uppercased())_"
        var variables = [prefix + "CLIENT_ID": client.id, prefix + "CLIENT_SECRET": client.secret]
        if backend == .googleDrive { variables[prefix + "SCOPE"] = RcloneRemote.driveScope }
        let run = Task { [rclone, variables] in
            try await rclone.run(
                ["authorize", backend.rcloneType, "--template", page, "--config", "/dev/null"],
                variables: variables, timeout: Self.signInTimeout,
            )
        }
        runs.insert(run)
        defer { runs.remove(run) }
        let output: Data
        do {
            output = try await withTaskCancellationHandler { try await run.value } onCancel: { run.cancel() }
        } catch let error as AppError {
            let reason = error.localizedDescription.components(separatedBy: "Fatal error: ").last!
            throw AppError(reason.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let text = String(decoding: output, as: UTF8.self)
        guard let start = text.range(of: Self.tokenStart), let end = text.range(of: Self.tokenEnd, range: start.upperBound ..< text.endIndex),
              let token = GoogleToken(json: String(text[start.upperBound ..< end.lowerBound]))
        else { throw AppError(String(localized: .googleSignInFailed)) }
        guard backend == .googleDrive else { return GoogleSignIn(token: token.json) }
        return try await GoogleSignIn(token: token.json, accountID: driveAccountID(accessToken: token.accessToken))
    }

    func stop() async {
        for run in runs {
            run.cancel()
            _ = await run.result
        }
    }

    private func driveAccountID(accessToken: String) async throws -> String {
        var request = URLRequest(url: Self.driveAbout)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let about = try? JSONDecoder().decode(DriveAbout.self, from: data),
              !about.user.permissionId.isEmpty
        else { throw AppError(String(localized: .googleSignInFailed)) }
        return about.user.permissionId
    }
}

private struct DriveAbout: Decodable {
    struct User: Decodable { let permissionId: String }
    let user: User
}
