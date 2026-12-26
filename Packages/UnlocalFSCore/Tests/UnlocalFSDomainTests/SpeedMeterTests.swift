import Foundation
import Testing
import UnlocalFSDomain

struct SpeedMeterTests {
    private let rclone = RcloneProcess(pid: 42, startedAt: Date(timeIntervalSince1970: 1000))
    private let start = Date(timeIntervalSince1970: 2000)
    private var meter = SpeedMeter()

    init() {
        meter.read(reading(network: 10000, uploaded: 4000, after: 0))
        meter.read(reading(network: 19000, uploaded: 10000, after: 3))
    }

    @Test mutating func speedIsTheBytesMovedSinceTheLastCheck() {
        #expect((meter.upload, meter.download) == (2000, 1000))
        meter.read(reading(network: 19000, uploaded: 10000, after: 6))
        #expect((meter.upload, meter.download) == (0, 0))
    }

    @Test mutating func checksCloseTogetherKeepTheSpeed() {
        meter.read(reading(network: 1_019_000, uploaded: 10000, after: 3.01))
        #expect((meter.upload, meter.download) == (2000, 1000))
        meter.read(reading(network: 1_019_000, uploaded: 10000, after: 5))
        #expect((meter.upload, meter.download) == (0, 500_000))
    }

    @Test mutating func checksEverySecondShowTheAverageOfTheLastTwoSeconds() {
        meter.read(reading(network: 23000, uploaded: 14000, after: 4))
        #expect((meter.upload, meter.download) == (4000, 0))
        meter.read(reading(network: 23000, uploaded: 14000, after: 5))
        #expect((meter.upload, meter.download) == (2000, 0))
        meter.read(reading(network: 23000, uploaded: 14000, after: 6))
        #expect((meter.upload, meter.download) == (0, 0))
    }

    @Test mutating func anOlderReadingKeepsTheSpeed() {
        meter.read(reading(network: 15000, uploaded: 8000, after: 6))
        #expect((meter.upload, meter.download) == (2000, 1000))
    }

    @Test(arguments: [120.0, -60])
    mutating func aLongPauseOrAClockThatMovesBackStartsAgainFromZero(seconds: TimeInterval) {
        meter.read(reading(network: 30000, uploaded: 10000, after: seconds))
        #expect((meter.upload, meter.download) == (0, 0))
        meter.read(reading(network: 36000, uploaded: 13000, after: seconds + 3))
        #expect((meter.upload, meter.download) == (1000, 1000))
    }

    @Test mutating func aNewProcessStartsAgainFromZero() {
        let restarted = RcloneProcess(pid: 43, startedAt: start + 4)
        meter.read(reading(network: 30000, uploaded: 10000, after: 6, process: restarted))
        #expect((meter.upload, meter.download) == (0, 0))
    }

    private func reading(network: Int64, uploaded: Int64, after seconds: TimeInterval, process: RcloneProcess? = nil) -> TrafficReading {
        TrafficReading(process: process ?? rclone, network: network, uploaded: uploaded, date: start + seconds)
    }
}
