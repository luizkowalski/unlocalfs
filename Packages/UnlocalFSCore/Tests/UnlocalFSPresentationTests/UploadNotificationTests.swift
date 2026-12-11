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
        #expect(desktop.notifications.map(\.isQuiet) == [false, true, false])
        #expect(desktop.notifications.map(\.body) == [connection.name, connection.name, connection.name])
    }

    @Test func theLastUploadOfARunShowsABannerEvenAfterTheFirstOne() async throws {
        try fixture.serve(connection, queued: 2)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue(#"{"name":"big.mov","id":1,"size":400,"expiry":5,"tries":0,"delay":5,"uploading":true}"#)
        try fixture.transferred(upload("small.txt", 1))
        await app.refresh()
        try fixture.queue()
        try fixture.transferred(upload("small.txt", 1), upload("big.mov", 2))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("small.txt")), String(localized: .filesFinishedUploading(2))])
        #expect(desktop.notifications.map(\.isQuiet) == [false, false])
    }

    @Test func aTrailingMetadataUploadDoesNotRepeatTheBanner() async throws {
        try fixture.serve(connection, queued: 2)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue(#"{"name":".DS_Store","id":1,"size":1,"expiry":5,"tries":0,"delay":5,"uploading":false}"#)
        try fixture.transferred(upload("photo.jpg", 1))
        await app.refresh()
        try fixture.queue()
        try fixture.transferred(upload("photo.jpg", 1), upload(".DS_Store", 2))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("photo.jpg"))])
    }

    @Test func aSingleFinishedUploadShowsItsFileNameAndABanner() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred(upload("photos/trip.jpg", 1))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("trip.jpg"))])
        #expect(desktop.notifications.map(\.body) == [connection.name])
        #expect(desktop.notifications.map(\.isQuiet) == [false])
    }

    @Test func aHundredFinishedUploadsShowAsOneHundredPlus() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred((0 ..< 100).map { upload("file-\($0).txt", $0 % 60) })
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

    @Test func savingOneFileAgainAndAgainCountsItOnce() async throws {
        try fixture.serve(connection, queued: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue()
        try fixture.transferred(upload("notes.txt", 1), upload("notes.txt", 2), upload("notes.txt", 3))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .finishedUploading("notes.txt"))])
    }

    @Test func aFileThatStaysFailedDoesNotSilenceLaterUploads() async throws {
        let failed = #"{"name":"failed-0.txt","id":9,"size":1,"expiry":30,"tries":2,"delay":10,"uploading":false}"#
        try fixture.serve(connection, queued: 1, failed: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()

        try fixture.queue(failed)
        try fixture.transferred(upload("a.txt", 1))
        await app.refresh()
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2))
        await app.refresh()

        let titles = [String(localized: .finishedUploading("a.txt")), String(localized: .finishedUploading("b.txt"))]
        #expect(desktop.notifications.map(\.title).suffix(2) == titles[...])
        #expect(desktop.notifications.suffix(2).map(\.isQuiet) == [false, false])
        #expect(desktop.notifications.suffix(2).map(\.body) == [connection.name, connection.name])
    }

    @Test func aBrokenControlConnectionKeepsTheRunGoing() async throws {
        try fixture.serve(connection, queued: 3, downloaded: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2))
        await app.refresh()

        try FileManager.default.removeItem(at: fixture.paths.socket(connection))
        await app.refresh()
        try fixture.serve(connection, queued: 3, downloaded: 1)
        try fixture.transferred(upload("a.txt", 1), upload("b.txt", 2), upload("c.txt", 3))
        await app.refresh()

        #expect(desktop.notifications.map(\.title) == [String(localized: .filesFinishedUploading(2)), String(localized: .filesFinishedUploading(3))])
        #expect(desktop.notifications.map(\.isQuiet) == [false, true])
    }

    @Test func aDriveThatStopsForgetsWhatItWasWaitingFor() async throws {
        try fixture.serve(connection, queued: 2, downloaded: 1)
        let app = fixture.app(desktop: desktop)
        await app.refresh()
        await app.disconnect(connection)

        try FileManager.default.removeItem(at: fixture.paths.socket(connection))
        try FileManager.default.removeItem(at: fixture.paths.pidFile(connection))
        await app.refresh()
        try fixture.serve(connection, downloaded: 1)
        try fixture.transferred(upload("while-stopped.txt", 1))
        await app.refresh()

        #expect(desktop.notifications.isEmpty)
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
        #expect(desktop.notifications.map(\.body) == [String(localized: .canDisconnectDrive(connection.name))])
    }
}
