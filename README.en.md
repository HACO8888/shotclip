<img src="assets/icon.png" width="128" alt="ShotClip icon">

# shotclip

[繁體中文](README.md) | English

Copies every macOS screenshot to the clipboard and keeps the file.

macOS can either save a screenshot or copy it to the clipboard, but not both. shotclip does both. It is a small menu bar app written in Swift, with no third-party dependencies and no network access.

## Install

1. Download `ShotClip.dmg` from [Releases](https://github.com/HACO8888/shotclip/releases/latest).
2. Open it, drag ShotClip to the Applications folder, and launch it from there.
3. When macOS asks whether ShotClip can access your Desktop, click Allow.

Requires macOS 13 or later, on Apple silicon or Intel. The app is notarized by Apple and signed with Lazco Corporation's Developer ID.

Take screenshots as usual (`⌘⇧3`, `⌘⇧4`, `⌘⇧5`), then paste with `⌘V`. If a thumbnail appears in the corner, wait for it to disappear first.

It has only been tested on macOS 27 with Apple silicon. If something doesn't work on your setup, please open an issue.

## Choose whether to show the thumbnail

While the thumbnail is on screen, macOS hasn't written the screenshot to disk yet, so ShotClip can't read it. Click the ShotClip icon in the menu bar to choose what you prefer. The menu is currently in Traditional Chinese only:

| Menu item | Ready to paste | Trade-off |
|---|---|---|
| 立即複製（不顯示縮圖）<br>Copy immediately, no thumbnail | In under a second | You can't drag or mark up the thumbnail |
| 顯示縮圖（約 5 秒後才複製）<br>Show thumbnail, copy after about 5 seconds | Once the thumbnail disappears | Keeps the standard macOS behavior. Swipe the thumbnail to the right to copy sooner |

Installing ShotClip doesn't change this setting. macOS shows the thumbnail by default.

## Launch at login

This is turned on the first time you open the app. To turn it off, uncheck 登入時自動啟動 (Launch at login) in the menu.

## What gets copied

- Only new screenshots. Other images in the folder, old screenshots, and screen recordings are ignored.
- If you drag the thumbnail straight into another app, macOS doesn't save a file, so nothing is copied.
- If your screenshots are saved as JPG or HEIC, the clipboard gets a PNG. The file isn't changed.
- Capturing several displays at once creates several files. Only the last one stays on the clipboard.

## Troubleshooting

Check the log at `~/Library/Logs/shotclip.log` first. Its messages are in Traditional Chinese.

- **The log says 無法讀取 (cannot read)**: in System Settings, go to Privacy & Security, then Files & Folders, and allow ShotClip. Then reopen the app.
- **You changed where screenshots are saved**: choose 結束 ShotClip (Quit ShotClip) in the menu, then reopen the app so it picks up the new location.

## Uninstall

Uncheck 登入時自動啟動 (Launch at login) in the menu, choose 結束 ShotClip (Quit ShotClip), then move the app to the Trash.

## How it works

shotclip watches the screenshot folder with FSEvents. When a new image appears, it checks for the `kMDItemIsScreenCapture` attribute that macOS adds to screenshots, waits until the file is fully written, and then copies it to the clipboard.

## Install from source

Requires Xcode or the Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/HACO8888/shotclip.git
cd shotclip
./shotclip.sh install
```

The app is installed in `~/Applications`.

| Command | What it does |
|---|---|
| `./shotclip.sh install` | Build, install, and open the app. Also use this to update |
| `./shotclip.sh status` | Show whether it is running, plus recent log entries |
| `./shotclip.sh thumbnail on` or `off` | Turn the thumbnail on or off, same as the menu |
| `./shotclip.sh uninstall` | Stop and remove the app |
| `./tests/test.sh` | Run the tests |
| `swift assets/make-icon.swift` | Regenerate the app icon |
| `./package.sh` | Build a signed and notarized dmg. Requires a Developer ID certificate |

The tests capture a small corner of the screen as sample data. They use their own folders and clipboards, so your clipboard isn't touched.

## License

[MIT](LICENSE)
