// 데이터 모델: 고정 앱·앱 그룹·프로필, 실행 중 앱, 배지, 다운로드 폴더, 휴지통 (F1.3~F1.7, F3.1, F3.3)
import AppKit
import Combine

func normPath(_ url: URL) -> String { url.resolvingSymlinksInPath().path }

struct DockItem: Identifiable {
    let id: String          // 정규화한 앱 경로
    let url: URL
    let name: String
    let pinned: Bool
    let app: NSRunningApplication?
}

final class IconCache {
    /// 다운로드 파일마다 하나씩 늘어나므로 개수를 묶는다
    private static let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 300; return c }()
    static func icon(_ path: String) -> NSImage {
        if let i = cache.object(forKey: path as NSString) { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(i, forKey: path as NSString)
        return i
    }
    static func forget(_ path: String) { cache.removeObject(forKey: path as NSString) }
}

// MARK: 앱 줄의 칸 / 앱 그룹 / 프로필

struct AppGroup: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var color: String
    var apps: [String]
}

/// 앱 줄의 한 칸: 앱 하나 또는 앱 그룹
struct Entry: Codable, Identifiable, Hashable {
    var app: String?
    var group: AppGroup?
    var id: String { app ?? group?.id ?? "?" }
    static func app(_ p: String) -> Entry { Entry(app: p, group: nil) }
    static func grp(_ g: AppGroup) -> Entry { Entry(app: nil, group: g) }
}

struct Profile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var entries: [Entry]
    var position: String
    var iconSize: Double
    var magnification: Bool
    var magSize: Double
    var widgets: [String]?
}

enum Slot: Identifiable {
    case app(DockItem)
    case group(AppGroup, [DockItem])
    var id: String {
        switch self { case .app(let i): return i.id; case .group(let g, _): return g.id }
    }
}

final class DockModel: ObservableObject {
    static let shared = DockModel()

    private struct Config: Codable {
        var profiles: [Profile]?
        var activeID: String?
        var pinned: [String]?       // 2단계 이전 형식(이전 버전 호환)
        var imported: Bool
    }
    private let configURL = DockState.dir.appendingPathComponent("config.json")

    @Published var entries: [Entry] = [] { didSet { syncEntries() } }
    @Published var profiles: [Profile] = []
    @Published var activeID: String = ""
    @Published var running: [NSRunningApplication] = []
    @Published var badges: [String: String] = [:]
    @Published var bounce: [String: Int] = [:]
    @Published var iconSize: CGFloat = 48
    @Published var accessibilityOK = AXIsProcessTrusted()
    @Published var groupHint: String?                 // 그룹 만들기 후보(길게 머문 대상)
    var draggingID: String?
    var dropEnter: (target: String, at: Date)?
    var uiLocks = 0                                   // 팝업이 열려 있는 동안 Dock이 숨지 않게 한다

    private var imported = false
    private var bag = Set<AnyCancellable>()

