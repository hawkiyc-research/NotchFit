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

你照常在「系統設定 > 背景圖片」挑照片、選縮放方式和填充色，NotchFit 會在背景自動處理，不需要另外操作。

### 功能

- **黑色選單列**：選單列那一條塗成黑色，瀏海看不出來。
- **照片排在選單列下方**（可關閉）：依照你在系統設定選的縮放方式排版，只是排版範圍改成選單列以下。支援「填滿螢幕」、「縮放以符合螢幕」、「延展以填滿螢幕」、「置中」、「並排顯示」五種縮放方式和填充色。關閉這個選項時，照片照系統原本的方式鋪滿整個螢幕，黑色長條直接蓋在上方。
- **選單列顏色**：可選純黑，或跟隨系統設定裡這張桌布的填充色。在系統設定改了填充色，NotchFit 會自動跟著更新。
- **圓角**：把選單列下方桌布的左上角和右上角畫成圓角。
- **多個桌面（Spaces）**：每個桌面各自處理。切換桌面、換照片、改縮放方式、改解析度、從睡眠喚醒時都會自動更新。
- **自動配合機型和解析度**：選單列高度直接向 macOS 查詢，換機型或改解析度都不需要手動調整。
- **螢幕範圍**：可選只處理 MacBook 內建螢幕（預設），或處理所有螢幕。
- **登入時自動啟動**。
- **介面語言**：繁體中文、英文、西班牙文、德文、法文、日文、韓文，依 macOS 的語言設定自動選用。其他語言顯示英文。
- **不改動原始照片**：處理好的檔案另外存放，沒有用到的舊檔案會自動清除。請保留原始照片：變更選項、解析度或停用 NotchFit 時，都要用它重新製作或還原。
- **不會重複處理**：NotchFit 用檔案內容（SHA-256）辨認處理過的圖片，改名、搬移或複製都認得出來，色條不會越疊越厚。
- **所有桌面一次處理**：打開 NotchFit 後，會一次處理所有桌面和「你的照片」清單，不用逐一切換桌面。
- **關閉或結束時換回原圖**：取消「啟用」或結束 NotchFit 時，所有桌面和「你的照片」會一次換回原本的照片。

### 系統需求

- macOS 27 或更新版本。
- Apple 晶片的 Mac。
- 螢幕有鏡頭開孔的 MacBook（瀏海或動態島）。

目前只在 16 吋、有瀏海的 MacBook Pro 上測試過。動態島機型尚未實測。

### 沒有瀏海的 Mac 和外接螢幕

NotchFit 是為了有瀏海或動態島的 MacBook 製作的，不適用於沒有鏡頭開孔的機型，例如 M1 MacBook Air 和 iMac。

如果仍然安裝在這些機型上，內建螢幕和外接螢幕的處理方式相同：選單列那一條會塗成黑色（或桌布的填充色），照片依照你在系統設定選的縮放方式排版。「背景圖片排在選單列下方」決定照片上緣貼齊選單列下緣，還是鋪滿整個螢幕。

外接螢幕只有在「螢幕」選「所有螢幕」時才會處理。沒有選單列的外接螢幕不會處理：關閉「系統設定 > 桌面與 Dock」的「顯示器有單獨的空間」時，只有主螢幕有選單列。

### 鏡像輸出

鏡像輸出時，兩台螢幕顯示同一張畫面，選單列的樣子也會相同。NotchFit 的處理方式，取決於「系統設定 > 顯示器」的「最佳化」選了哪一台：

- **MacBook 內建螢幕**：和沒有鏡像時一樣處理。外接螢幕顯示同一張畫面，所以選單列那一條也會是黑色（或桌布的填充色）。
- **外接螢幕**：當成外接螢幕處理。「螢幕」選「只限 MacBook 螢幕」時不處理，兩台螢幕都顯示原本的桌布；選「所有螢幕」時，兩台螢幕的選單列那一條都會塗色。這時 macOS 會把畫面放在 MacBook 的瀏海下方，不論有沒有處理，瀏海都不會擋到畫面。

以上在 16 吋 MacBook Pro（macOS 27.3）上，用模擬外接螢幕的 HDMI 接頭測試過，外接螢幕比例包括 16:9、16:10 和 4:3。測試只確認了 MacBook 螢幕上的結果，還沒有接上真正的外接螢幕確認。

### 用 Homebrew 安裝（建議）

