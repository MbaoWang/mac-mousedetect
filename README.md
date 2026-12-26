# MouseDetect

接上滑鼠時自動停用 MacBook 內建觸控板，拔掉就恢復。選單列 App，支援 macOS 26 以上、Apple Silicon。

## 安裝

### 下載

從 [Releases](https://github.com/MbaoWang/mac-mousedetect/releases) 下載 zip，解壓縮後把 `MouseDetect.app` 拖到「應用程式」。
App 沒有經過 Apple 公證，第一次打開前要先解除隔離：

```bash
xattr -dr com.apple.quarantine /Applications/MouseDetect.app
```

打開後依照下方說明允許「輸入監控」。

### 自行編譯

需要 Xcode Command Line Tools（`xcode-select --install`）。

```bash
git clone https://github.com/MbaoWang/mac-mousedetect.git
```

```bash
cd mac-mousedetect && ./scripts/install.sh
```

腳本會編譯、安裝到 `/Applications` 並啟動。

### 權限

到「系統設定 → 隱私權與安全性 → 輸入監控」打開 MouseDetect；
如果清單裡沒有，按「＋」從「應用程式」加入。系統若要求重新打開 App，照做即可。

只需要這一個權限，不需要「輔助使用」，也不需要 root。

> 預設是 ad-hoc 簽章，**每次更新或重新編譯都要重新授權一次**。有簽章憑證的話可以避免：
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

App 看到的是「接收器有沒有插著」，不是「滑鼠有沒有開機」。另外，有些鍵盤（特別是 QMK／VIA 鍵盤）
會同時宣告自己是滑鼠，如果被誤判，在清單中取消勾選就好。

## 運作方式

App 用 IOKit 監聽 HID 裝置，有滑鼠時以 `kIOHIDOptionsTypeSeizeDevice` 獨佔內建觸控板的 HID 介面。
獨佔期間核心不會把資料往上送，所以游標、點按、捲動與手勢會一起停用，外接滑鼠不受影響。

獨佔綁在 App 的行程上。App 結束、當掉或被強制結束時，核心會自動釋放，觸控板不會卡住。
睡眠與切換使用者時也會主動釋放。

## 疑難排解

**權限已開但仍顯示需要權限**：舊的授權失效了，清掉後重新授權。

```bash
tccutil reset ListenEvent io.github.mbaowang.MouseDetect
```

**其他問題**：從選單選「拷貝診斷資訊」。內容包含 HID 介面清單與錯誤碼，不含序號。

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
