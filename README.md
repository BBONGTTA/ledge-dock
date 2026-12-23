# Ledge

한국어 | [English](#english)

> **상태: 개인 프로젝트 / 비공식·무보증.** 한 명이 자기 맥에서 쓰려고 만든 앱입니다. 다른 Mac에서의 동작은 **확인 전**입니다.

Ledge는 순정 Dock을 화면에서 가리고, 같은 자리에 직접 그린 Dock을 띄우는 Dock 대체 앱입니다. 순정 Dock의 고정 앱과 다운로드 폴더를 처음 한 번 가져오고, 그 뒤로는 Ledge 자체 목록을 씁니다. 앱 그룹, 파일 임시 보관(Shelf), 프로필, 지금 재생·다음 일정·개발 서버 칸, 창 미리보기, Claude 사용량 패널을 더했습니다.

## 처음 켜면 이렇게 보입니다
- **메뉴 막대**에 `dock.rectangle` 모양 아이콘이 생깁니다. 메뉴에는 프로필 목록, 설정…, Dock 보이기, 로그인 시 자동 실행, 순정 Dock 복구(Ledge 종료), Ledge 종료가 있습니다. 손쉬운 사용 허용이 없으면 맨 위에 경고 아이콘과 함께 "손쉬운 사용 허용 필요…"가 보입니다.
- **Dock**은 기본값이 **화면 아래, 떠 있는 레이아웃(유리 질감), 자동 숨김 켜짐, 아이콘 크기 48pt**입니다. 자동 숨김이 켜져 있으므로 평소에는 보이지 않고, 아래 가장자리에 커서를 대면 올라옵니다. 바로 보고 싶으면 메뉴의 "Dock 보이기"나 ⌃⌥D를 쓰세요.
- Dock 안에는 앞쪽에 고정 앱 아이콘들이, 뒤쪽에는 지금 재생·개발 서버 같은 칸과 다운로드 폴더, 휴지통이 있습니다. 앱 아이콘에는 배지(알림 숫자)가 표시됩니다. 프로필 이름은 처음에 "기본"입니다.
- 기본으로 켜진 위젯은 **지금 재생, 개발 서버 목록, 사용량 패널**이고, **다음 일정은 꺼져** 있습니다.
- 화면 **오른쪽 가장자리 가운데**(높이의 가운데 절반)에 커서를 0.3초 대면 **Claude 사용량 패널**이 옆에서 미끄러져 나옵니다(Dock이 오른쪽이면 왼쪽).
- 순정 Dock은 사라진 것처럼 보이지만 삭제된 것이 아니라 자동 숨김 값만 바뀐 것입니다(아래 "순정 Dock 숨김과 원복").

## 주요 기능
- **Dock**: 위치(아래·위·왼쪽·오른쪽), 레이아웃(떠 있음·고정), 자동 숨김, 아이콘 크기(32~128pt), Dock 배경 투명도, 주 모니터에만 표시, 다중 모니터
- **앱 그룹**: 앱을 다른 앱 위로 끌어 0.7초 이상 머물렀다 놓으면 그룹이 됩니다. 우클릭으로 이름 바꾸기·그룹 풀기·그룹에서 빼기
- **Shelf**: 파일을 끌어 놓아 임시로 모아 두고 다시 끌어낼 수 있는 칸(우클릭 "비우기…")
- **프로필**: 앱 줄·그룹·위치·크기를 한 묶음으로 저장하고 ⌃⌥1~9로 전환
- **지금 재생**: 클릭하면 재생/일시정지, 옆으로 쓸면 이전/다음
- **다음 일정**: 켜면 캘린더 읽기 허용을 묻고 가까운 일정을 보여 줍니다
- **개발 서버 목록**: 열린 localhost 포트가 있을 때만 보입니다
- **창 미리보기**: 실행 중 앱 아이콘에 커서를 올리면 열린 창 목록이 뜨고, 누르면 그 창이 앞으로 옵니다
- **창 겹침 흐림**, **화면 공유·녹화·스크린샷에서 숨김**(설정 토글)
- **휴지통 칸 우클릭**: 휴지통 비우기…, 바탕화면 정리…(설치 파일·스크린샷 등을 목록으로 보여 주고 확인하면 **휴지통으로** 옮김)
- **키보드 잠금**: 키보드 청소용. 키보드 입력만 막고 트랙패드·마우스는 쓰며, 화면 가운데 "키보드 잠금 해제" 버튼으로 풀거나 3분 뒤 자동 해제됩니다

## 사용 순서
1. 설치하고 열어 둡니다(아래 "설치"). 손쉬운 사용 허용 창이 뜨면 허용합니다.
2. 메뉴 막대 아이콘 → **설정…**에서 위치·레이아웃·자동 숨김·크기를 고릅니다.
3. 필요한 위젯을 **위젯 탭**에서 켜고, 앱 줄을 정리하고, 프로필을 만들어 ⌃⌥1~9로 바꿔 씁니다.

## 설정 창 (메뉴 막대 → 설정…, 또는 ⌘,)
| 탭 | 항목 |
|---|---|
| Dock | 위치 · 레이아웃(떠 있음/고정) · 자동 숨김 · 주 모니터에만 Dock 표시 · 화면 공유·녹화·스크린샷에서 숨김 · 크기(32~128pt) · Dock 투명도(0~85%) |
| 위젯 | 지금 재생 · 다음 일정 · 개발 서버 목록 · 사용량 패널(가장자리). 켜 둔 위젯은 프로필에 함께 저장됩니다 |
| 프로필 | 전환 · 새로 만들기… · 이름 바꾸기… · 삭제 |
| 일반 | 손쉬운 사용·화면 기록 허용 상태와 열기 버튼, 단축키 안내, 순정 Dock 복구 |

"고정" 레이아웃에 자동 숨김을 끄면 최대화한 창이 Dock 자리를 피합니다(창이 열리거나 크기가 바뀔 때).

## 키보드 단축키
| 키 | 동작 |
|---|---|
| ⌃⌥1 ~ ⌃⌥9 | 프로필 전환 |
| ⌃⌥D | Dock 보이기/숨기기 |
| ⌘, | 설정 열기 |
| ⌘Q | **앱 종료가 아니라 설정 창만 닫기**(종료는 메뉴 막대의 "Ledge 종료") |
| ⌘W | 창 닫기 |

## 요구 사항
- macOS 26 이상, Apple 실리콘(arm64). 소스에서 빌드하려면 Xcode 명령줄 도구(`swiftc`).

## 설치
### A. 받은 zip(앱)으로 설치 — 코드 서명은 ad-hoc, Apple 공증 없음
1. 릴리스의 `Ledge-<버전>.zip`을 풀고 `Ledge.app`을 `~/Applications`로 옮깁니다. 이 위치에서 처음 실행하면 로그인 시 자동 실행이 한 번 켜집니다(메뉴에서 끌 수 있음).
2. 처음 열 때 "확인되지 않은 개발자" 경고가 뜹니다. Ledge는 macOS 26 이상이 필요하므로 아래 방법을 씁니다(macOS 15 이상에서는 우클릭 → 열기 우회가 없어졌습니다).
   - 앱을 **더블클릭해 경고를 한 번 띄운 뒤**, **시스템 설정 → 개인정보 보호 및 보안**을 열고 아래쪽의 **"그래도 열기"** → 확인.
   - 비공식 대안(신뢰하는 출처일 때만, 3번으로 체크섬을 먼저 대조한 뒤): 터미널에서 `xattr -d com.apple.quarantine ~/Applications/Ledge.app`
   - 이 방법은 Apple 문서 기준이며 **이 맥(macOS 27.0.1)에서는 아직 직접 확인하지 못했습니다.**
3. `shasum -a 256 Ledge-<버전>.zip` 결과가 릴리스 설명의 체크섬과 같은지 확인하세요.

### B. 소스에서 빌드
```bash
./build.sh            # build/DockMine.app (실행 파일 이름은 코드명 DockMine)
./build.sh --install  # ~/Applications/Ledge.app 에 설치(실행 중이면 끄고 교체)
```
서명은 기본이 ad-hoc입니다. 고정 인증서가 있으면 `SIGN_IDENTITY="인증서 이름" ./build.sh`로 서명하세요(다시 빌드해도 손쉬운 사용 허용이 유지됩니다).

시험: `tests/run.sh` — 순수 로직 회귀 시험(임시 폴더만 쓰고 창·Dock 설정은 건드리지 않음).

## 권한
| 권한 | 용도 | 없으면 |
|---|---|---|
| 손쉬운 사용 | 창 복원·배지·창 자리 피하기·키보드 잠금 | 해당 기능 제한 |
| 화면 기록(선택) | 창 미리보기에 창 이미지 표시 | 창 제목만 표시 |
| 캘린더(선택, 기본 꺼짐) | 다음 일정 칸 | 칸 비활성 |
| 다운로드 폴더·Finder 제어 | 다운로드 칸, 휴지통 비우기 | 해당 칸 제한 |

권한은 시스템 설정 → 개인정보 보호 및 보안에서 줍니다. 다시 빌드하거나 앱을 교체하면 서명이 바뀌어 손쉬운 사용 허용을 다시 해야 할 수 있습니다.

## 순정 Dock 숨김과 원복
- `defaults`로 `autohide=true`, `autohide-delay=1000`만 바꾸고, 원래 값은 `~/Library/Application Support/DockMine/state.env`에 저장합니다.
- 정상 종료하면 원래 값으로 되돌리고, 강제 종료됐다면 다음 실행 때 가장 먼저 원복합니다.
- **비상**: Dock이 안 보이면 저장소의 `tools/restore-dock.sh`를 실행하세요.
- 스크립트가 없으면(zip으로 받은 경우) Ledge를 끄고 터미널에서 아래를 실행합니다. 원래 Dock 자동 숨김을 켜 두고 썼다면 첫 줄은 뺍니다.

  ```sh
  defaults write com.apple.dock autohide -bool false
  defaults delete com.apple.dock autohide-delay
  killall Dock
  ```

## Claude 사용량 패널 — 무엇을 읽고 어디로 보내나요?
- 화면 오른쪽 가장자리 가운데에 커서를 0.3초 대면 나오는 패널이 Claude의 5시간·주간 사용량(원형 게이지, 리셋까지 남은 시간)을 보여 줍니다.
- 이를 위해 **Claude Code가 이미 저장해 둔 로그인(OAuth) 토큰을 읽습니다**: 먼저 `~/.claude/.credentials.json`, 없으면 macOS 키체인의 `Claude Code-credentials` 항목(`/usr/bin/security` 사용). 토큰을 읽기만 하고 갱신은 Claude Code가 합니다.
- 토큰은 **`https://api.anthropic.com/api/oauth/usage` 에 보내는 요청의 Authorization 헤더에만** 쓰입니다. 파일·디스크·로그에 저장하지 않고 다른 곳으로 보내지 않습니다(소스: `Sources/Usage.swift`).
- 이 주소는 **공식 문서가 없는 비공식(내부) API**입니다. 예고 없이 바뀌거나 막힐 수 있고, 이 앱을 쓰는 것이 Anthropic의 약관에 맞는지는 사용자가 판단해야 합니다.
- 패널이 열려 있을 때는 1분마다, 닫혀 있어도 한도 알림용으로 10분마다 조회하며, 429를 받으면 `Retry-After`만큼 쉽니다. 쓰고 싶지 않으면 설정 → 위젯 탭에서 **"사용량 패널(가장자리)"를 끄세요**(기본은 켜짐).

## 한도 알림
- 사용한 양이 주간 50%·90%, 5시간 80%를 넘으면 가장자리 사용량 패널이 4초 떠올랐다 들어갑니다(지점마다 그 한도 주기당 한 번). 사용량 패널을 켜 둔 경우에만 동작합니다.
- 지점 바꾸기(사용한 % 기준): `defaults write io.github.bbongtta.ledge weeklyAlertAt -array -int 70 -int 95`, 5시간은 `fiveHourAlertAt`.

## 다음 일정 칸의 구글 문서(선택)
기본은 캘린더(허용 시)만 씁니다. 날짜별 일정을 적은 구글 문서(링크 공유)를 읽게 하려면 `defaults write io.github.bbongtta.ledge scheduleDocID <문서ID>`로 문서 ID를 지정합니다. 본문에 "날짜별 일정"이 있는 문서만 사본으로 저장합니다(`~/Library/Application Support/DockMine/schedule.md`).

## 자주 묻는 질문
**Q. 처음 열 때 경고가 떠요 ("확인되지 않은 개발자", "확인할 수 없습니다", "손상되었기 때문에 열 수 없습니다").** Apple 공증을 받지 않은 앱이라 정상이며, 문구는 이렇게 두 가지로 나올 수 있고 해결 방법은 같습니다(설치 단계 참고). 단, zip의 SHA-256이 릴리스 값과 다르면 열지 마세요.
**Q. 어떤 권한을 줘야 하나요? 안 주면요?** 손쉬운 사용만 사실상 필요합니다. 화면 기록은 창 미리보기에 창 이미지를 보이는 데만 쓰이고, 캘린더는 다음 일정 칸을 켤 때만 묻습니다. 위 권한 표를 보세요.

**Q. 순정 Dock이 사라졌어요 / 안 돌아와요.** 메뉴 막대의 "순정 Dock 복구 (Ledge 종료)"를 쓰거나, 앱이 꺼진 상태라면 `tools/restore-dock.sh`를 실행하세요.

**Q. 어떻게 지우나요?** 메뉴에서 "순정 Dock 복구 (Ledge 종료)"로 종료해 순정 Dock을 되돌린 뒤 `Ledge.app`을 휴지통에 넣습니다. 메뉴의 "로그인 시 자동 실행"을 먼저 꺼 두세요. 남은 설정은 `~/Library/Application Support/DockMine` 폴더를 지우고 `defaults delete io.github.bbongtta.ledge`를 실행하면 모두 사라집니다.

**Q. 설정을 처음 상태로 돌리고 싶어요.** 앱을 종료한 뒤 `defaults delete io.github.bbongtta.ledge`와 `~/Library/Application Support/DockMine/config.json` 삭제를 하면 다음 실행 때 순정 Dock에서 다시 가져옵니다(Shelf 내용은 `shelf.json`에 따로 있습니다).

## 알려진 한계
- 다른 Mac에서 **확인 전**(개발자 본인 Mac 1대에서 주로 시험).
- 위치·크기는 모니터별로 따로 저장하지 않고, 사용량 패널은 주 모니터에만 나옵니다.
- 창이 Dock 자리를 피하는 기능은 고정 레이아웃 + 자동 숨김 끔일 때만 동작합니다.
- 사용량 조회는 비공식 API에 의존합니다. 설정 창에서 단축키를 바꿀 수는 없습니다.
- 자동 업데이트·Apple 공증이 없습니다.

## 라이선스·출처
MIT(`LICENSE`). `bridge/NowPlaying.m`과 사용량 조회 방식은 ClangNotch(MIT)에서 가져와 고쳤습니다. `THIRD_PARTY_NOTICES.md` 참고. 설계 문서: `docs/spec/`, `docs/adr/`.

---

## English

> **Status: personal project, unofficial, no warranty.** Built for one person's own Mac. Behavior on other Macs is **not verified yet**.

Ledge hides the stock Dock and draws its own in the same place. On first launch it imports the stock Dock's pinned apps and Downloads folder once, then uses its own list. It adds app groups, a Shelf, profiles, Now Playing / next-event / dev-server chips, window previews and a Claude usage panel.

### What you see on first launch
- A `dock.rectangle` icon appears in the **menu bar**. Its menu lists profiles, Settings…, Show Dock, Launch at login, Restore stock Dock (quits Ledge) and Quit Ledge. If Accessibility is not granted, "Accessibility permission needed…" appears at the top with a warning icon.
- The **Dock** defaults to: bottom of the screen, floating (glass) layout, **auto-hide on**, 48 pt icons. Because auto-hide is on it stays hidden until you move the cursor to the bottom edge; use "Show Dock" in the menu or ⌃⌥D to see it right away.
- The Dock holds your pinned apps first, then chips such as Now Playing and dev servers, the Downloads folder and the Trash. The profile is named "기본" (Default).
- Widgets on by default: **Now Playing, dev-server list, usage panel**. **Next event is off.**
- Resting the cursor for 0.3 s on the **middle half of the right screen edge** slides out the **Claude usage panel** (on the left edge if the Dock is on the right).
- The stock Dock looks gone, but it is not deleted: only its auto-hide values are changed (see below).

### Features
- Dock: position (bottom/top/left/right), layout (floating/fixed), auto-hide, icon size 32–128 pt, background opacity, main-display-only, multiple displays
- App groups (drag an app onto another and hold ≥ 0.7 s), Shelf (temporary file holder), profiles (⌃⌥1–9)
- Now Playing (click = play/pause, swipe sideways = previous/next), next event (asks for Calendar access when enabled), dev servers (only shown when a localhost port is open)
- Window previews on hover, fade when windows overlap, hide from screen sharing/recording/screenshots (toggle)
- Right-click the Trash tile: Empty Trash…, Clean Desktop… (lists installers/screenshots and, after confirmation, moves them **to the Trash**)
- Keyboard lock for cleaning: blocks only the keyboard; unlock via the on-screen "keyboard unlock" button or automatically after 3 minutes

### Quick start
1. Install and open Ledge (see below); grant Accessibility if asked.
2. Menu bar icon → **Settings…** and pick position, layout, auto-hide and size.
3. Turn on the widgets you want in the **Widgets** tab, tidy the app row, and create profiles to switch with ⌃⌥1–9.

### Settings (menu bar → Settings…, or ⌘,)
| Tab | Items |
|---|---|
| Dock | position · layout · auto-hide · main display only · hide from sharing/recording/screenshots · size · Dock opacity |
| Widgets | Now Playing · next event · dev servers · usage panel (edge). Enabled widgets are saved with the profile |
| Profiles | switch · new… · rename… · delete |
| General | Accessibility / Screen Recording status with buttons, shortcut list, restore stock Dock |

### Keyboard shortcuts
| Keys | Action |
|---|---|
| ⌃⌥1 – ⌃⌥9 | switch profile |
| ⌃⌥D | show/hide the Dock |
| ⌘, | open Settings |
| ⌘Q | **closes the Settings window only — it does not quit** (use "Quit Ledge" in the menu bar menu) |
| ⌘W | close window |

### Requirements, install and build
macOS 26+, Apple silicon (arm64); Xcode command line tools (`swiftc`) to build.

**Install (prebuilt zip; ad-hoc signed, not notarized).** Unzip `Ledge-<version>.zip` and move `Ledge.app` to `~/Applications` (the first launch from there turns on launch-at-login once; you can turn it off in the menu). Ledge needs macOS 26+, so on macOS 15+ the Gatekeeper steps are: double-click the app once to trigger the warning, then open System Settings → Privacy & Security, scroll to the bottom, click **"Open Anyway"** and confirm (right-click → Open no longer works for this on macOS 15+). `xattr -d com.apple.quarantine ~/Applications/Ledge.app` is an unofficial alternative — use it only for a source you trust, after comparing `shasum -a 256 Ledge-<version>.zip` with the checksum in the release notes. These steps follow Apple's documentation and are **not yet verified on this author's Mac**.

**Build:** `./build.sh` (output `build/DockMine.app`; `DockMine` is the codename) or `./build.sh --install` (installs to `~/Applications/Ledge.app`). Signing is ad-hoc by default; use `SIGN_IDENTITY="Your Certificate" ./build.sh` to keep Accessibility permission across rebuilds.

**Tests:** `tests/run.sh` runs regression tests for the pure logic (temporary folder only; no windows or Dock settings are touched).

### Permissions
Accessibility (window restore, badges, window avoidance, keyboard lock); Screen Recording (optional, window thumbnails — titles only without it); Calendars (optional, off by default); Downloads folder and Finder control (downloads tile, empty Trash). Grant them in System Settings → Privacy & Security. Rebuilding or replacing the app changes the signature and may require granting Accessibility again.

### Restoring the stock Dock
Ledge only changes `autohide=true` and `autohide-delay=1000` via `defaults` and saves the originals to `~/Library/Application Support/DockMine/state.env`. It restores them on quit, and on the next launch after a crash. If the Dock is missing, run `tools/restore-dock.sh` from the repository.

### Claude usage panel — what it reads and where it sends it
- The panel shows your Claude 5-hour and weekly usage (ring gauges and time until reset).
- It **reads the OAuth token Claude Code already stored**: `~/.claude/.credentials.json` first, otherwise the macOS Keychain item `Claude Code-credentials` (via `/usr/bin/security`). It only reads the token; refreshing it is left to Claude Code.
- The token is used **only in the `Authorization` header of a request to `https://api.anthropic.com/api/oauth/usage`**. It is not written to disk or logs and not sent anywhere else (see `Sources/Usage.swift`).
- That endpoint is an **undocumented, unofficial API**. It may change or be blocked without notice, and whether using it fits Anthropic's terms is your call.
- It polls once a minute while the panel is open and every 10 minutes while it is closed (for limit alerts), and honors `Retry-After` on HTTP 429. To opt out, turn off **"사용량 패널(가장자리)" (usage panel)** in Settings → Widgets (on by default).

### Limit alerts
- When usage passes 50% or 90% of the weekly limit, or 80% of the 5-hour limit, the edge usage panel slides out for 4 seconds (once per threshold per limit cycle). Only works while the usage panel is enabled.
- To change thresholds (percent used): `defaults write io.github.bbongtta.ledge weeklyAlertAt -array -int 70 -int 95`; use `fiveHourAlertAt` for the 5-hour limit.

### Optional schedule document
By default only Calendar (if allowed) is used. To also read a link-shared Google Doc, run `defaults write io.github.bbongtta.ledge scheduleDocID <DOC_ID>`.

### FAQ
- **"Unidentified developer" warning?** Expected for a non-notarized app. macOS 15+: open the app once, then System Settings → Privacy & Security → scroll down → "Open Anyway" → confirm. (Control-click → Open no longer bypasses this on macOS 15+.) `xattr -d com.apple.quarantine ~/Applications/Ledge.app` is an unofficial alternative — use it only for a source you trust, after checking the SHA-256 checksum. Not yet verified on this Mac (macOS 27.0.1); based on Apple's documentation.
- **The warning says "damaged" instead of "cannot verify the developer"?** Both messages can appear for apps that are not notarized; the steps above are the same. If the zip's checksum does not match, do not open it.
- **Which permissions do I need?** Practically only Accessibility; Screen Recording only adds window thumbnails; Calendar only matters if you enable next event.
- **The stock Dock is missing.** Use "Restore stock Dock (quits Ledge)" in the menu, or run `tools/restore-dock.sh` if the app is not running.
- **No script (zip install)?** Quit Ledge and run the commands below. Skip the first line if you already had Dock auto-hide turned on before using Ledge.

  ```sh
  defaults write com.apple.dock autohide -bool false
  defaults delete com.apple.dock autohide-delay
  killall Dock
  ```
- **How do I uninstall?** Turn off "Launch at login" in the menu, choose "Restore stock Dock (quits Ledge)", move `Ledge.app` to the Trash, then delete `~/Library/Application Support/DockMine` and run `defaults delete io.github.bbongtta.ledge`.
- **How do I reset settings?** Quit the app, run `defaults delete io.github.bbongtta.ledge` and delete `~/Library/Application Support/DockMine/config.json`; on next launch it re-imports from the stock Dock (the Shelf is kept separately in `shelf.json`).

### Known limitations
Not verified on other Macs; per-monitor position/size is not stored; the usage panel appears on the main display only; window avoidance works only with the fixed layout and auto-hide off; usage relies on an unofficial API; shortcuts cannot be changed in Settings; no auto-update, no notarization.

### License
MIT (`LICENSE`). `bridge/NowPlaying.m` and the usage approach are adapted from ClangNotch (MIT) — see `THIRD_PARTY_NOTICES.md`.
