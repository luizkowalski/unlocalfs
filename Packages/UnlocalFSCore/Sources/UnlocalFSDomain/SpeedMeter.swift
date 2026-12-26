import Foundation

public struct SpeedMeter: Sendable {
    private static let shortestInterval: TimeInterval = 1
    private static let longestInterval: TimeInterval = 10

    public private(set) var upload = 0.0
    public private(set) var download = 0.0
    private var latest: TrafficReading?

    public init() {}

    public mutating func read(_ reading: TrafficReading) {
        guard let latest, latest.process == reading.process else { return restart(from: reading) }
        let seconds = reading.date.timeIntervalSince(latest.date)
        guard reading.network >= latest.network, !(0 ..< Self.shortestInterval).contains(seconds) else { return }
        guard (Self.shortestInterval ... Self.longestInterval).contains(seconds) else { return restart(from: reading) }
        let bytes = reading.network - latest.network
        let uploaded = min(bytes, reading.uploaded - latest.uploaded)
        upload = Double(uploaded) / seconds
        download = Double(bytes - uploaded) / seconds
        self.latest = reading
    }

    private mutating func restart(from reading: TrafficReading) {
        upload = 0
        download = 0
        latest = reading
    }
}
