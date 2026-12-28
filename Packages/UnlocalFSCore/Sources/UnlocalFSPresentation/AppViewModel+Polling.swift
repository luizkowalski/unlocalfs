import Foundation
import UnlocalFSDomain

public extension AppViewModel {
    func run() async {
        await refresh()
        async let _ = connectAutomatically()
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: pollInterval)
            } catch { return }
            await refresh()
        }
    }

    internal var pollInterval: Duration {
        statuses.values.contains(where: \.isTransferring) ? .seconds(1) : .seconds(3)
    }

    func refresh() async {
        guard !sleeping else { return }
        if refreshing {
            refreshRequested = true
            return
        }
        refreshing = true
        defer { refreshing = false }
        repeat {
            let started = Date.now
            refreshRequested = false
            let checked = connections.filter { !busy.contains($0.id) }
            await withTaskGroup(of: (Connection, MountStatus).self) { group in
                for connection in checked {
                    group.addTask { [drives] in await (connection, drives.status(connection)) }
                }
                for await (connection, status) in group {
                    guard !sleeping, !refreshRequested, !busy.contains(connection.id) else { continue }
                    update(status, for: connection)
                    statusCheckedAt[connection.id] = started
                }
            }
        } while refreshRequested && !sleeping
    }

    func willSleep() { sleeping = true }

    func didWake() async {
        sleeping = false
        await refresh()
    }

    func networkChanged(available: Bool) async {
        networkAvailable = available
        await refresh()
    }

    internal func recordSpeed(_ sample: SpeedSample, for id: UUID) {
        var samples = speeds[id, default: []]
        samples.removeAll { !(0 ..< Self.speedWindow).contains(sample.date.timeIntervalSince($0.date)) }
        if let last = samples.last, floor(last.date.timeIntervalSinceReferenceDate) == floor(sample.date.timeIntervalSinceReferenceDate) {
            if last.upload == sample.upload, last.download == sample.download { return }
            samples.removeLast()
        }
        samples.append(sample)
        speeds[id] = samples
    }

    internal func update(_ status: MountStatus, for connection: Connection) {
        if status.failedUploads > 0, notifiedFailures.insert(connection.id).inserted {
            let body = status.uploadError.map { String(localized: .uploadsFailedReason($0)) } ?? String(localized: .uploadsFailedBody)
            desktop.notify(id: "uploads-failed-\(connection.id)", title: String(localized: .uploadsFailed(connection.name)), body: body, fallbackToAlert: false)
        }
        if status.uploadsSettled { notifiedFailures.remove(connection.id) }
        notifyFinishedUploads(status, for: connection)
        let previous = statuses[connection.id]
        let started = status.hasNetworkTransfer && previous?.hasNetworkTransfer != true
        let progressed = previous.map { $0.isServing && status.networkBytes > $0.networkBytes } ?? false
        if started || progressed { desktop.renewTransferSleepAssertion() }
        if previous != status { statuses[connection.id] = status }
        if status.isServing {
            recordSpeed(SpeedSample(status, at: .now), for: connection.id)
        } else if !status.isRunning, speeds[connection.id] != nil {
            speeds[connection.id] = nil
        }
    }
}
