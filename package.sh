#!/bin/bash
# 打包成可以直接下載使用的 dmg：Universal binary、Developer ID 簽署、Apple 公證。
# 公證憑證要先存進鑰匙圈一次（設定名稱是 notary）：
#   xcrun notarytool store-credentials notary --apple-id <Apple ID> --team-id <Team ID>
set -euo pipefail
cd "$(dirname "$0")"

OUT=build
APP="$OUT/dmg/ShotClip.app"
DMG="$OUT/ShotClip.dmg"
MIN=$(plutil -extract LSMinimumSystemVersion raw Info.plist)

_PK_GREEN='\033[0;32m' _PK_RED='\033[0;31m' _PK_CYAN='\033[0;36m' _PK_NC='\033[0m'
log_info()    { echo -e "${_PK_CYAN}[i]${_PK_NC} $1"; }
log_success() { echo -e "${_PK_GREEN}[✓]${_PK_NC} $1"; }
log_error()   { echo -e "${_PK_RED}[✗]${_PK_NC} $1" >&2; }

notarize() {
  local result
  result=$(xcrun notarytool submit "$1" --keychain-profile notary --wait --timeout 15m 2>&1) || true
  grep -q 'status: Accepted' <<<"$result" || { log_error "公證失敗"; echo "$result" >&2; return 1; }
}

IDENTITY=$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')
[[ -n "$IDENTITY" ]] || { log_error "找不到 Developer ID Application 憑證"; exit 1; }

log_info "編譯 arm64 和 x86_64..."
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp -R assets/AppIcon.icns Resources/*.lproj "$APP/Contents/Resources/"
swiftc -O -target "arm64-apple-macos$MIN" main.swift -o "$OUT/arm64" &
arm=$!
swiftc -O -target "x86_64-apple-macos$MIN" main.swift -o "$OUT/x86_64" &
intel=$!
wait $arm
wait $intel
lipo -create "$OUT/arm64" "$OUT/x86_64" -output "$APP/Contents/MacOS/shotclip"
rm "$OUT/arm64" "$OUT/x86_64"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"

# App 和 dmg 都附上公證票據，從 dmg 拖出來的 App 離線也能通過檢查
log_info "公證 App（通常要幾分鐘）..."
ditto -c -k --keepParent "$APP" "$OUT/ShotClip.zip"
notarize "$OUT/ShotClip.zip"
rm "$OUT/ShotClip.zip"
xcrun stapler staple -q "$APP"

log_info "製作並公證 dmg..."
ln -s /Applications "$OUT/dmg/Applications"
hdiutil create -quiet -volname ShotClip -srcfolder "$OUT/dmg" -format UDZO "$DMG"
codesign --timestamp --sign "$IDENTITY" "$DMG"
notarize "$DMG"
xcrun stapler staple -q "$DMG"

log_success "完成：$DMG"
