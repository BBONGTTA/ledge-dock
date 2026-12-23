// 가장자리 사용량 패널 (F4.4, S7). 오른쪽 가장자리(Dock이 오른쪽이면 왼쪽)에 커서를 0.3초 대면 슬라이드로 나온다.
import AppKit
import SwiftUI
import Combine

private func remaining(_ d: Date?) -> String {
    guard let d else { return "" }
    let s = Int(d.timeIntervalSinceNow)
    if s <= 0 { return "곧" }
    if s >= 86400 { return "\(s / 86400)일 \((s % 86400) / 3600)시간" }
    if s >= 3600 { return "\(s / 3600)h \((s % 3600) / 60)m" }
    return "\(max(1, s / 60))분"
}

struct UsageBar: View {
    let title: String
    let info: LimitInfo?
    let dim: Bool

    var body: some View {
        let p = min(max(info?.percent ?? 0, 0), 100)
        let color: Color = p >= 85 ? .red : p >= 60 ? .orange : .green
        HStack(spacing: 8) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12))
                GeometryReader { g in Capsule().fill(color).frame(width: g.size.width * p / 100) }
            }
            .frame(height: 6)
            Text(info == nil ? "–" : "\(Int(p.rounded()))%").font(.system(size: 11, weight: .medium).monospacedDigit())
                .frame(width: 32, alignment: .trailing)
            Text(remaining(info?.resetsAt)).font(.system(size: 10)).foregroundStyle(.secondary)
                .frame(width: 58, alignment: .trailing)
        }
        .opacity(dim ? 0.45 : 1)
    }
}

struct UsageSection: View {
    let name: String
    let u: ToolUsage
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.system(size: 12, weight: .semibold))
                Spacer()
                if let e = u.error { Text(e).font(.system(size: 10)).foregroundStyle(.orange) }
            }
            if u.five != nil || u.week != nil {
                UsageBar(title: "5시간", info: u.five, dim: u.stale)
                UsageBar(title: "주간", info: u.week, dim: u.stale)
            }
        }
    }
}

/// 원형 게이지(가장자리에 세로 한 줄로 붙는 작은 칸): 링 + 남은 시간
struct UsageRing: View {
    let label: String
    let info: LimitInfo?
    let dim: Bool
    var showClock = false
    var body: some View {
        let p = min(max(info?.percent ?? 0, 0), 100)
        let color: Color = p >= 85 ? .red : p >= 60 ? .orange : .green
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(.primary.opacity(0.14), lineWidth: 3)
                Circle().trim(from: 0, to: p / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(info == nil ? "–" : "\(Int(p.rounded()))").font(.system(size: 10, weight: .semibold).monospacedDigit())
            }
            .frame(width: 32, height: 32)
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
            Text(info?.resetsAt == nil ? "–" : remaining(info?.resetsAt)).font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
            if showClock, let d = info?.resetsAt {
                Text(String(format: "%02d:%02d 리셋", Calendar.current.component(.hour, from: d), Calendar.current.component(.minute, from: d))).font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .frame(width: 56)
        .opacity(dim ? 0.45 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// 사용량 패널: 가장자리에 붙는 좁은 세로 한 줄 (5시간 / 주간)
struct UsagePanelView: View {
    @ObservedObject var store = UsageStore.shared
    @ObservedObject var st = DockSettings.shared
    var body: some View {
        let u = store.claude
        VStack(spacing: 8) {
            // AI 이름표(다른 AI가 늘면 칸마다 하나씩)
            Text("Claude").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                .opacity(u.stale ? 0.45 : 1)
            UsageRing(label: "5시간", info: u.five, dim: u.stale, showClock: true)
            UsageRing(label: "주간", info: u.week, dim: u.stale)
            if let e = u.error {
                Text(e).font(.system(size: 10)).foregroundStyle(.orange).multilineTextAlignment(.center)
                    .frame(width: 56).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 10)
        .help(u.error ?? "")
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .modifier(GlassBackground())
        .padding(6)
        .fixedSize()
    }
}

final class UsagePanelController {
    private let panel: NSPanel
    private let hosting = NSHostingView(rootView: UsagePanelView())
    private let initialScreen: NSScreen
    /// 모니터를 바꾸면 처음 잡은 NSScreen은 낡은 값이라 주 화면을 다시 읽는다
    private var screen: NSScreen { NSScreen.screens.first ?? initialScreen }
    private let st = DockSettings.shared
    private var shown = false
    private var showWork: DispatchWorkItem?
    private var hideWork: DispatchWorkItem?
    private var timer: Timer?
    private var monitors: [Any] = []
    private var sharingSub: AnyCancellable?
    private var peekWork: DispatchWorkItem?   // 한도 알림으로 잠깐 띄운 동안
    private var alertSub: AnyCancellable?
    private var alertTimer: Timer?

    init(screen: NSScreen) {
        initialScreen = screen
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 160),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.sharingType = st.hideFromSharing ? .none : .readOnly
        sharingSub = st.$hideFromSharing.sink { [weak self] h in self?.panel.sharingType = h ? .none : .readOnly }
        panel.orderFrontRegardless()
        panel.setFrame(frame(shown: false), display: false)

        let mask: NSEvent.EventTypeMask = [.mouseMoved]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.mouseChanged() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.mouseChanged(); return e }) { monitors.append(m) }
        watchLimits()
    }

    /// 패널이 닫혀 있어도 지점을 알아챌 수 있게 10분마다 조회한다(사용량 위젯이 켜져 있을 때만)
    private func watchLimits() {
        Task { @MainActor [weak self] in
            self?.alertSub = UsageStore.shared.$claude.sink { [weak self] u in self?.checkLimits(u) }
            if self?.st.isOn(.usage) == true { UsageStore.shared.refresh() }
        }
        alertTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            guard self?.st.isOn(.usage) == true else { return }
            Task { @MainActor in UsageStore.shared.refresh() }
        }
    }

    private func checkLimits(_ u: ToolUsage) {
        // 화면이 꺼졌거나 잠겨 있으면(화면 보호기 포함) 기록하지 않고 다음 조회에서 다시 본다
        guard st.isOn(.usage), !u.stale, CGDisplayIsAsleep(CGMainDisplayID()) == 0, !Self.screenHidden else { return }
        var crossed = false
        for (window, info) in [(LimitAlert.Window.fiveHour, u.five), (.weekly, u.week)] {
            guard let info, let reset = info.resetsAt else { continue }
            var alert = LimitAlert.load(window)
            if alert.update(percent: info.percent, resetsAt: reset, thresholds: window.thresholds) { crossed = true }
            alert.save(window)
        }
        // 새 값이 패널에 그려진 뒤에 띄운다
        if crossed { DispatchQueue.main.async { [weak self] in self?.peek() } }
    }

    private static var screenHidden: Bool {
        let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        return locked || !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.ScreenSaver.Engine").isEmpty
    }

    private func peek() {
        guard !shown else { return }
        NSLog("DockMine: 한도 알림으로 사용량 패널을 띄움")
        show()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.peekWork = nil
            // 커서가 가만히 올라가 있으면 닫지 않는다(벗어나면 평소처럼 닫힘)
            if !self.panel.frame.insetBy(dx: -14, dy: -14).contains(NSEvent.mouseLocation) { self.hide() }
        }
        peekWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }

    /// Dock이 오른쪽에 있으면 패널은 왼쪽으로 옮겨진다(F4.4 충돌 규칙)
    private var onLeft: Bool { st.position == .right }

    private func frame(shown: Bool) -> NSRect {
        let size = hosting.fittingSize
        let f = screen.frame
        let y = f.midY - size.height / 2
        let x: CGFloat
        if onLeft { x = shown ? f.minX : f.minX - size.width - 20 }
        else { x = shown ? f.maxX - size.width : f.maxX + 20 }
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func atEdge(_ loc: NSPoint) -> Bool {
        let f = screen.frame
        let band = f.height * 0.5          // 가운데 절반 높이만 반응(창 끝 스크롤바 등과 겹치지 않게)
        guard abs(loc.y - f.midY) <= band / 2 else { return false }
        return onLeft ? loc.x <= f.minX + 1 : loc.x >= f.maxX - 2
    }

    private func mouseChanged() {
        let loc = NSEvent.mouseLocation
        if !shown {
            if atEdge(loc), st.isOn(.usage) {
                if showWork == nil {
                    let w = DispatchWorkItem { [weak self] in
                        guard let self else { return }
                        self.showWork = nil
                        if self.atEdge(NSEvent.mouseLocation) { self.show() }
                    }
                    showWork = w
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
                }
            } else { showWork?.cancel(); showWork = nil }
        } else {
            let keep = panel.frame.insetBy(dx: -14, dy: -14)
            if peekWork != nil {
                // 알림으로 떠 있을 때는 커서를 올려야 평소 동작(벗어나면 닫힘)으로 넘어간다
                guard keep.contains(loc) else { return }
                peekWork?.cancel(); peekWork = nil
            }
            if keep.contains(loc) { hideWork?.cancel(); hideWork = nil }
            else if hideWork == nil {
                let w = DispatchWorkItem { [weak self] in self?.hideWork = nil; self?.hide() }
                hideWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
            }
        }
    }

    func show() {
        guard !shown else { return }
        shown = true
        Task { @MainActor in UsageStore.shared.refresh(force: true) }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in UsageStore.shared.refresh() }
        }
        panel.setFrame(frame(shown: false), display: true)
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.2
            panel.animator().setFrame(frame(shown: true), display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard shown else { return }
        shown = false
        peekWork?.cancel(); peekWork = nil
        timer?.invalidate(); timer = nil
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.2
            panel.animator().setFrame(frame(shown: false), display: true)
            panel.animator().alphaValue = 0
        }
    }

    func relayoutIfNeeded() {
        panel.setFrame(frame(shown: shown), display: true)
    }
    var isShown: Bool { shown }
}
