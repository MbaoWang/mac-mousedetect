<img src="Resources/AppIcon.svg" width="96" alt="">

# MouseDetect

接上滑鼠時自動停用 MacBook 內建觸控板，拔掉就恢復。

- macOS 26 以上、Apple Silicon（M 系列）
- 選單列 App，沒有視窗，也不會出現在 Dock
- 只需要「輸入監控」一個權限，不需要「輔助使用」或管理員密碼
- App 當掉或被強制結束時，觸控板會自動恢復

> macOS 內建類似功能：「系統設定 → 輔助使用 → 指標控制 → 有滑鼠或無線觸控板時忽略內建觸控板」。
> 如果它在你的滑鼠上正常，就不需要這個 App。

## 安裝

請從原始碼自行編譯，這樣可以確定執行的內容和原始碼一致。

1. 安裝 Xcode Command Line Tools：

   ```bash
   xcode-select --install
   ```

2. 取得原始碼，兩種方式擇一：

   **用 git 下載：**

   ```bash
   git clone https://github.com/MbaoWang/mac-mousedetect.git ~/Downloads/mac-mousedetect && cd ~/Downloads/mac-mousedetect
   ```

   **下載 zip：** 從 [Releases](https://github.com/MbaoWang/mac-mousedetect/releases) 下載最新版的 Source code (zip) 並解壓縮，
   用終端機進入該資料夾，再解除系統對下載檔案的隔離（用 git 下載的不需要這一步）：

   ```bash
   xattr -dr com.apple.quarantine .
   ```

3. 編譯並安裝：

   ```bash
   ./scripts/install.sh
   ```

腳本會編譯、安裝到 `/Applications` 並啟動。更新時重複第 2、3 步即可。

### 權限

到「系統設定 → 隱私權與安全性 → 輸入監控」打開 MouseDetect；
如果清單裡沒有，按「＋」從「應用程式」加入。系統若要求重新打開 App，照做即可。

> 預設是 ad-hoc 簽章，**每次更新或重新編譯都要重新授權一次**，「登入時啟動」也請確認是否還勾選著。
> 有簽章憑證的話可以避免重新授權：
> `SIGN_IDENTITY="憑證名稱" ./scripts/install.sh`

## 使用

選單列圖示：

| 圖示 | 狀態 |
|---|---|
| 觸控板加手指 | 觸控板使用中 |
| 滑鼠 | 觸控板已停用 |
| 暫停 | 已手動暫停，觸控板使用中 |
| 驚嘆號 | 想停用但失敗，點開看原因 |

- **⌃⌥⌘T**：暫停／恢復自動停用。滑鼠沒電、但接收器還插著時，用這個救回觸控板。
- **裝置清單**：取消勾選某個裝置，它連著時就不會停用觸控板。
- **登入時啟動**：在選單中勾選。

### 哪些裝置會觸發

USB（含 2.4G 接收器）與藍牙的滑鼠預設會觸發。外接觸控板和虛擬指標裝置（例如 Karabiner）會列出，但預設不觸發。

### 需要注意

- **接收器插著就算有滑鼠**，即使滑鼠沒開機。帶電腦出門前記得拔掉，或按 ⌃⌥⌘T。
- **鎖定畫面時觸控板仍會停用。** 請用鍵盤解鎖，再按 ⌃⌥⌘T。
- **有些鍵盤會被當成滑鼠**，特別是 QMK／VIA 鍵盤。在裝置清單中取消勾選就好。

## 運作方式

App 用 IOKit 監聽 HID 裝置，有滑鼠時以 `kIOHIDOptionsTypeSeizeDevice` 獨佔內建觸控板的 HID 介面。
獨佔期間核心不會把資料往上送，所以游標、點按、捲動與手勢會一起停用，外接滑鼠不受影響。

獨佔綁在 App 的行程上。App 結束、當掉或被強制結束時，核心會自動釋放，觸控板不會卡住。
睡眠與切換使用者時也會主動釋放。

## 安全與隱私

- **為什麼需要「輸入監控」**：macOS 規定獨佔輸入裝置必須有這個權限。它技術上也允許讀取鍵盤輸入，
  但 App 沒有任何讀取按鍵或觸控內容的程式碼，也不會獨佔鍵盤。
- **沒有連網**，也沒有使用第三方套件。
- **已啟用 Hardened Runtime**，防止其他程式注入後借用這個權限。
- **沒有沙盒，也沒有經過 Apple 公證**，所以請自行編譯，不要使用別人給的執行檔。

## 疑難排解

**權限已開但仍顯示需要權限**：舊的授權失效了，清掉後重新授權。

```bash
tccutil reset ListenEvent io.github.mbaowang.MouseDetect
```

**其他問題**：從選單選「拷貝診斷資訊」。內容包含內建裝置與外接滑鼠的名稱、型號代碼與錯誤碼，不含序號。
裝置名稱可能含有你的姓名，貼給別人前請先看過。

## 移除

先在選單取消「登入時啟動」並結束 App，再執行：

```bash
rm -rf /Applications/MouseDetect.app && tccutil reset ListenEvent io.github.mbaowang.MouseDetect
```

## 正式版與測試版

| 分支 | 內容 | 標籤範例 |
|---|---|---|
| `main` | 正式版，已在實體 MacBook 上測試過 | `v1.0.1` |
| `beta` | 測試版，新的修改先放這裡 | `v1.1.0-beta.1` |

修改先進 `beta`，實機測試通過後才合併到 `main` 並發佈。安裝測試版：

```bash
git clone -b beta https://github.com/MbaoWang/mac-mousedetect.git
```

兩個版本會安裝到同一個位置，後安裝的會取代先安裝的。

## 測試狀態

1.0.1 已在實體 MacBook 上測試：接上與拔掉滑鼠、⌃⌥⌘T、強制結束 App、睡眠喚醒、切換使用者、登入時啟動。
獨佔與釋放的程式另外在 macOS 26.7.3 與 27.0.1 虛擬機上測試過。

## 開發

```bash
swift test
```

```bash
./scripts/build.sh
```

`MouseDetectCore` 是純判斷邏輯，`MouseDetect` 是 IOKit 與選單列部分。
`TrackpadSeizerTests` 會短暫獨佔真實的指標裝置，預設跳過；要執行請用 `CI=1 swift test`。

做法參考了 [MutePad](https://github.com/FahrilPratama/mute-pad)（MIT），程式碼為重新撰寫。
