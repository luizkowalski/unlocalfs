<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.png">
    <img src="assets/logo.png" alt="UnlocalFS app icon: an open hard drive with a cloudy blue sky reflected in its disk" width="220">
  </picture>
</p>

<h1 align="center">UnlocalFS</h1>

UnlocalFS puts your S3 or Google Cloud Storage bucket, a Google Drive folder, or your SFTP server, in Finder. Add a connection once, click **Connect**, and it shows up as a drive you can browse, open, and save to like any other folder on your Mac. You can connect the whole bucket, or just one folder of it as its own drive.

<h2 align="center">Works with</h2>

<table align="center" role="presentation">
  <tr>
    <td align="center" width="180"><img src="docs/public/providers/amazon-s3.svg" alt="" width="36" height="36"><br>Amazon S3</td>
    <td align="center" width="180"><img src="docs/public/providers/cloudflare.svg" alt="" width="36" height="36"><br>Cloudflare R2</td>
    <td align="center" width="180"><img src="docs/public/providers/gcs.svg" alt="" width="36" height="36"><br>Google Cloud Storage</td>
    <td align="center" width="180"><img src="docs/public/providers/google-drive.svg" alt="" width="36" height="36"><br>Google Drive</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/public/providers/minio.svg" alt="" width="36" height="36"><br>MinIO</td>
    <td align="center"><img src="docs/public/providers/wasabi.svg" alt="" width="36" height="36"><br>Wasabi</td>
    <td align="center"><img src="docs/public/providers/digital-ocean.svg" alt="" width="36" height="36"><br>DigitalOcean Spaces</td>
    <td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/public/providers/sftp-dark.svg"><img src="docs/public/providers/sftp.svg" alt="" width="36" height="36"></picture><br>SFTP</td>
  </tr>
</table>

<p align="center">Plus any other S3-compatible storage.</p>

## Features

- **Finder integration:** Open, edit, and save files in your bucket or on your SFTP server like any other folder on your Mac.
- **Encrypted drives:** Encrypt file contents and names before upload, so your storage provider can’t read them. Export an rclone config to get your files back without UnlocalFS.
- **Google Cloud Storage:** Sign in with your Google account in the browser, or import a service-account key. UnlocalFS keeps either in your Keychain.
- **Google Drive:** Sign in with your Google account to keep files in a Google Drive folder. UnlocalFS sees only the files it made.
- **SFTP servers:** Sign in with a password, a private key, or ssh-agent. UnlocalFS asks you to check the server's key fingerprint before it connects for the first time.
- **Mount a folder as a drive:** Turn one folder in a bucket or on a server into its own drive.
- **Read-only drives:** Open files while blocking apps from changing or deleting them through the drive.
- **Automatic connections:** Open UnlocalFS at login and connect your chosen drives automatically.
- **Safe disconnects:** Prevent a drive from disconnecting while uploads are pending or need a retry.
- **Drive health:** Check drives after wake and network changes. Reconnect an unavailable drive while keeping its cache.
- **Notifications:** Get told when uploads finish, grouped in one notification per drive, and when uploads fail. A drive you tried to disconnect tells you when it is safe.
- **Finder badges:** See in Finder which files and folders are uploaded, still uploading, or failed. Turn on the Finder extension in Settings.
- **Sharing links:** Right-click a file on an S3 drive in Finder to copy a link that expires after 1 hour, 1 day, or 7 days.
- **Refresh files:** See changes made from other apps or Macs right away.
- **Duplicate connections:** Reuse a drive’s settings and credentials to connect another folder quickly.
- **No tracking:** Connect directly to your storage provider, with no UnlocalFS account, analytics, or telemetry.

![UnlocalFS window with an R2 drive uploading files](assets/unlocal.png)

## Documentation

Read the [user guide](https://unlocalfs.com) for installation, connection and drive settings, encryption, sharing links, and troubleshooting.

## Install

Download the latest `UnlocalFS-<version>.dmg` from [Releases](https://github.com/luizkowalski/unlocalfs/releases), open it, and drag **UnlocalFS** to Applications. It requires macOS 15 or later and a Mac with Apple silicon (M1 or later).

The app is not notarized yet, so macOS blocks it the first time. Remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/UnlocalFS.app
```

You can also open the app once, then choose **System Settings → Privacy & Security → Open Anyway**.

## Build from source

You need Xcode and [Mise](https://mise.jdx.dev/getting-started.html):

```sh
mise install
mise xcode               # opens the project in Xcode; build and run with Cmd+R
mise test                # runs all tests
swiftformat .            # formats the code
swiftlint lint --strict  # runs SwiftLint
```

`mise test` runs all tests, including drives mounted against local S3 and SFTP servers and Keychain, with `xcodebuild test -scheme UnlocalFSCore-Package` in `Packages/UnlocalFSCore`. The tests use `xcodebuild` and not `swift test`, because before Xcode 27 only `xcodebuild` generates the Swift symbols for the String Catalogs.

CI does not use Mise. It runs the same `xcodebuild test` command with Xcode 27, then checks the format with `swiftformat --lint .`, lints, and builds the app with Xcode 27, for every pull request and every push to `main`. Publishing a GitHub release builds the app with Xcode 27 and attaches a DMG to the release. The release tag sets the app version.

Builds use ad-hoc signing by default. To use the same development certificate for local Debug and Release builds, including Xcode's Cmd+R, create `Signing.local.xcconfig` in the repository root:

```xcconfig
CODE_SIGN_IDENTITY = Apple Development: Your Name (CERTIFICATE_ID)
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Find the certificate name with `security find-identity -v -p codesigning` and your Team ID in Xcode's account settings. This file is ignored by Git. Run `mise xcode` once to regenerate the project; later edits to the file apply on the next build.

Google sign-in needs the UnlocalFS OAuth client. Without it, the app says that Google sign-in is not available. For a local build, add the client to `Signing.local.xcconfig`:

```xcconfig
GOOGLE_CLIENT_ID = CLIENT_ID.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET = CLIENT_SECRET
```

Releases use the signing certificate and the `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` secrets configured in GitHub. A release stops when the client is missing.

The app uses Clean Architecture with MVVM and Observation:

- `UnlocalFSDomain` owns connection rules, repository and drive interfaces, and save, delete, toggle, share, and quit use cases.
- `UnlocalFSInfrastructure` implements JSON persistence, Keychain storage, rclone commands, and filesystem operations. It depends on Domain.
- `UnlocalFSFinderLink` holds the message port between the app and the Finder extension. It depends on Domain.
- `UnlocalFSPresentation` contains the view models. It depends only on Domain. `AppViewModel` shares window and menu bar state; `ViewModelFactory` creates the editor and activity models.
- `UnlocalFS/Presentation` contains the SwiftUI views.
- `UnlocalFS/Application` constructs dependencies and handles macOS lifecycle events, Finder, clipboard, notifications, and login registration.

SwiftPM target dependencies enforce the core boundary. App polling follows the app lifecycle; activity polling follows the view lifecycle. Existing configuration and Keychain formats remain compatible. See [the architecture guide](docs/architecture.md).

## Documentation development

See [docs/README.md](docs/README.md) to run the documentation site locally and add screenshots.

## License

UnlocalFS bundles rclone, which is released under the [MIT License](https://github.com/rclone/rclone/blob/master/COPYING). See `packaging/THIRD_PARTY_NOTICES.txt`.
