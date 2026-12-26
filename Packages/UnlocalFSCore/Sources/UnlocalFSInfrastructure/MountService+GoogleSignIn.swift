import Foundation
import UnlocalFSDomain

public extension MountService {
    nonisolated func signInWithGoogle(for backend: Backend) async throws -> GoogleSignIn { try await googleAuthorizer.signIn(for: backend) }
    nonisolated func stopSignIns() async { await googleAuthorizer.stop() }

    func applyGoogleSignIn(_ connection: Connection, credentials: Credentials) async throws {
        let storage = try await remote(for: connection, credentials: credentials).storageRemote
        do {
            _ = try await control(connection, "config/update", body: JSONEncoder().encode(storage))
            for upload in try await control(UploadQueue.self, connection, "vfs/queue").queue where upload.hasFailedAttempt {
                _ = try? await control(connection, "vfs/queue-set-expiry", ["id": "\(upload.id)", "expiry": "0"])
            }
        } catch {
            throw credentials.redacted(error)
        }
    }

    internal func isRevokedGrant(_ connection: Connection, error message: String?) -> Bool {
        connection.usesGoogleSignIn && message?.contains("invalid_grant") == true
    }
}
