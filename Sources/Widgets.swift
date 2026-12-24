// 위젯 구역 (F4.1~F4.3, F4.5): 지금 재생 · 다음 일정 · 개발 서버. 앱 줄 뒤 구분선 다음 같은 줄에 놓인다.
import AppKit
import SwiftUI
import EventKit

// MARK: 위젯 켜기/끄기 (프로필에 함께 저장)
enum WidgetKind: String, CaseIterable, Identifiable {
    case nowPlaying, calendar, dev, usage
    var id: String { rawValue }
    var label: String {
        switch self {
        case .nowPlaying: return "지금 재생"
        case .calendar: return "다음 일정"
        case .dev: return "개발 서버 목록"
        case .usage: return "사용량 패널(가장자리)"
        }
    }
    var defaultOn: Bool { self != .calendar }
}

// MARK: Now Playing (ClangNotch의 브리지 방식)
struct NowPlayingInfo: Equatable {
    var title: String
    var artist: String?
    var playing: Bool
    var bundleID: String?
    var artwork: NSImage?
    static func == (a: NowPlayingInfo, b: NowPlayingInfo) -> Bool {
        a.title == b.title && a.artist == b.artist && a.playing == b.playing && a.bundleID == b.bundleID && (a.artwork == nil) == (b.artwork == nil)
    }
}

final class NowPlayingMonitor: ObservableObject {
    static let shared = NowPlayingMonitor()
    @Published private(set) var info: NowPlayingInfo?

    private var process: Process?
    private var commands: FileHandle?
    private var buffer = Data()
    private var quickExits = 0
    private var startedAt = Date.distantPast
    private var retry: DispatchWorkItem?

    private static let perlScript = """
        use DynaLoader;
        my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
        my $sym = DynaLoader::dl_find_symbol($lib, "cn_stream") or die DynaLoader::dl_error();
        DynaLoader::dl_install_xsub("main::cn_stream", $sym);
        cn_stream();
        """

    func sync() { DockSettings.shared.isOn(.nowPlaying) ? start() : stop() }

    private func start() {
        guard process == nil, quickExits < 3 else { return }
        let lib = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks/libDockMineNowPlaying.dylib")
        guard FileManager.default.fileExists(atPath: lib.path), FileManager.default.isExecutableFile(atPath: "/usr/bin/perl") else { quickExits = 3; return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", Self.perlScript, lib.path]
        p.environment = ["PATH": "/usr/bin:/bin"]       // PERL5OPT 같은 환경값이 브리지에 코드를 싣지 못하게
        let out = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = inp
        out.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self.receive(d, from: p) }
        }
        p.terminationHandler = { ended in DispatchQueue.main.async { self.exited(ended) } }
        do { try p.run() } catch { quickExits = 3; return }
        process = p
        commands = inp.fileHandleForWriting
        _ = fcntl(inp.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        startedAt = Date()
        buffer = Data()
    }

    func stop() {
        retry?.cancel()
        let p = process
        process = nil
        try? commands?.close(); commands = nil
        p?.terminate()
        info = nil
        quickExits = 0      // 껐다 켜면 다시 시도한다
    }

    private func exited(_ ended: Process) {
        guard ended === process else { return }
        process = nil
        try? commands?.close(); commands = nil
        info = nil
        quickExits = Date().timeIntervalSince(startedAt) < 10 ? quickExits + 1 : 0
        guard DockSettings.shared.isOn(.nowPlaying), quickExits < 3 else { return }
        let w = DispatchWorkItem { [weak self] in self?.sync() }
        retry = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
    }

    private func receive(_ data: Data, from src: Process) {
        guard src === process else { return }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { handle(j) }
        }
    }

    private func handle(_ j: [String: Any]) {
        let playing = j["playing"] as? Bool ?? false
        guard let title = (j["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            if !playing { info = nil }
            return
        }
        var n = NowPlayingInfo(title: title, artist: j["artist"] as? String, playing: playing,
                               bundleID: j["parent"] as? String ?? j["bundle"] as? String, artwork: nil)
        if let a = j["art"] as? String, let d = Data(base64Encoded: a), let img = NSImage(data: d) { n.artwork = img }
        else if info?.title == title { n.artwork = info?.artwork }      // 같은 곡이면 표지를 유지
        if n != info || (n.artwork != nil && info?.artwork == nil) { info = n }
    }

    func toggle() { write("toggle") }
    func next() { write("next") }
    func prev() { write("prev") }
    private func write(_ s: String) { try? commands?.write(contentsOf: Data((s + "\n").utf8)) }
}

