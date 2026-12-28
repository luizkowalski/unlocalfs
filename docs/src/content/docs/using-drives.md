---
title: Using drives
description: Manage file activity, refresh files, and disconnect safely.
---

Drives mount in `~/UnlocalFS`. Files you open are cached on your Mac, so apps can read and edit them at local speed. Changes upload to your bucket after you close the file.

The app shows pending uploads and will not disconnect a drive until they finish.

While files upload or download, UnlocalFS keeps your Mac from sleeping automatically. The display can still turn off. To cover short gaps between files, UnlocalFS allows automatic sleep again 10 seconds after it last detects a transfer starting or making progress.

Select a connected drive to see its activity.

- When nothing is moving, the empty Activity table tells you that all changes are uploaded.
- While files move, it shows how many files are uploading, above a table of every file with its folder, status, and size. The table fills the window and scrolls when the list is long.

Failed uploads come first, then files that upload or download, then files that wait, then finished files. Each group is sorted by name.

A failed upload shows **Upload failed**; click it to see the error from the storage server and when UnlocalFS tries again. Failed uploads do not count in the uploading total. A file that uploads again after a failure shows an orange retry icon next to its progress.

Uploads and downloads show their own progress when available. A finished upload, or a download that got the whole file, stays in the table as Uploaded or Downloaded for 30 seconds, so small files that move in less than a second still show.

A download gets only the parts of a file that an app reads. Finder and Quick Look read parts of files to show previews, so files you did not open can show as downloading for a few seconds and stop before 100%. The list refreshes twice a second while files move.

Below the table, the Speed graph shows the last minute of upload speed above the line and download speed below it, with the current speeds at the top. Point at the graph to see the speeds at that moment. UnlocalFS records the speed of every connected drive, so the graph keeps its last minute when you switch between drives.

Click **Show Inspector** in the toolbar, or choose **View → Show Inspector**, to see the drive settings and how much of its cache limit the drive uses on your Mac. When the cache is full, the oldest copies are cleared. UnlocalFS remembers whether the panel is open.

A disconnected drive shows where it opens in Finder and a **Connect** button instead of its activity. Select **Connect when UnlocalFS opens** below the button to turn on the same drive setting without opening the editor.

Deletions are not shown because rclone does not report Finder deletions in its activity data. Disconnect the drive yourself when you are finished.

UnlocalFS sends a notification when files on a drive cannot upload, with the error when the storage server reports one. While uploads fail, the drive page shows the latest error below its status. UnlocalFS tries again on its own, up to every 5 minutes, while the drive stays connected.

If you click **Disconnect** while uploads are pending, a system alert explains that the drive will stay connected until uploads finish. Choose **OK** to keep working. Its status shows the pending upload count, and the activity list shows progress. The app tells you when uploads finish, so you know it is safe to try disconnecting again.

UnlocalFS also sends a notification when files finish uploading, with one notification per drive.

- A single file shows its name. Several files show their count, up to "100+ files".
- The notification comes when no file waits to upload, so a large copy gives one notification at the end.
- If you tried to disconnect the drive, it also says you can disconnect.
- Turn this off with **Notify when uploads finish** in Settings; the notification for a disconnect you tried still appears.
- UnlocalFS counts a file once per run, and does not count `.DS_Store` files and `._` files.

Downloads remain visible in the activity list; they do not add a separate disconnect restriction.

If macOS cannot eject a drive, a system alert asks you to close files and stop apps using it.

- Choose **Keep Connected** to leave it mounted, or **Try Again** after closing the files.
- Retrying only disconnects; it does not reconnect a drive that has already been disconnected.

Other connection problems show their explanation below the drive status as plain text.

**Disconnect All** starts without confirmation and disconnects all drives at the same time. Drives that cannot disconnect stay connected, and UnlocalFS selects the first of them. Resolve the problem, then try again.

Changes made to the bucket from other apps or Macs show within 5 minutes. To see them sooner, click **Refresh** in the app, or choose **Refresh Files** in the **Drive** menu, the sidebar menu, or the menu bar.

If a drive shows **Needs reconnect**, click **Reconnect** in the app or menu bar. UnlocalFS tries a normal eject, waits for the old service to stop, and connects again using the same cache.

