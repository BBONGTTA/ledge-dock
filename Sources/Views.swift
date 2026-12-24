// Dock 화면 (S1~S3)
import SwiftUI
import UniformTypeIdentifiers

struct GlassBackground: ViewModifier {
    @ObservedObject var st = DockSettings.shared
    /// 배경 유리만 투명하게 한다(아이콘은 그대로). 1이면 기본 유리.
    var opacity: Double = 1
    func body(content: Content) -> some View {
        let r: CGFloat = 22
        let shape: UnevenRoundedRectangleShape = {
            if st.layout == .floating { return UnevenRoundedRectangleShape(r, r, r, r) }
            // 고정: 화면 가장자리에 붙는 쪽은 모서리를 각지게
            switch st.position {
            case .bottom: return UnevenRoundedRectangleShape(r, r, 0, 0)
            case .top: return UnevenRoundedRectangleShape(0, 0, r, r)
            case .left: return UnevenRoundedRectangleShape(0, r, 0, r)
            case .right: return UnevenRoundedRectangleShape(r, 0, r, 0)
            }
        }()
        if st.reduceTransparency {
            content.background(shape.fill(Color(nsColor: .windowBackgroundColor)).opacity(opacity))
                .overlay(shape.stroke(.gray.opacity(0.4 * opacity), lineWidth: 0.5))
        } else if opacity < 0.995 {
            content.background { Color.clear.glassEffect(.regular, in: shape).opacity(opacity) }
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

/// 위왼 / 위오 / 아래왼 / 아래오 순서로 반지름을 받는 모서리 모양
struct UnevenRoundedRectangleShape: Shape {
    let tl, tr, bl, br: CGFloat
    init(_ tl: CGFloat, _ tr: CGFloat, _ bl: CGFloat, _ br: CGFloat) { self.tl = tl; self.tr = tr; self.bl = bl; self.br = br }
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: tl, bottomLeadingRadius: bl, bottomTrailingRadius: br, topTrailingRadius: tr, style: .continuous)
            .path(in: rect)
    }
}

struct DockView: View {
    @ObservedObject var dev = DevServersModel.shared
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared

    var body: some View {
        let slots = model.slots
        let others = model.others
        let v = st.position.vertical
        let layout = v ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        let pill = layout {
            ForEach(slots) { slot in
                switch slot {
                case .app(let i): AppIconView(item: i)
                case .group(let g, let items): GroupTile(group: g, items: items)
                }
            }
            if !others.isEmpty {
                DockDivider()
                ForEach(others) { AppIconView(item: $0) }
            }
            if WidgetsRow.any(st, dev) {
                DockDivider()
                WidgetsRow()
            }
            DockDivider()
            DownloadsTile()
            ShelfTile()
            KeyboardLockTile()
            TrashTile()
        }
        .padding(.horizontal, v ? 8 : 12).padding(.vertical, v ? 12 : 8)
        .modifier(GlassBackground(opacity: st.dockOpacity))

        // 확대할 때 아이콘이 커지는 자리를 화면 안쪽에 비워 둔다(투명)
        let e = st.extra + 6
        let inset: EdgeInsets = {
            switch st.position {
            case .bottom: return EdgeInsets(top: e, leading: 24, bottom: 0, trailing: 24)
            case .top: return EdgeInsets(top: 0, leading: 24, bottom: e, trailing: 24)
            case .left: return EdgeInsets(top: 24, leading: 0, bottom: 24, trailing: e)
            case .right: return EdgeInsets(top: 24, leading: e, bottom: 24, trailing: 0)
            }
        }()
        pill
            .padding(inset)
            .fixedSize()
    }
}

/// 팝업이 열린 동안 Dock을 붙잡는다. 팝업이 열린 채 칸이 사라져도 잠금이 남지 않게 푼다.
struct DockLock: ViewModifier {
    let active: Bool
    @State private var held = false
    func body(content: Content) -> some View {
        content
            .onAppear { hold(active) }
            .onChange(of: active) { _, v in hold(v) }
            .onDisappear { hold(false) }
    }
    private func hold(_ v: Bool) {
        guard v != held else { return }
        held = v
        DockModel.shared.uiLocks += v ? 1 : -1
    }
}

/// 팝업은 별도 창이라 '화면 공유에서 숨김' 설정을 창마다 따로 걸어야 한다
struct HideFromSharing: ViewModifier {
    @ObservedObject var st = DockSettings.shared
    func body(content: Content) -> some View { content.background(SharingType(hidden: st.hideFromSharing)) }