// MARK: 다음 일정
/// 공유 구글 문서(날짜별 일정)를 읽어 일정으로 바꾼다. 문서는 링크 공유가 켜져 있으면 직접 받고,
/// 아니면 ~/Library/Application Support/DockMine/schedule.md 에 저장된 사본을 쓴다.
enum ScheduleDoc {
    /// 일정 문서 ID. `defaults write io.github.bbongtta.ledge scheduleDocID <문서ID>`로 지정한다(기본은 없음).
    static var docID: String? {
        let id = UserDefaults.standard.string(forKey: "scheduleDocID") ?? ""
        return id.isEmpty ? nil : id
    }
    static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DockMine/schedule.md")
    }
    struct Item { let title: String; let start: Date; let end: Date }

    /// 링크 공유가 켜진 문서면 받아서 사본을 갱신한다(비공개면 조용히 건너뜀).
    static func refreshFromWeb() {
        guard let docID, let url = URL(string: "https://docs.google.com/document/d/\(docID)/export?format=txt") else { return }
        var req = URLRequest(url: url); req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let d = data,
                  let t = String(data: d, encoding: .utf8), t.contains("날짜별 일정") else { return }
            try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: cacheURL)
        }.resume()
    }

    static func items(now: Date = Date()) -> [Item] {
        guard let text = try? String(contentsOf: cacheURL, encoding: .utf8) else { return [] }
        let cal = Calendar.current
        let dateRe = try! NSRegularExpression(pattern: #"^([0-9]{1,2})월\s*([0-9]{1,2})일"#)
        let timeRe = try! NSRegularExpression(pattern: #"^([0-9]{1,2}):([0-9]{2})\s+(.+)$"#)
        let allDayRe = try! NSRegularExpression(pattern: #"^종일\s+(.+)$"#)
        var out: [Item] = []
        var section = ""            // "daily" 또는 "dates"
        var day: Date? = nil
        func makeDay(_ m: Int, _ d: Int) -> Date? {
            for y in [cal.component(.year, from: now), cal.component(.year, from: now) + 1] {
                if let dt = cal.date(from: DateComponents(year: y, month: m, day: d)), dt > now.addingTimeInterval(-86400 * 30) { return dt }
            }
            return nil
        }
        for raw in text.components(separatedBy: .newlines) {
            // 마크다운 기호(#, -, *, 공백)를 걷어낸다
            var l = raw.trimmingCharacters(in: .whitespaces)
            while let f = l.first, "#-*• ".contains(f) { l.removeFirst() }
            l = l.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "\\[", with: "[").replacingOccurrences(of: "\\]", with: "]")
                .trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix("(비어") { continue }
            if l.hasPrefix("매일") { section = "daily"; continue }
            if l.hasPrefix("날짜별 일정") { section = "dates"; continue }
            let ns = l as NSString, full = NSRange(location: 0, length: ns.length)
            if let m = dateRe.firstMatch(in: l, range: full) {
                section = "dates"
                day = makeDay(Int(ns.substring(with: m.range(at: 1)))!, Int(ns.substring(with: m.range(at: 2)))!)
                continue
            }
            if l.hasPrefix("✅") || l.hasPrefix("❌") { continue }
            if let m = timeRe.firstMatch(in: l, range: full) {
                let h = Int(ns.substring(with: m.range(at: 1)))!, mi = Int(ns.substring(with: m.range(at: 2)))!
                let title = ns.substring(with: m.range(at: 3))
                if section == "daily" { continue }
                else if section == "dates", let d = day, let st = cal.date(bySettingHour: h, minute: mi, second: 0, of: d) {
                    out.append(Item(title: title, start: st, end: st.addingTimeInterval(30 * 60)))
                }
            } else if section == "dates", let d = day, let m = allDayRe.firstMatch(in: l, range: full),
                      let st = cal.date(bySettingHour: 9, minute: 0, second: 0, of: d), let en = cal.date(bySettingHour: 23, minute: 59, second: 0, of: d) {
                out.append(Item(title: ns.substring(with: m.range(at: 1)), start: st, end: en))
            }
        }
        return out
    }
}

final class NextEventModel: ObservableObject {
    static let shared = NextEventModel()
    struct Ev: Equatable { let title: String; let start: Date }
    enum State: Equatable { case off, denied, none, upcoming([Ev]) }
    @Published private(set) var state: State = .off
    private let store = EKEventStore()
    private var timer: Timer?
    private var started = false
    private var calendarOK = false
    private var tickCount = 0
    private var storeObserver: NSObjectProtocol?

    func sync() {
        if DockSettings.shared.isOn(.calendar) { start() } else { timer?.invalidate(); timer = nil; started = false; state = .off }
    }
    private func start() {
        guard !started else { return }
        started = true
        // 문서 일정은 캘린더 허용과 상관없이 항상 읽는다
        ScheduleDoc.refreshFromWeb()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tickCount += 1
            if self.tickCount % 20 == 0 { ScheduleDoc.refreshFromWeb() }   // 약 10분마다
            self.reload()
        }
        store.requestFullAccessToEvents { [weak self] ok, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if ok && self.storeObserver == nil {
                    self.storeObserver = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: self.store, queue: .main) { _ in
                        if self.started { self.reload() }
                    }
                }
                self.reload()
            }
        }
        reload()
    }
    func reload() {
        let now = Date()
        // 실행 중에 허용·해제가 바뀔 수 있다. 허용 전에 만든 저장소는 reset해야 일정이 보인다
        let granted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        if granted && !calendarOK { store.reset() }
        calendarOK = granted
        var cands: [(String, Date, Date)] = ScheduleDoc.items(now: now).filter { $0.end > now }.map { ($0.title, $0.start, $0.end) }
        if calendarOK {
            let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: now.addingTimeInterval(7 * 86400), calendars: nil)
            cands += store.events(matching: pred).filter { !$0.isAllDay && $0.endDate > now }.map { ($0.title ?? "(제목 없음)", $0.startDate, $0.endDate) }
        }
        let sorted = cands.sorted { $0.1 < $1.1 }
        // 앞으로 이틀(오늘·내일) 안의 일정을 모두 담되, 3개가 안 되면 가까운 3개
        let cal = Calendar.current
        let limit = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))!
        var pick = sorted.filter { $0.1 < limit }
        if pick.count < 3 { pick = Array(sorted.prefix(3)) }   // 이틀치가 3개 미만이면 가까운 3개로 채운다
        if !pick.isEmpty { state = .upcoming(pick.map { Ev(title: $0.0, start: $0.1) }) }
        else { state = calendarOK || !ScheduleDoc.items(now: now).isEmpty ? .none : .denied }
    }
    func open() {
        guard let id = ScheduleDoc.docID, let url = URL(string: "https://docs.google.com/document/d/\(id)/edit") else { return }
        NSWorkspace.shared.open(url)
    }
}

