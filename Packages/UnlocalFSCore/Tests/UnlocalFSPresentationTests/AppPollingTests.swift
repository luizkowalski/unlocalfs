import Foundation
import Synchronization
import Testing
@testable import UnlocalFSDomain
import UnlocalFSInfrastructure
@testable import UnlocalFSPresentation
import UnlocalFSTestSupport

@MainActor @Suite(.timeLimit(.minutes(1))) final class AppPollingTests {
    let fixture: ViewModelFixture

    init() throws { fixture = try ViewModelFixture() }

    deinit { fixture.remove() }

    @Test func drivesAreCheckedEverySecondWhileFilesMove() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, queued: 1)
        let app = fixture.app()
        #expect(app.pollInterval == .seconds(3))

        await app.refresh()
        #expect(app.pollInterval == .seconds(1))

        try fixture.serve(connection, downloading: true)
        await app.refresh()
        #expect(app.pollInterval == .seconds(1))

        try fixture.serve(connection, failed: 1)
        await app.refresh()
        #expect(app.pollInterval == .seconds(3))
    }

    @Test func onlyNewOrProgressingTransfersRenewSleepProtection() async throws {
        let upload = Connection.s3(name: "Upload")
        let download = Connection.s3(name: "Download")
        let bytes = Mutex(1)
        try fixture.serve(upload) { _ in
            let count = bytes.withLock { $0 }
            guard count > 0 else { return Self.connected }
            let counters = #""bytes":\#(count),"serverSideCopyBytes":0,"serverSideMoveBytes":0"#
            let file = #"{"name":"file","size":100,"srcFs":":local:cache","dstFs":":s3:bucket"}"#
            return statusBatch(stats: #"{\#(counters),"transferring":[\#(file)]}"#)
        }
        try fixture.serve(download, queued: 1)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()
        #expect(desktop.preventsSleep)
        desktop.preventsSleep = false
        await app.refresh()
        #expect(!desktop.preventsSleep)
        bytes.withLock { $0 += 1 }
        await app.refresh()
        #expect(desktop.preventsSleep)

        desktop.preventsSleep = false
        try fixture.serve(download, downloading: true)
        await app.refresh()
        bytes.withLock { $0 = 0 }
        await app.refresh()
        #expect(desktop.preventsSleep)

        desktop.preventsSleep = false
        try fixture.serve(download, queued: 1, failed: 1)
        await app.refresh()
        #expect(!desktop.preventsSleep)
    }

    @Test func filesTransferredBetweenPollsPreventSleepOnlyWhileBytesIncrease() async throws {
        let connection = Connection.s3()
        let bytes = Mutex(100)
        try fixture.serve(connection) { _ in
            let count = bytes.withLock { $0 }
            return statusBatch(stats: #"{"bytes":\#(count),"serverSideCopyBytes":0,"serverSideMoveBytes":0}"#)
        }
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        await app.refresh()
        #expect(!desktop.preventsSleep)

        bytes.withLock { $0 += 100 }
        await app.refresh()
        #expect(desktop.preventsSleep)

        desktop.preventsSleep = false
        await app.refresh()
        #expect(!desktop.preventsSleep)
        bytes.withLock { $0 = 0 }
        await app.refresh()
        #expect(!desktop.preventsSleep)
    }

    @Test func transfersStayProtectedWhileAnotherDriveConnectsAtStartup() async throws {
        let slow = Connection.s3(name: "Slow") { $0.connectsAutomatically = true }
        try fixture.repository.save(slow, credentials: .s3())
        let fast = Connection.s3(name: "Fast")
        try fixture.serve(fast, downloading: true)
        let hold = fixture.root.appending(path: "hold-connection")
        try Data().write(to: hold)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        async let _ = app.run()
        defer { try? FileManager.default.removeItem(at: hold) }
        try await waitUntil { fixture.rcloneCalls.contains("lsf") }
        desktop.preventsSleep = false
        try fixture.serve(fast, downloading: true, downloaded: 100)
        try await waitUntil(timeout: .seconds(5)) { desktop.preventsSleep }
        #expect(app.busy.contains(slow.id))
    }

    @Test func downloadingAVersionPreviewPreventsSleep() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection) { request in
            let batch = try JSONDecoder().decode([String: [[String: String]]].self, from: request.body)
            let inputs = try #require(batch["inputs"])
            let preview = #"{"name":"report.txt","size":100,"srcFs":":s3:bucket","dstFs":"/tmp/preview"}"#
            let results = inputs.map { input in
                switch input["_path"] {
                case "vfs/stats": return #"{"diskCache":{"bytesUsed":0}}"#
                case "vfs/queue": return #"{"queue":[]}"#
                case "core/stats" where input["group"] == nil: return #"{\#(rcloneCounters),"transferring":[\#(preview)]}"#
                case "core/stats": return #"{\#(rcloneCounters)}"#
                default: return #"{"transferred":[]}"#
                }
            }
            return #"{"results":[\#(results.joined(separator: ","))]}"#
        }
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)

        await app.refresh()

        #expect(desktop.preventsSleep)
    }

    @Test func unavailableTransferStatusDoesNotRenewSleepProtection() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, downloading: true)
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        #expect(desktop.preventsSleep)
        desktop.preventsSleep = false
        try fixture.serve(connection) { _ in throw ControlFailure("Unavailable") }
        await app.refresh()

        #expect(!desktop.preventsSleep)
    }

    @Test func healthyDriveUpdatesWhileAnotherDriveWaits() async throws {
        let slow = Connection.s3(name: "A slow")
        let fast = Connection.s3(name: "B fast")
        let (entered, enter) = AsyncStream.makeStream(of: Void.self)
        let (release, resume) = AsyncStream.makeStream(of: Void.self)
        defer { resume.finish() }
        try fixture.serve(slow) { _ in
            enter.finish()
            for await _ in release {}
            return Self.connected
        }
        try fixture.serve(fast) { _ in Self.connected }
        let app = fixture.app()
        let polling = Task { await app.refresh() }
        for await _ in entered {}

        for _ in 0 ..< 100 where !app.isActive(fast) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(app.isActive(fast))
        #expect(!app.isActive(slow))
        resume.finish()
        await polling.value
        #expect(app.isActive(slow))
    }

    @Test func delayedStatusDoesNotRestoreADisconnectedDrive() async throws {
        let connection = Connection.s3()
        let socket = fixture.paths.socket(connection)
        let hold = Mutex(false)
        let (entered, enter) = AsyncStream.makeStream(of: Void.self)
        let (release, resume) = AsyncStream.makeStream(of: Void.self)
        defer { resume.finish() }
        try fixture.serve(connection) { request in
            switch request.method {
            case "job/list": return #"{"runningIds":[]}"#
            case "core/quit":
                try FileManager.default.removeItem(at: socket)
                return "{}"
            default:
                if hold.withLock({ held in
                    defer { held = false }
                    return held
                }) {
                    enter.finish()
                    for await _ in release {}
                }
                return Self.connected
            }
        }
        let app = fixture.app()
        await app.refresh()
        hold.withLock { $0 = true }
        let polling = Task { await app.refresh() }
        for await _ in entered {}

        await app.disconnect(connection)
        #expect(!app.isActive(connection))
        resume.finish()
        await polling.value

        #expect(!app.isActive(connection))
    }

    private nonisolated static let connected = statusBatch()

    @Test func loginItemStateIsNotReadOnEveryPoll() async {
        let desktop = TestDesktopServices(paths: fixture.paths)
        let app = fixture.app(desktop: desktop)
        desktop.opensAtLogin = true

        await app.refresh()

        #expect(!app.opensAtLogin)
        app.syncOpensAtLogin()
        #expect(app.opensAtLogin)
    }
}