    private struct SharingType: NSViewRepresentable {
        let hidden: Bool
        func makeNSView(context: Context) -> Probe { Probe() }
        func updateNSView(_ v: Probe, context: Context) { v.hidden_ = hidden; v.apply() }
        final class Probe: NSView {
            var hidden_ = false
            func apply() { window?.sharingType = hidden_ ? .none : .readOnly }
            override func viewDidMoveToWindow() { apply() }
        }
    }
}

struct DockDivider: View {
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    var body: some View {
        if st.position.vertical { Divider().frame(width: model.iconSize * 0.8) }
        else { Divider().frame(height: model.iconSize * 0.8) }
    }
}

/// 아이콘 + 실행 표시 점 (점은 화면 가장자리 쪽)
struct DockTile<Icon: View>: View {
    let dot: Bool
    let icon: Icon
    @ObservedObject var st = DockSettings.shared
    init(dot: Bool = false, @ViewBuilder icon: () -> Icon) { self.dot = dot; self.icon = icon() }

    var body: some View {
        let d = Circle().fill(.primary.opacity(0.8)).frame(width: 4, height: 4).opacity(dot ? 1 : 0)
        Group {
            switch st.position {
            case .bottom: VStack(spacing: 2) { icon; d }
            case .top: VStack(spacing: 2) { d; icon }
            case .left: HStack(spacing: 2) { d; icon }
            case .right: HStack(spacing: 2) { icon; d }
            }
        }
    }
}

struct AppIconView: View {
    let item: DockItem
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var offset: CGSize = .zero

    var body: some View {
        let exists = FileManager.default.fileExists(atPath: item.url.path)
        DockTile(dot: item.app != nil) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if exists { Image(nsImage: IconCache.icon(item.id)).resizable() }
                    else { Image(systemName: "questionmark.app.dashed").resizable().scaledToFit().foregroundStyle(.secondary) }
                }
                .frame(width: model.iconSize, height: model.iconSize)
                if let b = model.badges[item.id] {
                    Text(b).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(.red)).offset(x: 6, y: -4)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: 3)
            .opacity(model.groupHint == item.id ? 1 : 0).padding(-3))
        .offset(offset)
        .contentShape(Rectangle())
        .help(item.app == nil ? item.name : "")
        .accessibilityElement(children: .ignore).accessibilityLabel(item.name).accessibilityValue(model.badges[item.id].map { "알림 \($0)" } ?? "").accessibilityAddTraits(.isButton)
        .accessibilityAction { Actions.activate(item) }
        .modifier(WindowPreviewModifier(item: item))
        .onTapGesture { Actions.activate(item) }
        .onChange(of: model.bounce[item.id] ?? 0) { bounceNow() }
        .onDrag {
            model.draggingID = item.id
            return NSItemProvider(object: item.id as NSString)
        }
        .onDrop(of: [.fileURL, .text], delegate: ReorderDelegate(targetID: item.id, isGroup: false, isEntry: item.pinned, model: model))
        .contextMenu { menu }
    }

    @ViewBuilder var menu: some View {
        if let app = item.app {
            let wins = Actions.windows(of: app)
            if !wins.isEmpty {
                ForEach(wins.indices, id: \.self) { i in
                    Button(wins[i].0) { Actions.raise(wins[i].1, app: app) }
                }
                Divider()
            }
        }
        Button("새 창") { Actions.newWindow(item) }
        if item.pinned {
            Menu("그룹") {
                Button("새 그룹 만들기") { model.newGroup(from: item.id) }
                ForEach(model.entries.compactMap { $0.group }) { g in
                    Button("\(g.name)에 넣기") { model.addToGroup(item.id, group: g.id) }
                }
            }
        }
        Button(item.pinned ? "Dock에서 제거" : "Dock에 유지") { model.togglePin(item) }
        Button("Finder에서 보기") { Actions.reveal(item) }
        if let app = item.app { Button("종료") { app.terminate() } }
    }

    private func bounceNow() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.5) {
                if let a = item.app, a.isActive { return }
                withAnimation(.easeOut(duration: 0.22)) { offset = st.position.bounce }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                    withAnimation(.easeIn(duration: 0.22)) { offset = .zero }
                }
            }
        }
    }
}

