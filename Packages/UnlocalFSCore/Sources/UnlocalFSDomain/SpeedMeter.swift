import Foundation

public struct SpeedMeter: Sendable {
    private static let shortestInterval: TimeInterval = 1
    private static let longestInterval: TimeInterval = 10
    private static let averagedInterval: TimeInterval = 2.5

    public private(set) var upload = 0.0
    public private(set) var download = 0.0
    private var readings: [TrafficReading] = []

    public init() {}

    public mutating func read(_ reading: TrafficReading) {
        guard let latest = readings.last, latest.process == reading.process else { return restart(from: reading) }
        let elapsed = reading.date.timeIntervalSince(latest.date)
        guard reading.network >= latest.network, !(0 ..< Self.shortestInterval).contains(elapsed) else { return }
        guard (Self.shortestInterval ... Self.longestInterval).contains(elapsed) else { return restart(from: reading) }
        readings.removeAll { reading.date.timeIntervalSince($0.date) > Self.averagedInterval }
        let base = readings.first ?? latest
        let seconds = reading.date.timeIntervalSince(base.date)
        let bytes = reading.network - base.network
        let uploaded = min(bytes, reading.uploaded - base.uploaded)
        upload = Double(uploaded) / seconds
        download = Double(bytes - uploaded) / seconds
        readings.append(reading)
    }

    private mutating func restart(from reading: TrafficReading) {
        upload = 0
        download = 0
        readings = [reading]
    }
}
