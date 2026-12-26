import Foundation
import UnlocalFSDomain

struct Rclone {
    let executable: URL
    let helperDirectory: URL

    func environment(_ variables: [String: String] = [:]) -> [String: String] {
        [
            "HOME": URL.homeDirectory.path,
            "PATH": "\(helperDirectory.path):/usr/bin:/bin:/usr/sbin:/sbin",
            "TMPDIR": URL.temporaryDirectory.path,
            "LANG": "en_US.UTF-8",
        ].merging(variables) { _, new in new }
    }

    func run(_ arguments: [String], input: String = "", variables: [String: String] = [:], timeout: Duration = .seconds(30)) async throws -> Data {
        try await Command.run(executable, arguments, input: input, environment: environment(variables), timeout: timeout)
    }

    func run(_ arguments: [String], on remote: RcloneRemote) async throws -> Data {
        do {
            return try await run(arguments + [
                "--config", "/dev/null", "--retries", "1", "--low-level-retries", "1", "--contimeout", "5s", "--timeout", "10s",
            ], variables: remote.environment, timeout: .seconds(20))
        } catch {
            throw (remote.credentials ?? Credentials()).redacted(error)
        }
    }

    func obscure(_ secret: String) async throws -> String {
        guard !secret.isEmpty else { return "" }
        let output = try await run(["obscure", "-", "--config", "/dev/null"], input: secret)
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Credentials {
    func redacted(_ error: any Error) -> AppError {
        var message = error.localizedDescription
        for secret in secrets where !secret.isEmpty {
            message = message.replacingOccurrences(of: secret, with: "[redacted]")
        }
        return AppError(message)
    }
}
