#!/bin/zsh
# DockMine이 죽었거나 순정 Dock이 숨겨진 채 남았을 때 순정 Dock을 되돌리는 비상 스크립트.
# 사용: tools/restore-dock.sh (저장소 폴더에서)
STATE="$HOME/Library/Application Support/DockMine/state.env"

# DockMine이 떠 있으면 먼저 끈다(끄면서 스스로 원복한다).
pkill -x DockMine 2>/dev/null && sleep 2

if [[ -f "$STATE" ]]; then
  AH=$(grep '^AUTOHIDE=' "$STATE" | cut -d= -f2-)
  DL=$(grep '^DELAY=' "$STATE" | cut -d= -f2-)
  if [[ "$AH" == "none" ]]; then defaults delete com.apple.dock autohide 2>/dev/null
  elif [[ "$AH" == "1" ]]; then defaults write com.apple.dock autohide -bool true
  else defaults write com.apple.dock autohide -bool false; fi
  if [[ "$DL" == "none" ]]; then defaults delete com.apple.dock autohide-delay 2>/dev/null
  else defaults write com.apple.dock autohide-delay -float "$DL"; fi
  rm -f "$STATE"
  echo "저장된 값으로 원복했습니다."
else
  # 상태 파일이 없을 때: DockMine이 넣은 값(1000)일 때만 지운다.
  if [[ "$(defaults read com.apple.dock autohide-delay 2>/dev/null)" == "1000" ]]; then
    defaults delete com.apple.dock autohide-delay
    echo "autohide-delay(1000)를 지웠습니다."
  else
    echo "되돌릴 DockMine 설정이 없습니다."
  fi
fi
killall Dock
