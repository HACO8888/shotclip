// shotclip：macOS 截圖一存檔，就把圖片複製到剪貼簿（原檔保留）。
//
// 用法：shotclip [--watch 資料夾] [--pasteboard 名稱]
// 這些參數都是測試用的，平常不帶參數即可。

import AppKit
import CoreServices
import ImageIO
import ServiceManagement
import UniformTypeIdentifiers

/// 介面文字以英文為 key，翻譯放在 Resources/<語言>.lproj/Localizable.strings。
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// 紀錄一律用英文，回報問題時才好對照。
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

    /// 先讀一次資料夾，讓系統在啟動時就詢問權限，而不是等到第一次截圖。
    /// 使用者回應前讀取會一直卡住，所以在背景進行，選單列圖示才能馬上出現。
    func start() {
        DispatchQueue.global().async { [self] in
            do {
                _ = try FileManager.default.contentsOfDirectory(atPath: folder)
            } catch {
                log("Cannot read \(folder): \(error.localizedDescription)")
            }
            DispatchQueue.main.async { [self] in
                guard startStream() else {
                    log("Cannot start watching files")
                    exit(1)
                }
                log("Watching: \(folder)")
            }
        }
    }

    private func startStream() -> Bool {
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
        return FSEventStreamStart(stream)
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
                log("Cannot read screenshot: \((path as NSString).lastPathComponent)")
            }
            return
        }

        handled = handled.filter { Date().timeIntervalSince($0.value) < maxAge * 2 }
        handled[id] = Date()
        pasteboard.clearContents()
        let ok = pasteboard.setData(png, forType: .png)
        log("\(ok ? "Copied" : "Could not write to the clipboard"): \((path as NSString).lastPathComponent)")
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
        log("Launch at login: \(enabled ? "on" : "off")")
    } catch {
        log("Cannot change launch at login: \(error.localizedDescription)")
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
        alert.messageText = L("Move ShotClip to the Applications folder first")
        alert.informativeText = L("Then open it again from there.")
        alert.addButton(withTitle: L("OK"))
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
    private let login = NSMenuItem(title: L("Launch at login"), action: #selector(toggleLogin), keyEquivalent: "")
    private let instant = NSMenuItem(title: L("Copy immediately (no thumbnail)"), action: #selector(hideThumbnail), keyEquivalent: "")
    private let delayed = NSMenuItem(title: L("Show thumbnail (copies after about 5 seconds)"), action: #selector(showThumbnail), keyEquivalent: "")

    override init() {
        super.init()
        statusItem.button?.image = NSImage(
            systemSymbolName: "camera.viewfinder", accessibilityDescription: "ShotClip")
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(NSMenuItem(title: L("After taking a screenshot"), action: nil, keyEquivalent: ""))
        menu.addItem(instant)
        menu.addItem(delayed)
        menu.addItem(.separator())
        menu.addItem(login)
        menu.addItem(NSMenuItem(title: L("Quit ShotClip"), action: #selector(quit), keyEquivalent: "q"))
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
        log(ok ? "Thumbnail: \(shows ? "on" : "off")" : "Cannot change the thumbnail setting")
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
watcher.start()
// 測試時會同時開好幾個，不需要圖示
let statusMenu = isTesting ? nil : StatusMenu()
app.run()
