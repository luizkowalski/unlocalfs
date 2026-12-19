---
title: Traffic
description: See how much data each drive uploaded and downloaded.
---

The **Traffic** row at the top of the sidebar shows how much data your drives moved over the network in the last 30 days. Select it to open the Traffic page.

Choose **30 Days**, **90 Days**, or **12 Months**. The chart shows a bar for each day, or for each month when the range is longer than three months, with upload above the line and download below it.

Drag across the chart to see only those days, and click the ✕ next to the title to see the whole period again.

To see other dates, choose **Custom**, then click the dates in the title. Pick a preset such as **Last Month**, or click the first and last day in the calendar and click **Apply**.

The page shows the total for all drives, split into upload and download.

The list shows each drive that moved data, with a bar for its share.

One line under the list names the drives that moved nothing. A deleted drive still shows in periods where it moved data.

- The calendar starts weeks on the first day of the week set in **System Settings → General → Language & Region**. Days follow your Mac's time zone.
- Only data that moves over the network counts. Opening a file that is already in the cache, renaming or moving files in Finder, and **Duplicate** do not count.
- Previews count as downloads, because Finder reads the file to show them.
- UnlocalFS saves the numbers every hour, when a drive disconnects, and when a new day starts.
  - If the app quits unexpectedly while drives stay connected, it catches up the next time it opens.
  - If your Mac shuts down unexpectedly, up to an hour of traffic can be lost.
- Traffic history starts when you install this version, so the first months show less than your real use.
- The numbers count file data only. Your provider's bill can be higher, because it also counts requests and folder listings.