/// 앱·그룹 칸에 떨어뜨리는 동작: 순서 바꾸기 / 길게 머문 뒤 떨어뜨리면 그룹 만들기 / 그룹 위면 그룹에 넣기 / Finder의 .app이면 고정
struct ReorderDelegate: DropDelegate {
    let targetID: String
    let isGroup: Bool
    let isEntry: Bool          // 앱 줄에 고정된 칸인가(실행 중 비고정 앱이면 false)
    let model: DockModel
    static let dwell: TimeInterval = 0.7

    func dropEntered(info: DropInfo) {
        model.dropEnter = (targetID, Date())
        guard !isGroup, isEntry, !info.hasItemsConforming(to: [.fileURL]), let d = model.draggingID, d != targetID, model.entries.first(where: { $0.id == d })?.group == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.dwell) {
            if model.dropEnter?.target == targetID { model.groupHint = targetID }
        }
    }
    func dropExited(info: DropInfo) {
        if model.dropEnter?.target == targetID { model.dropEnter = nil }
        if model.groupHint == targetID { model.groupHint = nil }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        let dwelled = model.dropEnter.map { $0.target == targetID && Date().timeIntervalSince($0.at) >= Self.dwell } ?? false
        model.dropEnter = nil
        model.groupHint = nil
        // 취소한 Dock 끌기의 ID가 남아 있어도 파일 끌어놓기는 파일로 처리한다
        if info.hasItemsConforming(to: [.fileURL]) { model.draggingID = nil }
        if let d = model.draggingID {
            model.draggingID = nil
            let draggedIsGroup = model.entries.first(where: { $0.id == d })?.group != nil
            if d == targetID { return true }
            withAnimation(.easeInOut(duration: 0.15)) {
                if draggedIsGroup {
                    if isEntry { model.move(d, before: targetID) }
                } else if isGroup {
                    model.addToGroup(d, group: targetID)
                } else if isEntry && dwelled {
                    model.createGroup(dragged: d, onto: targetID)
                } else if isEntry {
                    model.move(d, before: targetID)
                }
            }
            return true
        }
        let target = isEntry ? targetID : nil
        for p in info.itemProviders(for: [.fileURL]) {
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { model.addPinned(url, before: target) } }
            }
        }
        return true
    }
}

// MARK: - 앱 그룹 (F3.1)

extension String {
    var groupColor: Color {
        switch self {
        case "blue": return .blue
        case "green": return .green
        case "orange": return .orange
        case "red": return .red
        case "purple": return .purple
        default: return .gray
        }
    }
}

struct GroupTile: View {
    let group: AppGroup
    let items: [DockItem]
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var open = false

