<img src="assets/icon.png" width="128" alt="ShotClip 圖示">

# shotclip

macOS 截圖後，自動把圖片放進剪貼簿，原本的截圖檔照樣保留。

*Copies every macOS screenshot to the clipboard while keeping the file.*

macOS 內建只能選「存檔」或「進剪貼簿」其中一個，shotclip 讓兩個同時成立。它是一支 Swift 寫的選單列小程式，沒有第三方套件，也不會連網。

## 安裝

1. 從 [Releases](https://github.com/HACO8888/shotclip/releases/latest) 下載 `ShotClip.dmg`。
2. 打開後把 ShotClip 拖到「應用程式」資料夾，再從那裡打開。
3. 系統詢問是否允許 ShotClip 取用桌面時，按「允許」。

需要 macOS 13 以上，Apple silicon 和 Intel 都能用。App 已經過 Apple 公證，由 Lazco Corporation 的開發者憑證簽署。

照平常的方式截圖（`⌘⇧3`、`⌘⇧4`、`⌘⇧5`），就能按 `⌘V` 貼上。如果右下角有縮圖，要等它消失。

實際只在 macOS 27（Apple silicon）上測試過，其他環境如果有問題，歡迎開 issue。

## 選擇要不要縮圖

右下角的縮圖還在畫面上時，macOS 還沒把截圖寫成檔案，所以 ShotClip 也拿不到圖片。點選單列的 ShotClip 圖示，可以選你要的方式：

| 選項 | 多久能貼上 | 差別 |
|---|---|---|
| 立即複製（不顯示縮圖） | 不到 1 秒 | 不能從縮圖直接拖曳或標記 |
| 顯示縮圖（約 5 秒後才複製） | 縮圖消失後 | 保留 macOS 原本的行為，把縮圖往右滑掉可以提早複製 |

安裝時不會更動這個設定，macOS 預設是顯示縮圖。

## 登入時自動啟動

第一次打開後就會設定好。不需要的話，在選單取消勾選「登入時自動啟動」。

## 哪些圖片會被複製

- 只複製剛截的圖，不理會資料夾裡的其他圖片、舊截圖和螢幕錄影。
- 把縮圖直接拖到其他 app 時，macOS 不會存檔，所以不會進剪貼簿。
- 截圖格式設成 JPG 或 HEIC 時，剪貼簿裡會是 PNG，原檔不變。
- 多螢幕同時截圖會產生多個檔案，剪貼簿只留最後一張。

## 沒有反應時

先看紀錄檔 `~/Library/Logs/shotclip.log`。

- **紀錄顯示無法讀取資料夾或截圖**：到「系統設定」的「隱私權與安全性」，在「檔案與檔案夾」裡允許 ShotClip，再重新打開 App。
- **改過截圖的存檔位置**：從選單結束 ShotClip，再重新打開，讓它讀取新位置。

## 移除

在選單取消勾選「登入時自動啟動」，按「結束 ShotClip」，再把 App 丟到垃圾桶。

## 運作方式

shotclip 用 FSEvents 監看截圖資料夾，看到新圖片就檢查 macOS 替截圖加上的 `kMDItemIsScreenCapture` 屬性，確認是截圖、而且檔案寫完了，才放進剪貼簿。

## 從原始碼安裝

需要 Xcode 或 Command Line Tools（`xcode-select --install`）。

```sh
git clone https://github.com/HACO8888/shotclip.git
cd shotclip
./shotclip.sh install
```

App 會裝在 `~/Applications`。

| 指令 | 作用 |
|---|---|
| `./shotclip.sh install` | 編譯、安裝並打開，更新程式後也用這個 |
| `./shotclip.sh status` | 查看是否執行中，以及最近的紀錄 |
| `./shotclip.sh thumbnail on` 或 `off` | 開關右下角縮圖，和選單裡的選項相同 |
| `./shotclip.sh uninstall` | 停止並移除 |
| `./tests/test.sh` | 執行測試 |
| `swift assets/make-icon.swift` | 重新產生 App 圖示 |
| `./package.sh` | 打包成簽署並公證過的 dmg，需要 Developer ID 憑證 |

測試會擷取螢幕角落的一小塊當素材，並使用獨立的資料夾和剪貼簿，不會動到你正在用的剪貼簿。

## 授權

[MIT](LICENSE)
