---
title: Troubleshooting
description: Resolve connection, upload, and Finder issues.
---

## macOS blocks the app

The app is not notarized yet. Follow the first-launch steps in [Getting started](/getting-started/#install).

## A connection test fails

Check the endpoint, region, bucket, and credentials in [Connection settings](/connection-settings/).

- Use the service endpoint without the bucket or a folder path.
- Include the session token when your credentials require one.

Check that your credentials have access to the bucket and that your storage endpoint is reachable.

For encrypted drives, an incorrect password or unencrypted names in the top folder can prevent connection. See [Encryption](/encryption/).

## A Google Drive connection is empty or fails

- **Files that you have in Google Drive do not show.** The drive shows only what UnlocalFS made. See [Google Drive](/google-drive/#what-the-drive-shows).
- **Sign In Again shows a different-account error.** Sign in with the Google account that you used when you added the drive. Its files are in that account.
- **Files do not open, but no uploads wait.** If Google ends the sign-in, Finder can show read errors without a sign-in notice. Disconnect and connect the drive, then sign in again with the same account.
- **Uploads fail after a large copy.** [Google limits Workspace users to 750 GB of uploads and copies in 24 hours](https://developers.google.com/workspace/drive/api/guides/limits#additional_constraints). Uploads stay queued and retry automatically. Google may block more uploads for 24 hours.

## A Google Cloud Storage connection fails

- **Google sign-in does not finish.** Sign-in waits for your browser for up to 5 minutes. Click **Cancel Sign-In** and try again.
  - Only one Google sign-in runs at a time, so finish or cancel the other one first.
  - If another app uses port 53682 on your Mac, sign-in fails at once with that message. Quit the other app, then try again.
- **The drive shows Needs Google sign-in.** Google ended the sign-in. Click **Sign In Again…** on the drive page. The drive stays connected and waiting uploads resume. If your organization requires frequent sign-in, this can happen often.
- **Files do not open, but no upload waits.** When Google ends the sign-in and nothing waits to upload, Finder shows read errors but the drive page shows no sign-in notice. Disconnect and connect the drive. UnlocalFS then asks you to sign in again.
- **The key is not accepted.** Import the JSON key file you downloaded from Google Cloud. Check that the service account and its key still exist.
- **The bucket is not found.** UnlocalFS does not create buckets. Create the bucket in the Google Cloud console, or check the bucket name. See [Google Cloud Storage](/google-cloud-storage/).
- **Access is denied.** Give your Google account or the service account the **Storage Object User** role on the bucket. Check the bucket name. A new sign-in does not change this.
- **Uploads fail.** Check that the role is on the bucket and that the key is not expired or disabled. The drive page shows the error.

Test Connection shows that UnlocalFS can list the folder. It does not check write permission.

## An SFTP connection fails

- **The server is unknown or its key changed.** UnlocalFS shows the server's fingerprint and does not connect until you approve it. Check the fingerprint with the server's administrator before you choose **Trust and Connect**. For a changed key, find out why before you choose **Replace Key and Connect**.
- **UnlocalFS cannot read a key file.** Check that the path in the connection exists and that you can read it.
- **ssh-agent is not available.** Start an agent and load a key with `ssh-add`, or enter the agent's socket in the connection. UnlocalFS does not start an agent, and it does not fall back to a password.
- **Sign-in fails.** Check the username, password, or key passphrase. The server must accept the sign-in option you chose.
- **A folder is not found.** An empty folder means your home folder. A folder that starts with `/` is a path from the server's root.

Test Connection shows that UnlocalFS can list the folder. It does not check write permission. If uploads fail, the drive page shows the error and blocks an unsafe disconnect.

## A drive needs reconnecting

Click **Reconnect** in the app or menu bar. UnlocalFS tries a normal eject, waits for the old service to stop, and connects using the same cache.

- If the drive's service answers but cannot report its status, UnlocalFS checks its upload queue first and waits while uploads are pending.
- If the service does not answer at all, UnlocalFS stops it with a forced eject and terminates the process, because a service that cannot answer cannot save its uploads either.
- Recovery also stops if the drive cannot eject.

Close files open on the drive before trying again.

Wake and network changes refresh drive health. Reconnecting stays manual.

## Uploads fail or disconnect is blocked

Select the drive to see why uploads fail.

- The drive page shows the latest error, and **Upload failed** in Activity shows each file's error and next try.
- UnlocalFS sends a notification with the error when files cannot upload.
- It tries again on its own, up to every 5 minutes, while the drive stays connected.

Restore network access and check that the credentials still allow writes and that the storage is not full.

The app will not disconnect while uploads are pending or need a retry. It sends a notification when uploads finish, and always does so if you tried to disconnect.

:::caution
Do not delete the cache while uploads are pending.
:::

If large uploads to an SFTP drive fail with "the server may not support multi-thread uploads", the server does not support **Multi-connection uploads**. Follow the steps in [Drive settings](/drive-settings/#advanced) to turn the option off.

Click **Log** in the drive toolbar to inspect the drive log. Logs are in `~/Library/Logs/UnlocalFS`.

When a log reaches 5 MB, UnlocalFS starts a new one and keeps the two previous logs, with the date in their names. Older logs are deleted.

## A drive cannot eject

A drive cannot eject while an app has a file open on it. Finder and Quick Look open files for a short time to show previews.

When you disconnect, UnlocalFS tries again for 10 seconds before it shows an error. If the error stays, quit the apps that use files on the drive and try again.

## Files download when you did not open them

Finder and Quick Look read parts of files to show icons, previews, and details such as the length of a video. UnlocalFS cannot tell these reads apart from a copy, so they show in the drive's activity as downloads.

They get only the parts the apps read, usually a few megabytes, and stop well before 100%.

A bigger cache limit keeps these parts on your Mac, so Finder does not download them again.

## Changes from another app do not appear

Changes made through another app, drive, or Mac normally appear within 5 minutes. Click **Refresh** in the app, or choose **Refresh Files** in the **Drive** menu, sidebar menu, or menu bar, to see them sooner.

Avoid editing the same file through two drives at once: one save can overwrite the other.

## Finder badges or menu items are missing

- Open **UnlocalFS → Settings**. If **Finder extension** shows **Turn On…**, click it and turn on the UnlocalFS extension.
- UnlocalFS must run. Badges and menu items go away when you quit it.
- The share and duplicate items show only for files, not folders, and only when all selected files are on one drive that supports them. **Show Versions…** and **Show Recently Deleted…** show for one file or one folder on an S3 drive.
- If you have more than one copy of UnlocalFS on your Mac, macOS can load the extension from an old copy. Remove the old copies and turn on the extension again.

## Versions do not load

The window shows the server's error.

An `AccessDenied` error means that the drive's access key cannot read versions. Give it the `s3:ListBucketVersions`, `s3:GetObjectVersion`, and `s3:GetBucketVersioning` permissions.

Some S3-compatible providers do not support versions.

## Copy Share Link is missing

Turn on the Finder extension: open **UnlocalFS → Settings** and click **Turn On…** next to **Finder extension**.

Links require a connected, unencrypted S3 drive and an uploaded file. SFTP drives do not support links.

## Finder adds .DS_Store files

To stop Finder from writing `.DS_Store` files on network drives, run:

```sh
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
killall Finder
```

This setting applies to all network drives. macOS can still add `._` files when copying files with extended attributes.