    init() {
        load()
        if profiles.isEmpty {
            if !imported { importFromNativeDock() }
            else { makeDefaultProfile(entries: entries) }
        }
        ensureFinderFirst()
        if let p = profiles.first(where: { $0.id == activeID }) ?? profiles.first { activeID = p.id; entries = p.entries; applySettings(of: p) }
        reloadRunning()
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                  NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                  NSWorkspace.didUnhideApplicationNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.reloadRunning() }
        }
        // 위치·크기 같은 설정을 바꾸면 현재 프로필에 저장한다
        DockSettings.shared.objectWillChange.debounce(for: .milliseconds(600), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.snapshotActive(); self?.save() }.store(in: &bag)
    }

    // MARK: 저장·불러오기
    private func load() {
        guard FileManager.default.fileExists(atPath: configURL.path) else { return }
        guard let data = try? Data(contentsOf: configURL), let c = try? JSONDecoder().decode(Config.self, from: data) else {
            // 아래 흐름이 config.json을 새로 쓰므로, 읽지 못한 파일은 옮겨 둔다
            let backup = DockState.dir.appendingPathComponent("config.broken-\(Int(Date().timeIntervalSince1970)).json")
            do { try FileManager.default.moveItem(at: configURL, to: backup) }
            catch { NSLog("DockMine: 읽지 못한 설정 파일을 백업하지 못했습니다: \(error)") }
            return
        }
        imported = c.imported
        if let ps = c.profiles, !ps.isEmpty {
            profiles = ps
            activeID = c.activeID ?? ps[0].id
        } else if let old = c.pinned {
            entries = old.map { .app($0) }
            makeDefaultProfile(entries: entries)
        }
    }

    /// Finder는 독에 두지 않는다(의도된 동작). 예전에 고정해 둔 것도 모든 프로필에서 뺀다.
    static let finderPath = normPath(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
    private func ensureFinderFirst() {
        let f = Self.finderPath
        for i in profiles.indices {
            profiles[i].entries.removeAll { $0.app == f }
            for j in profiles[i].entries.indices where profiles[i].entries[j].group != nil {
                profiles[i].entries[j].group!.apps.removeAll { $0 == f }
            }
        }
        save()
    }

    func save() {
        try? FileManager.default.createDirectory(at: DockState.dir, withIntermediateDirectories: true)
        let c = Config(profiles: profiles, activeID: activeID, pinned: nil, imported: true)
        if let data = try? JSONEncoder().encode(c) { try? data.write(to: configURL, options: .atomic) }
    }

    private func makeDefaultProfile(entries: [Entry]) {
        let st = DockSettings.shared
        let p = Profile(id: UUID().uuidString, name: "기본", entries: entries, position: st.position.rawValue,
                        iconSize: st.iconSize, magnification: st.magnification, magSize: st.magSize)
        profiles = [p]; activeID = p.id
    }

    /// 처음 한 번, 순정 Dock의 고정 앱을 읽어 온다(읽기 전용).
    private func importFromNativeDock() {
        var paths: [String] = []
        if let arr = CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [[String: Any]] {
            for tile in arr {
                guard let td = tile["tile-data"] as? [String: Any], let fd = td["file-data"] as? [String: Any],
                      let s = fd["_CFURLString"] as? String, let url = URL(string: s) else { continue }
                paths.append(normPath(url))
            }
        }
        imported = true
        entries = paths.map { .app($0) }
        makeDefaultProfile(entries: entries)
        save()
    }

    private func syncEntries() {
        if let i = profiles.firstIndex(where: { $0.id == activeID }) { profiles[i].entries = entries }
        save()
    }

    // MARK: 프로필 (F3.3)
    func snapshotActive() {
        guard let i = profiles.firstIndex(where: { $0.id == activeID }) else { return }
        let st = DockSettings.shared
        profiles[i].entries = entries
        profiles[i].position = st.position.rawValue
        profiles[i].iconSize = st.iconSize
        profiles[i].magnification = st.magnification
        profiles[i].magSize = st.magSize
        profiles[i].widgets = Array(st.widgets).sorted()
    }

    private func applySettings(of p: Profile) {
        let st = DockSettings.shared
        st.position = DockPosition(rawValue: p.position) ?? .bottom
        st.iconSize = p.iconSize
        st.magnification = p.magnification
        st.magSize = p.magSize
        if let w = p.widgets { st.widgets = Set(w) }
    }

    func switchProfile(_ id: String) {
        guard id != activeID, let p = profiles.first(where: { $0.id == id }) else { return }
        snapshotActive()
        activeID = id
        entries = p.entries
        applySettings(of: p)
        save()
    }

    /// 현재 상태를 복사해 새 프로필을 만들고 바로 전환한다
    func newProfile(name: String) {
        snapshotActive()
        guard var p = profiles.first(where: { $0.id == activeID }) else { return }
        p.id = UUID().uuidString
        p.name = name
        profiles.append(p)
        activeID = p.id
        save()
    }

    func renameProfile(_ id: String, to name: String) {
        guard let i = profiles.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        profiles[i].name = name
        save()
    }

    /// 마지막 하나는 지울 수 없다
    func deleteProfile(_ id: String) {
        guard profiles.count > 1, let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        let wasActive = id == activeID
        profiles.remove(at: i)
        if wasActive, let first = profiles.first { activeID = first.id; entries = first.entries; applySettings(of: first) }
        save()
    }

    var activeProfileName: String { profiles.first { $0.id == activeID }?.name ?? "" }

    // MARK: 실행 중 앱
    func reloadRunning() {
        running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.bundleURL != nil && $0.processIdentifier != getpid()
        }
    }

    /// 고정된 모든 앱 경로(그룹 안 포함)
    var allPinned: Set<String> {
        var s = Set<String>()
        for e in entries { if let a = e.app { s.insert(a) }; if let g = e.group { g.apps.forEach { s.insert($0) } } }
        return s
    }

    var allPinnedList: [String] {
        entries.flatMap { e -> [String] in e.app.map { [$0] } ?? e.group?.apps ?? [] }
    }

    func item(_ path: String) -> DockItem {
        let url = URL(fileURLWithPath: path)
        let app = running.first { normPath($0.bundleURL!) == path }
        return DockItem(id: path, url: url, name: displayName(url), pinned: true, app: app)
    }

    var slots: [Slot] {
        entries.map { e in
            if let a = e.app { return .app(item(a)) }
            let g = e.group!
            return .group(g, g.apps.map { item($0) })
        }
    }

    /// 고정되지 않은 실행 중 앱
    var others: [DockItem] {
        let used = allPinned
        return running.sorted { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) }
            .filter { !used.contains(normPath($0.bundleURL!)) && normPath($0.bundleURL!) != Self.finderPath }
            .map { DockItem(id: normPath($0.bundleURL!), url: $0.bundleURL!, name: $0.localizedName ?? displayName($0.bundleURL!), pinned: false, app: $0) }
    }

    func displayName(_ url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    // MARK: 고정 편집
    func togglePin(_ item: DockItem) {
        if item.pinned { removeApp(item.id) } else { entries.append(.app(item.id)) }
    }

    /// 앱을 줄(또는 그룹)에서 뺀다. 그룹에 앱이 하나만 남으면 그룹을 풀고, 비면 지운다.
    @discardableResult
    func removeApp(_ path: String) -> Int? {
        var at: Int?
        var out: [Entry] = []
        for e in entries {
            if e.app == path { at = out.count; continue }
            if var g = e.group, g.apps.contains(path) {
                g.apps.removeAll { $0 == path }
                at = out.count
                if g.apps.count >= 2 { out.append(.grp(g)) }
                else if g.apps.count == 1 { out.append(.app(g.apps[0])) }
                continue
            }
            out.append(e)
        }
        entries = out
        return at
    }

    func entryIndex(_ id: String) -> Int? { entries.firstIndex { $0.id == id } }

    /// 앱 또는 그룹을 target 자리로 옮긴다: 뒤로 끌면 target 뒤, 그 밖에는 앞. 줄에 없던 앱이면 새로 고정한다.
    func move(_ id: String, before target: String) {
        guard id != target else { return }
        var after = 0
        if let from = entryIndex(id), let to = entryIndex(target), from < to { after = 1 }
        if let g = entries.first(where: { $0.id == id })?.group {
            var out = entries.filter { $0.id != id }
            let t = out.firstIndex { $0.id == target }.map { $0 + after } ?? out.count
            out.insert(.grp(g), at: t)
            entries = out
        } else {
            removeApp(id)
            let t = entryIndex(target).map { $0 + after } ?? entries.count
            entries.insert(.app(id), at: t)
        }
    }

    func addPinned(_ url: URL, before target: String?) {
        guard url.pathExtension == "app" else { return }
        let p = normPath(url)
        guard !allPinned.contains(p) else { return }
        if let t = target, let i = entryIndex(t) { entries.insert(.app(p), at: i) } else { entries.append(.app(p)) }
    }

    // MARK: 앱 그룹 (F3.1)
    private func mutateGroup(_ id: String, _ f: (inout AppGroup) -> Void) {
        guard let i = entryIndex(id), var g = entries[i].group else { return }
        f(&g); entries[i] = .grp(g)
    }

    /// 다른 앱 위에 앱을 떨어뜨려 그룹을 만든다
    func createGroup(dragged: String, onto target: String) {
        guard dragged != target, entryIndex(target) != nil || allPinned.contains(target) else { return }
        removeApp(dragged)
        guard let i = entryIndex(target) else { return }
        let g = AppGroup(id: UUID().uuidString, name: "그룹", color: "gray", apps: [target, dragged])
        entries[i] = .grp(g)
    }

    /// 우클릭 → 그룹 만들기: 이 앱 하나로 새 그룹을 만든다(이후 앱을 끌어 넣는다)
    func newGroup(from path: String) {
        guard let i = entryIndex(path) else { return }
        entries[i] = .grp(AppGroup(id: UUID().uuidString, name: "그룹", color: "gray", apps: [path]))
    }

    func addToGroup(_ path: String, group id: String, before: String? = nil) {
        // 이미 그 그룹에 있으면 순서만 바꾼다(removeApp을 거치면 2개짜리 그룹이 풀려 앱이 사라진다)
        if entries.first(where: { $0.id == id })?.group?.apps.contains(path) == true {
            guard path != before else { return }
            mutateGroup(id) { $0.apps.removeAll { $0 == path } }
        } else {
            removeApp(path)
        }
        mutateGroup(id) { g in
            if let b = before, let i = g.apps.firstIndex(of: b) { g.apps.insert(path, at: i) } else { g.apps.append(path) }
        }
    }

    func removeFromGroup(_ path: String, group id: String) {
        guard let gi = entryIndex(id) else { return }
        removeApp(path)
        let at = min(gi + (entryIndex(id) != nil ? 1 : 0), entries.count)
        entries.insert(.app(path), at: at)
    }

    func dissolve(_ id: String) {
        guard let i = entryIndex(id), let g = entries[i].group else { return }
        entries.replaceSubrange(i...i, with: g.apps.map { .app($0) })
    }

    func rename(group id: String, to name: String) { if !name.isEmpty { mutateGroup(id) { $0.name = name } } }
    func recolor(group id: String, to color: String) { mutateGroup(id) { $0.color = color } }

    // MARK: 크기 (화면 폭에 맞춰 줄인다)
    func updateIconSize(screenLength: CGFloat) {
        // 위젯 칩은 아이콘 한 칸 + (가로일 때) 글자 영역 90pt를 차지한다
        let st = DockSettings.shared, dev = DevServersModel.shared
        // 일정 칸은 가로 Dock에서 아이콘 없이 글자 영역(170pt)만 차지한다
        let vertical = st.position.vertical
        let calOn = st.isOn(.calendar)
        let w = (st.isOn(.nowPlaying) ? 1 : 0) + (calOn && vertical ? 1 : 0) + (st.isOn(.dev) && !dev.servers.isEmpty ? 1 : 0)
        let anyWidget = w > 0 || calOn
        let others90 = CGFloat((st.isOn(.nowPlaying) ? 1 : 0) + (st.isOn(.dev) && !dev.servers.isEmpty ? 1 : 0)) * 90
        let text: CGFloat = vertical ? 0 : others90 + (calOn ? CalendarWidget.textWidth + 12 : 0)
        let count = CGFloat(entries.count + others.count + 3 + w + (anyWidget ? 1 : 0))
        let usable = screenLength - 80 - 40 - text
        let s = floor(usable / count) - 6
        let size = min(CGFloat(DockSettings.shared.iconSize), max(28, s))
        if size != iconSize { iconSize = size }
    }

    // MARK: 배지 (순정 Dock의 접근성 정보에서 읽는다, 손쉬운 사용 필요)
    func refreshBadges() {
        let trusted = AXIsProcessTrusted()
        // @Published는 같은 값을 넣어도 Dock 전체를 다시 그리게 한다
        if accessibilityOK != trusted { accessibilityOK = trusted }
        guard trusted else { if !badges.isEmpty { badges = [:] }; return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Self.readBadges()
            DispatchQueue.main.async {
                guard let self else { return }
                for (k, v) in result where self.badges[k] != v && !v.isEmpty {
                    if let app = self.running.first(where: { normPath($0.bundleURL!) == k }), !app.isActive {
                        self.bounce[k, default: 0] += 1
                    }
                }
                if self.badges != result { self.badges = result }
            }
        }
    }

    private static func attr(_ e: AXUIElement, _ n: String) -> AnyObject? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
    }
    private static func readBadges() -> [String: String] {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [:] }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        var out: [String: String] = [:]
        for list in (attr(app, "AXChildren") as? [AXUIElement]) ?? [] {
            for item in (attr(list, "AXChildren") as? [AXUIElement]) ?? [] {
                guard let label = attr(item, "AXStatusLabel") as? String, !label.isEmpty,
                      let url = attr(item, "AXURL") as? NSURL, let u = url as URL? else { continue }
                out[normPath(u)] = label.count > 3 && Int(label) != nil ? "99+" : label
            }
        }
        return out
    }
}

