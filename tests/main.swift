import Foundation

func expect<T: Equatable>(_ got: T, _ want: T, _ what: String, line: UInt = #line) {
    precondition(got == want, "\(what): got \(got), want \(want)", line: line)
}

precondition(DockState.dir.path.hasPrefix(testHome.path + "/"), "DockState.dir가 임시 폴더가 아닙니다")
precondition(ScheduleDoc.cacheURL.path.hasPrefix(testHome.path + "/"), "일정 사본이 임시 폴더가 아닙니다")
try! FileManager.default.createDirectory(at: DockState.dir, withIntermediateDirectories: true)

func write(_ text: String, to url: URL) { try! text.write(to: url, atomically: true, encoding: .utf8) }

// MARK: 예전 pinned 형식

let configURL = DockState.dir.appendingPathComponent("config.json")
let (a, b, c, d) = ("/fake/A.app", "/fake/B.app", "/fake/C.app", "/fake/D.app")
write(#"{"pinned":["\#(a)","\#(DockModel.finderPath)","\#(b)","\#(c)"],"imported":true}"#, to: configURL)

let m = DockModel()

/// 앱은 경로, 그룹은 [앱,앱]
func row(_ model: DockModel = m) -> [String] {
    model.entries.map { e in
        e.app.map { ($0 as NSString).lastPathComponent }
            ?? "[" + e.group!.apps.map { ($0 as NSString).lastPathComponent }.joined(separator: ",") + "]"
    }
}
let (A, B, C, D) = ("A.app", "B.app", "C.app", "D.app")

expect(row(), [A, B, C], "old pinned decode, Finder dropped")
expect(m.profiles.count, 1, "default profile")
expect(m.activeID, m.profiles[0].id, "active profile")
let saved = try! JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as! [String: Any]
precondition(saved["pinned"] == nil && saved["profiles"] != nil, "config was not migrated")
expect(row(DockModel()), [A, B, C], "reload of migrated config")

// MARK: 고정 앱 이동

func reset() { m.entries = [a, b, c].map { .app($0) } }

m.move(c, before: a); expect(row(), [C, A, B], "move forward")
m.move(c, before: c); expect(row(), [C, A, B], "move onto itself")
m.move(c, before: "missing"); expect(row(), [A, B, C], "move to end")
m.move(d, before: b); expect(row(), [A, D, B, C], "move pins a new app")

reset()
m.move(a, before: b); expect(row(), [B, A, C], "onto right neighbour")
m.move(a, before: c); expect(row(), [B, C, A], "forward onto last")
reset()
m.createGroup(dragged: b, onto: a)
m.move(m.entries[0].id, before: c); expect(row(), [C, "[A.app,B.app]"], "group forward to end")

reset()
m.addPinned(URL(fileURLWithPath: d), before: b); expect(row(), [A, D, B, C], "addPinned before")
m.addPinned(URL(fileURLWithPath: a), before: nil); expect(row(), [A, D, B, C], "addPinned duplicate")
m.addPinned(URL(fileURLWithPath: "/fake/x.txt"), before: nil); expect(row(), [A, D, B, C], "addPinned non-app")

// MARK: 앱 그룹

reset()
m.createGroup(dragged: c, onto: a); expect(row(), ["[A.app,C.app]", B], "create group")
let g = m.entries[0].id
m.createGroup(dragged: b, onto: b); expect(row(), ["[A.app,C.app]", B], "group onto itself")
m.addToGroup(b, group: g, before: c); expect(row(), ["[A.app,B.app,C.app]"], "add before")
m.addToGroup(a, group: g); expect(row(), ["[B.app,C.app,A.app]"], "reorder to end")
m.addToGroup(a, group: g, before: a); expect(row(), ["[B.app,C.app,A.app]"], "reorder onto itself")
m.removeApp(b); expect(row(), ["[C.app,A.app]"], "remove from 3-app group")
m.addToGroup(a, group: g, before: c); expect(row(), ["[A.app,C.app]"], "reorder keeps a 2-app group")
expect(m.entries[0].id, g, "group id kept")
m.addPinned(URL(fileURLWithPath: c), before: nil); expect(row(), ["[A.app,C.app]"], "grouped app is already pinned")
m.removeApp(a); expect(row(), [C], "1-app group collapses")

reset()
m.createGroup(dragged: b, onto: a)
let g2 = m.entries[0].id
m.move(g2, before: "missing"); expect(row(), [C, "[A.app,B.app]"], "move group to end")
m.move(g2, before: c); expect(row(), ["[A.app,B.app]", C], "move group forward")
m.move(a, before: c); expect(row(), [B, A, C], "drag app out of group")

reset()
m.createGroup(dragged: b, onto: a)
m.addToGroup(c, group: m.entries[0].id)
m.removeFromGroup(a, group: m.entries[0].id); expect(row(), ["[B.app,C.app]", A], "removeFromGroup, group stays")
m.removeFromGroup(b, group: m.entries[0].id); expect(row().sorted(), [A, B, C], "removeFromGroup, group collapses")

reset()
m.newGroup(from: b); expect(row(), [A, "[B.app]", C], "new 1-app group")
m.addToGroup(c, group: m.entries[1].id); expect(row(), [A, "[B.app,C.app]"], "fill new group")
m.dissolve(m.entries[1].id); expect(row(), [A, B, C], "dissolve keeps order")
m.dissolve(a); expect(row(), [A, B, C], "dissolve on a plain app")
expect(m.profiles[0].entries, m.entries, "active profile follows entries")
expect(row(DockModel()), [A, B, C], "edits persisted")

// MARK: 한도 알림

let t = Date(timeIntervalSince1970: 1_800_000_000)
var alert = LimitAlert()
expect(alert.update(percent: 49.9, resetsAt: t, thresholds: [50, 90]), false, "below")
expect(alert.update(percent: 50, resetsAt: t, thresholds: [50, 90]), true, "exactly at threshold")
expect(alert.update(percent: 60, resetsAt: t, thresholds: [50, 90]), false, "once per threshold")
expect(alert.update(percent: 95, resetsAt: t.addingTimeInterval(3600), thresholds: [50, 90]), true, "next threshold, 1h jitter")
expect(alert.fired, [50, 90], "fired")
expect(alert.update(percent: 10, resetsAt: t.addingTimeInterval(7201), thresholds: [50, 90]), false, "new cycle, low")
expect(alert.fired, [], "new cycle clears")
expect(alert.update(percent: 100, resetsAt: t.addingTimeInterval(7201), thresholds: [50, 90]), true, "two at once")
expect(alert.fired, [50, 90], "both marked")
expect(LimitAlert.Window.fiveHour.thresholds, [80], "5h default")
expect(LimitAlert.Window.weekly.thresholds, [50, 90], "weekly default")
alert.save(.weekly)
expect(LimitAlert.load(.weekly), alert, "save/load")
expect(LimitAlert.load(.fiveHour), LimitAlert(), "windows are separate")

// MARK: 일정 문서

let cal = Calendar.current
func date(_ y: Int, _ mo: Int, _ day: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: mo, day: day, hour: h, minute: mi))!
}

