// shotclip：macOS 截圖一存檔，就把圖片複製到剪貼簿（原檔保留）。
//
// 用法：shotclip [--watch 資料夾] [--pasteboard 名稱]
// 這些參數都是測試用的，平常不帶參數即可。

import AppKit
import CoreServices
import ImageIO
import ServiceManagement
import UniformTypeIdentifiers

func log(_ message: String) {
    print("\(Date().formatted(.iso8601)) \(message)")
}

func option(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

/// FSEvents 回報的是解析過 symlink 的路徑（/private/var/...），比對前要先統一。
func realPath(_ path: String) -> String {
    guard let resolved = realpath((path as NSString).expandingTildeInPath, nil) else { return path }
    defer { free(resolved) }
    return String(cString: resolved)
}

/// 系統設定的截圖存檔位置，沒設定時是桌面。
func screenshotFolder() -> String {
    let location = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
    return location.flatMap { $0.isEmpty ? nil : $0 } ?? "~/Desktop"
}

final class Watcher {
    /// 只處理剛產生的檔案，之後改名、開啟或編輯舊截圖都不會動到剪貼簿。
    private let maxAge: TimeInterval = 30
    private let folder: String
    private let pasteboard: NSPasteboard
    private var handled: [String: Date] = [:]
    private var stream: FSEventStreamRef?

    init(folder: String, pasteboard: NSPasteboard) {
        self.folder = realPath(folder)
        self.pasteboard = pasteboard
    }

    func start() -> Bool {
        // 先讀一次資料夾，讓系統在啟動時就跳出權限詢問，而不是等到第一次截圖。
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: folder)
        } catch {
            log("無法讀取 \(folder)：\(error.localizedDescription)")
        }

        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        let callback: FSEventStreamCallback = { _, info, _, paths, _, _ in
            let watcher = Unmanaged<Watcher>.fromOpaque(info!).takeUnretainedValue()
            let changed = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
            for path in Set(changed) where watcher.isCandidate(path) { watcher.handle(path) }
        }
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
            | kFSEventStreamCreateFlagNoDefer
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, [folder] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.1, FSEventStreamCreateFlags(flags))
        else { return false }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else { return false }
        log("監看中：\(folder)")
        return true
    }

    private func isCandidate(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard !url.lastPathComponent.hasPrefix("."),
              UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
        else { return false }
        return url.deletingLastPathComponent().path == folder
    }

    private func handle(_ path: String, previousID: String? = nil, retries: Int = 20) {
        var info = stat()
        guard stat(path, &info) == 0 else { return }
        let born = Date(timeIntervalSince1970: TimeInterval(info.st_birthtimespec.tv_sec))
        guard Date().timeIntervalSince(born) < maxAge else { return }

        // 用 inode 而不是路徑辨識，同一張截圖改名或更新屬性時才不會重複複製。
        let id = "\(info.st_ino)-\(info.st_size)-\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec)"
        guard handled[id] == nil else { return }

        // 事件可能比寫檔完成早到。ImageIO 對寫到一半的檔案也會回報完整，
        // 所以要等大小和修改時間連續兩次都沒變才讀取。
        guard id == previousID, isScreenshot(path), let png = pngData(path) else {
            if retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.handle(path, previousID: id, retries: retries - 1)
                }
            } else if access(path, R_OK) != 0 || isScreenshot(path) {
                log("無法讀取截圖：\((path as NSString).lastPathComponent)")
            }
            return
        }

        handled = handled.filter { Date().timeIntervalSince($0.value) < maxAge * 2 }
        handled[id] = Date()
        pasteboard.clearContents()
        let ok = pasteboard.setData(png, forType: .png)
        log("\(ok ? "已複製" : "寫入剪貼簿失敗")：\((path as NSString).lastPathComponent)")
    }

    /// macOS 會在截圖檔加上這個屬性，靠它區分截圖和資料夾裡的其他圖片。
    private func isScreenshot(_ path: String) -> Bool {
        getxattr(path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }

    private func pngData(_ path: String) -> Data? {
        guard let data = FileManager.default.contents(atPath: path),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        if CGImageSourceGetType(source) as String? == UTType.png.identifier { return data }

        // 截圖格式設成 JPG、HEIC 等時轉成 PNG，各種 app 才都貼得上。
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

func setLoginItem(_ enabled: Bool) {
    do {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        log("登入時自動啟動：\(enabled ? "開啟" : "關閉")")
    } catch {
        log("無法變更登入時自動啟動：\(error.localizedDescription)")
    }
}

/// 以 App 執行時的啟動檢查。測試直接執行程式，不會經過這裡。
func prepareApp() {
    let bundle = Bundle.main
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundle.bundleIdentifier ?? "")
        .filter { $0.processIdentifier != getpid() }
    guard others.isEmpty else { exit(0) }

    // 直接從 dmg 或下載資料夾打開時，路徑是暫時的，登入時會找不到 App。
    if bundle.bundlePath.hasPrefix("/Volumes/") || bundle.bundlePath.contains("/AppTranslocation/") {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "請先把 ShotClip 拖到「應用程式」資料夾"
        alert.informativeText = "移過去之後再打開一次就可以了。"
        alert.addButton(withTitle: "好")
        alert.runModal()
        exit(0)
    }

    freopen(NSHomeDirectory() + "/Library/Logs/shotclip.log", "a", stdout)
    setvbuf(stdout, nil, _IOLBF, 0)

    // 只在第一次啟動時設定，之後尊重使用者的選擇
    if !UserDefaults.standard.bool(forKey: "didSetLoginItem") {
        setLoginItem(true)
        UserDefaults.standard.set(true, forKey: "didSetLoginItem")
    }
}

/// 選單列圖示，讓使用者選擇要不要保留 macOS 的截圖縮圖。
final class StatusMenu: NSObject, NSMenuDelegate {
    private static let domain = "com.apple.screencapture" as CFString
    private static let key = "show-thumbnail" as CFString

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let login = NSMenuItem(title: "登入時自動啟動", action: #selector(toggleLogin), keyEquivalent: "")
    private let instant = NSMenuItem(title: "立即複製（不顯示縮圖）", action: #selector(hideThumbnail), keyEquivalent: "")
    private let delayed = NSMenuItem(title: "顯示縮圖（約 5 秒後才複製）", action: #selector(showThumbnail), keyEquivalent: "")

    override init() {
        super.init()
        statusItem.button?.image = NSImage(
            systemSymbolName: "camera.viewfinder", accessibilityDescription: "ShotClip")
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(NSMenuItem(title: "截圖後", action: nil, keyEquivalent: ""))
        menu.addItem(instant)
        menu.addItem(delayed)
        menu.addItem(.separator())
        menu.addItem(login)
        menu.addItem(NSMenuItem(title: "結束 ShotClip", action: #selector(quit), keyEquivalent: "q"))
        for item in menu.items where item.action != nil { item.target = self }
        statusItem.menu = menu
    }

    /// 每次打開選單都重新讀取，這樣用指令或系統截圖工具改過設定，選單也會是對的。
    func menuNeedsUpdate(_ menu: NSMenu) {
        CFPreferencesAppSynchronize(Self.domain)
        // 沒設定過時，macOS 預設會顯示縮圖。
        let shows = CFPreferencesCopyAppValue(Self.key, Self.domain) as? Bool ?? true
        instant.state = shows ? .off : .on
        delayed.state = shows ? .on : .off
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func hideThumbnail() { setThumbnail(false) }
    @objc private func showThumbnail() { setThumbnail(true) }
    @objc private func toggleLogin() {
        setLoginItem(SMAppService.mainApp.status != .enabled)
        // 使用者曾在系統設定關掉時，只能由使用者自己在那裡重新打開
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
    @objc private func quit() { NSApp.terminate(nil) }

    private func setThumbnail(_ shows: Bool) {
        CFPreferencesSetAppValue(Self.key, shows as CFBoolean, Self.domain)
        let ok = CFPreferencesAppSynchronize(Self.domain)
        log(ok ? "縮圖已\(shows ? "開啟" : "關閉")" : "無法變更縮圖設定")
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
if CommandLine.arguments.contains("--unregister") {
    setLoginItem(false)
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let isTesting = option("--watch") != nil
if !isTesting { prepareApp() }

let watcher = Watcher(
    folder: option("--watch") ?? screenshotFolder(),
    pasteboard: option("--pasteboard").map { NSPasteboard(name: .init($0)) } ?? .general)
guard watcher.start() else {
    log("無法啟動檔案監看")
    exit(1)
}
// 測試時會同時開好幾個，不需要圖示
let statusMenu = isTesting ? nil : StatusMenu()
app.run()