// MARK: 개발 서버 (localhost 포트)
struct DevServer: Identifiable, Equatable {
    var id: Int { port }
    let port: Int
    let command: String
}

final class DevServersModel: ObservableObject {
    static let shared = DevServersModel()
    @Published private(set) var servers: [DevServer] = []
    private var timer: Timer?
    private let q = DispatchQueue(label: "dockmine.devservers")
    private static let hints = ["node", "bun", "deno", "python", "ruby", "php", "uvicorn", "gunicorn", "vite", "next", "webpack",
                                "esbuild", "go", "air", "java", "cargo", "rails", "hugo", "jekyll", "serve", "http-server", "npm", "pnpm", "yarn", "tsx", "ts-node", "flask", "caddy", "swift"]

    func sync() {
        if DockSettings.shared.isOn(.dev) {
            guard timer == nil else { return }
            scan()
            timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { [weak self] _ in
                // lsof는 비싸서 Dock이 보일 때만 돌린다. 숨어 있던 동안의 변화는 보일 때 다시 읽는다
                if (NSApp.delegate as? AppDelegate)?.controllers.contains(where: { $0.shown }) == true { self?.scan() }
            }
            timer?.tolerance = 1
        } else { timer?.invalidate(); timer = nil; servers = [] }
    }
    func scanIfEnabled() { if timer != nil { scan() } }
    func scan() {
        q.async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            p.arguments = ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fcn"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            var found: [Int: String] = [:]
            var cmd = ""
            for l in (String(data: data, encoding: .utf8) ?? "").split(separator: "\n") {
                if l.hasPrefix("c") { cmd = String(l.dropFirst()) }
                else if l.hasPrefix("n") {
                    let addr = String(l.dropFirst())
                    guard addr.hasPrefix("127.0.0.1:") || addr.hasPrefix("*:") || addr.hasPrefix("[::1]:") || addr.hasPrefix("localhost:"),
                          let port = Int(addr.split(separator: ":").last ?? ""), port >= 1024 else { continue }
                    let lc = cmd.lowercased()
                    if Self.hints.contains(where: { lc.hasPrefix($0) }) { found[port] = cmd }
                }
            }
            let list = found.map { DevServer(port: $0.key, command: $0.value) }.sorted { $0.port < $1.port }
            DispatchQueue.main.async { if list != self?.servers { self?.servers = list } }
        }
    }
}

