import FinderSync
import SwiftUI
import UnlocalFSPresentation

struct SettingsView: View {
    @Environment(AppViewModel.self) private var model
    @AppStorage(AppDelegate.showsMenuBarExtraKey) private var showsMenuBarExtra = true
    @AppStorage(AppDelegate.showsMenuBarSpeedsKey) private var showsMenuBarSpeeds = true
    @AppStorage(AppDelegate.notifiesUploadsKey) private var notifiesUploads = true
    @State private var finderExtensionEnabled = FIFinderSyncController.isExtensionEnabled

    var body: some View {
        Form {
            Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
            Toggle(isOn: $showsMenuBarExtra) {
                Text("Show in menu bar")
                Text("When the menu bar icon is off, UnlocalFS stays in the Dock after you close its window.")
            }
            Toggle("Show transfer speeds in menu bar", isOn: $showsMenuBarSpeeds)
                .disabled(!showsMenuBarExtra)
            Toggle(isOn: $notifiesUploads) {
                Text("Notify when uploads finish")
                Text("Files that finish uploading together share one notification per drive.")
            }
            LabeledContent {
                if finderExtensionEnabled {
                    Text("On")
                } else {
                    Button("Turn On…") { FIFinderSyncController.showExtensionManagementInterface() }
                }
            } label: {
                Text("Finder extension")
                Text("Shows upload status in Finder and adds Copy Share Link and Duplicate on Server to its right-click menu.")
                if !finderExtensionEnabled {
                    Text("While it is off, you cannot copy share links, duplicate files on the server, or show versions from Finder.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
        .onAppear { model.syncOpensAtLogin() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            finderExtensionEnabled = FIFinderSyncController.isExtensionEnabled
        }
    }
}