    var body: some View {
        let size = model.iconSize
        let nums = items.compactMap { model.badges[$0.id] }.compactMap { Int($0.replacingOccurrences(of: "+", with: "")) }
        DockTile(dot: items.contains { $0.app != nil }) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(group.color.groupColor.opacity(0.4))
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).stroke(.white.opacity(0.35), lineWidth: 1)
                    let cell = size * 0.36
                    VStack(spacing: size * 0.06) {
                        ForEach(0..<2, id: \.self) { r in
                            HStack(spacing: size * 0.06) {
                                ForEach(0..<2, id: \.self) { c in
                                    let idx = r * 2 + c
                                    if idx < items.count { Image(nsImage: IconCache.icon(items[idx].id)).resizable().frame(width: cell, height: cell) }
                                    else { Color.clear.frame(width: cell, height: cell) }
                                }
                            }
                        }
                    }
                }
                .frame(width: size, height: size)
                if !nums.isEmpty {
                    Text("\(nums.reduce(0, +))").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(.red)).offset(x: 6, y: -4)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: 3)
            .opacity(model.groupHint == group.id ? 1 : 0).padding(-3))
        .contentShape(Rectangle())
        .help(group.name)
        .accessibilityElement(children: .ignore).accessibilityLabel(group.name).accessibilityValue(nums.isEmpty ? "" : "알림 \(nums.reduce(0, +))").accessibilityAddTraits(.isButton)
        .accessibilityAction { open.toggle() }
        .onTapGesture { open.toggle() }
        .modifier(DockLock(active: open))
        .onDrag {
            model.draggingID = group.id
            return NSItemProvider(object: group.id as NSString)
        }
        .onDrop(of: [.fileURL, .text], delegate: ReorderDelegate(targetID: group.id, isGroup: true, isEntry: true, model: model))
        .popover(isPresented: $open, arrowEdge: st.position.popoverEdge) { GroupCard(group: group, items: items, close: { open = false }).modifier(HideFromSharing()) }
        .contextMenu {
            Button("이름 바꾸기…") {
                model.uiLocks += 1
                if let n = Prompt.text("그룹 이름", initial: group.name) { model.rename(group: group.id, to: n) }
                model.uiLocks -= 1
            }
            Menu("색") {
                ForEach([("gray", "회색"), ("blue", "파랑"), ("green", "초록"), ("orange", "주황"), ("red", "빨강"), ("purple", "보라")], id: \.0) { c in
                    Button(c.1) { model.recolor(group: group.id, to: c.0) }
                }
            }
            Button("그룹 풀기") { model.dissolve(group.id) }
        }
    }
}

struct GroupCard: View {
    let group: AppGroup
    let items: [DockItem]
    let close: () -> Void
    @ObservedObject var model = DockModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(group.name).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(76), spacing: 8), count: 4), spacing: 10) {
                ForEach(items) { item in
                    VStack(spacing: 4) {
                        Image(nsImage: IconCache.icon(item.id)).resizable().frame(width: 52, height: 52)
                        Text(item.name).font(.caption).lineLimit(1).frame(width: 72)
                        Circle().fill(.primary.opacity(0.7)).frame(width: 4, height: 4).opacity(item.app != nil ? 1 : 0)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { Actions.activate(item); close() }
                    .onDrag {
                        model.draggingID = item.id
                        return NSItemProvider(object: item.id as NSString)
                    }
                    .onDrop(of: [.text], delegate: GroupCellDelegate(target: item.id, group: group.id, model: model))
                    .contextMenu {
                        Button("그룹에서 빼기") { model.removeFromGroup(item.id, group: group.id) }
                        Button("Finder에서 보기") { Actions.reveal(item) }
                        if let app = item.app { Button("종료") { app.terminate() } }
                    }
                }
            }
        }
        .padding(16)
    }
}

/// 그룹 안에서 순서 바꾸기 / 밖의 앱을 그 자리에 넣기
struct GroupCellDelegate: DropDelegate {
    let target: String
    let group: String
    let model: DockModel
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        guard let d = model.draggingID, d != target else { model.draggingID = nil; return true }
        model.draggingID = nil
        withAnimation(.easeInOut(duration: 0.15)) { model.addToGroup(d, group: group, before: target) }
        return true
    }
}

