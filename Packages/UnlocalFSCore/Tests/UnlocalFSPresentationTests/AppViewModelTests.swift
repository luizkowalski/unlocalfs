import Foundation
import Testing
@testable import UnlocalFSDomain
import UnlocalFSInfrastructure
@testable import UnlocalFSPresentation
import UnlocalFSTestSupport

@MainActor final class AppViewModelTests {
    let fixture: ViewModelFixture

    init() throws { fixture = try ViewModelFixture() }

    deinit { fixture.remove() }

    @Test func activatingACheckingDriveDoesNothing() async throws {
        let connection = Connection.s3()
        try fixture.repository.save(connection, credentials: Credentials.s3())
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.activate(connection)

        #expect(desktop.openedDrives.isEmpty)
        #expect(app.problem(connection) == nil)
        #expect(app.driveStatus(connection).text == String(localized: .checking))
    }

    @Test func activatingAnEjectedDriveKeepsItsServiceRunning() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        await app.activate(connection)

        #expect(desktop.openedDrives.isEmpty)
        #expect(app.problem(connection) == nil)
        #expect(app.driveStatus(connection).text == String(localized: .ejected))
        #expect(await fixture.service.status(connection).isRunning)
    }

    @Test func failedActivationShowsTheConnectErrorWithoutOpeningFinder() async throws {
        let connection = Connection.s3()
        try fixture.repository.save(connection, credentials: Credentials.s3())
        try "Connection failed".write(to: fixture.root.appending(path: "test-error"), atomically: true, encoding: .utf8)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        await app.activate(connection)

        #expect(desktop.openedDrives.isEmpty)
        #expect(app.problem(connection)?.contains("Connection failed") == true)
        #expect(!app.isActive(connection))
    }

    @Test func automaticConnectSavesAndKeepsTheCredentials() throws {
        let connection = Connection.s3()
        let credentials = Credentials.s3()
        try fixture.repository.save(connection, credentials: credentials)
        let app = fixture.app()

        app.setConnectsAutomatically(true, for: connection)

        #expect(app.connections.map(\.connectsAutomatically) == [true])
        #expect(try fixture.repository.all() == app.connections)
        #expect(try fixture.repository.credentials(for: connection.id) == credentials)
    }

    @Test func deletingADriveOnlyChangesSelectionWhenTheSelectedDriveIsDeleted() async throws {
        let first = Connection.s3 { $0.name = "First" }
        let second = Connection.s3 { $0.name = "Second" }
        let third = Connection.s3 { $0.name = "Third" }
        let fourth = Connection.s3 { $0.name = "Fourth" }
        for connection in [first, second, third, fourth] { try fixture.repository.save(connection, credentials: Credentials()) }
        let app = fixture.app()
        #expect(app.selection == .drive(first.id))

        app.selection = .traffic
        await app.delete(second)
        #expect(app.selection == .traffic)
        #expect(app.selected == nil)

        app.selection = .drive(third.id)
        await app.delete(fourth)
        #expect(app.selected == third)

        await app.delete(third)
        #expect(app.selected == first)
    }

    @Test func pinsFollowTheSavedDriveAcrossRenamesAndRelaunches() async throws {
        var drive = Connection.s3(name: "Media")
        try fixture.repository.save(drive, credentials: .s3())
        let desktop = TestDesktopServices(paths: fixture.paths)
        fixture.app(desktop: desktop).togglePin(drive)

        drive.name = "Photos"
        try fixture.repository.save(drive)
        var copy = ConnectionDraft(duplicating: drive).connection
        copy.name = "Archive"
        try fixture.repository.save(copy, credentials: .s3())
        let app = fixture.app(desktop: desktop)

        #expect(app.selected == drive)
        #expect(app.visibleConnections == [drive, copy])
        #expect(!app.isPinned(copy))

        await app.delete(drive)
        #expect(!app.isPinned(drive))
        #expect(app.selected == copy)
    }

    @Test func failedDeletionKeepsThePin() async throws {
        let drive = Connection.s3()
        try fixture.serve(drive, queued: 1)
        let app = fixture.app()
        app.togglePin(drive)

        await app.delete(drive)

        #expect(app.alert != nil)
        #expect(app.isPinned(drive))
    }

    @Test func failedUploadsNeedAttentionAndNotifyOnce() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, queued: 1, failed: 1, lastError: "AccessDenied: Access Denied")
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()
        await app.refresh()

        #expect(app.driveStatus(connection).indicator == .attention)
        #expect(app.driveStatus(connection) == .uploadFailed)
        #expect(app.driveStatus(connection).text == String(localized: .uploadNeedsAttention))
        #expect(app.uploadFailure(connection)?.uploadError == "AccessDenied: Access Denied")
        #expect(desktop.notifications.map(\.id) == ["uploads-failed-\(connection.id)"])
        #expect(desktop.notifications.map(\.title) == [String(localized: .uploadsFailed("My files"))])
        #expect(desktop.notifications.map(\.body) == [String(localized: .uploadsFailedReason("AccessDenied: Access Denied"))])

        await app.disconnect(connection)
        #expect(app.problem(connection) != nil)
        #expect(app.uploadFailure(connection)?.uploadError == "AccessDenied: Access Denied")

        try fixture.queue()
        await app.refresh()

        #expect(app.uploadFailure(connection) == nil)
    }

    @Test func failedUploadsWithoutAReasonStillNeedAttention() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, failed: 1)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()

        #expect(try #require(app.uploadFailure(connection)).uploadError == nil)
        #expect(desktop.notifications.map(\.body) == [String(localized: .uploadsFailedBody)])
    }

    @Test func pendingUploadsExplainBlockedDisconnectAndNotifyWhenFinished() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, queued: 1, cached: 2048)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()

        #expect(app.driveStatus(connection).indicator == .idle)
        #expect(app.driveStatus(connection).text == String(localized: .uploadsPending(1)))
        #expect(app.servingStatus(connection)?.bytesCached == 2048)
        #expect(!app.isShowingUploadsBlockingDisconnect)
        #expect(desktop.notifications.isEmpty)

        await app.disconnect(connection)

        #expect(app.problem(connection) == nil)
        #expect(await fixture.service.status(connection).isRunning)
        #expect(app.uploadsBlockingDisconnect == connection)
        #expect(app.uploadsBlockingMessage(connection) == String(localized: .uploadsPendingKeepAppRunning))
        #expect(app.needsMainWindow(connection))

        app.isShowingUploadsBlockingDisconnect = false
        #expect(!app.needsMainWindow(connection))
        try fixture.serve(connection)
        await app.refresh()
        await app.refresh()

        #expect(desktop.notifications.map(\.id) == ["uploads-\(connection.id)"])
        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading(connection.name))])
        #expect(desktop.notifications.map(\.body) == [String(localized: .canDisconnectDrive(connection.name))])
        #expect(await fixture.service.status(connection).isRunning)
    }

    @Test func uploadsInProgressAreNotReportedAsFailed() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, queued: 3)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()
        #expect(app.driveStatus(connection) == .uploading(count: 3, isMounted: false))

        try fixture.queue(#"{"name":"a.dmg","id":1,"size":4096,"expiry":-1,"tries":1,"uploading":true}"#)
        await app.refresh()

        #expect(app.driveStatus(connection).text == String(localized: .uploadsPending(1)))
        #expect(desktop.notifications.isEmpty)
    }

    @Test func onlyAnActiveDriveShowsTheNetworkIsUnavailable() async throws {
        let connection = Connection.s3()
        let stopped = Connection.s3()
        try ConnectionStore(url: fixture.paths.config).save(stopped)
        try fixture.serve(connection, queued: 1, failed: 1)
        let app = fixture.app()

        await app.networkChanged(available: false)

        #expect(app.isOffline(connection))
        #expect(app.driveStatus(connection).indicator == .attention)
        #expect(app.driveStatus(connection).text == String(localized: .networkUnavailable))
        #expect(!app.isOffline(stopped))
        #expect(app.driveStatus(stopped).text == String(localized: .disconnected))
    }

    @Test func connectAndDisconnectFollowTheConnectionState() async throws {
        let idle = Connection.s3()
        let connected = Connection.s3()
        try ConnectionStore(url: fixture.paths.config).save(idle)
        try fixture.serve(connected)
        let app = fixture.app()
        #expect(!app.isDisconnected(idle))

        await app.refresh()

        #expect(app.isDisconnected(idle))
        #expect(!app.isDisconnected(connected))
        #expect(app.canConnect(idle))
        #expect(!app.canDisconnect(idle))
        #expect(!app.canConnect(connected))
        #expect(app.canDisconnect(connected))
    }

    @Test func driveThatNeedsReconnectCanNeitherConnectNorDisconnect() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection)
        try Data("unavailable".utf8).write(to: fixture.root.appending(path: "vfs-stats.json"))
        let app = fixture.app()

        await app.refresh()

        #expect(app.needsReconnect(connection))
        #expect(!app.canConnect(connection))
        #expect(!app.canDisconnect(connection))
        #expect(app.canReconnect(connection))
        #expect(app.menuSearchResult(matching: connection.name) == connection)
    }

    @Test func disconnectAllDisconnectsTheOtherDrivesAndShowsTheFirstBlockedOne() async throws {
        let blocked = Connection.s3(name: "A blocked drive")
        let alsoBlocked = Connection.s3(name: "B blocked drive")
        let clean = Connection.s3(name: "C clean drive")
        try fixture.serve(blocked, queued: 1)
        try fixture.serve(alsoBlocked, queued: 1)
        try fixture.serveRunning(clean)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        await app.disconnectAll()

        #expect(!app.isActive(clean))
        #expect(app.isActive(alsoBlocked))
        #expect(app.uploadsBlockingDisconnect == blocked)
        #expect(app.selected == blocked)

        try fixture.serve(blocked)
        await app.refresh()

        let finished = [blocked, alsoBlocked].map { String(localized: .finishedUploading($0.name)) }
        #expect(Set(desktop.notifications.map(\.title)) == Set(finished))
    }

    @Test func disconnectAllDisconnectsEveryDriveAtTheSameTime() async throws {
        let overlap = Overlap()
        for name in ["A drive", "B drive"] {
            try fixture.serveRunning(Connection.s3(name: name)) {
                overlap.hold()
                defer { overlap.release() }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
        let app = fixture.app()
        await app.refresh()

        await app.disconnectAll()

        #expect(!app.connections.contains(where: app.isActive))
        #expect(overlap.peak == 2)
    }

    @Test func checkAgainClearsTheErrorAndReloadsTheStatus() async throws {
        let connection = Connection.s3()
        try ConnectionStore(url: fixture.paths.config).save(connection)
        let app = fixture.app()
        await app.refreshFiles(connection)
        #expect(app.problem(connection) != nil)
        #expect(app.driveStatus(connection).text == String(localized: .needsAttention))

        await app.checkAgain(connection)

        #expect(app.problem(connection) == nil)
        #expect(app.driveStatus(connection).text == String(localized: .disconnected))
    }

    @Test func cancellingTheExportWritesNothing() async throws {
        let connection = try fixture.saveEncryptedConnection()
        let app = fixture.app()

        await app.exportRcloneConfig(connection)

        #expect(app.alert == nil)
        #expect(fixture.rcloneCalls.isEmpty)
    }

    @Test(arguments: ["unlocalfs-s3", "unlocalfs"])
    func failedExportKeepsTheDestinationAndShowsAnAlertWithoutSecrets(remote: String) async throws {
        let connection = try fixture.saveEncryptedConnection()
        try remote.write(to: fixture.root.appending(path: "config-error"), atomically: true, encoding: .utf8)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let destination = fixture.root.appending(path: "My files rclone.conf")
        try Data("original".utf8).write(to: destination)
        desktop.rcloneConfigDestination = RcloneConfigDestination(url: destination, includesSecrets: true)
        let app = fixture.app(desktop: desktop)

        await app.exportRcloneConfig(connection)

        let alert = try #require(app.alert?.message)
        #expect(alert.contains("Failed to create \(remote)"))
        #expect(!alert.contains("saved-"))
        #expect(!alert.contains("prepared-password"))
        #expect(try String(contentsOf: destination, encoding: .utf8) == "original")
        let config = try String(contentsOf: fixture.root.appending(path: "export-config"), encoding: .utf8)
        #expect(!FileManager.default.fileExists(atPath: URL(filePath: config).deletingLastPathComponent().path))
    }

    @Test func unencryptedDrivesCannotExportAConfig() async throws {
        let connection = Connection.s3()
        try fixture.repository.save(connection, credentials: Credentials(accessKey: "saved-access", secretKey: "saved-secret"))
        let export = ExportRcloneConfigUseCase(repository: fixture.repository, drives: fixture.service)

        await #expect(throws: AppError.self) {
            try await export.execute(connection, to: fixture.root.appending(path: "My files rclone.conf"), includesSecrets: true)
        }
        #expect(fixture.rcloneCalls.isEmpty)
    }

    @Test func loginFailureKeepsTheSystemStateAndShowsAnError() {
        let desktop = TestDesktopServices(paths: fixture.paths)
        desktop.loginError = AppError("Login registration failed")
        let app = fixture.app(desktop: desktop)

        app.setOpensAtLogin(true)

        #expect(!app.opensAtLogin)
        #expect(app.alert?.message == "Login registration failed")
    }
}
