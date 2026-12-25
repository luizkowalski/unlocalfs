import Foundation
import Testing
import UnlocalFSDomain
@testable import UnlocalFSPresentation
import UnlocalFSTestSupport

@MainActor final class AppSearchTests {
    let fixture: ViewModelFixture

    init() throws { fixture = try ViewModelFixture() }

    deinit { fixture.remove() }

    private func appWithUnlocals() throws -> AppViewModel {
        for name in ["Backups", "Homelab", "Homelab Media", "Café"] {
            try fixture.repository.save(Connection.s3(name: name), credentials: Credentials())
        }
        return fixture.app()
    }

    @Test func queryFiltersTheSidebarIgnoringCaseAndAccents() throws {
        let app = try appWithUnlocals()
        app.openSearch()

        let expectations = [
            ("homelab", ["Homelab", "Homelab Media"]),
            ("  Homelab Media ", ["Homelab Media"]),
            ("CAFE", ["Café"]),
            ("  ", ["Backups", "Café", "Homelab", "Homelab Media"]),
            ("", ["Backups", "Café", "Homelab", "Homelab Media"]),
            ("zzz", []),
        ]
        for (query, names) in expectations {
            app.searchQuery = query
            #expect(app.visibleConnections.map(\.name) == names, "query “\(query)”")
            #expect(app.showsTraffic == query.allSatisfy(\.isWhitespace), "query “\(query)”")
        }
    }

    @Test func menuSearchLeavesTheSidebarAndSelectionAlone() throws {
        let app = try appWithUnlocals()
        app.openSearch()
        app.searchQuery = "Backups"
        app.submitSearch()

        let matches = app.connections(matching: "lab")

        #expect(matches.map(\.name) == ["Homelab", "Homelab Media"])
        #expect(app.connections(matching: "").map(\.id) == app.connections.map(\.id))
        #expect(app.visibleConnections.map(\.name) == ["Backups"])
        #expect(app.selected?.name == "Backups")
    }

    @Test func searchMatchesTheProviderAndItsStorageDetails() throws {
        let archive = Connection.s3(name: "Archive", endpoint: "https://café.example.org:9000", bucket: "reports", folder: "annual") {
            $0.provider = .aws
        }
        let cloud = Connection.gcs(name: "Cloud") {
            $0.bucket = "invoices"
            $0.folder = "paid"
        }
        let photos = Connection.googleDrive(name: "Photos", folder: "Viagens/Verão")
        let server = Connection.sftp { $0.sftp.remotePath = "/srv/music" }
        for drive in [archive, cloud, photos, server] { try fixture.repository.save(drive, credentials: Credentials()) }
        let app = fixture.app()

        for (query, drive) in [
            ("AWS", archive), ("amazon s3", archive), ("cafe.example", archive), ("xn--caf-dma", archive), ("reports/annual", archive),
            ("GCS", cloud), ("google cloud", cloud), ("invoices", cloud), ("paid", cloud),
            ("google drive", photos), ("verao", photos),
            ("sftp", server), ("FILES.example", server), ("/srv/music", server),
        ] {
            app.searchQuery = query
            #expect(app.visibleConnections == [drive], "query “\(query)”")
        }
    }

    @Test func searchIgnoresInactiveProviderFieldsAndEndpointSecrets() throws {
        let drive = Connection.s3(endpoint: "https://user:secret@objects.example.org/?token=private") {
            $0.sftp.host = "old.server"
        }
        try fixture.repository.save(drive, credentials: Credentials.s3())
        let app = fixture.app()

        #expect(app.connections(matching: "objects") == [drive])
        for query in ["old.server", "https", "secret", "private"] {
            #expect(app.connections(matching: query).isEmpty, "query “\(query)”")
        }
    }

    @Test func menuReturnTargetsTheFirstVisibleDriveWithoutSkippingAnUnavailablePin() async throws {
        let first = Connection.sftp(name: "Home")
        let media = Connection.sftp(name: "Media")
        for drive in [first, media] { try fixture.repository.save(drive, credentials: Credentials()) }
        let app = fixture.app()
        await app.refresh()
        app.statuses[first.id]?.isMounted = true

        #expect(app.menuSearchResult(matching: "") == nil)
        #expect(app.menuSearchResult(matching: "  ") == nil)
        #expect(app.menuSearchResult(matching: "unknown") == nil)
        #expect(app.menuSearchResult(matching: " sftp ") == first)
        app.togglePin(media)
        #expect(app.menuSearchResult(matching: "sftp") == media)

        app.edit(media)
        #expect(app.menuSearchResult(matching: "sftp") == nil)
    }

    @Test func pinnedMatchesComeFirstWithoutChangingTheSearchOrSelection() throws {
        let app = try appWithUnlocals()
        let media = try #require(app.connections.first { $0.name == "Homelab Media" })
        let cafe = try #require(app.connections.first { $0.name == "Café" })
        let selected = app.selected
        app.openSearch()
        app.searchQuery = "home"

        app.togglePin(media)
        app.togglePin(cafe)

        #expect(app.selected == selected)
        #expect(app.visibleConnections.map(\.name) == ["Homelab Media", "Homelab"])
        #expect(app.connections(matching: "").map(\.name) == ["Café", "Homelab Media", "Backups", "Homelab"])
        #expect(app.connections(matching: "zzz").isEmpty)
        app.submitSearch()
        #expect(app.selected == media)

        app.togglePin(media)
        #expect(app.visibleConnections.map(\.name) == ["Homelab", "Homelab Media"])
        #expect(app.selected == media)
    }

