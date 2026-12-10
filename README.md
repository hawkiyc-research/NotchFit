<p align="center"><img src="docs/icon.png" width="128" alt="NotchFit icon"></p>

<h1 align="center">NotchFit</h1>

<p align="center">
讓 MacBook 的瀏海消失在黑色選單列裡，而且桌布照片不會被選單列蓋住。<br>
Hide the MacBook notch in a black menu bar, without the menu bar covering your wallpaper.
</p>

[繁體中文](#繁體中文) · [English](#english)

---

## 繁體中文

### 這是什麼

NotchFit 是一個常駐在選單列的小工具。它把選單列那一條變成黑色，瀏海就融入黑色背景，看不出來。

一般的「隱藏瀏海」做法，是在桌布最上面蓋一條黑色長條，照片頂端就被遮住了。NotchFit 預設會把照片排進**選單列以下的區域**，照片完整保留，上緣剛好貼齊選單列下緣。

你照常在「系統設定 > 桌布」挑照片、選縮放方式和填充色，NotchFit 會在背景自動處理，不需要另外操作。

### 功能

- **黑色選單列**：選單列那一條塗成黑色，瀏海看不出來。
- **照片排在選單列下方**（可關閉）：依照你在系統設定選的縮放方式排版，只是排版範圍改成選單列以下。支援「填滿螢幕」、「縮放以符合螢幕」、「延展以填滿螢幕」、「置中」、「並排顯示」五種縮放方式和填充色。關閉這個選項時，照片照系統原本的方式鋪滿整個螢幕，黑色長條直接蓋在上方。
- **選單列顏色**：可選純黑，或跟隨系統設定裡這張桌布的填充色。在系統設定改了填充色，NotchFit 會自動跟著更新。
- **圓角**：把畫面四個角畫成圓角。
- **多個桌面（Spaces）**：每個桌面各自處理。切換桌面、換照片、改縮放方式、改解析度、從睡眠喚醒時都會自動更新。
- **螢幕範圍**：可選只處理 MacBook 內建螢幕（預設），或處理所有螢幕。
- **登入時自動啟動**。
- **不改動原始照片**：處理好的檔案另外存放，沒有任何桌面在用的舊檔案會自動清除。

### 系統需求

- macOS 14 或更新版本，建議用在有瀏海的 MacBook。
- 目前只在 macOS 27（Apple 晶片的 MacBook Pro）上測試過，在 macOS 14 到 26 上未經測試。

### 安裝

1. 到 [Releases](../../releases) 下載 `NotchFit-x.y.z.zip`，解壓縮。
2. 把 `NotchFit.app` 移到 **「應用程式」資料夾（/Applications）**。請務必放在這裡：在 macOS 27 上，放在其他位置的 App，系統不會記住它的選單列圖示，圖示可能一直被藏起來。
3. 打開 NotchFit。這個 App 沒有 Apple 開發者簽章，第一次打開時 macOS 會擋下來：
   - 到「系統設定 > 隱私權與安全性」，在下方找到 NotchFit，按「強制打開」。
   - 或在終端機執行：`xattr -dr com.apple.quarantine /Applications/NotchFit.app`
4. 打開後，選單列會出現 NotchFit 的圖示。

如果你用選單列圖示管理工具（例如 Bartender、Ice、BuhoBarX），新圖示可能被自動收進隱藏區，請在工具裡把它移到可見區。

### 建議的系統設定

選單列要呈現純黑，需要兩個設定都關閉：

- 「系統設定 > 選單列」中的「顯示選單列背景」
- 「系統設定 > 輔助使用 > 顯示器」中的「降低透明度」

### 使用方式

照片、縮放方式、填充色都在「系統設定 > 桌布」設定，NotchFit 會自動跟著處理。選單列圖示的選單如下：

| 選項 | 說明 | 預設 |
|---|---|---|
| Enabled | 總開關。關閉後，各桌面會換回原本的照片 | 開 |
| Fit Wallpaper Below Menu Bar | 開：照片排在選單列以下。關：照片鋪滿整個螢幕，黑條蓋在上方 | 開 |
| Menu Bar Color | Black（純黑），或 Wallpaper Fill Color（跟隨系統設定的填充色） | Black |
| Rounded Corners | 畫面四角畫成圓角 | 關 |
| Screens | MacBook Screen Only（只處理內建螢幕），或 All Screens（所有螢幕） | MacBook Screen Only |
| Launch at Login | 登入時自動啟動 | 關 |
| Quit NotchFit | 結束程式 | |

### 運作方式

1. NotchFit 讀取目前桌面的照片，以及你在系統設定選的縮放方式和填充色。
2. 產生一張和螢幕實際像素一樣大的圖：頂端是選單列高度的色條，照片依你選的方式排在下方。
3. 把這張圖設成目前桌面的桌布。
4. 其他桌面的處理版會在背景先做好，切過去時只需要套用。

背景處理會平行執行。同時處理的數量是「CPU 核心數 − 6」，保留 6 個核心給你日常使用，並受記憶體上限限制。

### 已知限制

- **macOS 只允許 App 設定「目前顯示中」那個桌面的桌布。** 所以設定變更後，每個桌面要等你第一次切過去才會更新，那一下會短暫看到原圖。
- **不支援的桌布類型**：Apple 內建的動態桌布和空拍桌布、「照片」App 的相簿、自動輪播，以及含多張影像的動態 HEIC 檔。NotchFit 只處理單張的一般照片檔。
- **「並排顯示」的照片處理後，系統設定會顯示成「置中」。** macOS 不允許 App 設定「並排顯示」，所以處理版是以「置中」方式套用；畫面上看到的仍然是並排效果。
- **用到 macOS 未公開的部分。** NotchFit 會唯讀系統的桌布紀錄檔，並透過未公開的介面取得各桌面的資訊，用來偵測「並排顯示」和預先處理其他桌面。日後 macOS 更新可能改變這些行為；讀不到時會退回只處理目前的桌面。
- **App 沒有 Apple 開發者簽章**，第一次打開需要手動允許，見上面的「安裝」。

### 進階設定

以下設定沒有放在選單裡，可以用終端機調整，改完後重新啟動 NotchFit 才會生效：

```bash
defaults write io.github.hawkiyc.NotchFit cornerRadius -float 12      # 圓角半徑（點），預設 10
defaults write io.github.hawkiyc.NotchFit barHeightAdjust -int 1      # 色條高度微調（像素），預設 0
defaults write io.github.hawkiyc.NotchFit reservedCores -int 6        # 平行處理時保留的核心數，預設 6
defaults write io.github.hawkiyc.NotchFit pollInterval -float 2       # 檢查桌布變更的間隔（秒），預設 2
```

保留核心數也可以用環境變數 `NOTCHFIT_RESERVED_CORES` 指定。

### 檔案位置

| 內容 | 位置 |
|---|---|
| 處理好的桌布 | `~/Library/Application Support/NotchFit/Generated/` |
| 處理版與原圖的對照表 | `~/Library/Application Support/NotchFit/registry.json` |
| 執行紀錄 | `~/Library/Logs/NotchFit.log`（超過 2 MB 時，舊內容移到同一資料夾的 `NotchFit.log.old`） |
| 選項設定 | `~/Library/Preferences/io.github.hawkiyc.NotchFit.plist` |

### 解除安裝

1. 在選單取消「Enabled」，然後把每個桌面都切過一次，讓它們換回原本的照片。如果跳過這一步，刪掉處理版之後，還沒換回來的桌面會找不到桌布。
2. 取消「Launch at Login」，再選「Quit NotchFit」。
3. 刪除 `/Applications/NotchFit.app`，以及上表列出的檔案和資料夾。

第 2 步一定要在刪除 App 之前做：登入項目只能由 NotchFit 自己取消，App 刪掉後就沒有程式能取消它。

**如果已經刪掉 App，卻沒有先取消「Launch at Login」：** NotchFit 不會再被啟動，但「系統設定 > 一般 > 登入項目與延伸功能」裡可能留下一筆 NotchFit。可以這樣清除：

- 在登入項目清單中選取 NotchFit，按「−」移除。
- 如果移除不掉，把 NotchFit 重新放回 `/Applications` 並打開，在選單取消「Launch at Login」，選「Quit NotchFit」，再刪除一次。系統是用 App 識別碼記錄登入項目，裝回同一個 App 後，就能由它自己把紀錄取消。

### 從原始碼編譯

需要 Xcode，或只裝 Command Line Tools（`xcode-select --install`）。這個專案沒有 Xcode 專案檔，直接用編譯腳本：

```bash
./build.sh                                        # 產生 build/NotchFit.app
ditto build/NotchFit.app /Applications/NotchFit.app
open /Applications/NotchFit.app
```

`./build.sh --tools` 會另外編譯開發用的量測工具。

### 專案結構

| 路徑 | 內容 |
|---|---|
| `Sources/main.swift` | App 進入點，另有離線排版測試模式（`--render`） |
| `Sources/Controller.swift` | 偵測桌面、桌布、螢幕變更，決定何時處理和套用 |
| `Sources/Renderer.swift` | 排版與輸出處理版 |
| `Sources/RenderQueue.swift` | 平行處理佇列與對照表 |
| `Sources/Wallpaper.swift` | 讀取目前桌布與系統的桌布紀錄（唯讀） |
| `Sources/Screens.swift` | 螢幕尺寸、選單列高度、桌面（Spaces）資訊 |
| `Sources/Cleanup.swift` | 清除沒在用的處理版 |
| `Sources/StatusMenu.swift` | 選單列圖示與選單 |
| `Sources/Settings.swift`、`Model.swift`、`Log.swift` | 設定、資料型別、紀錄 |
| `Sources/IconArt.swift`、`Tools/make_icon.swift` | 用程式繪製 App 圖示並產生 `.icns` |
| `Tools/` | 開發時用的量測工具：`probe`（螢幕與桌布資訊）、`scanline`（量測截圖）、`calib_sequence.sh`（校正流程）、`store_lookup.py`（查桌布紀錄） |

### 授權

本專案以 [GNU General Public License v3.0](LICENSE) 授權。

---

## English

### What it is

NotchFit is a small menu bar app. It paints the menu bar strip black so the notch blends into it and disappears.

The usual way to hide the notch is to draw a black bar over the top of the wallpaper, which covers the top of your photo. By default NotchFit lays the photo out in the **area below the menu bar** instead, so the whole picture stays visible and its top edge meets the bottom of the menu bar.

You keep choosing photos, placement and fill colour in System Settings > Wallpaper as usual. NotchFit picks up every change in the background; there is nothing else to do.

### Features

- **Black menu bar**: the menu bar strip is painted black, so the notch disappears.
- **Wallpaper below the menu bar** (can be turned off): the picture follows the placement you chose in System Settings, laid out in the area below the menu bar. Fill Screen, Fit to Screen, Stretch to Fill Screen, Center and Tile are supported, along with the fill colour. With the option off, the picture covers the whole screen as macOS normally lays it out, and the black bar is painted over it.
- **Menu bar colour**: pure black, or the fill colour chosen for the wallpaper in System Settings. When you change the fill colour there, NotchFit follows.
- **Rounded corners**: rounds the four corners of the screen.
- **Multiple Spaces**: every Space is handled separately. Switching Spaces, changing the photo, the placement or the resolution, and waking from sleep all trigger an update.
- **Screens**: the built-in MacBook screen only (default), or all screens.
- **Launch at login**.
- **Originals are never modified**: processed copies are stored separately, and old copies that no Space uses are removed automatically.

### Requirements

- macOS 14 or later. Intended for MacBooks with a notch.
- So far tested only on macOS 27 (Apple silicon MacBook Pro). macOS 14 to 26 are untested.

### Install

1. Download `NotchFit-x.y.z.zip` from [Releases](../../releases) and unzip it.
2. Move `NotchFit.app` to the **Applications folder (/Applications)**. Put it there and nowhere else: on macOS 27, the menu bar does not remember the icon of an app stored elsewhere, and the icon may stay hidden.
3. Open NotchFit. The app is not signed with an Apple Developer ID, so macOS blocks it the first time:
   - Open System Settings > Privacy & Security, find NotchFit near the bottom and click "Open Anyway".
   - Or run in Terminal: `xattr -dr com.apple.quarantine /Applications/NotchFit.app`
4. Once it is running, the NotchFit icon appears in the menu bar.

If you use a menu bar manager (Bartender, Ice, BuhoBarX and the like), it may put the new icon in its hidden section. Move it to the visible section there.

### Recommended system settings

For a pure black menu bar, turn off both of these:

- "Show menu bar background" in System Settings > Menu Bar
- "Reduce transparency" in System Settings > Accessibility > Display

### Usage

Photos, placement and fill colour are set in System Settings > Wallpaper, and NotchFit follows them. The menu bar icon has these items:

| Item | What it does | Default |
|---|---|---|
| Enabled | Master switch. When turned off, each Space gets its original photo back | On |
| Fit Wallpaper Below Menu Bar | On: lay the picture out below the menu bar. Off: cover the whole screen and paint the bar over it | On |
| Menu Bar Color | Black, or Wallpaper Fill Color (follows the fill colour in System Settings) | Black |
| Rounded Corners | Round the four corners of the screen | Off |
| Screens | MacBook Screen Only (built-in display), or All Screens | MacBook Screen Only |
| Launch at Login | Start NotchFit when you log in | Off |
| Quit NotchFit | Quit the app | |

### How it works

1. NotchFit reads the current Space's photo and the placement and fill colour chosen in System Settings.
2. It renders an image with the screen's exact pixel size: a bar as tall as the menu bar at the top, and the photo laid out below it as you chose.
3. It sets that image as the wallpaper of the current Space.
4. Processed copies for the other Spaces are rendered in the background beforehand, so switching to them only needs the set call.

Background rendering runs in parallel on "CPU cores − 6" workers, leaving 6 cores free for your own work, and is capped by a memory budget.

### Known limitations

- **macOS only lets apps set the wallpaper of the Space currently shown.** After a change, each Space updates the first time you switch to it, and the original photo shows briefly at that moment.
- **Unsupported wallpapers**: Apple's built-in dynamic and aerial wallpapers, Photos albums, automatic rotation, and dynamic HEIC files with several images. NotchFit only handles single still photos.
- **Tile shows as Center in System Settings after processing.** macOS does not let apps set Tile, so the processed copy is applied with Center; the screen still shows the tiled picture.
- **Undocumented parts of macOS are used.** NotchFit reads the system's wallpaper store (read only) and uses private interfaces to list Spaces, which it needs to detect Tile and to pre-render other Spaces. Future macOS updates may change these; when they cannot be read, NotchFit falls back to handling only the current Space.
- **The app is not signed with a Developer ID**, so it has to be allowed by hand the first time (see Install).

### Advanced settings

These are not in the menu. Set them in Terminal and restart NotchFit:

```bash
defaults write io.github.hawkiyc.NotchFit cornerRadius -float 12      # corner radius in points, default 10
defaults write io.github.hawkiyc.NotchFit barHeightAdjust -int 1      # bar height fine-tuning in pixels, default 0
defaults write io.github.hawkiyc.NotchFit reservedCores -int 6        # cores left free while rendering, default 6
defaults write io.github.hawkiyc.NotchFit pollInterval -float 2       # wallpaper change check interval in seconds, default 2
```

The reserved core count can also be set with the `NOTCHFIT_RESERVED_CORES` environment variable.

### File locations

| What | Where |
|---|---|
| Processed wallpapers | `~/Library/Application Support/NotchFit/Generated/` |
| Map from processed copies to originals | `~/Library/Application Support/NotchFit/registry.json` |
| Log | `~/Library/Logs/NotchFit.log` (past 2 MB the old content moves to `NotchFit.log.old` in the same folder) |
| Preferences | `~/Library/Preferences/io.github.hawkiyc.NotchFit.plist` |

### Uninstall

1. Turn off "Enabled" in the menu, then visit every Space once so each gets its original photo back. If you skip this, Spaces that were not restored lose their wallpaper once the processed copies are deleted.
2. Turn off "Launch at Login", then choose "Quit NotchFit".
3. Delete `/Applications/NotchFit.app` and the files and folders listed above.

Do step 2 before deleting the app: only NotchFit itself can remove its login item, and once the app is gone nothing can.

**If you already deleted the app without turning off "Launch at Login":** NotchFit will not start again, but an entry for it may remain in System Settings > General > Login Items & Extensions. To clear it:

- Select NotchFit in the login items list and click "−".
- If it cannot be removed, put NotchFit back in `/Applications` and open it, turn off "Launch at Login" in its menu, choose "Quit NotchFit", and delete it again. macOS records login items by app identifier, so the reinstalled app can remove its own entry.

### Build from source

Requires Xcode or just the Command Line Tools (`xcode-select --install`). There is no Xcode project; use the build script:

```bash
./build.sh                                        # builds build/NotchFit.app
ditto build/NotchFit.app /Applications/NotchFit.app
open /Applications/NotchFit.app
```

`./build.sh --tools` also builds the developer measurement tools.

### Project layout

| Path | Contents |
|---|---|
| `Sources/main.swift` | App entry point, plus an offline layout test mode (`--render`) |
| `Sources/Controller.swift` | Watches Space, wallpaper and display changes; decides when to render and apply |
| `Sources/Renderer.swift` | Layout and output of processed copies |
| `Sources/RenderQueue.swift` | Parallel render queue and the processed-copy registry |
| `Sources/Wallpaper.swift` | Reads the current wallpaper and the system wallpaper store (read only) |
| `Sources/Screens.swift` | Screen size, menu bar height and Space information |
| `Sources/Cleanup.swift` | Removes processed copies nothing uses |
| `Sources/StatusMenu.swift` | Menu bar icon and menu |
| `Sources/Settings.swift`, `Model.swift`, `Log.swift` | Settings, data types, logging |
| `Sources/IconArt.swift`, `Tools/make_icon.swift` | Draws the app icon in code and writes the `.icns` |
| `Tools/` | Development helpers: `probe` (screen and wallpaper info), `scanline` (measures screenshots), `calib_sequence.sh` (calibration run), `store_lookup.py` (wallpaper store lookup) |

### License

Licensed under the [GNU General Public License v3.0](LICENSE).