// MARK: 위젯 칩 모양
struct WidgetChip: View {
    let symbol: String?
    let image: NSImage?
    let line1: String
    let line2: String?
    var tint: Color = .secondary
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared

    var body: some View {
        let s = model.iconSize
        let v = st.position.vertical
        DockTile {
            HStack(spacing: 6) {
                ZStack {
                    if let image { Image(nsImage: image).resizable().scaledToFill() }
                    else {
                        RoundedRectangle(cornerRadius: s * 0.22, style: .continuous).fill(.primary.opacity(0.1))
                        if let symbol { Image(systemName: symbol).font(.system(size: s * 0.42)).foregroundStyle(tint) }
                    }
                }
                .frame(width: s, height: s)
                .clipShape(RoundedRectangle(cornerRadius: s * 0.22, style: .continuous))
                if !v {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(line1).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        if let line2 { Text(line2).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .frame(width: 84, alignment: .leading)
                }
            }
        }
    }
}

struct NowPlayingCard: View {
    @ObservedObject var np = NowPlayingMonitor.shared
    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let a = np.info?.artwork { Image(nsImage: a).resizable().scaledToFill() }
                else { ZStack { Color.gray.opacity(0.2); Image(systemName: "music.note").font(.system(size: 36)).foregroundStyle(.secondary) } }
            }
            .frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 6) {
                Text(np.info?.title ?? "재생 없음").font(.system(size: 15, weight: .semibold)).lineLimit(2)
                if let a = np.info?.artist { Text(a).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                Spacer(minLength: 4)
                HStack(spacing: 22) {
                    Button { np.prev() } label: { Image(systemName: "backward.fill").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .accessibilityLabel("이전 곡")
                    Button { np.toggle() } label: { Image(systemName: np.info?.playing == true ? "pause.fill" : "play.fill").font(.system(size: 22)).frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .accessibilityLabel(np.info?.playing == true ? "일시정지" : "재생")
                    Button { np.next() } label: { Image(systemName: "forward.fill").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .accessibilityLabel("다음 곡")
                }
                .buttonStyle(.plain).font(.system(size: 17))
            }
            .frame(width: 190, height: 120, alignment: .leading)
        }
        .padding(16)
    }
}

struct NowPlayingWidget: View {
    @ObservedObject var np = NowPlayingMonitor.shared
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var card = false
    var body: some View {
        let i = np.info
        WidgetChip(symbol: "music.note", image: i?.artwork, line1: i?.title ?? "재생 없음", line2: i.map { $0.artist ?? ($0.playing ? "재생 중" : "일시정지") })
            .opacity(i?.playing == false ? 0.6 : 1)
            .contentShape(Rectangle())
            .help(i.map { "\($0.title)\($0.artist.map { " — " + $0 } ?? "")  (클릭: 재생/일시정지, 쓸기: 이전/다음)" } ?? "재생 중인 곡 없음")
            .onTapGesture { np.toggle() }
            .onLongPressGesture(minimumDuration: 0.5) { card = true }          // 길게 누르면 카드로 확장(F5.4)
            .modifier(DockLock(active: card))
            .popover(isPresented: $card, arrowEdge: st.position.popoverEdge) { NowPlayingCard().modifier(HideFromSharing()) }
            .gesture(DragGesture(minimumDistance: 20).onEnded { g in
                let d = abs(g.translation.width) >= abs(g.translation.height) ? g.translation.width : g.translation.height
                if d < 0 { np.next() } else { np.prev() }
            })
    }
}

struct CalendarWidget: View {
    @ObservedObject var m = NextEventModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var tick = Date()

    static func when(_ d: Date, now: Date) -> String {
        let cal = Calendar.current
        let t = d.formatted(.dateTime.hour().minute())
        if cal.isDate(d, inSameDayAs: now) { return "오늘 " + t }
        if let tm = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(d, inSameDayAs: tm) { return "내일 " + t }
        return "\(cal.component(.month, from: d))/\(cal.component(.day, from: d)) " + t
    }
    var body: some View {
        let events: [NextEventModel.Ev] = { if case .upcoming(let e) = m.state { return e } else { return [] } }()
        let note: String? = { switch m.state { case .denied: return "캘린더 허용 필요"; case .none: return "일정 없음"; default: return nil } }()
        let all = events.map { "\(Self.when($0.start, now: tick))  \($0.title)" }.joined(separator: "\n")
        Group {
            if m.state == .off { EmptyView() }
            else if st.position.vertical {
                WidgetChip(symbol: "calendar", image: nil, line1: "", line2: nil, tint: .red)
            } else {
                // 가로 Dock: 아이콘 없이 앞으로 이틀 안의 일정 중 앞의 2개를 두 줄로 보여 준다
                DockTile {
                    VStack(alignment: .leading, spacing: 1) {
                        if let note { Text(note).font(.system(size: 11, weight: .semibold)).lineLimit(1) }
                        ForEach(Array(events.prefix(3).enumerated()), id: \.offset) { _, e in
                            HStack(spacing: 4) {
                                Text(Self.when(e.start, now: tick)).font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit()
                                Text(e.title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                            }
                        }
                    }
                    .frame(width: CalendarWidget.textWidth, alignment: .leading)
                    .frame(height: DockModel.shared.iconSize)
                }
            }
        }
        .contentShape(Rectangle())
        .help(all.isEmpty ? (note ?? "") : all)
        .onTapGesture {
            if m.state == .denied { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
            else { m.open() }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { tick = $0 }
    }
    static let textWidth: CGFloat = 170
}

struct DevServersWidget: View {
    @ObservedObject var m = DevServersModel.shared
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var open = false
    var body: some View {
        WidgetChip(symbol: "server.rack", image: nil, line1: "\(m.servers.count) running", line2: m.servers.first.map { ":\($0.port)" }, tint: .green)
            .contentShape(Rectangle())
            .onTapGesture { m.scan(); open.toggle() }
            .modifier(DockLock(active: open))
            .popover(isPresented: $open, arrowEdge: st.position.popoverEdge) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(m.servers) { s in
                        Button { NSWorkspace.shared.open(URL(string: "http://localhost:\(s.port)")!); open = false } label: {
                            HStack { Text(verbatim: ":\(s.port)").monospacedDigit().bold(); Text(s.command).foregroundStyle(.secondary); Spacer() }
                                .padding(.horizontal, 8).padding(.vertical, 4).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if m.servers.isEmpty { Text("열린 서버 없음").foregroundStyle(.secondary).padding(8) }
                }
                .frame(width: 220).padding(6)
                .modifier(HideFromSharing())
            }
    }
}

/// 위젯 구역: 켜진 위젯만, 개발 서버는 서버가 있을 때만
struct WidgetsRow: View {
    @ObservedObject var st = DockSettings.shared
    @ObservedObject var dev = DevServersModel.shared
    static func any(_ st: DockSettings, _ dev: DevServersModel) -> Bool {
        st.isOn(.nowPlaying) || st.isOn(.calendar) || (st.isOn(.dev) && !dev.servers.isEmpty)
    }
    var body: some View {
        if st.isOn(.nowPlaying) { NowPlayingWidget() }
        if st.isOn(.calendar) { CalendarWidget() }
        if st.isOn(.dev) && !dev.servers.isEmpty { DevServersWidget() }
    }
}
