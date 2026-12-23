#!/bin/bash
# 安裝與管理 shotclip。用法見 usage()。
set -euo pipefail
cd "$(dirname "$0")"

LABEL=tw.haco.shotclip
APP="$HOME/Applications/ShotClip.app"
BIN="$APP/Contents/MacOS/shotclip"
OLD_PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/shotclip.log"

_SC_GREEN='\033[0;32m' _SC_RED='\033[0;31m' _SC_CYAN='\033[0;36m' _SC_BLUE='\033[0;34m' _SC_NC='\033[0m'
log_info()    { echo -e "${_SC_CYAN}[i]${_SC_NC} $1"; }
log_success() { echo -e "${_SC_GREEN}[✓]${_SC_NC} $1"; }
log_error()   { echo -e "${_SC_RED}[✗]${_SC_NC} $1" >&2; }

usage() {
  cat <<EOF
用法：./shotclip.sh <指令>

  install         從原始碼編譯、安裝並打開（更新程式後也用這個）
  uninstall       停止並移除
  status          查看是否執行中，以及最近的紀錄
  thumbnail off   關閉右下角縮圖，截圖後幾乎立刻進剪貼簿
  thumbnail on    恢復縮圖，等縮圖消失（約 5 秒）才進剪貼簿
EOF
}

PROCESS="ShotClip.app/Contents/MacOS/shotclip"
running() { pgrep -f "$PROCESS" >/dev/null; }

stop() {
  # 1.0.0 是用 LaunchAgent 啟動的，要先移除，否則會重複啟動
  if [[ -f "$OLD_PLIST" ]]; then
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    rm -f "$OLD_PLIST"
  fi
  pkill -f "$PROCESS" 2>/dev/null || return 0
  for _ in {1..50}; do
    running || return 0
    sleep 0.1
  done
  log_error "無法結束執行中的 ShotClip"
  return 1
}

install() {
  log_info "編譯中..."
  local build identity
  build=$(mktemp -d)
  swiftc -O main.swift -o "$build/shotclip"

  stop
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp Info.plist "$APP/Contents/Info.plist"
  cp -R assets/AppIcon.icns Resources/*.lproj "$APP/Contents/Resources/"
  mv "$build/shotclip" "$BIN"
  rmdir "$build"

  # 用固定憑證簽署，重新編譯後才不必再次授權資料夾權限；沒有憑證或簽署失敗就用 ad-hoc
  identity=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
  codesign --force --sign "${identity:--}" "$APP" 2>/dev/null || codesign --force --sign - "$APP"

  open "$APP"
  sleep 1
  running || { log_error "啟動失敗，請看 $LOG"; return 1; }
  log_success "已安裝並啟動，選單列會出現 ShotClip 圖示"
  log_info "如果系統詢問是否允許 ShotClip 取用桌面，請按「允許」"
}

uninstall() {
  stop
  [[ -x "$BIN" ]] && "$BIN" --unregister >/dev/null
  rm -rf "$APP"
  rm -f "$LOG"
  defaults delete "$LABEL" 2>/dev/null || true
  log_success "已移除（縮圖設定不變，要恢復請執行 $0 thumbnail on）"
}

status() {
  if running; then log_success "執行中"; else log_error "沒有在執行"; fi
  if [[ "$(defaults read com.apple.screencapture show-thumbnail 2>/dev/null)" == 0 ]]; then
    echo -e "  縮圖：${_SC_BLUE}關閉${_SC_NC}"
  else
    echo -e "  縮圖：${_SC_BLUE}開啟${_SC_NC}"
  fi
  echo -e "  紀錄：${_SC_BLUE}$LOG${_SC_NC}"
  tail -n 5 "$LOG" 2>/dev/null | sed 's/^/    /' || true
}

thumbnail() {
  case "${1:-}" in
    on)  defaults write com.apple.screencapture show-thumbnail -bool true;  log_success "縮圖已開啟" ;;
    off) defaults write com.apple.screencapture show-thumbnail -bool false; log_success "縮圖已關閉" ;;
    *)   usage; return 1 ;;
  esac
}

case "${1:-}" in
  install|uninstall|status) "$1" ;;
  thumbnail) thumbnail "${2:-}" ;;
  *) usage; exit 1 ;;
esac
