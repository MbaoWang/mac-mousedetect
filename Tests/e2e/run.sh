#!/bin/bash
# 端對端測試：用虛擬的「內建觸控板」與「USB 滑鼠」驗證真正的 App。
# 只適合在 CI 的拋棄式虛擬機執行，需要先跑過 scripts/build.sh。
set -uo pipefail
cd "$(dirname "$0")/../.."

if [[ "${CI:-}" != true ]]; then
    echo "這個測試會清除 MouseDetect 的設定，只能在 CI 執行。" >&2
    exit 1
fi

app=build/MouseDetect.app/Contents/MacOS/MouseDetect
vhid=build/virtual-hid
domain=io.github.mbaowang.MouseDetect
seized=0xe00002c5
free=0x00000000
pids=()
trap 'kill -9 "${pids[@]}" 2>/dev/null' EXIT

clang -o "$vhid" Tests/e2e/virtual-hid.c -framework CoreFoundation -framework IOKit || exit 1
codesign --force --sign - --entitlements Tests/e2e/virtual-hid.entitlements "$vhid" || exit 1

probe() { "$app" --diagnose | sed -n 's/.*"Fake Trackpad".*probe=\(0x[0-9a-f]*\).*/\1/p'; }

expect() {
    local want=$1 label=$2 got=
    for _ in $(seq 20); do
        got=$(probe)
        [[ "$got" == "$want" ]] && { echo "ok   $label ($got)"; return; }
        sleep 0.5
    done
    echo "FAIL ${label}: want=${want} got=${got:-none}"
    "$app" --diagnose
    cat build/app.log
    exit 1
}

start() { "$@" & pids+=($!); disown; last=$!; }

# 虛擬機自帶的指標裝置不能影響測試。
overrides=()
for id in $("$app" --diagnose | sed -n 's/.*\] \([0-9a-f:]*\) .*外接指標.*/\1/p' | sort -u); do
    overrides+=("$id" -bool false)
done
defaults delete "$domain" 2>/dev/null
[[ ${#overrides[@]} -gt 0 ]] && defaults write "$domain" deviceOverrides -dict "${overrides[@]}"

"$vhid" "Fake Trackpad" FIFO 0 0 & pids+=($!)
sleep 1
if ! kill -0 "${pids[0]}" 2>/dev/null; then
    wait "${pids[0]}"
    echo "virtual-hid exited with status $?"
    exit 1
fi
expect $free "沒有 App 時觸控板可用"

start "$app" 2>build/app.log; app_pid=$last
sleep 2
expect $free "沒有滑鼠時觸控板可用"

start "$vhid" "Fake Mouse" USB 0x1234 0x5678; mouse_pid=$last
expect $seized "接上滑鼠後觸控板停用"

kill "$mouse_pid"
expect $free "拔掉滑鼠後觸控板恢復"

start "$vhid" "Fake Mouse" USB 0x1234 0x5678
expect $seized "重新接上後再次停用"

kill -9 "$app_pid"
expect $free "App 被強制結束後觸控板恢復"
