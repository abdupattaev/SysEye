# SysEye 1.3.1

[Download for Apple silicon](https://abdupattaev.github.io/SysEye/downloads/SysEye-1.3.1-arm64.zip) · [SHA-256 checksum](docs/downloads/SysEye-1.3.1-arm64.zip.sha256)

The new icon folds a ribbon of cyan, blue and violet into an S. Features, settings and system requirements are unchanged from 1.3. The build is ad hoc signed and hasn’t been notarized by Apple, so macOS may block it.

## SysEye 1.3

[Download for Apple silicon](https://abdupattaev.github.io/SysEye/downloads/SysEye-1.3-arm64.zip) · [SHA-256 checksum](docs/downloads/SysEye-1.3-arm64.zip.sha256)

- Move across any dashboard graph to [compare all six readings at the same moment](docs/screenshots/Dashboard-Inspect.png). Click a graph to open Performance.
- The dashboard has new [dark](docs/screenshots/Dashboard-Dark.png) and [light](docs/screenshots/Dashboard-Light.png) designs. The optional one-second hover preview shows a progress line and respects Reduce Motion.
- Hover over Disk for a Cleanup shortcut. Scan first, review the files and sizes, then choose what to remove. Deletion requires confirmation.

The ZIP includes SysEye.app, the user guide and the MIT license. It requires Apple silicon and macOS 26 or later. This build is ad hoc signed and hasn’t been notarized by Apple, so macOS may block it. You can also [build from source](README.md#build-from-source).

To verify the ZIP, save the checksum beside it and run `shasum -a 256 -c SysEye-1.3-arm64.zip.sha256` in that folder.

## SysEye 1.2.1

[Download for Apple silicon](https://github.com/abdupattaev/SysEye/raw/refs/heads/main/docs/downloads/SysEye-1.2.1-arm64.zip) · [SHA-256 checksum](docs/downloads/SysEye-1.2.1-arm64.zip.sha256)

The new icon frames three activity bars with blue and mint arcs. This update changes only the artwork and version number. Your settings and the way SysEye works stay the same.

The ZIP contains SysEye.app and the MIT license. It targets Apple silicon on macOS 26 and later. The binary is ad hoc signed and has not been notarized by Apple. macOS may block it. To compile your own copy, see [Build from source](README.md#build-from-source).

The packaged app icon includes sizes up to 512 pixels to keep the download small. The source build also includes a 1024-pixel icon.

To verify the ZIP, save the checksum file next to the ZIP, open Terminal in that folder and run

```sh
shasum -a 256 -c SysEye-1.2.1-arm64.zip.sha256
```

For details about GPU estimates, performance readings and optional cleanup, see the [user guide](GUIDE.md).

## SysEye 1.2

[Download for Apple silicon](https://github.com/abdupattaev/SysEye/raw/refs/heads/main/docs/downloads/SysEye-1.2-arm64.zip) · [SHA-256 checksum](docs/downloads/SHA256SUMS)

The first public release includes a customizable menu bar, six live graphs, per-core CPU history and a searchable process list. Click the menu bar readings once for the dashboard or twice for Performance. Hover is optional. Open at Login is enabled by default and can be turned off in Settings.
