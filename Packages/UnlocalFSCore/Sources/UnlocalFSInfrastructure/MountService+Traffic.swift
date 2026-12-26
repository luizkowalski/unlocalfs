import Foundation
import OSLog
import UnlocalFSDomain

struct TrafficTracker {
    var meter: TrafficMeter
    var uploads: UploadTally

    mutating func read(_ snapshot: ControlSnapshot, at date: Date, into status: inout MountStatus) -> TrafficSave? {
        let reading = TrafficReading(process: uploads.process, network: snapshot.networkBytes, uploaded: uploads.read(snapshot), date: date)
        let speeds = meter.speeds(to: reading)
        if status.uploadSpeed == 0 { status.intervalUploadSpeed = speeds.upload }
        if status.downloadSpeed == 0 { status.intervalDownloadSpeed = speeds.download }
        return meter.read(reading, calendar: .current)
    }
}

struct UploadTally {
    let process: RcloneProcess
    private var finished: Int64 = 0
    private var uploaded: Int64 = 0
    private var counted: Set<FinishedTransfer> = []
    private var network: Int64 = 0

    init(process: RcloneProcess) { self.process = process }

    mutating func read(_ snapshot: ControlSnapshot) -> Int64 {
        guard snapshot.networkBytes >= network else { return uploaded }
        let finishedUploads = snapshot.finished.filter(\.isNetworkUpload)
        var justFinished = Set<String>()
        for transfer in finishedUploads where !counted.contains(transfer) {
            finished += transfer.bytes
            justFinished.insert(transfer.name)
        }
        counted = Set(finishedUploads)
        guard snapshot.networkBytes > network || !justFinished.isEmpty else { return uploaded }
        network = snapshot.networkBytes
        let inFlight = snapshot.transfers.filter { $0.isNetworkUpload && !justFinished.contains($0.name) }.reduce(0) { $0 + ($1.bytes ?? 0) }
        uploaded = max(uploaded, finished + inFlight)
        return uploaded
    }
}

extension MountService {
    func recordTraffic(_ snapshot: ControlSnapshot, for connection: Connection, into status: inout MountStatus) {
        guard rcloneState(connection) == .running, let pid = savedPID(connection), let process = Self.process(pid: pid) else { return }
        do {
            var tracker = try trackers[connection.id]
                ?? TrafficTracker(meter: TrafficMeter(checkpoint: traffic.checkpoint(for: connection.id)), uploads: UploadTally(process: process))
            if tracker.uploads.process != process { tracker.uploads = UploadTally(process: process) }
            if let save = tracker.read(snapshot, at: .now, into: &status) { try traffic.save(save, for: connection) }
            trackers[connection.id] = tracker
        } catch {
            Logger().error("Could not record traffic: \(error, privacy: .public)")
        }
        status.unsavedTraffic = trackers[connection.id]?.meter.unsaved ?? Traffic()
    }

    func saveTraffic(_ connection: Connection) {
        guard var tracker = trackers[connection.id], let save = tracker.meter.save(calendar: .current) else { return }
        do {
            try traffic.save(save, for: connection)
        } catch {
            Logger().error("Could not save traffic: \(error, privacy: .public)")
            return
        }
        trackers[connection.id] = tracker
    }
}