expect(ScheduleDoc.items().count, 0, "no schedule file")
try! FileManager.default.createDirectory(at: ScheduleDoc.cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
write("""
# 매일
- 07:00 기상
## 날짜별 일정
10:00 날짜 없는 줄
### **6월 15일** (월)
- 9:05 회의
* **14:30** \\[팀\\] 점검
• 종일 휴가
- ✅ 15:00 완료
- ❌ 16:00 취소
(비어 있음)
메모 한 줄
6월20일
18:00 저녁
""", to: ScheduleDoc.cacheURL)
let items = ScheduleDoc.items(now: date(2026, 6, 15, 12))
expect(items.map(\.title), ["회의", "[팀] 점검", "휴가", "저녁"], "titles")
expect(items.map(\.start), [date(2026, 6, 15, 9, 5), date(2026, 6, 15, 14, 30), date(2026, 6, 15, 9), date(2026, 6, 20, 18)], "starts")
expect(items.map(\.end), [date(2026, 6, 15, 9, 35), date(2026, 6, 15, 15), date(2026, 6, 15, 23, 59), date(2026, 6, 20, 18, 30)], "ends")

// 30일 넘게 지난 날짜는 내년으로 본다
write("1월 3일\n10:00 새해\n11월 25일\n10:00 25일 전\n11월 15일\n10:00 35일 전\n", to: ScheduleDoc.cacheURL)
expect(ScheduleDoc.items(now: date(2026, 12, 20)).map(\.start), [date(2027, 1, 3, 10), date(2026, 11, 25, 10), date(2027, 11, 15, 10)], "year rollover")

// MARK: state.env

expect(DockState.parseState(), nil, "no state file")
write("PID=12\nAUTOHIDE=none\nDELAY=0.5\n", to: DockState.file)
expect(DockState.parseState(), ["PID": "12", "AUTOHIDE": "none", "DELAY": "0.5"], "valid state")
write("PID=12\nAUTOHIDE=1\nDELAY=a=b\njunk\n", to: DockState.file)
expect(DockState.parseState()?["DELAY"], "a=b", "split at first =")
for bad in ["", "PID=1\nAUTOHIDE=1\n", "AUTOHIDE=1\nDELAY=2\n", "PID=1\nAUTOHIDE=\nDELAY=2\n"] {
    write(bad, to: DockState.file)
    expect(DockState.parseState(), nil, "damaged state \(bad.debugDescription)")
}

try! Data([0xff, 0xfe, 0x00]).write(to: DockState.file)
expect(DockState.parseState(), nil, "binary state")

// MARK: 손상·누락된 저장 파일

try! Data([0xff, 0xfe, 0xff]).write(to: ScheduleDoc.cacheURL)
expect(ScheduleDoc.items().count, 0, "binary schedule")

let shelfURL = DockState.dir.appendingPathComponent("shelf.json")
expect(ShelfModel().paths, [], "no shelf file")
for bad in ["", "[\"/a\"", "{}", "[1]"] {
    write(bad, to: shelfURL)
    expect(ShelfModel().paths, [], "damaged shelf \(bad.debugDescription)")
}
ShelfModel().add(URL(fileURLWithPath: a))
expect(ShelfModel().paths, [a], "shelf recovers and persists")

func brokenConfigs() -> [URL] {
    try! FileManager.default.contentsOfDirectory(at: DockState.dir, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasPrefix("config.broken-") }
}
try! FileManager.default.removeItem(at: configURL)
expect(DockModel().profiles.count, 1, "no config")
expect(brokenConfigs().count, 0, "nothing to back up")
write("{\"profiles\":[", to: configURL)
expect(DockModel().profiles.count, 1, "damaged config")
expect(brokenConfigs().map { try! String(contentsOf: $0, encoding: .utf8) }, ["{\"profiles\":["], "damaged config kept")

// MARK: 사용량 데이터 원본 (키체인·네트워크 없이)

let credDir = testHome.appendingPathComponent(".claude")
let cred = credDir.appendingPathComponent(".credentials.json")
precondition(ClaudeToken.read() == nil, "no credentials")
try! FileManager.default.createDirectory(at: credDir, withIntermediateDirectories: true)
for bad in ["", "{", "[]", "{}", #"{"claudeAiOauth":1}"#, #"{"claudeAiOauth":{"accessToken":""}}"#, #"{"claudeAiOauth":{"accessToken":5}}"#] {
    write(bad, to: cred)
    precondition(ClaudeToken.read() == nil, "damaged credentials \(bad)")
}
for (expiry, expired) in [(#","expiresAt":1"#, true), (#","expiresAt":99999999999999"#, false), ("", false), (#","expiresAt":"x""#, false)] {
    write(#"{"claudeAiOauth":{"accessToken":"fake"\#(expiry)}}"#, to: cred)
    expect(ClaudeToken.read()?.expired, expired, "expiry \(expiry)")
}

MainActor.assumeIsolated {
    for bad: Any? in [nil, NSNull(), "x", [String: Any](), ["utilization": "50"], ["utilization": NSNull()]] {
        expect(UsageStore.limit(bad), nil, "odd limit \(String(describing: bad))")
    }
    expect(UsageStore.limit(["utilization": 150, "resets_at": "soon"]), LimitInfo(percent: 150, resetsAt: nil), "bad date")
    for s in ["2027-01-15T08:00:00Z", "2027-01-15T08:00:00.000+00:00"] {
        expect(UsageStore.limit(["utilization": 1, "resets_at": s])?.resetsAt, Date(timeIntervalSince1970: 1_800_000_000), "date \(s)")
    }
}

print("모든 시험 통과")
