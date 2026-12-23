# shotclip

macOS 截圖後，自動把圖片放進剪貼簿，原本的截圖檔照樣保留。

*Copies every macOS screenshot to the clipboard while keeping the file.*

macOS 內建只能選「存檔」或「進剪貼簿」其中一個，shotclip 讓兩個同時成立。它是一支 Swift 寫的選單列小程式，沒有第三方套件，也不會連網。

## 安裝

需要 Xcode 或 Command Line Tools（`xcode-select --install`）。

```sh
git clone https://github.com/HACO8888/shotclip.git
cd shotclip
./shotclip.sh install
```

第一次啟動時，系統會詢問是否允許 ShotClip 取用桌面，請按「允許」。之後登入時會自動啟動。

照平常的方式截圖（`⌘⇧3`、`⌘⇧4`、`⌘⇧5`），就能按 `⌘V` 貼上。如果右下角有縮圖，要等它消失。

目前只在 macOS 27（Apple silicon）上測試過。

## 選擇要不要縮圖

右下角的縮圖還在畫面上時，macOS 還沒把截圖寫成檔案，所以 ShotClip 也拿不到圖片。點選單列的 ShotClip 圖示，可以選你要的方式：

| 選項 | 多久能貼上 | 差別 |
|---|---|---|
| 立即複製（不顯示縮圖） | 不到 1 秒 | 不能從縮圖直接拖曳或標記 |
| 顯示縮圖（約 5 秒後才複製） | 縮圖消失後 | 保留 macOS 原本的行為，把縮圖往右滑掉可以提早複製 |

安裝時不會更動這個設定，macOS 預設是顯示縮圖。

從選單按「結束 ShotClip」後，下次登入會再自動啟動。想馬上開回來就執行 `./shotclip.sh install`。

## 指令

| 指令 | 作用 |
|---|---|
| `./shotclip.sh install` | 安裝並啟動，更新程式後也用這個 |
| `./shotclip.sh status` | 查看是否執行中，以及最近的紀錄 |
| `./shotclip.sh thumbnail on` 或 `off` | 開關右下角縮圖，和選單裡的選項相同 |
| `./shotclip.sh uninstall` | 停止並移除 |

## 哪些圖片會被複製

- 只複製剛截的圖，不理會資料夾裡的其他圖片、舊截圖和螢幕錄影。
- 把縮圖直接拖到其他 app 時，macOS 不會存檔，所以不會進剪貼簿。
- 截圖格式設成 JPG 或 HEIC 時，剪貼簿裡會是 PNG，原檔不變。
- 多螢幕同時截圖會產生多個檔案，剪貼簿只留最後一張。

## 沒有反應時

先執行 `./shotclip.sh status` 看紀錄。

- **紀錄顯示無法讀取資料夾**：到「系統設定」的「隱私權與安全性」，在「檔案與檔案夾」裡允許 ShotClip，再執行一次 `./shotclip.sh install`。
- **改過截圖的存檔位置**：重新執行 `./shotclip.sh install`，讓它讀取新位置。

## 運作方式

shotclip 用 FSEvents 監看截圖資料夾，看到新圖片就檢查 macOS 替截圖加上的 `kMDItemIsScreenCapture` 屬性，確認是截圖、而且檔案寫完了，才放進剪貼簿。

安裝時會產生這些檔案，`uninstall` 會全部移除：

- `~/Applications/ShotClip.app`
- `~/Library/LaunchAgents/tw.haco.shotclip.plist`
- `~/Library/Logs/shotclip.log`

## 測試

```sh
./tests/test.sh
```

測試會擷取螢幕角落的一小塊當素材，並使用獨立的資料夾和剪貼簿，不會動到你正在用的剪貼簿。

## 授權

[MIT](LICENSE)
