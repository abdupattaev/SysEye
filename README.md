<p align="center"><img src="docs/icon.png" width="96" alt="SysEye icon"></p>

# SysEye

A free, open-source task manager for the macOS menu bar.

I built SysEye because I wanted to glance at a few live graphs while building things on my Mac. Most of the tools I tried cost money or locked me into a layout I couldn’t change. I wanted to choose what I saw and get back to work. I hope you find it useful too.

**[Download SysEye 1.2.1 for Apple silicon](https://github.com/abdupattaev/SysEye/raw/refs/heads/main/docs/downloads/SysEye-1.2.1-arm64.zip)** · [Project page](https://abdupattaev.github.io/SysEye/) · [Release notes](https://github.com/abdupattaev/SysEye/blob/main/RELEASES.md)

## Getting started

The download targets **Apple silicon and macOS 26 or later**. Unzip it, move **SysEye.app** into Applications and open it. This build is ad hoc signed and hasn’t been notarized by Apple. macOS may block it. You can also [build it locally](#build-from-source).

SysEye enables Open at Login on first launch. You can switch it off in Settings. Closing the window keeps the readings in the menu bar. Press ⌘Q to quit.

| Action | What you’ll see |
| --- | --- |
| Click the menu bar readings | A dashboard with CPU, GPU, memory, swap, disk and network graphs |
| Double-click | Performance history for the last 30 seconds, one minute or two minutes |
| Right-click the CPU graph | Separate graphs for each performance and efficiency core |
| Choose Processes | A searchable, sortable list of running processes |
| Choose Settings | Menu bar readings, optional one-second hover, chart styles and themes |

Readings stay on your Mac. CPU percentages are relative to the whole machine. Per-process GPU numbers are estimates and may not add up to the overall reading. A dash means macOS didn’t provide the data.

**Cleanup is optional.** It scans your local Trash and SysEye’s own temporary files older than a week. Review the list and sizes before selecting anything. Confirmed deletion is permanent. [More about the readings and cleanup](GUIDE.md).

## Build from source

Use Xcode with a macOS 26 or newer SDK. The release was built with Xcode 27.3 on Apple silicon. No third-party packages are required.

```sh
git clone https://github.com/abdupattaev/SysEye.git
cd SysEye
./build.sh
open SysEye.app
```

Run `./test.sh` to check sampling, menu actions and cleanup safeguards. Cleanup tests use disposable files in the build folder.

## License

[MIT](LICENSE). Free for everyone to use, modify and share. [Bug reports and ideas](https://github.com/abdupattaev/SysEye/issues) are welcome.
