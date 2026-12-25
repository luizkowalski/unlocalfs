import Foundation
import UnlocalFSDomain

public extension AppViewModel {
    var visibleConnections: [Connection] {
        connections(matching: searchQuery)
    }

    func shortcutNumber(_ connection: Connection) -> Int? {
        numberedDrives.firstIndex { $0.id == connection.id }.map { $0 + 1 }
    }

    func selectDrive(number: Int) -> Bool {
        guard let drive = numberedDrives.first(where: { shortcutNumber($0) == number }) else { return false }
        selection = .drive(drive.id)
        return true
    }

    private var numberedDrives: ArraySlice<Connection> { visibleConnections.prefix(9) }

    func connections(matching query: String) -> [Connection] {
        let term = query.driveSearchTerm
        return term.isEmpty ? orderedConnections : orderedConnections.filter { $0.matchesSearch(term) }
    }

    func menuSearchResult(matching query: String) -> Connection? {
        let term = query.driveSearchTerm
        guard !term.isEmpty, let first = orderedConnections.first(where: { $0.matchesSearch(term) }),
              canActivate(first) else { return nil }
        return first
    }

    var showsTraffic: Bool { searchQuery.driveSearchTerm.isEmpty }

    func openSearch() {
        isSearching = true
        searchFocusRequest += 1
    }

    func closeSearch() {
        searchQuery = ""
        isSearching = false
    }

    func closeSearchIfEmpty() {
        if searchQuery.driveSearchTerm.isEmpty { closeSearch() }
    }

    func submitSearch() {
        guard let first = visibleConnections.first else { return }
        if case let .drive(id) = selection, visibleConnections.contains(where: { $0.id == id }) { return }
        selection = .drive(first.id)
    }
}

private extension String {
    var driveSearchTerm: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private extension Connection {
    func matchesSearch(_ query: String) -> Bool {
        func matches(_ value: String) -> Bool { value.localizedStandardContains(query) }

        if matches(name) || matches(provider.title) { return true }
        if provider == .aws || provider == .googleCloudStorage, matches(provider.rawValue) { return true }
        switch backend {
        case .s3Compatible:
            if matches(bucketPath) { return true }
            guard let url = URLComponents(string: endpoint), let host = url.host else { return false }
            if matches(host) { return true }
            guard let encoded = url.encodedHost, encoded != host else { return false }
            return matches(encoded)
        case .gcs:
            return matches(bucketPath)
        case .googleDrive:
            return matches(storageName)
        case .sftp:
            return matches(sftp.host) || matches(sftp.remotePath)
        }
    }
}
