import Foundation
import Synchronization
import Testing
import UnlocalFSDomain
@testable import UnlocalFSInfrastructure
import UnlocalFSTestSupport

struct TrafficTests {
    private let start = Date(timeIntervalSince1970: 1000)

    @Test func folderTransfersShowSpeedEvenWhenNoFileIsStillMoving() throws {
        var tracker = tracker()
        #expect(try speeds(&tracker, reply(stats: counters(bytes: 0)), after: 0) == [0, 0])
        let uploads = finished("folder/a.jpg", "folder/b.jpg", "folder/c.jpg")
        #expect(try speeds(&tracker, reply(stats: counters(bytes: 3000), transferred: uploads), after: 3) == [1000, 0])
        #expect(try speeds(&tracker, reply(stats: counters(bytes: 9000), transferred: uploads), after: 6) == [0, 2000])
        #expect(try speeds(&tracker, reply(stats: counters(bytes: 9000), transferred: uploads), after: 9) == [0, 0])
    }

    @Test func overwrittenFileCountsAsAnUploadOnce() throws {
        var tracker = tracker()
        func overwriting(_ bytes: Int) -> String {
            #"{"name":"a.jpg","size":1000,"bytes":\#(bytes),"srcFs":"/cache","dstFs":":s3:bucket"}"#
        }
        _ = try speeds(&tracker, reply(stats: counters(bytes: 0)), after: 0)
        _ = try speeds(&tracker, reply(stats: counters(bytes: 1000), transferred: finished("a.jpg")), after: 3)
        let writing = reply(stats: counters(bytes: 1600, transferring: overwriting(600)), transferred: finished("a.jpg"))
        #expect(try speeds(&tracker, writing, after: 6) == [200, 0])

        let again = finished("a.jpg").replacingOccurrences(of: "10:00:00Z", with: "10:00:15Z")
        let finishing = reply(stats: counters(bytes: 2200, transferring: overwriting(1000)), transferred: again)
        _ = try speeds(&tracker, finishing, after: 9)
        _ = try speeds(&tracker, finishing, after: 12)
        #expect(try tracker.uploads.read(snapshot(finishing)) == 2000)
    }

    @Test func uploadsThatLeaveTheFullFinishedListStillCountAsUploads() throws {
        var tracker = tracker()
        func names(_ range: Range<Int>) -> [String] { range.map { "folder/\($0).jpg" } }
        _ = try speeds(&tracker, reply(stats: counters(bytes: 0)), after: 0)
        let uploading = reply(stats: counters(bytes: 300_000), transferred: finished(names(200 ..< 300)))
        #expect(try speeds(&tracker, uploading, after: 3) == [100_000, 0])

        let download = #"{"name":"movie.mkv","size":90000,"bytes":60000,"srcFs":":s3:bucket"}"#
        let both = reply(stats: counters(bytes: 660_000, transferring: download), transferred: finished(names(500 ..< 600)))
        #expect(try speeds(&tracker, both, after: 6) == [100_000, 20000])

        let last = reply(stats: counters(bytes: 663_000), transferred: finished(names(503 ..< 603)))
        #expect(try speeds(&tracker, last, after: 9) == [1000, 0])
    }

    @Test func networkTrafficStaysUnsavedUntilDisconnectSavesItForToday() async throws {
        try await withRclone(replying: reply(stats: busyStats(bytes: 12000))) { drives, connection, _, batch in
            let status = await drives.service.status(connection)
            let beforeDisconnect = try drives.traffic.traffic(in: today ... today)
            #expect(status.unsavedTraffic == Traffic(upload: 4000, download: 6000))
            #expect(beforeDisconnect.isEmpty)

            batch.set(reply(stats: busyStats(bytes: 14000)))
            try await drives.service.unmount(connection)
            #expect(try drives.traffic.traffic(in: today ... today).map(\.traffic) == [Traffic(upload: 4000, download: 8000)])
        }
    }

    @Test func brokenTrafficDatabaseNeverBlocksStatusOrDisconnect() async throws {
        try await withRclone(replying: reply(stats: busyStats())) { drives, connection, _, _ in
            let broken = TrafficStore(url: URL(filePath: "/dev/null/traffic.sqlite"))
            let service = MountService(executable: drives.root.appending(path: "rclone"), helperDirectory: drives.root, paths: drives.paths, traffic: broken, googleClient: .test)
            let status = await service.status(connection)
            #expect(status.isRunning && status.controlError == nil)
            try await service.unmount(connection)
            #expect(await !service.status(connection).isActive)
        }
    }

