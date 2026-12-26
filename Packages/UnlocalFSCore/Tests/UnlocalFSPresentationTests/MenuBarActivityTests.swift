import Testing
import UnlocalFSDomain
import UnlocalFSInfrastructure
@testable import UnlocalFSPresentation
import UnlocalFSTestSupport

@MainActor final class MenuBarActivityTests {
    let fixture: ViewModelFixture

    init() throws { fixture = try ViewModelFixture() }

    deinit { fixture.remove() }

    @Test func menuBarShowsUploadsBeforeDownloads() async throws {
        let connection = Connection.s3()
        try fixture.serve(connection, queued: 1, downloading: true)
        let app = fixture.app()

        await app.refresh()
        #expect(app.activity == .uploading)

        try fixture.serve(connection, downloading: true)
        await app.refresh()
        #expect(app.activity == .downloading)

        try fixture.serve(connection)
        await app.refresh()
        #expect(app.activity == .idle)
    }

    @Test func menuBarTotalsOnlyCurrentTransfersInEachDirection() {
        let app = fixture.app()
        let photos = Connection.s3(name: "Photos")
        let videos = Connection.s3(name: "Videos")
        var first = MountStatus()
        first.isRunning = true
        first.uploadSpeed = 30.4
        first.downloadSpeed = 5
        var second = MountStatus()
        second.isRunning = true
        second.uploadSpeed = 15.4
        second.downloadSpeed = 3

        app.update(first, for: photos)
        app.update(second, for: videos)
        #expect(app.menuBarSpeeds == [.init(direction: .upload, bytesPerSecond: 46), .init(direction: .download, bytesPerSecond: 8)])

        first.downloadSpeed = 0
        second.controlError = "Disconnected"
        app.update(first, for: photos)
        app.update(second, for: videos)
        #expect(app.menuBarSpeeds == [.init(direction: .upload, bytesPerSecond: 30)])

        first.uploadSpeed = 0
        first.uploads = ["queued.txt": .pending]
        first.downloadSpeed = 5
        app.update(first, for: photos)
        #expect(app.menuBarSpeeds == [.init(direction: .download, bytesPerSecond: 5)])

        app.busy.insert(photos.id)
        #expect(app.menuBarSpeeds.isEmpty)
        app.busy.remove(photos.id)

        first.downloadSpeed = 0
        app.update(first, for: photos)
        #expect(app.menuBarSpeeds.isEmpty)
    }
}
