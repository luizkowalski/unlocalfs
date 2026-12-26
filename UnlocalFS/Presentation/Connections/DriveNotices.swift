import SwiftUI
import UnlocalFSDomain
import UnlocalFSPresentation

struct DriveNotices: View {
    @Environment(AppViewModel.self) private var model
    let connection: Connection

    var body: some View {
        let problem = model.problem(connection)
        let failure = model.uploadFailure(connection)
        let isOffline = model.isOffline(connection)
        let signingIn = model.isSigningIn(connection)
        if problem != nil || failure != nil || isOffline || signingIn {
            FittedScrollView {
                if signingIn {
                    notice("Signing in to Google", systemImage: "person.badge.key") {
                        Text("Finish signing in in your browser.")
                    } actions: {
                        Button("Cancel Sign-In") { model.cancelSignIn(connection) }
                    }
                }
                if let problem {
                    problemNotice(problem)
                }
                if let failure {
                    uploadFailureNotice(failure.uploadError)
                }
                if isOffline {
                    Label("Network unavailable. Cached files are kept.", systemImage: "wifi.slash")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func problemNotice(_ problem: String) -> some View {
        notice("Connection needs attention", systemImage: "exclamationmark.triangle") {
            Text(problem).textSelection(.enabled)
        } actions: {
            if model.needsSignIn(connection) { signInAgainButton }
            Button("Check Again") { Task { await model.checkAgain(connection) } }
        }
    }

    private func uploadFailureNotice(_ error: String?) -> some View {
        notice("Uploads are failing", systemImage: "exclamationmark.triangle") {
            if let error {
                Text(error).textSelection(.enabled)
            } else {
                Text("rclone did not report a reason. The log has the details.")
            }
            Text("UnlocalFS tries again on its own, up to every 5 minutes, while the drive stays connected.")
        } actions: {
            if model.needsSignIn(connection) { signInAgainButton }
            if error == nil {
                Button("Show Log") { model.openLog(connection) }
            }
        }
    }

    private var signInAgainButton: some View {
        GoogleSignInButton(title: Text("Sign In Again…")) { await model.signInAgain(connection) }
    }

    private func notice(
        _ title: LocalizedStringKey, systemImage: String, @ViewBuilder message: () -> some View, @ViewBuilder actions: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Label(title, systemImage: systemImage)
                .font(.headline)
            VStack(alignment: .leading, spacing: 12) { message() }.font(.callout).foregroundStyle(.secondary)
            actions()
            Divider()
        }
    }
}

private struct FittedScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: height)
    }
}
