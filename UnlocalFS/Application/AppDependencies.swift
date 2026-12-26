import Foundation
import UnlocalFSDomain
import UnlocalFSInfrastructure
import UnlocalFSPresentation

@MainActor struct AppDependencies {
    let model: AppViewModel
    let viewModels: ViewModelFactory
    let finder: FinderSyncResponder

    static func live() -> AppDependencies {
        let paths = AppPaths.standard
        let contents = Bundle.main.bundleURL.appending(path: "Contents")
        let repository = SavedConnectionRepository(store: ConnectionStore(url: paths.config), credentials: Keychain())
        let initialConnections = Result {
            try paths.prepare()
            return try repository.all()
        }
        let traffic = TrafficStore(url: paths.traffic)
        let drives = MountService(
            executable: contents.appending(path: "Helpers/rclone"),
            helperDirectory: contents.appending(path: "Resources/libexec"),
            paths: paths, traffic: traffic, googleClient: GoogleClient(
                id: Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? "",
                secret: Bundle.main.object(forInfoDictionaryKey: "GoogleClientSecret") as? String ?? "",
            ),
        )
        let versionsWindows = VersionsWindows(fileVersions: FileVersionsUseCase(drives: drives))
        let desktop = MacOSDesktopServices(paths: paths, versionsWindows: versionsWindows)
        let model = AppViewModel(
            initialConnections: initialConnections, repository: repository, drives: drives,
            deleteConnection: DeleteConnectionUseCase(repository: repository, drives: drives),
            connectDrive: ConnectDriveUseCase(repository: repository, drives: drives),
            signInAgain: SignInAgainUseCase(repository: repository, drives: drives),
            exportConfig: ExportRcloneConfigUseCase(repository: repository, drives: drives),
            quit: QuitUseCase(drives: drives), desktop: desktop,
        )
        return AppDependencies(model: model, viewModels: ViewModelFactory(
            app: model, repository: repository, drives: drives, saveConnection: SaveConnectionUseCase(repository: repository, drives: drives),
            traffic: traffic,
        ), finder: FinderSyncResponder(
            app: model, drives: drives, shareFiles: ShareFilesUseCase(repository: repository, drives: drives),
            duplicateFiles: DuplicateFilesUseCase(repository: repository, drives: drives), desktop: desktop,
        ))
    }
}
