#!/bin/bash
# 編譯、安裝到 /Applications 並啟動。
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh

bundle_id=io.github.mbaowang.MouseDetect
osascript -e "if application id \"$bundle_id\" is running then tell application id \"$bundle_id\" to quit" 2>/dev/null || true
rm -rf /Applications/MouseDetect.app
cp -R build/MouseDetect.app /Applications/

# ad-hoc 簽章每次編譯都不同，舊的授權會變成「看起來開著但沒作用」，所以先清掉再重新授權。
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    tccutil reset ListenEvent "$bundle_id" >/dev/null 2>&1 || true
fi

open /Applications/MouseDetect.app
echo "已安裝並啟動。請到「系統設定 → 隱私權與安全性 → 輸入監控」允許 MouseDetect。"
