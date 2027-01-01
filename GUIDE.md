# Using SysEye

Click the menu bar readings to open the dashboard. Click outside or click the readings again to close it. To show the panel automatically after one second, enable **Settings → Dashboard → Open on hover**. The chevron expands the panel. Use Settings to choose which graphs and how many top apps to show.

Move across any dashboard graph to compare all the visible readings at the same timestamp. The strip below the cards shows the time and extra details, such as disk reads and writes. The top CPU apps stay live. Move off the graph to return to live readings. Click a card to open its graph in Performance.

Double-click the menu bar readings for Performance. Move the pointer across a CPU or GPU graph to compare both values at the same moment. Right-click the CPU graph to switch between total usage and individual cores. Select Memory and then Swap for swap history.

In Processes, search by name or PID. Click a column header to sort. **Quit App** requests a normal quit from a selected regular app after confirmation. Use the vertical list of graphs to open a resource in Performance.

## What the numbers mean

SysEye samples about once a second and keeps up to two minutes of readings in memory. Rates need two samples. The full process list and GPU client timings are collected only while Processes is open.

- **CPU** uses the full machine as 100%. One fully occupied core on a ten-core Mac accounts for about 10%. The dashboard ranks regular apps by their main process. Helpers appear separately in Processes.
- **Memory** includes non-purgeable internal memory, wired memory and compressed pages. Each process shows its physical footprint. The swap graph uses currently allocated swap space. Byte units scale by 1024.
- **GPU** uses the graphics driver’s device reading. Per-process estimates use changes in visible GPU client execution time. Overlapping work, different sampling intervals and unavailable counters can affect totals.
- **Disk** measures block storage activity. macOS accounts for per-process disk I/O separately, so those figures can differ from device activity.
- **Network** counts active en interfaces such as Wi-Fi and Ethernet. The summary adds both directions. Performance plots download and upload separately.

## Cleanup

Choose **Cleanup** at the bottom of the dashboard or use the shortcut that appears when you hover over Disk. Press **Scan** to see eligible items and their sizes. Neither opening Cleanup nor scanning removes anything.

Scanning reads local Trash and looks for `SysEye-*.tmp` files older than seven days in SysEye’s own Temporary cache folder. It leaves browser caches, shared temporary folders, project workspaces and cloud storage alone. The scanner skips links, items owned by others, nested volumes, recognized cloud placeholders and Git metadata. macOS may restrict Trash access.

Nothing starts selected. A selected folder includes its contents. Check the names and sizes carefully because **permanent deletion cannot be undone**. SysEye checks items again before removing them. If files change or an operation is interrupted, a folder may be only partly emptied. Scan again after an error.