// MARK: - Shelf (F3.2)

struct ShelfTile: View {
    @ObservedObject var shelf = ShelfModel.shared
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var open = false
    @State private var targeted = false

    var body: some View {
        DockTile {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "tray.full.fill").resizable().scaledToFit().padding(model.iconSize * 0.14)
                    .foregroundStyle(.secondary)
                    .frame(width: model.iconSize, height: model.iconSize)
                    .background(RoundedRectangle(cornerRadius: model.iconSize * 0.24, style: .continuous).fill(.white.opacity(targeted ? 0.4 : 0.18)))
                if !shelf.paths.isEmpty {
                    Text("\(shelf.paths.count)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(.blue)).offset(x: 6, y: -4)
                }
            }
        }
        .contentShape(Rectangle())
        .help("Shelf")
        .accessibilityElement(children: .ignore).accessibilityLabel("Shelf").accessibilityValue("\(shelf.paths.count)개").accessibilityAddTraits(.isButton)
        .accessibilityAction { open.toggle() }
        .onTapGesture { open.toggle() }
        .modifier(DockLock(active: open))
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { shelf.add(url) } }
                }
            }
            return true
        }
        .popover(isPresented: $open, arrowEdge: st.position.popoverEdge) { ShelfCard().modifier(HideFromSharing()) }
        .contextMenu {
            Button("비우기…") {
                model.uiLocks += 1
                if Prompt.confirm("Shelf를 비울까요?", "보관한 파일 목록만 지워지고 원본 파일은 그대로입니다.", ok: "비우기") { shelf.clear() }
                model.uiLocks -= 1
            }
        }
    }
}

struct ShelfCard: View {
    @ObservedObject var shelf = ShelfModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Shelf").font(.headline)
            if shelf.paths.isEmpty {
                Text("파일을 끌어다 놓으면 잠시 보관합니다.\n(원본은 복사하지 않고 위치만 기억합니다)")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 60)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(shelf.paths, id: \.self) { p in
                        let exists = FileManager.default.fileExists(atPath: p)
                        HStack(spacing: 8) {
                            Image(nsImage: exists ? IconCache.icon(p) : NSImage(systemSymbolName: "questionmark.square.dashed", accessibilityDescription: nil)!)
                                .resizable().frame(width: 28, height: 28).opacity(exists ? 1 : 0.4)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(URL(fileURLWithPath: p).lastPathComponent).lineLimit(1).truncationMode(.middle)
                                if !exists { Text("없음").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer(minLength: 0)
                            Button { shelf.remove(p) } label: { Image(systemName: "xmark.circle.fill").frame(width: 20, height: 20).contentShape(Rectangle()) }
                                .accessibilityLabel("목록에서 빼기")
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                        }
                        .opacity(exists ? 1 : 0.6)
                        .contentShape(Rectangle())
                        .onTapGesture { if exists { NSWorkspace.shared.open(URL(fileURLWithPath: p)) } }
                        .onDrag { NSItemProvider(contentsOf: URL(fileURLWithPath: p)) ?? NSItemProvider() }
                    }
                }
            }.frame(maxHeight: 300)
        }
        .padding(14).frame(width: 320)
    }
}

// MARK: - 다운로드 스택

struct DownloadsTile: View {
    @ObservedObject var dl = DownloadsModel.shared
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @State private var open = false
    @State private var offset: CGSize = .zero

