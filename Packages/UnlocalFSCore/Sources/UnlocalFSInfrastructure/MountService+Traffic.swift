import Foundation
import OSLog
import UnlocalFSDomain

struct TrafficTracker {
    var uploads: UploadTally
    var speeds = SpeedMeter()
    var meter: TrafficMeter?

    mutating func read(_ snapshot: ControlSnapshot, at date: Date) -> TrafficReading {
        let reading = TrafficReading(process: uploads.process, network: snapshot.networkBytes, uploaded: uploads.read(snapshot), date: date)
        speeds.read(reading)
        return reading
    }
}

struct UploadTally {
    private static let finishedListLimit = 100

    let process: RcloneProcess
    private var finished: Int64 = 0
    private var uploaded: Int64 = 0
    private var counted: Set<FinishedTransfer> = []
    private var network: Int64?

    init(process: RcloneProcess) { self.process = process }

    mutating func read(_ snapshot: ControlSnapshot) -> Int64 {
        let isFirst = network == nil
        let moved = snapshot.networkBytes - (network ?? 0)
        guard moved >= 0 else { return uploaded }
        network = snapshot.networkBytes
        let justFinished = snapshot.finished.filter { !counted.contains($0) }
        let finishedUploads = justFinished.filter(\.isNetworkUpload)
        counted = Set(snapshot.finished)
        guard moved > 0 || !finishedUploads.isEmpty else { return uploaded }
        finished += finishedUploads.reduce(0) { $0 + $1.bytes }
        let finishedNames = Set(finishedUploads.map(\.name))
        let inFlight = snapshot.transfers.filter { $0.isNetworkUpload && !finishedNames.contains($0.name) }.reduce(0) { $0 + ($1.bytes ?? 0) }
        if !isFirst, snapshot.finished.count >= Self.finishedListLimit {
            let downloaded = justFinished.filter { !$0.isUpload }.reduce(0) { $0 + $1.bytes }
                + snapshot.transfers.filter { !$0.isUpload }.reduce(0) { $0 + ($1.bytes ?? 0) }
            finished += max(0, uploaded + moved - downloaded - finished - inFlight)
        }
        uploaded = max(uploaded, finished + inFlight)
        return uploaded
    }
}

extension MountService {
    func recordTraffic(_ snapshot: ControlSnapshot, for connection: Connection, into status: inout MountStatus) {
        guard rcloneState(connection) == .running, let pid = savedPID(connection), let process = Self.process(pid: pid) else { return }
        var tracker = trackers[connection.id] ?? TrafficTracker(uploads: UploadTally(process: process))
        if tracker.uploads.process != process { tracker.uploads = UploadTally(process: process) }
        let reading = tracker.read(snapshot, at: .now)
        do {
            var meter = try tracker.meter ?? TrafficMeter(checkpoint: traffic.checkpoint(for: connection.id))
            if let save = meter.read(reading, calendar: .current) { try traffic.save(save, for: connection) }
            tracker.meter = meter
        } catch {
            Logger().error("Could not record traffic: \(error, privacy: .public)")
        }
        trackers[connection.id] = tracker
        status.uploadSpeed = tracker.speeds.upload
        status.downloadSpeed = tracker.speeds.download
        status.unsavedTraffic = tracker.meter?.unsaved ?? Traffic()
    }

    func saveTraffic(_ connection: Connection) {
        guard var tracker = trackers[connection.id], let save = tracker.meter?.save(calendar: .current) else { return }
        do {
            try traffic.save(save, for: connection)
        } catch {
            Logger().error("Could not save traffic: \(error, privacy: .public)")
            return
        }
        trackers[connection.id] = tracker
    }
}
