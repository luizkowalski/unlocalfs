import Foundation
import UnlocalFSDomain

public extension AppViewModel {
    var visibleConnections: [Connection] {
        connections(matching: searchQuery)
    }

    func connections(matching query: String) -> [Connection] {
        query.isEmpty ? orderedConnections : orderedConnections.filter { $0.matchesSearch(query) }
    }

    func menuSearchResult(matching query: String) -> Connection? {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let first = connections(matching: query).first,
              canToggle(first), canOpen(first) || canConnect(first) else { return nil }
        return first
    }

    var showsTraffic: Bool { searchQuery.isEmpty }

    func openSearch() {
        isSearching = true
        searchFocusRequest += 1
    }

    func closeSearch() {
        searchQuery = ""
        isSearching = false
    }

    func closeSearchIfEmpty() {
        if searchQuery.isEmpty { isSearching = false }
    }

    func submitSearch() {
        guard let first = visibleConnections.first else { return }
        if case let .drive(id) = selection, visibleConnections.contains(where: { $0.id == id }) { return }
        selection = .drive(first.id)
    }
}

private extension Connection {
    func matchesSearch(_ query: String) -> Bool {
        if name.localizedStandardContains(query) || provider.title.localizedStandardContains(query) { return true }
        if provider == .aws || provider == .googleCloudStorage, provider.rawValue.localizedStandardContains(query) { return true }
        switch backend {
        case .s3Compatible:
            return bucketPath.localizedStandardContains(query) || URL(string: endpoint)?.host()?.localizedStandardContains(query) == true
        case .gcs:
            return bucketPath.localizedStandardContains(query)
        case .googleDrive:
            return storageName.localizedStandardContains(query)
        case .sftp:
            return sftp.host.localizedStandardContains(query) || sftp.remotePath.localizedStandardContains(query)
        }
    }
}
