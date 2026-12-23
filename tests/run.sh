#!/bin/bash
# 실제 Sources를 임시 폴더에 복사해 시스템 접근 지점만 바꾼 뒤 함께 컴파일한다.
set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d "${TMPDIR:-/tmp}/dockmine-tests.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/src" "$work/home"

redirect() {
    sed -e 's/FileManager\.default\.homeDirectoryForCurrentUser/testHome/g' \
        -e 's/FileManager\.default\.urls(for: \.applicationSupportDirectory, in: \.userDomainMask)\[0\]/testAppSupport/g' \
        -e 's/UserDefaults\.standard/TestDefaults.standard/g' \
        -e 's/CFPreferencesCopyAppValue(/testDockPreference(/g' \
        -e 's#"/usr/bin/defaults"#"/usr/bin/false"#g' \
        -e 's#"/usr/bin/killall"#"/usr/bin/false"#g' \
        -e 's#"/usr/bin/security"#"/usr/bin/false"#g' \
        -e 's#`/usr/bin/security`#security#g' \
        -e 's/NSHomeDirectory()/testHome.path/g' \
        -e 's/private static func limit/static func limit/'
}

for f in Model DockState UsageAlert Usage; do
    redirect < "Sources/$f.swift" > "$work/src/$f.swift"
done
# Widgets.swift는 화면 코드가 섞여 있어 ScheduleDoc 선언만 뽑는다.
{ echo 'import Foundation'; sed -n '/^enum ScheduleDoc {/,/^}/p' Sources/Widgets.swift | redirect; } > "$work/src/ScheduleDoc.swift"
grep -q 'static func items' "$work/src/ScheduleDoc.swift" || { echo "ScheduleDoc을 뽑지 못했습니다" >&2; exit 1; }

# 바꾸지 못한 접근 지점이 있으면 실행하지 않는다.
if grep -nE 'homeDirectoryForCurrentUser|NSHomeDirectory|applicationSupportDirectory|UserDefaults\.|CFPreferences|SecItem|/usr/bin/(defaults|killall|security)' "$work/src/"*.swift; then
    echo "격리되지 않은 코드가 있어 중단합니다" >&2
    exit 1
fi

swiftc -Onone -o "$work/tests" "$work/src/"*.swift tests/*.swift
TZ=Asia/Seoul HOME="$work/home" CFFIXED_USER_HOME="$work/home" TEST_HOME="$work/home" "$work/tests"
