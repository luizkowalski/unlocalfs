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

    @Test func menuBarUsesLiveActivityAndCountsEachDriveOnce() {
        let app = fixture.app()
        let drive = Connection.s3()
        var status = MountStatus()
        status.isRunning = true
        status.uploadSpeed = 2000
        status.downloadSpeed = 250
        app.update(status, for: drive)
        let download = FileActivity(path: "folder/photo.jpg", size: 1000, state: .downloading, bytesTransferred: 300, bytesPerSecond: 150)
        app.recordSpeed(SpeedSample([download], at: .now), for: drive.id)
        #expect(app.menuBarSpeeds == [.init(direction: .download, bytesPerSecond: 150)])

        let queued = FileActivity(path: "folder/queued.jpg", size: 1000, state: .queued, bytesTransferred: nil)
        app.recordSpeed(SpeedSample([queued], at: .now), for: drive.id)
        #expect(app.menuBarSpeeds.isEmpty)

        status.uploadSpeed = 0
        status.downloadSpeed = 0
        status.intervalUploadSpeed = 2000
        app.update(status, for: drive)
        app.recordSpeed(SpeedSample([download], at: .now), for: drive.id)
        #expect(app.menuBarSpeeds == [.init(direction: .upload, bytesPerSecond: 2000), .init(direction: .download, bytesPerSecond: 150)])

        status.intervalUploadSpeed = 0
        app.update(status, for: drive)
        #expect(app.menuBarSpeeds.isEmpty)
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

        first.downloadSpeed = 0
        app.update(first, for: photos)
        #expect(app.menuBarSpeeds.isEmpty)
    }
}
