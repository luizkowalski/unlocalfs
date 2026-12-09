import Foundation
import Testing
import UnlocalFSDomain
@testable import UnlocalFSInfrastructure
import UnlocalFSTestSupport

@Suite(.timeLimit(.minutes(2))) struct S3DriveTests {
    @Test func driveDownloadsUploadsAndDeletesFiles() async throws {
        try await withS3Drive { drive, bucket in
            try await verifyRoundTrip(drive, storage: bucket, credentials: s3Credentials)
        }
    }

    @Test func openFileKeepsTheDriveConnectedUntilItCloses() async throws {
        try await withS3Drive { drive, bucket in
            try Data("open file".utf8).write(to: bucket.appending(path: "open.txt"))
            try await drive.service.mount(drive.connection, credentials: s3Credentials)
            let file = try FileHandle(forReadingFrom: drive.mounted.appending(path: "open.txt"))
            defer { try? file.close() }

            await #expect(throws: DriveEjectError.self) { try await drive.service.unmount(drive.connection) }
            #expect(await drive.service.status(drive.connection).isMounted)

            try file.close()
            try await drive.service.unmount(drive.connection)
            #expect(await !drive.service.status(drive.connection).isActive)
        }
    }

    @Test func encryptedDriveStoresOnlyCiphertextAndRefusesPlainNames() async throws {
        try await withS3Drive(encrypted: true) { drive, bucket in
            let credentials = try await drive.service.prepareCredentials(
                Credentials(accessKey: "test-key", secretKey: "test-secret", encryptionPassword: "-correct horse "),
            )
            try await drive.service.mount(drive.connection, credentials: credentials)
            try Data("top secret".utf8).write(to: drive.mounted.appending(path: "secret plan.txt"))
            try await drive.waitForUploads()
            try await drive.service.unmount(drive.connection)

            let stored = try FileManager.default.contentsOfDirectory(atPath: bucket.path)
            let object = try #require(stored.first)
            #expect(stored.count == 1)
            #expect(!object.contains("secret"))
            #expect(try !String(decoding: Data(contentsOf: bucket.appending(path: object)), as: UTF8.self).contains("top secret"))

            let config = drive.paths.support.appending(path: "My files rclone.conf")
            try await drive.service.exportRcloneConfig(drive.connection, credentials: credentials, to: config)
            #expect(try await rclone(drive, config, "cat", "unlocalfs:secret plan.txt") == "top secret")

            try FileManager.default.createDirectory(at: bucket.appending(path: "Docs"), withIntermediateDirectories: true)
            try Data("plain".utf8).write(to: bucket.appending(path: "Docs/plain.txt"))
            let unreadable = String(localized: .namesCannotBeDecrypted)
            await #expect { try await drive.service.mount(drive.connection, credentials: credentials) } throws: { $0.localizedDescription == unreadable }
        }
    }

    @Test func uploadedFileGetsAShareLink() async throws {
        try await withS3Drive { drive, _ in
            try await drive.service.mount(drive.connection, credentials: s3Credentials)
            try Data("report".utf8).write(to: drive.mounted.appending(path: "report.txt"))
            try await drive.waitForUploads()

            let link = try await drive.service.shareLink(for: drive.connection, path: "report.txt", expiry: .hour, credentials: s3Credentials)
            #expect(link.path().hasSuffix("/report.txt"))
        }
    }

    @Test(arguments: [false, true])
    func duplicateCopiesFinishedUploadsAndStopDeletesQueuedOnes(encrypted: Bool) async throws {
        try await withS3Drive(encrypted: encrypted) { drive, bucket in
            let credentials = try await drive.service.prepareCredentials(
                Credentials(accessKey: "test-key", secretKey: "test-secret", encryptionPassword: encrypted ? "pw" : ""),
            )
            try await drive.service.mount(drive.connection, credentials: credentials)
            try Data("report".utf8).write(to: drive.mounted.appending(path: "report.txt"))
            try await drive.waitForUploads()
            try Data("draft".utf8).write(to: drive.mounted.appending(path: "draft.txt"))

            await #expect { _ = try await drive.service.duplicate("draft.txt", in: drive.connection) } throws: { error in
                error.localizedDescription == String(localized: .duplicateFileStillUploading)
            }
            await #expect { try await drive.service.deleteFileToStopUpload("report.txt", in: drive.connection) } throws: { error in
                error.localizedDescription == String(localized: .uploadAlreadyFinished("report.txt"))
            }
            try await drive.service.deleteFileToStopUpload("draft.txt", in: drive.connection)
            #expect(try !FileManager.default.contentsOfDirectory(atPath: drive.mounted.path).contains("draft.txt"))
            let uploaded = await drive.service.status(drive.connection).unsavedTraffic.upload
            #expect(try await drive.service.duplicate("report.txt", in: drive.connection) == "report copy.txt")
            #expect(try await drive.service.duplicate("report.txt", in: drive.connection) == "report copy 2.txt")

            try await waitUntil(timeout: .seconds(5)) {
                let listed = try FileManager.default.contentsOfDirectory(atPath: drive.mounted.path)
                return listed.contains("report copy.txt") && listed.contains("report copy 2.txt")
            }
            #expect(try String(contentsOf: drive.mounted.appending(path: "report copy 2.txt"), encoding: .utf8) == "report")
            try await drive.waitForUploads()
            #expect(try FileManager.default.contentsOfDirectory(atPath: bucket.path).count == 3)
            #expect(await drive.service.status(drive.connection).unsavedTraffic.upload == uploaded)
        }
    }

    @Test(arguments: [false, true])
    func cleanupListsUnfinishedUploadsAndKeepsRecentOnes(encrypted: Bool) async throws {
        try await withS3Drive(encrypted: encrypted) { drive, _ in
            let credentials = try await drive.service.prepareCredentials(
                Credentials(accessKey: "test-key", secretKey: "test-secret", encryptionPassword: encrypted ? "pw" : ""),
            )
            try await drive.service.mount(drive.connection, credentials: credentials)
            _ = try await Command.run(URL(filePath: "/usr/bin/curl"), [
                "--fail", "--silent", "--show-error", "--request", "POST", "\(drive.connection.endpoint)/my-bucket/big.bin?uploads",
                "--aws-sigv4", "aws:amz:us-east-1:s3", "--user", "test-key:test-secret",
            ])

            let uploads = try await drive.service.unfinishedUploads(in: drive.connection)
            try #require(uploads.map(\.key) == ["big.bin"])
            try await drive.service.removeAbandonedUploads(in: drive.connection)
            #expect(try await drive.service.unfinishedUploads(in: drive.connection) == uploads)
            try await drive.service.unmount(drive.connection)
        }
    }

    @Test func duplicatesInFlightKeepTheirNamesApartAndBlockDisconnect() async throws {
        try await withS3Drive { drive, bucket in
            try Data("report".utf8).write(to: bucket.appending(path: "report.txt"))
            try await drive.service.mount(drive.connection, credentials: s3Credentials)
            let hold = drive.paths.support.appending(path: "hold")
            let entered = drive.paths.support.appending(path: "entered")
            let reserved = drive.paths.support.appending(path: "reserved")
            let socket = drive.paths.socket(drive.connection)
            let rclone = socket.deletingLastPathComponent().appending(path: "rclone.sock")
            try FileManager.default.moveItem(at: socket, to: rclone)
            let slowCopies = try ControlServer(at: socket) { request in
                if request.method == "operations/copyfile", FileManager.default.fileExists(atPath: hold.path) {
                    FileManager.default.createFile(atPath: entered.path, contents: Data())
                    try await Task.sleep(for: .seconds(2))
                }
                if request.method == "operations/stat", FileManager.default.fileExists(atPath: entered.path) {
                    FileManager.default.createFile(atPath: reserved.path, contents: Data())
                }
                return try await String(decoding: ControlSocket.post(rclone, request.method, body: request.body, timeout: .seconds(10)), as: UTF8.self)
            }
            defer { slowCopies.stop() }
            let service = drive.service
            let connection = drive.connection

            try Data().write(to: hold)
            let first = Task { try await service.duplicate("report.txt", in: connection) }
            try await waitUntil { FileManager.default.fileExists(atPath: entered.path) }
            await #expect { try await service.unmount(connection) } throws: { error in
                error.localizedDescription == String(localized: .copyInProgress)
            }
            let second = Task { try await service.duplicate("report.txt", in: connection) }
            try await waitUntil { FileManager.default.fileExists(atPath: reserved.path) }
            try FileManager.default.removeItem(at: hold)
            #expect(try await [first.value, second.value] == ["report copy.txt", "report copy 2.txt"])

            await #expect(throws: AppError.self) { _ = try await service.duplicate("missing.txt", in: connection) }
            try await service.unmount(connection)
        }
    }

    @Test func onlyAmazonS3DrivesExportStorageClassAndEncryption() async throws {
        let key = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
        var amazon = Connection.s3 { $0.provider = .aws }
        let defaults = amazon
        amazon.aws.storageClass = .standardInfrequentAccess
        amazon.aws.serverSideEncryption = .kms
        amazon.aws.kmsKeyID = key
        var leftoverKey = amazon
        leftoverKey.aws.serverSideEncryption = .s3Managed
        var minio = amazon
        minio.provider = .minio
        try await withOfflineDrive(Connection.s3()) { drive in
            func exported(_ connection: Connection) async throws -> [String: String] {
                let config = drive.paths.config.deletingLastPathComponent().appending(path: "\(UUID()).conf")
                try await drive.service.exportRcloneConfig(connection, credentials: nil, to: config)
                let options = try await dump(drive, config)["unlocalfs-s3"] ?? [:]
                return options.filter { ["storage_class", "server_side_encryption", "sse_kms_key_id"].contains($0.key) }
            }
            var exports: [[String: String]] = []
            for connection in [amazon, leftoverKey, minio, defaults] { try await exports.append(exported(connection)) }
            #expect(exports == [
                ["storage_class": "STANDARD_IA", "server_side_encryption": "aws:kms", "sse_kms_key_id": key],
                ["storage_class": "STANDARD_IA", "server_side_encryption": "AES256"],
                [:],
                [:],
            ])
        }
    }
}