- A service that does not answer at all is force-ejected and stopped.
- Recovery stops while uploads are pending, or if the drive cannot eject or the old service cannot be stopped.
- Wake and network changes refresh drive health; reconnecting stays manual.

The activity table shows each file’s name, folder, transfer status, and size. When you switch drives, the table shows **Checking activity…** until it receives that drive’s activity. Drag the column headers’ dividers to adjust their widths. Click **Upload failed** to see the error and retry time.

To stop an upload, click the ⓧ button next to a file that waits, uploads, or failed.

:::caution
UnlocalFS stops the upload by deleting the file from the drive, so you lose the changes you did not upload.
:::

A confirmation with a **Stop and Delete** button shows first: the file is deleted from this drive, and if the server has an older copy, that copy is deleted too.

- If the upload finishes before you confirm, UnlocalFS deletes nothing and tells you.
- If the drive is disconnected, UnlocalFS deletes nothing and asks you to reconnect.
- While an app keeps the file open, macOS hides it under a `.nfs` name until the app closes it.
- When you stop a large S3 upload that is in progress, its parts can stay in the bucket. **Clean Up Unfinished Uploads…** removes them after a day.

## Finder badges and menu

The UnlocalFS Finder extension shows the upload status of each file and folder on a connected drive:

- A gray circle with dots: UnlocalFS has not checked the file yet. It changes to another badge within a few seconds.
- A green check: the file is on the server.
- A blue arrow: the file waits to upload or uploads now.
- A red mark: an upload failed. UnlocalFS tries again on its own. Select the drive in the app to see the error.

A folder shows the status of the files in it: a red mark if one of them failed, a blue arrow if one of them waits, and a green check when all of them are on the server. The drive icon in `~/UnlocalFS` shows the status of the whole drive.

Wait for the green check before you disconnect the drive or close your Mac.

The extension also adds **Copy Share Link**, **Duplicate on Server**, and **Show Versions…** to the menu when you right-click files, and **Show Recently Deleted…** when you right-click a folder. It shows only the items that work for the selection. See [Sharing links](/sharing-links/), [Duplicating files](/duplicating-files/), and [File versions](/file-versions/).