先安裝 [Homebrew](https://brew.sh/)，再執行：

```bash
brew install --cask hawkiyc-research/tap/notchfit
```

裝好之後，第一次打開需要手動允許，做法請看「[第一次打開](#第一次打開)」。

**更新：**

```bash
brew update
```

```bash
brew upgrade --cask hawkiyc-research/tap/notchfit
```

更新時 Homebrew 會結束執行中的 NotchFit，NotchFit 會先把桌面換回原本的照片。新版打開後會再次處理。

**移除：** 請先照「[解除安裝](#解除安裝)」換回原本的桌布，再執行：

```bash
brew uninstall --cask hawkiyc-research/tap/notchfit
```

- 移除時會保留設定和處理好的桌布。加上 `--zap` 會把這些檔案一起移到垃圾桶。你的原始照片不受影響。
- 如果「應用程式」資料夾裡已經有用 ZIP 安裝的同版本 NotchFit，安裝指令加上 `--adopt`，就能交給 Homebrew 管理。
- 版本與指令也可以在[套件頁面](https://hawkiyc-research.github.io/homebrew-tap/cask/notchfit/)查看。

### 下載 ZIP 安裝

1. 到 [GitHub Releases](https://github.com/hawkiyc-research/NotchFit/releases) 下載 `NotchFit-x.y.z.zip`，解壓縮。
2. 把 `NotchFit.app` 移到 **「應用程式」資料夾（/Applications）**。請務必放在這裡：在 macOS 27 上，放在其他位置的 App，系統不會記住它的選單列圖示，圖示可能一直被藏起來。

更新時，先在選單選「結束 NotchFit」，再用新版取代舊的 `NotchFit.app`。

### 第一次打開

這個 App 沒有經過 Apple 公證。用 Homebrew 或 ZIP 安裝時，macOS 會阻擋第一次打開：

1. 打開 NotchFit，出現警告後先關閉警告。
2. 到「系統設定 > 隱私權與安全性」，找到 NotchFit，按「強制打開」。也可以改在終端機執行 `xattr -dr com.apple.quarantine /Applications/NotchFit.app`，再打開一次。
3. 打開後，選單列會出現 NotchFit 的圖示。

從 0.2.1 起，每個版本都用同一張固定的憑證簽署：

- **用 Homebrew 更新**：允許過一次後，Homebrew 會確認新舊版本是同一個 App，並沿用你的允許，更新後不需要再允許。從 0.2.0 更新時例外，需要再允許一次。
- **自己下載 ZIP 更新**：macOS 可能會把新下載的檔案再檢查一次，需要再按一次「強制打開」。

如果 macOS 顯示的是惡意軟體或檔案損毀警告，請不要繼續打開。

如果你用選單列圖示管理工具（例如 Bartender、Ice、BuhoBarX），新圖示可能被自動收進隱藏區，請在工具裡把它移到可見區。

**不建議同時使用其他瀏海工具**，例如 TopNotch 這類隱藏瀏海的 App，或在瀏海周圍顯示內容的 App。它們可能同時更換桌布，或在選單列上疊加自己的畫面，造成顯示異常。安裝 NotchFit 前，請先結束並移除這些工具。

### 建議的系統設定

選單列要呈現純黑，需要兩個設定都關閉：

- 「系統設定 > 選單列」中的「顯示選單列背景」
- 「系統設定 > 輔助使用 > 顯示器」中的「降低透明度」

### 使用方式

照片、縮放方式、填充色都在「系統設定 > 背景圖片」設定，NotchFit 會自動跟著處理。選單列圖示的選單如下：

| 選項 | 說明 | 預設 |
|---|---|---|
| 啟用 | 總開關。關閉後，所有桌面和「你的照片」會一次換回原本的照片 | 開 |
| 背景圖片排在選單列下方 | 開：照片排在選單列以下。關：照片鋪滿整個螢幕，黑條蓋在上方 | 開 |
| 選單列顏色 | 黑色，或背景圖片的填充顏色（跟隨系統設定） | 黑色 |
| 圓角 | 選單列下方桌布的左上角和右上角畫成圓角 | 關 |
| 螢幕 | 只限 MacBook 螢幕（只處理內建螢幕），或所有螢幕 | 只限 MacBook 螢幕 |
| 在登入時打開 | 登入時自動啟動 | 關 |
| 修復「你的照片」⋯ | 重新檢查所有桌面和清單，補回缺漏的照片（見下方說明） | |
| 結束 NotchFit | 把所有桌面和「你的照片」換回原本的照片，然後結束 | |

**第一次打開**：NotchFit 會請你允許它取用「你的照片」的檔案夾。視窗會先選好檔案夾，按「允許」即可。這是 macOS 存放清單的那一個檔案夾（`~/Library/Containers/com.apple.wallpaper.extension.image/Data`），NotchFit 不需要取用整個磁碟。選「稍後」也能使用，但只會處理桌面；之後可以從選單的「修復「你的照片」」允許。

**一次處理所有桌面**：

1. NotchFit 用檔案內容（SHA-256）辨認每張圖片是原圖還是處理版，處理過的不會再處理一次。
2. 每張照片做一張帶有標記的處理版，換掉所有桌面和清單裡的原圖。重複的項目只留一筆。
3. 從舊版更新時，會依對照表找回清單缺漏的照片。照片檔案如果已經移動或刪除，就維持原樣。
4. 更改前先備份系統的桌布設定，更改後再讀回核對；macOS 沒有採用時會自動還原。

套用時 macOS 會重新載入桌布，畫面會閃一下。你的照片檔案不會被更改。

**結束 NotchFit**：從選單結束，或由其他程式要求結束（例如 Homebrew 更新）時，都會先換回原本的照片。登出或關機時會直接結束，下次登入後桌面維持處理版。

### 運作方式

1. NotchFit 讀取目前桌面的照片，以及你在系統設定選的縮放方式和填充色。
2. 產生一張和螢幕實際像素一樣大的圖：頂端是選單列高度的色條，照片依你選的方式排在下方。
3. 把這張圖設成目前桌面的桌布。
4. 其他桌面的處理版會在背景先做好，切過去時只需要套用。

背景處理會平行執行。同時處理的數量是「CPU 核心數 − 6」，保留 6 個核心給你日常使用，並受記憶體上限限制。

### 已知限制

- **套用時畫面會閃一下。** macOS 只在桌布程式啟動時讀取設定，所以打開、結束 NotchFit 或變更選項時，NotchFit 會重新啟動 macOS 的桌布程式。
- **不支援的桌布類型**：Apple 內建的動態桌布和空拍桌布、「照片」App 的相簿、自動輪播，以及含多張影像的動態 HEIC 檔。NotchFit 只處理單張的一般照片檔。
- **新選的「並排顯示」照片，處理後可能顯示成「置中」。** macOS 不允許 App 對目前的桌面設定「並排顯示」；畫面上看到的仍然是並排效果。
- **「你的照片」清單會換成處理過的版本。** 每張照片一筆，可以直接從清單切換。之後新增的照片，停留幾秒後也會換成處理版。以整個檔案夾或「照片」App 相簿加入的項目不會更改，只處理桌面正在使用的那一張。
- **關機後不會自動換回。** 登出或關機時 NotchFit 直接結束，桌面會保留處理版。想換回原圖，請先從選單結束 NotchFit。
- **用到 macOS 未公開的部分。** NotchFit 會更改系統的桌布紀錄檔和「你的照片」清單，並透過未公開的介面取得選單列高度和各桌面的資訊。日後 macOS 更新可能改變這些格式；遇到不認得的格式時，NotchFit 不會寫入，並改為在你切到每個桌面時逐一處理。查不到選單列高度時，會改為測量選單列視窗。
- **App 沒有 Apple 開發者簽章**，使用的是專案自己的固定憑證，第一次打開需要手動允許，請看「[第一次打開](#第一次打開)」。

### 進階設定

以下設定沒有放在選單裡，可以用終端機調整，改完後重新啟動 NotchFit 才會生效：

```bash
defaults write io.github.hawkiyc.NotchFit cornerRadius -float 12      # 圓角半徑（點），預設 10
defaults write io.github.hawkiyc.NotchFit barHeightAdjust -int 1      # 色條高度微調（像素），預設 0
defaults write io.github.hawkiyc.NotchFit reservedCores -int 6        # 平行處理時保留的核心數，預設 6
defaults write io.github.hawkiyc.NotchFit pollInterval -float 2       # 檢查桌布變更的間隔（秒），預設 2
```

保留核心數也可以用環境變數 `NOTCHFIT_RESERVED_CORES` 指定。

### 回報問題

請到 [Issues](../../issues) 回報，並附上執行紀錄 `~/Library/Logs/NotchFit.log`。裡面有 Mac 機型、解析度、鏡頭開孔大小和選單列高度，每次啟動時各桌面使用的圖片，以及每次轉換、換回和結束的結果。也會有你的桌布檔名，有時是完整路徑，張貼前可以先檢查內容。

更改系統桌布設定前的備份在 `~/Library/Application Support/NotchFit/Backups/`，需要時可以一起附上。備份裡也有照片的路徑。

### 檔案位置

| 內容 | 位置 |
|---|---|
| 處理好的桌布 | `~/Library/Application Support/NotchFit/Generated/`（每個檔案的延伸屬性記著原圖路徑、原圖的 SHA-256、縮放方式和填充色，對照表遺失時用來重建） |
| 處理版與原圖的對照表（含檔案的 SHA-256） | `~/Library/Application Support/NotchFit/registry.json` |
| 執行紀錄 | `~/Library/Logs/NotchFit.log`（超過 2 MB 時，舊內容移到同一資料夾的 `NotchFit.log.old`） |
| 選項設定 | `~/Library/Preferences/io.github.hawkiyc.NotchFit.plist` |
| 系統桌布設定的備份 | `~/Library/Application Support/NotchFit/Backups/`（最早的一份和最近 10 份） |

### 解除安裝

1. 在選單取消「在登入時打開」。
2. 選「結束 NotchFit」。所有桌面會先換回原本的照片。如果跳過這一步就刪掉處理版，桌面會找不到桌布。
3. 刪除 App 和它的檔案：
   - 用 Homebrew 安裝的：執行 `brew uninstall --cask --zap hawkiyc-research/tap/notchfit`。`--zap` 會把上表列出的檔案和資料夾一起移到垃圾桶；不加 `--zap` 就只移除 App。
   - 用 ZIP 安裝的：刪除 `/Applications/NotchFit.app`，以及上表列出的檔案和資料夾。

第 1 步一定要在刪除 App 之前做：登入項目只能由 NotchFit 自己取消，App 刪掉後就沒有程式能取消它。

**如果已經刪掉 App，卻沒有先取消「在登入時打開」：** NotchFit 不會再被啟動，但「系統設定 > 一般 > 登入項目與延伸功能」裡可能留下一筆 NotchFit。可以這樣清除：

- 在登入項目清單中選取 NotchFit，按「−」移除。
- 如果移除不掉，把 NotchFit 重新放回 `/Applications` 並打開，在選單取消「在登入時打開」，選「結束 NotchFit」，再刪除一次。系統是用 App 識別碼記錄登入項目，裝回同一個 App 後，就能由它自己把紀錄取消。

### 從原始碼編譯

需要 Xcode，或只裝 Command Line Tools（`xcode-select --install`）。這個專案沒有 Xcode 專案檔，直接用編譯腳本：

```bash
./build.sh --install    # 編譯並安裝到 /Applications
open /Applications/NotchFit.app
```

已經用 Homebrew 安裝時，請先移除再使用 `--install`。`./build.sh --tools` 會另外編譯開發用的量測工具。

### 專案結構

| 路徑 | 內容 |
|---|---|
| `Sources/main.swift` | App 進入點，另有離線排版測試模式（`--render`）和批次轉換測試模式（`--batch`，可以只處理複本） |
| `Sources/Controller.swift` | 偵測桌面、桌布、螢幕變更，決定何時處理和套用 |
| `Sources/Renderer.swift` | 排版與輸出處理版 |
| `Sources/RenderQueue.swift` | 平行處理佇列與對照表 |
| `Sources/Wallpaper.swift` | 讀取目前桌布與系統的桌布紀錄（唯讀） |
| `Sources/Screens.swift` | 螢幕尺寸、選單列高度、桌面（Spaces）資訊 |
| `Sources/ContentHashes.swift` | 計算圖片內容的 SHA-256，用來辨認圖片 |
| `Sources/PhotoList.swift`、`Helper/NotchFitKeep.swift` | 讓處理版留在「你的照片」清單；後者是 App 內附的小工具 |
| `Sources/YourPhotos.swift` | 讀取和編輯「你的照片」清單的格式 |
| `Sources/SystemFiles.swift` | 編輯系統的桌布紀錄檔、備份、寫入與重新載入 |
| `Sources/FolderAccess.swift` | 請使用者允許取用「你的照片」的檔案夾 |
| `Sources/Batch.swift` | 一次轉換或換回所有桌面和「你的照片」 |
| `Sources/Flows.swift` | 打開、變更選項、修復與結束的流程和對話框 |
| `Sources/Cleanup.swift` | 清除沒在用的處理版 |
| `Sources/StatusMenu.swift` | 選單列圖示與選單 |
| `Sources/Settings.swift`、`Model.swift`、`Log.swift` | 設定、資料型別、紀錄 |
| `Sources/IconArt.swift`、`Tools/make_icon.swift` | 用程式繪製 App 圖示並產生 `.icns` |
| `build.sh` | 在暫存檔案夾編譯並組裝 App；加上 `--install` 會安裝到 `/Applications` |
| `app_copies.sh`、`Tools/registered_copies.swift` | 刪除組裝用的 App，並檢查 macOS 是否登記了多餘的副本 |
| `package_release.sh` | 用發布憑證簽署編譯好的 App，打包成發布用的 ZIP，並顯示 SHA-256 |
| `sign_release.sh`、`Tools/release_signer.swift` | 建立發布憑證，以及用它簽署 App |
| `Resources/*.lproj/Localizable.strings` | 選單與訊息的各語言文字。新增語言時，複製 `en.lproj` 並翻譯等號右邊的文字 |
| `Resources/ReleaseSigner.sha256` | 發布憑證的 SHA-256，公開資訊，用來確認簽署者 |
| `.github/workflows/` | 發布正式版後通知 Homebrew 倉庫更新版本 |
| `Tools/` | 開發時用的量測工具：`probe`（螢幕與桌布資訊）、`scanline`（量測截圖）、`calib_sequence.sh`（校正流程）、`store_lookup.py`（查桌布紀錄） |

### 發布新版本

1. 修改 `Resources/Info.plist` 的 `CFBundleShortVersionString` 和 `CFBundleVersion`。
2. 依序執行 `./build.sh` 和 `./package_release.sh`。後者會用發布憑證簽署 App，憑證不符時會停止；打包後會刪除組裝用的 App，只留下 ZIP，並檢查有沒有多餘的副本，避免更新工具因為找到多份 App 而停止。
3. 建立 `vX.Y.Z` 標籤，並在 GitHub Release 附上 `NotchFit-X.Y.Z.zip`。已經發布的檔案不要再更換，需要修正時請發布新版本。
4. 正式版發布後，`.github/workflows` 裡的流程會通知 [homebrew-tap](https://github.com/hawkiyc-research/homebrew-tap) 核對並更新版本。倉庫變數 `TAP_APP_CLIENT_ID` 沒有設定時，會略過通知。

發布憑證只需要用 `./sign_release.sh init` 建立一次。加密的私鑰在維護者 Mac 的 `~/.release-signing/NotchFit.p12`，密碼在登入鑰匙圈的「NotchFit release signing」，兩者都不會進入倉庫。私鑰檔案建立後會設為唯讀並鎖定，避免誤刪。**請備份這兩項**：遺失後只能換新憑證，所有使用者更新時都要重新允許一次。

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
- **Rounded corners**: rounds the top left and top right corners of the wallpaper below the menu bar.
- **Multiple Spaces**: every Space is handled separately. Switching Spaces, changing the photo, the placement or the resolution, and waking from sleep all trigger an update.
- **Adapts to the Mac and the resolution**: the menu bar height is read from macOS, so nothing needs adjusting on another model or after a resolution change.
- **Screens**: the built-in MacBook screen only (default), or all screens.
- **Launch at login**.
- **Languages**: English, Traditional Chinese, Spanish, German, French, Japanese and Korean, chosen from your macOS language settings. Other languages see English.
- **Originals are never modified**: processed copies are stored separately, and old copies that are no longer needed are removed automatically. Keep your original photos: they are needed to make a new version after a change of options or resolution, and to restore the wallpaper when NotchFit is turned off.
- **Never processed twice**: NotchFit recognizes processed pictures by their content (SHA-256), even when they were renamed, moved or copied, so the menu bar strip never grows.
- **Every Space at once**: when NotchFit opens, it handles all Spaces and the Your Photos list in one go. There is no need to visit each Space.
- **Original photos back when off**: turning off "Enabled" or quitting NotchFit puts your own photos back on all Spaces and in Your Photos at once.

### Requirements

- macOS 27 or later.
- A Mac with Apple silicon.
- A MacBook whose screen has a camera cutout (a notch or the Dynamic Island).

So far tested only on a 16-inch MacBook Pro with a notch. Models with the Dynamic Island are untested.

### Macs without a notch, and external displays

NotchFit is made for MacBooks with a notch or the Dynamic Island. It is not intended for Macs without a camera cutout, such as the M1 MacBook Air and the iMac.

If you install it on one of these anyway, the built-in screen is handled the same way as an external display: the menu bar strip is painted black (or in the wallpaper's fill colour), and the photo follows the placement chosen in System Settings. "Fit Wallpaper Below Menu Bar" decides whether the photo starts at the bottom edge of the menu bar or covers the whole screen.

External displays are handled only when Screens is set to All Screens. A display without a menu bar is left alone: when "Displays have separate Spaces" is off in System Settings > Desktop & Dock, only the main display has a menu bar.

### Display mirroring

While mirroring, both screens show the same picture, so the menu bar looks the same on both. What NotchFit does depends on which display is chosen under "Optimize for" in System Settings > Displays:

- **The built-in MacBook screen**: handled as it is without mirroring. The external display shows the same picture, so its menu bar strip is black (or in the wallpaper's fill colour) too.
- **The external display**: handled as an external display. With Screens set to MacBook Screen Only, nothing is changed and both screens show the original wallpaper; with All Screens, the menu bar strip is painted on both. macOS places the picture below the MacBook's notch in this case, so the notch does not cover it either way.

This was tested on a 16-inch MacBook Pro (macOS 27.3) with an HDMI dummy plug standing in for the external display, at 16:9, 16:10 and 4:3. Only the result on the MacBook's own screen was checked; it has not been confirmed on a real external display.

### Install with Homebrew (recommended)

Install [Homebrew](https://brew.sh/) first, then run:

```bash
brew install --cask hawkiyc-research/tap/notchfit
```

The first launch has to be allowed by hand. See [First launch](#first-launch).

**Update:**

```bash
brew update
```

```bash
brew upgrade --cask hawkiyc-research/tap/notchfit
```

Homebrew quits the running NotchFit during the update, and NotchFit puts your original photos back first. The new version processes them again when it opens.

**Remove:** follow [Uninstall](#uninstall) first to get your original wallpapers back, then run:

```bash
brew uninstall --cask hawkiyc-research/tap/notchfit
```

- Removing the app keeps its settings and the processed wallpapers. Add `--zap` to move them to the Trash as well. Your original photos are not affected.
- If the Applications folder already holds the same version installed from the ZIP, add `--adopt` to the install command and Homebrew takes over managing it.
- The version and commands are also on the [package page](https://hawkiyc-research.github.io/homebrew-tap/en/cask/notchfit/).

### Install from the ZIP

1. Download `NotchFit-x.y.z.zip` from [GitHub Releases](https://github.com/hawkiyc-research/NotchFit/releases) and unzip it.
2. Move `NotchFit.app` to the **Applications folder (/Applications)**. Put it there and nowhere else: on macOS 27, the menu bar does not remember the icon of an app stored elsewhere, and the icon may stay hidden.

To update, choose "Quit NotchFit" in the menu, then replace the old `NotchFit.app` with the new one.

### First launch

The app has not been notarized by Apple. Whether you installed it with Homebrew or from the ZIP, macOS blocks the first launch:

1. Open NotchFit and close the warning that appears.
2. In System Settings > Privacy & Security, find NotchFit and click "Open Anyway". Or run `xattr -dr com.apple.quarantine /Applications/NotchFit.app` in Terminal instead, then open it again.
3. Once it is running, the NotchFit icon appears in the menu bar.

From 0.2.1 on, every version is signed with the same fixed certificate:

- **Updating with Homebrew**: once you have allowed the app, Homebrew checks that the new version is the same app and carries your approval over, so you do not need to allow it again. The exception is updating from 0.2.0, which needs one more approval.
- **Updating from a downloaded ZIP**: macOS may check the newly downloaded file again and require another "Open Anyway".

If macOS warns about malware or a damaged file, do not open the app.

If you use a menu bar manager (Bartender, Ice, BuhoBarX and the like), it may put the new icon in its hidden section. Move it to the visible section there.

**Using other notch tools alongside NotchFit is not recommended.** This covers apps that hide the notch, such as TopNotch, and apps that show content around it. They may change the wallpaper too or draw over the menu bar, which can cause display problems. Quit and remove them before installing NotchFit.

### Recommended system settings

For a pure black menu bar, turn off both of these:

- "Show menu bar background" in System Settings > Menu Bar
- "Reduce transparency" in System Settings > Accessibility > Display

### Usage

Photos, placement and fill colour are set in System Settings > Wallpaper, and NotchFit follows them. The menu bar icon has these items:

| Item | What it does | Default |
|---|---|---|
| Enabled | Main switch. Turning it off puts your original photos back on all Spaces and in Your Photos | On |
| Fit Wallpaper Below Menu Bar | On: lay the picture out below the menu bar. Off: cover the whole screen and paint the bar over it | On |
| Menu Bar Color | Black, or Wallpaper Fill Color (follows the fill colour in System Settings) | Black |
| Rounded Corners | Round the top left and top right corners of the wallpaper below the menu bar | Off |
| Screens | MacBook Screen Only (built-in display), or All Screens | MacBook Screen Only |
| Launch at Login | Start NotchFit when you log in | Off |
| Repair “Your Photos”… | Check all Spaces and the list again and add back missing photos (see below) | |
| Quit NotchFit | Put your original photos back on all Spaces and in Your Photos, then quit | |

**First launch**: NotchFit asks for access to the folder of Your Photos. The folder is already selected in the window; just click "Allow". It is the one folder in which macOS keeps the list (`~/Library/Containers/com.apple.wallpaper.extension.image/Data`); NotchFit does not need access to your whole disk. With "Later" NotchFit still works but only handles the Spaces; you can allow it afterwards with "Repair “Your Photos”" in the menu.

**All Spaces at once**:

1. NotchFit tells originals from processed versions by their content (SHA-256), so nothing is processed twice.
2. It makes one marked processed version of each photo and puts it in place of the original on all Spaces and in the list. Duplicate entries become one.
3. After an update from an earlier version, it uses its records to add back photos missing from the list. If a photo file has been moved or deleted, its entry stays as it is.
4. It backs up the system's wallpaper settings first and reads them back afterwards. If macOS did not take the change, the previous settings are put back.

macOS reloads the wallpaper at that moment, so the screen flashes once. Your photo files are not changed.

**Quit NotchFit**: your original photos come back first, whether you quit from the menu or another program asks for it (such as a Homebrew update). When you log out or shut down, NotchFit quits at once and the Spaces keep their processed versions after the next login.

### How it works

1. NotchFit reads the current Space's photo and the placement and fill colour chosen in System Settings.
2. It renders an image with the screen's exact pixel size: a bar as tall as the menu bar at the top, and the photo laid out below it as you chose.
3. It sets that image as the wallpaper of the current Space.
4. Processed copies for the other Spaces are rendered in the background beforehand, so switching to them only needs the set call.

Background rendering runs in parallel on "CPU cores − 6" workers, leaving 6 cores free for your own work, and is capped by a memory budget.

### Known limitations

- **The screen flashes once when a change is applied.** macOS reads these settings only when its wallpaper programs start, so NotchFit restarts them when it opens, quits or an option changes.
- **Unsupported wallpapers**: Apple's built-in dynamic and aerial wallpapers, Photos albums, automatic rotation, and dynamic HEIC files with several images. NotchFit only handles single still photos.
- **A newly picked photo with Tile may show as Center after processing.** macOS does not let apps set Tile on the current Space; the screen still shows the tiled picture.
- **Your Photos lists the processed versions.** There is one entry per photo, and you can switch between them right there. Photos you add later are replaced after a few seconds on screen. Items added as a whole folder or as a Photos album are not changed; only the picture a Space is using is processed.
- **Shutting down does not put the originals back.** NotchFit quits at once when you log out or shut down, and the Spaces keep their processed versions. To get the originals back, quit NotchFit from its menu first.
- **It relies on undocumented parts of macOS.** NotchFit edits the system's wallpaper store and the Your Photos list, and uses private interfaces for the menu bar height and Space information. A future macOS update may change these formats. If NotchFit does not recognize one, it does not write to it and handles each Space when you switch to it instead. If the menu bar height is unavailable, it measures the menu bar window.
- **The app is not signed with an Apple Developer ID** but with the project's own fixed certificate, so it has to be allowed by hand the first time. See [First launch](#first-launch).

### Advanced settings

These are not in the menu. Set them in Terminal and restart NotchFit:

```bash
defaults write io.github.hawkiyc.NotchFit cornerRadius -float 12      # corner radius in points, default 10
defaults write io.github.hawkiyc.NotchFit barHeightAdjust -int 1      # bar height fine-tuning in pixels, default 0
defaults write io.github.hawkiyc.NotchFit reservedCores -int 6        # cores left free while rendering, default 6
defaults write io.github.hawkiyc.NotchFit pollInterval -float 2       # wallpaper change check interval in seconds, default 2
```

The reserved core count can also be set with the `NOTCHFIT_RESERVED_CORES` environment variable.

### Reporting problems

Open an [issue](../../issues) and attach the log, `~/Library/Logs/NotchFit.log`. It records the Mac model, resolution, camera cutout size and menu bar height, the picture of every Space at each launch, and the result of every conversion, restore and quit. It also contains the file names of your wallpapers, sometimes with their full paths, so you may want to check it before posting.

Backups of the system's wallpaper settings from before each change are in `~/Library/Application Support/NotchFit/Backups/`; attach one if it helps. They contain the paths of your photos too.

### File locations

| What | Where |
|---|---|
| Processed wallpapers | `~/Library/Application Support/NotchFit/Generated/` (an extended attribute on each file records the original's path and SHA-256, the placement and the fill colour, used to rebuild the map if it is lost) |
| Map from processed copies to originals, with the SHA-256 of the files | `~/Library/Application Support/NotchFit/registry.json` |
| Log | `~/Library/Logs/NotchFit.log` (past 2 MB the old content moves to `NotchFit.log.old` in the same folder) |
| Preferences | `~/Library/Preferences/io.github.hawkiyc.NotchFit.plist` |
| Backups of the system's wallpaper settings | `~/Library/Application Support/NotchFit/Backups/` (the first one and the latest 10) |

### Uninstall

1. Turn off "Launch at Login" in the menu.
2. Choose "Quit NotchFit". All Spaces get their original photos back first. If you skip this and delete the processed copies, the Spaces lose their wallpaper.
3. Delete the app and its files:
   - Installed with Homebrew: run `brew uninstall --cask --zap hawkiyc-research/tap/notchfit`. `--zap` also moves the files and folders listed above to the Trash; without it, only the app is removed.
   - Installed from the ZIP: delete `/Applications/NotchFit.app` and the files and folders listed above.

Do step 1 before deleting the app: only NotchFit itself can remove its login item, and once the app is gone nothing can.

**If you already deleted the app without turning off "Launch at Login":** NotchFit will not start again, but an entry for it may remain in System Settings > General > Login Items & Extensions. To clear it:

- Select NotchFit in the login items list and click "−".
- If it cannot be removed, put NotchFit back in `/Applications` and open it, turn off "Launch at Login" in its menu, choose "Quit NotchFit", and delete it again. macOS records login items by app identifier, so the reinstalled app can remove its own entry.

### Build from source

Requires Xcode or just the Command Line Tools (`xcode-select --install`). There is no Xcode project; use the build script:

```bash
./build.sh --install    # builds and installs to /Applications
open /Applications/NotchFit.app
```

If NotchFit is installed with Homebrew, uninstall it before using `--install`. `./build.sh --tools` also builds the developer measurement tools.

### Project layout

| Path | Contents |
|---|---|
| `Sources/main.swift` | App entry point, plus an offline layout test mode (`--render`) and a batch test mode (`--batch`, which can work on copies only) |
| `Sources/Controller.swift` | Watches Space, wallpaper and display changes; decides when to render and apply |
| `Sources/Renderer.swift` | Layout and output of processed copies |
| `Sources/RenderQueue.swift` | Parallel render queue and the processed-copy registry |
| `Sources/Wallpaper.swift` | Reads the current wallpaper and the system wallpaper store (read only) |
| `Sources/Screens.swift` | Screen size, menu bar height and Space information |
| `Sources/ContentHashes.swift` | SHA-256 of picture contents, used to recognize pictures |
| `Sources/PhotoList.swift`, `Helper/NotchFitKeep.swift` | Keep processed copies in Your Photos; the latter is a small helper inside the app |
| `Sources/YourPhotos.swift` | Reads and edits the format of the Your Photos list |
| `Sources/SystemFiles.swift` | Edits the system wallpaper store; backs up, writes and reloads |
| `Sources/FolderAccess.swift` | Asks the user for access to the Your Photos folder |
| `Sources/Batch.swift` | Converts or puts back all Spaces and Your Photos at once |
| `Sources/Flows.swift` | Launch, option change, repair and quit, with their dialogs |
| `Sources/Cleanup.swift` | Removes processed copies nothing uses |
| `Sources/StatusMenu.swift` | Menu bar icon and menu |
| `Sources/Settings.swift`, `Model.swift`, `Log.swift` | Settings, data types, logging |
| `Sources/IconArt.swift`, `Tools/make_icon.swift` | Draws the app icon in code and writes the `.icns` |
| `build.sh` | Compiles and assembles the app in a temporary folder; `--install` puts it in `/Applications` |
| `app_copies.sh`, `Tools/registered_copies.swift` | Delete the assembled app and check whether macOS has extra copies registered |
| `package_release.sh` | Signs the built app with the release certificate, packs it into the release ZIP and prints its SHA-256 |
| `sign_release.sh`, `Tools/release_signer.swift` | Create the release certificate and sign the app with it |
| `Resources/*.lproj/Localizable.strings` | Menu and message text for each language. To add one, copy `en.lproj` and translate the text to the right of the equals sign |
| `Resources/ReleaseSigner.sha256` | SHA-256 of the release certificate; public, used to confirm the signer |
| `.github/workflows/` | Asks the Homebrew tap to update its version after a stable release |
| `Tools/` | Development helpers: `probe` (screen and wallpaper info), `scanline` (measures screenshots), `calib_sequence.sh` (calibration run), `store_lookup.py` (wallpaper store lookup) |

### Releasing a new version

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `./build.sh`, then `./package_release.sh`. The latter signs the app with the release certificate and stops if it is not the expected one. It then deletes the assembled app, leaving only the ZIP, and checks for extra copies, because updaters may stop when they find several.
3. Create the `vX.Y.Z` tag and attach `NotchFit-X.Y.Z.zip` to the GitHub Release. Never replace a published file; release a new version to fix it.
4. Once a stable release is published, the workflows in `.github/workflows` ask [homebrew-tap](https://github.com/hawkiyc-research/homebrew-tap) to verify it and update its version. Without the repository variable `TAP_APP_CLIENT_ID`, this notice is skipped.

The release certificate is created once with `./sign_release.sh init`. The encrypted private key is stored on the maintainer's Mac in `~/.release-signing/NotchFit.p12` and its password in the login keychain as "NotchFit release signing"; neither goes into the repository. The key file is made read-only and locked once created, so it is not deleted by accident. **Back up both**: if they are lost, a new certificate is needed and every user has to allow the app again after updating.

### License

Licensed under the [GNU General Public License v3.0](LICENSE).
