# SysEye 1.2.1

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
