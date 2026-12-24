// 창 미리보기 (F5.1): 실행 중 앱 아이콘에 커서를 0.5초 올리면 그 앱의 창 축소 이미지를 보여 주고, 누르면 그 창이 맨 앞에 온다.
// 화면 기록 권한이 없으면 이미지 대신 창 제목만 보인다.
import AppKit
import SwiftUI
import ScreenCaptureKit

struct PreviewWin: Identifiable {
    let id = UUID()
    let title: String
    let ax: AXUIElement
    var thumb: NSImage?
}

@MainActor
final class PreviewLoader: ObservableObject {
    @Published var wins: [PreviewWin] = []
    @Published var loading = false

    func load(_ app: NSRunningApplication) {
        let base = Actions.windows(of: app).map { PreviewWin(title: $0.0, ax: $0.1, thumb: nil) }
        wins = base
        guard CGPreflightScreenCaptureAccess(), !base.isEmpty else { return }
        loading = true
        let pid = app.processIdentifier
        Task {
            defer { loading = false }
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
            var cands = content.windows.filter { $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 80 && $0.frame.height > 60 }
            var out = base
            for i in out.indices {
                // 제목이 같은 창을 먼저 맞추고, 제목이 없으면 남은 것을 순서대로
                let idx = cands.firstIndex { ($0.title ?? "") == out[i].title } ?? (out[i].title == "(제목 없음)" ? cands.indices.first : nil)
                guard let k = idx else { continue }
                let w = cands.remove(at: k)
                let cfg = SCStreamConfiguration()
                let scale = min(1, 360 / max(w.frame.width, 1))
                cfg.width = Int(w.frame.width * scale * 2); cfg.height = Int(w.frame.height * scale * 2)
                cfg.showsCursor = false
                if let cg = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: cfg) {
                    out[i].thumb = NSImage(cgImage: cg, size: NSSize(width: w.frame.width * scale, height: w.frame.height * scale))
                }
            }
            wins = out
        }
    }
}

struct PreviewCard: View {
    let app: NSRunningApplication
    @ObservedObject var loader: PreviewLoader
    let onPick: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(app.localizedName ?? "").font(.system(size: 12, weight: .semibold))
            if loader.wins.isEmpty { Text("열린 창 없음").foregroundStyle(.secondary).padding(8) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(loader.wins) { w in
                        Button { Actions.raise(w.ax, app: app); onPick() } label: {
                            VStack(spacing: 4) {
                                if let t = w.thumb {
                                    Image(nsImage: t).resizable().scaledToFit().frame(width: 180, height: 120)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.primary.opacity(0.2)))
                                } else if CGPreflightScreenCaptureAccess() == false {
                                    EmptyView()
                                } else {
                                    RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.08)).frame(width: 180, height: 120)
                                }
                                Text(w.title).font(.system(size: 11)).lineLimit(1).frame(width: 180)
                            }
                            .padding(4).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            if !CGPreflightScreenCaptureAccess() {
                Text("화면 기록을 허용하면 창 이미지가 보입니다(설정 → 일반).").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: 640)
        .fixedSize(horizontal: true, vertical: true)
    }
}

/// 실행 중 앱 아이콘에 붙이는 호버 미리보기
struct WindowPreviewModifier: ViewModifier {
    let item: DockItem
    @ObservedObject var model = DockModel.shared
    @ObservedObject var st = DockSettings.shared
    @StateObject private var loader = PreviewLoader()
    @State private var open = false
    @State private var overIcon = false
    @State private var overCard = false
    @State private var work: DispatchWorkItem?

    func body(content: Content) -> some View {
        content
            .onHover { h in
                overIcon = h
                work?.cancel()
                if h, item.app != nil, !open {
                    let w = DispatchWorkItem { if overIcon, let a = item.app { loader.load(a); open = true } }
                    work = w
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
                } else if !h { closeSoon() }
            }
            .modifier(DockLock(active: open))
            .popover(isPresented: $open, arrowEdge: st.position.popoverEdge) {
                if let app = item.app {
                    PreviewCard(app: app, loader: loader) { open = false }
                        .onHover { overCard = $0; if !$0 { closeSoon() } }
                        .modifier(HideFromSharing())
                }
            }
    }

    private func closeSoon() {
        let w = DispatchWorkItem { if !overIcon && !overCard { open = false } }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }
}
