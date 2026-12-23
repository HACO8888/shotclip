#!/bin/bash
# 端對端測試：每個案例各用一個暫存資料夾和獨立的具名剪貼簿，不會動到你正在用的剪貼簿。
set -uo pipefail
cd "$(dirname "$0")/.."

GREEN='\033[0;32m' RED='\033[0;31m' NC='\033[0m'
WORK=$(mktemp -d)
BIN="$WORK/shotclip"
trap 'pkill -f "$BIN" 2>/dev/null; rm -rf "$WORK"' EXIT

swiftc -O main.swift -o "$BIN" || exit 1
screencapture -x -R0,0,60,40 "$WORK/shot.png"
screencapture -x -t jpg -R0,0,60,40 "$WORK/shot.jpg"
cp "$WORK/shot.png" "$WORK/plain.png" && xattr -c "$WORK/plain.png"

# 印出「變更次數 PNG 內容的 base64」，沒有圖片時印 none
clip() {
  osascript -l JavaScript - "$1" <<'JS'
ObjC.import('AppKit')
function run([name]) {
  const pb = $.NSPasteboard.pasteboardWithName(name)
  const data = pb.dataForType('public.png')
  if (data.isNil()) return pb.changeCount + ' none'
  return pb.changeCount + ' ' + ObjC.unwrap(data.base64EncodedStringWithOptions(0))
}
JS
}

start() { # 案例名稱
  DIR="$WORK/$1" PB="shotclip-test-$$-$1"
  mkdir -p "$DIR"
  "$BIN" --watch "$DIR" --pasteboard "$PB" >"$WORK/$1.log" 2>&1 &
  sleep 1
}
copies() { grep -c Copied: "$WORK/$1.log"; }

png_is_copied_unchanged() {
  start png; cp "$WORK/shot.png" "$DIR/a.png"; sleep 1.5
  [[ $(copies png) == 1 && "$(clip "$PB" | cut -d' ' -f2)" == "$(base64 -i "$WORK/shot.png")" && -f "$DIR/a.png" ]]
}
jpg_becomes_png() {
  start jpg; cp "$WORK/shot.jpg" "$DIR/a.jpg"; sleep 1.5
  [[ $(copies jpg) == 1 && "$(clip "$PB" | cut -d' ' -f2)" == iVBOR* ]]
}
ordinary_image_is_ignored() {
  start plain; cp "$WORK/plain.png" "$DIR/a.png"; sleep 3
  [[ $(copies plain) == 0 && "$(clip "$PB")" == *none ]]
}
old_screenshot_is_ignored() {
  cp "$WORK/shot.png" "$WORK/old.png"; touch -t 202601010000 "$WORK/old.png"
  start old; mv "$WORK/old.png" "$DIR/a.png"; sleep 3
  [[ $(copies old) == 0 ]]
}
rename_does_not_copy_again() {
  start rename; cp "$WORK/shot.png" "$DIR/a.png"; sleep 1.5
  mv "$DIR/a.png" "$DIR/b.png"; xattr -w test 1 "$DIR/b.png"; sleep 1.5
  [[ $(copies rename) == 1 ]]
}
slow_write_is_copied_whole() {
  start slow
  xattr_value=$(xattr -px com.apple.metadata:kMDItemIsScreenCapture "$WORK/shot.png" | tr -d ' \n')
  # 分成 10 段、每段間隔約 40 毫秒寫入
  size=$(stat -f %z "$WORK/shot.png") step=$((size / 10 + 1))
  : >"$DIR/a.png"
  xattr -wx com.apple.metadata:kMDItemIsScreenCapture "$xattr_value" "$DIR/a.png"
  for ((o = 0; o < size; o += step)); do
    tail -c +$((o + 1)) "$WORK/shot.png" | head -c $step >>"$DIR/a.png"; sleep 0.04
  done
  sleep 1.5
  [[ $(copies slow) == 1 && "$(clip "$PB" | cut -d' ' -f2)" == "$(base64 -i "$WORK/shot.png")" ]]
}
unreadable_screenshot_is_logged() {
  start unreadable; cp "$WORK/shot.png" "$WORK/locked.png"; chmod 000 "$WORK/locked.png"
  mv "$WORK/locked.png" "$DIR/a.png"; sleep 3.5
  [[ $(copies unreadable) == 0 ]] && grep -q 'Cannot read screenshot: a.png' "$WORK/unreadable.log"
}

every_string_is_translated() {
  local key keys
  keys=$(grep -oE 'L\("[^"]+"\)' main.swift | sed 's/^L("//; s/")$//')
  [[ -n "$keys" ]] || return 1
  while IFS= read -r key; do
    grep -qF "\"$key\" = " Resources/zh-Hant.lproj/Localizable.strings || { echo "缺少翻譯：$key"; return 1; }
  done <<<"$keys"
  plutil -lint -s Resources/*.lproj/*.strings
}

cases=(png_is_copied_unchanged jpg_becomes_png ordinary_image_is_ignored old_screenshot_is_ignored
  rename_does_not_copy_again slow_write_is_copied_whole unreadable_screenshot_is_logged
  every_string_is_translated)
pids=()
for c in "${cases[@]}"; do "$c" & pids+=($!); done
failed=0
for i in "${!cases[@]}"; do
  if wait "${pids[$i]}"; then echo -e "${GREEN}[✓]${NC} ${cases[$i]}"
  else echo -e "${RED}[✗]${NC} ${cases[$i]}"; failed=1; fi
done
((failed)) && tail -n +1 "$WORK"/*.log
exit $failed
