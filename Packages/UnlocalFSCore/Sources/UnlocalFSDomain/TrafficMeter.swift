import Foundation

public struct RcloneProcess: Equatable, Sendable {
    public let pid: Int32
    public let startedAt: Date

    public init(pid: Int32, startedAt: Date) {
        self.pid = pid
        self.startedAt = startedAt
    }
}

public struct TrafficReading: Equatable, Sendable {
    public let process: RcloneProcess
    public let network: Int64
    public let uploaded: Int64
    public let date: Date

    public init(process: RcloneProcess, network: Int64, uploaded: Int64, date: Date) {
        self.process = process
        self.network = network
        self.uploaded = uploaded
        self.date = date
    }
}

public struct TrafficCheckpoint: Equatable, Sendable {
    public let process: RcloneProcess
    public let network: Int64
    public let savedAt: Date

    public init(process: RcloneProcess, network: Int64, savedAt: Date) {
        self.process = process
        self.network = network
        self.savedAt = savedAt
    }
}

public struct TrafficSave: Equatable, Sendable {
    public let day: TrafficDay
    public let traffic: Traffic
    public let checkpoint: TrafficCheckpoint

    public init(day: TrafficDay, traffic: Traffic, checkpoint: TrafficCheckpoint) {
        self.day = day
        self.traffic = traffic
        self.checkpoint = checkpoint
    }
}

public struct TrafficMeter: Sendable {
    private static let saveInterval: TimeInterval = 3600

    private var checkpoint: TrafficCheckpoint?
    private var latest: TrafficReading?
    private var lastSave: Date?
    private var uploadedAtSave: Int64 = 0

    public init(checkpoint: TrafficCheckpoint?) {
        self.checkpoint = checkpoint
        lastSave = checkpoint?.savedAt
    }

    public var unsaved: Traffic { latest.map(traffic) ?? Traffic() }

    public func speeds(to reading: TrafficReading) -> (upload: Double, download: Double) {
        guard let latest, latest.process == reading.process, reading.network > latest.network else { return (0, 0) }
        let seconds = reading.date.timeIntervalSince(latest.date)
        guard seconds > 0, seconds <= 10 else { return (0, 0) }
        let bytes = reading.network - latest.network
        let uploaded = min(bytes, max(0, reading.uploaded - latest.uploaded))
        return (Double(uploaded) / seconds, Double(bytes - uploaded) / seconds)
    }

    public mutating func read(_ reading: TrafficReading, calendar: Calendar) -> TrafficSave? {
        guard !isStale(reading) else { return nil }
        let previous = latest
        latest = reading
        var due: TrafficSave?
        if let previous, previous.process != reading.process || TrafficDay(previous.date, calendar: calendar) != TrafficDay(reading.date, calendar: calendar) {
            due = save(through: previous, calendar: calendar)
        }
        if previous?.process != reading.process {
            uploadedAtSave = checkpoint?.process == reading.process ? reading.uploaded : 0
        }
        if let due { return due }
        let lastSave = lastSave ?? reading.date
        self.lastSave = lastSave
        return reading.date.timeIntervalSince(lastSave) >= Self.saveInterval ? save(through: reading, calendar: calendar) : nil
    }

    public mutating func save(calendar: Calendar) -> TrafficSave? {
        guard let latest else { return nil }
        return save(through: latest, calendar: calendar)
    }

    private mutating func save(through reading: TrafficReading, calendar: Calendar) -> TrafficSave? {
        lastSave = reading.date
        let traffic = traffic(to: reading)
        guard traffic != Traffic() else { return nil }
        uploadedAtSave = reading.uploaded
        let save = TrafficSave(
            day: TrafficDay(reading.date, calendar: calendar), traffic: traffic,
            checkpoint: TrafficCheckpoint(process: reading.process, network: reading.network, savedAt: reading.date),
        )
        checkpoint = save.checkpoint
        return save
    }

    private func traffic(to reading: TrafficReading) -> Traffic {
        let base = checkpoint?.process == reading.process ? checkpoint?.network ?? 0 : 0
        let network = reading.network - base
        let upload = min(reading.uploaded - uploadedAtSave, network)
        return Traffic(upload: upload, download: network - upload)
    }

    private func isStale(_ reading: TrafficReading) -> Bool {
        let process = latest?.process ?? checkpoint?.process
        let network = latest?.network ?? checkpoint?.network ?? 0
        return process == reading.process && reading.network < network
    }
}