// MARK: - Shelf (F3.2): 파일을 복사하지 않고 원본 위치만 기억한다

final class ShelfModel: ObservableObject {
    static let shared = ShelfModel()
    private let url = DockState.dir.appendingPathComponent("shelf.json")
    @Published var paths: [String] = [] { didSet { save() } }

    init() {
        if let d = try? Data(contentsOf: url), let a = try? JSONDecoder().decode([String].self, from: d) { paths = a }
    }
    private func save() {
        try? FileManager.default.createDirectory(at: DockState.dir, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(paths) { try? d.write(to: url, options: .atomic) }
    }
    func add(_ u: URL) {
        let p = u.standardizedFileURL.path
        if !paths.contains(p) { paths.append(p) }
    }
    func remove(_ p: String) { paths.removeAll { $0 == p } }
    func clear() { paths = [] }
}

// MARK: - 다운로드 폴더 스택 (F1.6)

struct DLFile: Identifiable, Equatable {
    let id: URL
    let url: URL
    let name: String
    let date: Date
    let size: Int
    let temp: Bool
}

final class DownloadsModel: ObservableObject {
    static let shared = DownloadsModel()
    static let tempExt: Set<String> = ["crdownload", "download", "part", "partial", "opdownload"]
    let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

    @Published var files: [DLFile] = []
    @Published var inProgress = false
    @Published var finishedTick = 0
    @Published var accessible = true
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var scanning = false
    private var rescan = false
    private var dates: [String: Date] = [:]

