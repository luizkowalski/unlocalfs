import Foundation
import UnlocalFSDomain

public extension AppViewModel {
    var visibleConnections: [Connection] {
        connections(matching: searchQuery)
    }

    func connections(matching query: String) -> [Connection] {
        query.isEmpty ? orderedConnections : orderedConnections.filter { $0.name.localizedStandardContains(query) }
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