    @Test func numberShortcutsFollowTheFirstNineVisibleDrives() throws {
        let archives = (1 ... 9).map { Connection.s3(name: "Archive \($0)") }
        let server = Connection.sftp(name: "Work")
        for drive in archives + [server] { try fixture.repository.save(drive, credentials: Credentials()) }
        let app = fixture.app()
        app.togglePin(server)

        app.selection = .traffic
        #expect(!app.selectDrive(number: 0))
        #expect(app.selection == .traffic)
        #expect(app.selectDrive(number: 1))
        #expect(app.selected == server)
        #expect(app.selectDrive(number: 9))
        #expect(app.selected == archives[7])
        #expect(!app.selectDrive(number: 10))
        #expect(app.selected == archives[7])

        app.searchQuery = "archive 9"
        #expect(app.selectDrive(number: 1))
        #expect(app.selected == archives.last)
        #expect(!app.selectDrive(number: 2))
        #expect(app.selected == archives.last)

        app.closeSearch()
        #expect(app.selectDrive(number: 1))
        #expect(app.selected == server)
    }

    @Test func shortcutNumbersMatchTheDrivesTheySelect() throws {
        let archives = (1 ... 9).map { Connection.s3(name: "Archive \($0)") }
        let server = Connection.sftp(name: "Work")
        for drive in archives + [server] { try fixture.repository.save(drive, credentials: Credentials()) }
        let app = fixture.app()
        app.togglePin(server)

        #expect(app.visibleConnections.map(app.shortcutNumber) == [1, 2, 3, 4, 5, 6, 7, 8, 9, nil])
        for drive in app.visibleConnections.prefix(9) {
            #expect(try app.selectDrive(number: #require(app.shortcutNumber(drive))))
            #expect(app.selected == drive)
        }

        app.searchQuery = "archive 9"
        #expect(app.shortcutNumber(archives[8]) == 1)
        #expect(app.shortcutNumber(server) == nil)
    }

    @Test func fieldClosesOnEscOrWhenEmptyAndUnfocused() throws {
        let app = try appWithUnlocals()

        app.openSearch()
        app.searchQuery = "ho"
        app.closeSearchIfEmpty()
        #expect(app.isSearching)

        app.searchQuery = "  "
        #expect(app.isSearching)
        app.closeSearchIfEmpty()
        #expect(!app.isSearching)
        #expect(app.searchQuery.isEmpty)

        app.openSearch()
        app.searchQuery = "ho"
        app.closeSearch()
        #expect(!app.isSearching)
        #expect(app.searchQuery.isEmpty)
    }

    @Test func deletingASearchResultPrefersRemainingMatchesThenPinnedDrives() async throws {
        let app = try appWithUnlocals()
        try app.togglePin(#require(app.connections.first { $0.name == "Café" }))
        app.openSearch()
        app.searchQuery = "home"
        app.submitSearch()

        try await app.delete(#require(app.selected))

        #expect(app.selected?.name == "Homelab Media")
        try await app.delete(#require(app.selected))
        #expect(app.selected?.name == "Café")
    }

    @Test func submittingSelectsTheFirstMatchUnlessAMatchIsAlreadySelected() throws {
        let app = try appWithUnlocals()
        let backups = try #require(app.connections.first { $0.name == "Backups" })
        let media = try #require(app.connections.first { $0.name == "Homelab Media" })
        app.openSearch()
        app.searchQuery = "homelab"

        app.selection = .drive(backups.id)
        app.submitSearch()
        #expect(app.selected?.name == "Homelab")

        app.selection = .drive(media.id)
        app.submitSearch()
        #expect(app.selected == media)

        app.selection = .traffic
        app.submitSearch()
        #expect(app.selected?.name == "Homelab")

        app.searchQuery = "zzz"
        app.selection = .drive(backups.id)
        app.submitSearch()
        #expect(app.selected == backups)
    }

    @Test func connectingClosesTheSearchOnlyOnceTheDriveCanConnect() async throws {
        let first = Connection.s3(name: "First")
        let second = Connection.s3(name: "Second")
        for connection in [first, second] { try fixture.repository.save(connection, credentials: Credentials.s3()) }
        try "Connection failed".write(to: fixture.root.appending(path: "test-error"), atomically: true, encoding: .utf8)
        let app = fixture.app()

        app.openSearch()
        app.searchQuery = "fir"
        await app.toggle(first)

        #expect(app.isSearching)
        #expect(app.searchQuery == "fir")

        await app.refresh()
        await app.activate(first)

        #expect(!app.isSearching)
        #expect(app.searchQuery.isEmpty)
        #expect(app.selected == first)

        app.openSearch()
        app.searchQuery = "sec"
        await app.toggle(second)

        #expect(!app.isSearching)
        #expect(app.searchQuery.isEmpty)
    }
}