    var body: some View {
        DockTile {
            ZStack(alignment: .bottom) {
                Image(nsImage: dl.files.first(where: { !$0.temp }).map { IconCache.icon($0.url.path) }
                      ?? NSWorkspace.shared.icon(forFile: dl.folder.path))
                    .resizable().frame(width: model.iconSize, height: model.iconSize)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: model.iconSize * 0.34))
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .blue).offset(x: 4, y: 4)
                    }
                if dl.inProgress {
                    ProgressView().progressViewStyle(.linear).frame(width: model.iconSize - 8).padding(.bottom, 2)
                }
            }
        }
        .offset(offset)
        .contentShape(Rectangle())
        .help("다운로드")
        .accessibilityElement(children: .ignore).accessibilityLabel("다운로드").accessibilityValue(dl.inProgress ? "받는 중" : "").accessibilityAddTraits(.isButton)
        .accessibilityAction { open.toggle() }
        .onTapGesture { open.toggle() }
        .modifier(DockLock(active: open))
        .onChange(of: dl.finishedTick) {
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            withAnimation(.easeOut(duration: 0.22)) { offset = st.position.bounce }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { withAnimation(.easeIn(duration: 0.22)) { offset = .zero } }
        }
        .popover(isPresented: $open, arrowEdge: st.position.popoverEdge) { DownloadsCard(dl: dl).modifier(HideFromSharing()) }
    }
}

struct DownloadsCard: View {
    @ObservedObject var dl: DownloadsModel
    @State private var query = ""

    private func group(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "오늘" }
        if cal.isDateInYesterday(d) { return "어제" }
        return d.formatted(.dateTime.year().month().day())
    }

    var body: some View {
        let shown = dl.files.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        let groups = Dictionary(grouping: shown, by: { group($0.date) })
        let order = shown.reduce(into: [String]()) { if !$0.contains(group($1.date)) { $0.append(group($1.date)) } }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("다운로드").font(.headline)
                Spacer()
                Button("Finder에서 열기") { NSWorkspace.shared.open(dl.folder) }.buttonStyle(.link)
            }
            TextField("검색", text: $query).textFieldStyle(.roundedBorder)
            if !dl.accessible {
                Text("다운로드 폴더를 읽을 수 없습니다. 시스템 설정 > 개인정보 보호 및 보안에서 허용해 주세요.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if shown.isEmpty {
                Text(query.isEmpty ? "비어 있음" : "결과 없음").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 60)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(order, id: \.self) { g in
                        Text(g).font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                        ForEach(groups[g] ?? []) { f in
                            HStack(spacing: 8) {
                                Image(nsImage: IconCache.icon(f.url.path)).resizable().frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(f.name).lineLimit(1).truncationMode(.middle)
                                    Text(f.temp ? "받는 중" : ByteCountFormatter.string(fromByteCount: Int64(f.size), countStyle: .file))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                if f.temp { ProgressView().controlSize(.small) }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { if !f.temp { NSWorkspace.shared.open(f.url) } }
                            .onDrag { NSItemProvider(contentsOf: f.url) ?? NSItemProvider() }
                        }
                    }
                }
            }
            .frame(maxHeight: 320)
        }
        .padding(14).frame(width: 340)
    }
}

// MARK: - 휴지통

struct TrashTile: View {
    @ObservedObject var trash = TrashModel.shared
    @ObservedObject var model = DockModel.shared

    var body: some View {
        DockTile {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: NSImage(named: trash.state == true ? NSImage.trashFullName : NSImage.trashEmptyName)!)
                    .resizable().frame(width: model.iconSize, height: model.iconSize)
                if trash.state == nil {
                    Text("?").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 16, height: 16).background(Circle().fill(.gray))
                }
            }
        }
        .contentShape(Rectangle())
        .help("휴지통")
        .accessibilityElement(children: .ignore).accessibilityLabel("휴지통").accessibilityValue(trash.state.map { $0 ? "가득 참" : "비어 있음" } ?? "상태를 알 수 없음").accessibilityAddTraits(.isButton)
        .accessibilityAction { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")) }
        .onTapGesture { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")) }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { Actions.recycle([url]) } }
                }
            }
            return true
        }
        .contextMenu {
            Button("휴지통 비우기…") { Actions.emptyTrash() }
            Button("바탕화면 정리…") { Actions.cleanDesktop() }
        }
    }
}
