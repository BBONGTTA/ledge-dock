#!/bin/zsh
# DockMine 빌드 → build/DockMine.app. --install 이면 ~/Applications에 복사(실행 중이면 끄고 원복된 뒤 교체).
set -euo pipefail
cd "${0:A:h}"

APP=build/DockMine.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos26.0 -o "$APP/Contents/MacOS/DockMine" Sources/*.swift

# Now Playing 브리지: perl이 이 dylib을 불러 MediaRemote를 읽는다(ClangNotch 방식)
mkdir -p "$APP/Contents/Frameworks"
xcrun clang -fobjc-arc -O2 -dynamiclib -arch arm64 -mmacosx-version-min=26.0 -framework Foundation -framework ImageIO -framework CoreGraphics \
  -install_name @rpath/libDockMineNowPlaying.dylib bridge/NowPlaying.m -o "$APP/Contents/Frameworks/libDockMineNowPlaying.dylib"

cp Info.plist "$APP/Contents/Info.plist"
cp resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# 기본은 ad-hoc 서명. SIGN_IDENTITY="인증서 이름"을 주면 그 인증서로 서명한다
# (고정 인증서로 서명하면 다시 빌드해도 손쉬운 사용 허용이 유지된다).
SIGN="${SIGN_IDENTITY:--}"
codesign --force --sign "$SIGN" "$APP/Contents/Frameworks/libDockMineNowPlaying.dylib"
codesign --force --sign "$SIGN" "$APP"
echo "빌드 완료: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x DockMine 2>/dev/null && sleep 3 || true   # 종료 시 순정 Dock 원복
  mkdir -p ~/Applications
  rm -rf ~/Applications/Ledge.app
  cp -R "$APP" ~/Applications/Ledge.app
  echo "설치 완료: ~/Applications/Ledge.app"
fi