    init() {
        refresh()
        watch()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 0.5
    }

    private func watch() {
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        s.setEventHandler { [weak self] in self?.refresh() }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
    }

    /// 메인에서만 부른다. 훑는 중에 또 불리면 끝난 뒤 한 번만 다시 훑는다.
    func refresh() {
        if scanning { rescan = true; return }
        scanning = true
        let folder = folder
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let list = Self.scan(folder)
            DispatchQueue.main.async {
                guard let self else { return }
                self.scanning = false
                self.apply(list)
                if self.rescan { self.rescan = false; self.refresh() }
            }
        }
    }

    private static func scan(_ folder: URL) -> [DLFile]? {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isHiddenKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                      options: [.skipsHiddenFiles]) else { return nil }
        return urls.compactMap { u -> DLFile? in
            let v = try? u.resourceValues(forKeys: Set(keys))
            return DLFile(id: u, url: u, name: u.lastPathComponent, date: v?.contentModificationDate ?? .distantPast,
                          size: v?.fileSize ?? 0, temp: Self.tempExt.contains(u.pathExtension.lowercased()))
        }.sorted { $0.date > $1.date }
    }

    private func apply(_ result: [DLFile]?) {
        guard let list = result else {
            if accessible { accessible = false }
            return
        }
        if !accessible { accessible = true }
        for f in list where dates[f.url.path] != f.date { IconCache.forget(f.url.path) }
        dates = Dictionary(list.map { ($0.url.path, $0.date) }, uniquingKeysWith: { a, _ in a })
        let now = list.contains { $0.temp }
        if inProgress && !now { finishedTick += 1 }
        if inProgress != now { inProgress = now }
        let top = Array(list.prefix(300))
        if files != top { files = top }
    }
}

// MARK: - 휴지통 (F1.7)

final class TrashModel: ObservableObject {
    static let shared = TrashModel()
    @Published var state: Bool? = false   // true=찼음, false=비었음, nil=알 수 없음
    private var timer: Timer?
    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 1
    }
    func refresh() {
        let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
        if let list = try? FileManager.default.contentsOfDirectory(atPath: path) {
            let full = list.contains { $0 != ".DS_Store" }
            if state != full { state = full }
        } else if state != nil { state = nil }
    }
}
