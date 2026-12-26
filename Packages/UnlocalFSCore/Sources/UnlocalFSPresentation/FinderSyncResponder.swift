import Foundation
import UnlocalFSDomain

@MainActor public final class FinderSyncResponder {
    private let app: AppViewModel
    private let drives: any DriveGateway
    private let shareFiles: ShareFilesUseCase
    private let duplicateFiles: DuplicateFilesUseCase
    private let desktop: any DesktopServices
    private var announcedSnapshot: FinderSnapshot?

    public init(app: AppViewModel, repository: any ConnectionRepository, drives: any DriveGateway, desktop: any DesktopServices) {
        self.app = app
        self.drives = drives
        shareFiles = ShareFilesUseCase(repository: repository, drives: drives)
        duplicateFiles = DuplicateFilesUseCase(repository: repository, drives: drives)
        self.desktop = desktop
        app.onStatusChange = { [weak self] in self?.announceChange() }
    }

    private var servingDrives: [(connection: Connection, status: MountStatus)] {
        app.connections.compactMap { connection in app.servingStatus(connection).map { (connection, $0) } }
    }

    private var snapshot: FinderSnapshot {
        FinderSnapshot(drives: servingDrives.map { FinderSnapshot.Drive(mount: desktop.mountLocation($0.connection), uploads: $0.status.uploads) })
    }

    private var checkedAt: [URL: Date] {
        Dictionary(servingDrives.map { (desktop.mountLocation($0.connection), app.statusCheckedAt[$0.connection.id] ?? .distantPast) }, uniquingKeysWith: min)
    }

    private func menu(for files: [URL]) -> [FinderMenuItem] {
        let owners = files.map { versionsTarget(for: $0)?.connection }
        guard let connection = owners.first ?? nil, owners.allSatisfy({ $0 == connection }) else { return [] }
        let showsVersions = files.count == 1 && connection.versionsRefusal == nil
        if files.contains(where: \.hasDirectoryPath) {
            return showsVersions ? [FinderMenuItem(title: String(localized: .showRecentlyDeleted), command: .showVersions)] : []
        }
        var menu: [FinderMenuItem] = []
        if connection.shareLinkRefusal == nil {
            menu += ShareLinkExpiry.allCases.map { FinderMenuItem(title: $0.menuTitle, command: .copyShareLink($0)) }
        }
        if connection.serverCopyRefusal == nil {
            menu.append(FinderMenuItem(title: String(localized: .duplicateOnServer), command: .duplicateOnServer))
        }
        if showsVersions {
            menu.append(FinderMenuItem(title: String(localized: .showVersions), command: .showVersions))
        }
        return menu
    }

    private func versionsTarget(for file: URL) -> VersionsTarget? {
        if let drive = drives.remoteFile(file, among: app.connections) {
            return VersionsTarget(connection: drive.connection, path: drive.path, isFolder: file.hasDirectoryPath)
        }
        let driveRoot = app.connections.first { app.servingStatus($0) != nil && file.path(inside: desktop.mountLocation($0)) == "" }
        return driveRoot.map { VersionsTarget(connection: $0, path: "", isFolder: true) }
    }

    private func copyShareLinks(for files: [URL], expiry: ShareLinkExpiry) async {
        do {
            let links = try await shareFiles.execute(files, expiry: expiry)
            desktop.copyShareLinks(links)
            desktop.notify(
                title: String(localized: .linksCopied(links.count)),
                body: String(localized: .anyoneCanDownload(expiry.title)), fallbackToAlert: false,
            )
        } catch let error as FileActionError {
            desktop.notify(title: String(localized: .couldNotCopyLink(error.file.lastPathComponent)), body: error.localizedDescription, fallbackToAlert: true)
        } catch {
            desktop.notify(title: String(localized: .couldNotCopyShareLinks), body: error.localizedDescription, fallbackToAlert: true)
        }
    }

    private func duplicateOnServer(_ files: [URL]) async {
        do {
            let copies = try await duplicateFiles.execute(files)
            desktop.notify(
                title: String(localized: .filesDuplicated(copies.count)),
                body: ListFormatter.localizedString(byJoining: copies.map { ($0 as NSString).lastPathComponent }), fallbackToAlert: false,
            )
        } catch let error as FileActionError {
            desktop.notify(title: String(localized: .couldNotDuplicate(error.file.lastPathComponent)), body: error.localizedDescription, fallbackToAlert: true)
        } catch {
            desktop.notify(title: String(localized: .couldNotDuplicateFiles), body: error.localizedDescription, fallbackToAlert: true)
        }
    }

    public func reply(to request: FinderSyncRequest) -> FinderSyncReply {
        switch request {
        case let .snapshot(since):
            let snapshot = snapshot
            let version = snapshot.hashValue
            let checkedAt = checkedAt
            return since == version ? .unchanged(checkedAt: checkedAt) : .snapshot(snapshot, version: version, checkedAt: checkedAt)
        case let .menu(files):
            return .menu(menu(for: files))
        case let .run(command, files):
            switch command {
            case let .copyShareLink(expiry): Task { await copyShareLinks(for: files, expiry: expiry) }
            case .duplicateOnServer: Task { await duplicateOnServer(files) }
            case .showVersions:
                guard let target = files.first.flatMap(versionsTarget) else { return .failed }
                desktop.showVersions(target)
                return .windowOpened
            }
            return .accepted
        }
    }

    private func announceChange() {
        let snapshot = snapshot
        guard snapshot != announcedSnapshot else { return }
        announcedSnapshot = snapshot
        desktop.announceFinderChange()
    }
}

private extension ShareLinkExpiry {
    var menuTitle: String {
        switch self {
        case .hour: String(localized: .copyShareLinkHour)
        case .day: String(localized: .copyShareLinkDay)
        case .week: String(localized: .copyShareLinkWeek)
        }
    }
}
