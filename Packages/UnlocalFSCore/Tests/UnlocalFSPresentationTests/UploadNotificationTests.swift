import Foundation
import Testing
@testable import UnlocalFSDomain
@testable import UnlocalFSPresentation
import UnlocalFSTestSupport

@MainActor @Suite(.timeLimit(.minutes(1))) final class UploadNotificationTests {
    let fixture: ViewModelFixture
    let desktop: TestDesktopServices
    let connection = Connection.s3()

    init() throws {
        fixture = try ViewModelFixture()
        desktop = TestDesktopServices(paths: fixture.paths)
    }

    deinit { fixture.remove() }

    private func upload(_ name: String, _ second: Int, error: String = "") -> String {
        ViewModelFixture.upload(name, second: second, error: error)
    }

    @Test func uploadsThatFinishTogetherShareOneNotificationPerDrive() async throws {
        try fixture.serve(connection, queued: 3)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2))
        await app.refresh()
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2), upload("c.txt", 3))
        await app.refresh()
        await app.refresh()
        try fixture.queue()
        await app.refresh()

        let id = "uploads-\(connection.id)"
        #expect(desktop.notifications.map(\.id) == [id, id, id])
        #expect(desktop.notifications.map(\.title) == [
            String(localized: .filesFinishedUploading(2)), String(localized: .filesFinishedUploading(3)), String(localized: .filesFinishedUploading(3)),
        ])
        #expect(desktop.notifications.map(\.isQuiet) == [false, true, true])
        #expect(desktop.notifications.map(\.body) == [connection.name, connection.name, String(localized: .canDisconnectDrive(connection.name))])
    }

    @Test func aSingleFinishedUploadShowsItsFileNameWithoutABanner() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred(upload("photos/trip.jpg", 1))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("trip.jpg"))])
        #expect(desktop.notifications.map(\.body) == [String(localized: .canDisconnectDrive(connection.name))])
        #expect(desktop.notifications.map(\.isQuiet) == [true])
    }

    @Test func aHundredFinishedUploadsShowAsOneHundredPlus() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred(upload: (0 ..< 100).map { "file-\($0).txt" })
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .manyFilesFinishedUploading)])
    }

    @Test func uploadsThatLeaveTheQueueWithoutFinishingDoNotNotify() async throws {
        try fixture.serve(connection, queued: 2)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        await app.refresh()

        #expect(desktop.notifications.isEmpty)
    }

    @Test func macMetadataFilesAndFailedAttemptsDoNotCount() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred(
            upload("folder/.DS_Store", 1), upload("._photo.jpg", 2), upload("broken.txt", 3, error: "AccessDenied"), upload("real.txt", 4),
        )
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("real.txt"))])
    }

    @Test func uploadsThatFinishedBeforeTheFirstCheckDoNotNotify() async throws {
        try fixture.serve(connection)
        try fixture.transferred(upload("old.txt", 1))
        let app = fixture.app(desktop: desktop)

        await app.refresh()
        await app.refresh()

        #expect(desktop.notifications.isEmpty)
    }

    @Test func aDisconnectYouWaitForGetsOneNotificationThatCoversBoth() async throws {
        try fixture.serve(connection, queued: 2)
        let app = fixture.app(desktop: desktop)
        await app.refresh()
        await app.disconnect(connection)

        try fixture.queue()
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .filesFinishedUploading(2))])
        #expect(desktop.notifications.map(\.body) == [String(localized: .canDisconnectDrive(connection.name))])
        #expect(desktop.notifications.map(\.isQuiet) == [false])
    }

    @Test func turningTheSettingOffKeepsOnlyTheDisconnectNotice() async throws {
        desktop.notifiesUploads = false
        try fixture.serve(connection, queued: 2)
        let app = fixture.app(desktop: desktop)
        await app.refresh()
        await app.disconnect(connection)

        try fixture.transferred(upload("a.txt", 1))
        await app.refresh()
        #expect(desktop.notifications.isEmpty)

        try fixture.queue()
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading(connection.name))])
        #expect(desktop.notifications.map(\.body) == [String(localized: .canDisconnectNow)])
    }
}

private extension ViewModelFixture {
    func transferred(upload names: [String]) throws {
        let entries = names.enumerated().map { Self.upload($1, second: $0 % 60) }
        try Data(#"{"transferred":[\#(entries.joined(separator: ","))]}"#.utf8).write(to: root.appending(path: "transferred.json"))
    }
}