    @Test func relaunchCountsOnlyWhatMovedSinceTheLastSave() async throws {
        try await withRclone(replying: reply(stats: counters(bytes: 12000), transferred: finished("old.mov"))) { drives, connection, rclone, _ in
            let earlier = TrafficCheckpoint(process: rclone, network: 10000, savedAt: .now - 60)
            try drives.traffic.save(TrafficSave(day: today, traffic: Traffic(), checkpoint: earlier), for: connection)
            #expect(await drives.service.status(connection).unsavedTraffic == Traffic(upload: 0, download: 2000))
        }
    }

    @Test func olderSnapshotDoesNotCountFinishedUploadsAgain() async throws {
        let newer = reply(stats: counters(bytes: 5000), transferred: finished("a.mov", "b.mov"))
        let older = reply(stats: counters(bytes: 3000), transferred: finished("a.mov"))
        try await withRclone(replying: newer) { drives, connection, _, batch in
            for snapshot in [newer, older, newer] {
                batch.set(snapshot)
                #expect(await drives.service.status(connection).unsavedTraffic == Traffic(upload: 2000, download: 3000))
            }
        }
    }

    @Test func uploadFinishingDuringAReadCountsOnce() async throws {
        let transferring = #"{"name":"video.mov","size":1000,"bytes":1000,"srcFs":"/cache","dstFs":":s3:bucket"}"#
        let finishing = reply(stats: counters(bytes: 10000, transferring: transferring), transferred: finished("video.mov"))
        try await withRclone(replying: finishing) { drives, connection, _, _ in
            #expect(await drives.service.status(connection).unsavedTraffic == Traffic(upload: 1000, download: 9000))
        }
    }

    private func tracker() -> TrafficTracker {
        TrafficTracker(uploads: UploadTally(process: RcloneProcess(pid: 42, startedAt: start)))
    }

    private func snapshot(_ batch: String) throws -> ControlSnapshot {
        try JSONDecoder().decode(ControlSnapshot.self, from: Data(batch.utf8))
    }

    private func speeds(_ tracker: inout TrafficTracker, _ batch: String, after seconds: TimeInterval) throws -> [Double] {
        _ = try tracker.read(snapshot(batch), at: start + seconds)
        return [tracker.speeds.upload, tracker.speeds.download]
    }

    private func busyStats(bytes: Int = 12000) -> String {
        """
        {"bytes":\(bytes),"serverSideCopyBytes":0,"serverSideMoveBytes":2000,"transferring":[
            {"name":"video.mov","size":9000,"bytes":4000,"srcFs":"/cache","dstFs":":s3:bucket"},
            {"name":"renamed.mov","size":2000,"bytes":2000,"srcFs":":s3:bucket","dstFs":":s3:bucket"}
        ]}
        """
    }
}

private var today: TrafficDay { TrafficDay(.now, calendar: .current) }

private func counters(bytes: Int, transferring: String = "") -> String {
    #"{"bytes":\#(bytes),"serverSideCopyBytes":0,"serverSideMoveBytes":0,"transferring":[\#(transferring)]}"#
}

private func finished(_ names: String...) -> String { finished(names) }

private func finished(_ names: [String]) -> String {
    let transfers = names.map {
        #"{"name":"\#($0)","size":1000,"bytes":1000,"error":"","completed_at":"2026-10-19T10:00:00Z","srcFs":"/cache","dstFs":":s3:bucket"}"#
    }
    return #"{"transferred":[\#(transfers.joined(separator: ","))]}"#
}

private func reply(stats: String, transferred: String = #"{"transferred":[]}"#) -> String {
    statusBatch(stats: stats, transferred: transferred)
}

private func withRclone(
    replying initial: String, operation: (StubbedDrives, Connection, RcloneProcess, BatchReply) async throws -> Void,
) async throws {
    let drives = try StubbedDrives("traffic")
    defer { drives.remove() }
    let connection = Connection.s3()
    let rclone = Process()
    rclone.executableURL = URL(filePath: "/bin/sleep")
    rclone.arguments = ["60"]
    try rclone.run()
    defer { rclone.terminate() }
    try String(rclone.processIdentifier).write(to: drives.paths.pidFile(connection), atomically: true, encoding: .utf8)
    let socket = drives.paths.socket(connection)
    let batch = BatchReply(initial)
    let server = try ControlServer(at: socket) { request in
        switch request.method {
        case "job/list": return #"{"runningIds":[]}"#
        case "core/quit":
            rclone.terminate()
            rclone.waitUntilExit()
            try FileManager.default.removeItem(at: socket)
            return "{}"
        default: return batch.current
        }
    }
    defer { server.stop() }
    let process = try #require(MountService.process(pid: rclone.processIdentifier))
    try await operation(drives, connection, process, batch)
}

private final class BatchReply: Sendable {
    private let reply: Mutex<String>

    init(_ reply: String) { self.reply = Mutex(reply) }

    var current: String { reply.withLock { $0 } }

    func set(_ reply: String) { self.reply.withLock { $0 = reply } }
}