:::caution
Files that you delete on a drive do not go to the Trash. On an S3 bucket with versioning, you can get them back with [Recently Deleted](/file-versions/#recently-deleted).
:::

- The extension is off until you turn it on. Open **UnlocalFS → Settings** and click **Turn On…** next to **Finder Extension**. macOS opens the page where you turn on the UnlocalFS extension.
- Badges show only while UnlocalFS runs.
- A badge can be a few seconds old. After you save a file, it can show its old badge until UnlocalFS checks the drive again, which it does every 3 seconds, or every second while files transfer. A file that Finder shows for the first time has the gray badge until UnlocalFS has checked it.

## Clean up unfinished uploads

S3 uploads a large file in parts. If an upload stops before it finishes, for example because the Mac lost power or UnlocalFS was forced to quit, the parts stay in the bucket. Finder and the S3 console do not list them, but the storage provider still bills them until a lifecycle rule removes them.

To remove them, connect the drive and choose **Clean Up Unfinished Uploads…** from the **Drive** menu or the **More** menu on the drive page. UnlocalFS first counts the unfinished uploads in the drive's bucket and folder.

- Uploads that started more than a day ago are removed after you confirm.
- Newer uploads stay, because they can still be running on this or another Mac.
- Your files do not change.
- If the bucket has no uploads older than a day, UnlocalFS says so and removes nothing.
- The command is not available for read-only drives, SFTP, Google Cloud Storage, or Google Drive.

A drive with a folder also includes unfinished uploads in sibling folders whose names start with the same text, such as `photos2` for `photos`. Only uploads older than a day are removed there too.

## Pin a drive

Right-click a drive in the sidebar and choose **Pin Drive** to keep it at the top of both the sidebar and the menu bar. You can also choose **Pin Drive** from the drive’s **More** menu or its menu bar submenu. Choose **Unpin Drive** to return it to its usual position.

Pinned drives appear first, even in search results. Each group stays in alphabetical order. Pins stay on this Mac when you rename a drive or restart UnlocalFS. A duplicate starts unpinned. Pinning a drive does not connect it.

## Menu bar and quitting

Each drive in the menu shows its provider icon. The submenu of an encrypted drive shows **Encrypted drive** below its status.

Closing the window removes UnlocalFS from the Dock and keeps it in the menu bar, where you can connect, disconnect, and open drives. Choose **Open UnlocalFS** to show the window and Dock icon again.

Each drive shows its status next to its name. Green means connected. Blue means the drive is busy or uploading files. The upload count includes files waiting to upload. Orange means the drive needs attention. Gray appears while UnlocalFS checks a drive or when it is disconnected or ejected.

Click the menu bar icon and type in **Search drives**. In both the menu bar and sidebar, you can search by drive name, provider, bucket, hostname, or remote folder. Search ignores spaces at the start and end of your query. For example, `cafe` finds **Café** and `sftp` finds your SFTP drives. Clear the field or reopen the menu to see all drives. The sidebar search stays separate.

Press **Return** in the menu bar search field to open the first result in Finder. Pinned matches come first. UnlocalFS connects or reconnects the drive if needed. If the field is blank, there are no matches, or the first drive is unavailable, Return does nothing.

**Disconnect All Drives** applies to every connected drive, including drives hidden by the search.

To hide the menu-bar icon, turn off **Show in menu bar** in **UnlocalFS → Settings**. UnlocalFS then stays in the Dock after you close the window.

During transfers, the menu bar shows the total speed across all drives next to the filled drive icon. **↑** shows uploads and **↓** shows downloads. If both are active, you see both speeds side by side. Finder previews also count as downloads.

The speeds update every second while files move. UnlocalFS counts the bytes that moved, so a folder of small files shows its speed too. The Speed graph uses the same values. Each speed disappears when it reaches zero. Files waiting to upload do not add to the speed.

To hide both speeds, turn off **Show transfer speeds in menu bar** in **UnlocalFS → Settings**. This setting is on by default.

When no speed is shown, the icon is filled while a drive is connected. It shows turning arrows for pending uploads or a down arrow for downloads. With Reduce Motion enabled, the upload arrows stay still.

If a menu-bar disconnect is blocked by pending uploads or an eject failure, the main window opens to show its alert.

When you quit with drives connected, choose **Disconnect All and Quit** to try to disconnect them first, or **Cancel** to keep the app running. The app tries every active drive. If a drive cannot disconnect, UnlocalFS stays open and shows the drive error so you can close the files or apps using it and try again.

If the app closes unexpectedly, the drives keep running and the app picks them up again the next time it opens.

## Shortcuts

| Action | Shortcut |
|---|---|
| New connection | ⌘N |
| Edit the selected connection | ⌘I |
| Duplicate the selected connection | ⌘D |
| Delete the selected connection | ⌘⌫ |
| Select a drive by its position in the sidebar | ⌘1–⌘9 |
| Connect the selected drive | ⌘K |
| Disconnect the selected drive | ⌘E |
| Open the selected drive in Finder | ⌘O |
| Refresh the selected drive’s files | ⌘R |
| Show or hide the inspector | ⌃⌘I |
| Search drives in the sidebar | ⌘F |
| Settings | ⌘, |

Hold **⌘** to show each drive's number in the sidebar. The number shortcuts follow the first nine drives in the sidebar, with pinned drives first. Traffic does not count. When you search, **⌘1** selects the first match. Selecting a drive leaves its connection unchanged.

Press **Return** in the sidebar search field to move to the list, then **Return** again to connect or open the selected drive. Press **Esc** to close the search and return focus to the list. Connecting a drive also closes the search.

Use the **Drive** menu to connect, disconnect, open, or refresh the selected drive. Right-click a drive in the sidebar to see its available commands. In the drive toolbar, choose **More** to pin or unpin the drive, edit, duplicate, or delete its connection, or show its log.

You can only edit or delete a drive while it is disconnected. The delete shortcut is disabled while you add or edit a connection.

## Finder files and dates

S3 has no real folders, so folders show the time the drive connected as their modification date. Files show their own dates.

Finder can write `.DS_Store` files, and macOS can add `._` files when copying files with extended attributes. These files upload like other files. See [troubleshooting](/troubleshooting/) for the Finder setting.
