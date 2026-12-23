// Dock 창과 자동 숨김 (F1.3, F2.2). 화면마다 컨트롤러 하나(5단계 전까지는 주 화면만).
import AppKit
import SwiftUI
import Combine

final class DockPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class DockController {
    let id: CGDirectDisplayID
    private let initialScreen: NSScreen
    /// 해상도·배치가 바뀌면 NSScreen 객체의 값은 갱신되지 않아 매번 다시 찾는다
    var screen: NSScreen { NSScreen.screens.first { Self.displayID($0) == id } ?? initialScreen }
    let panel: DockPanel
    let hosting: NSHostingView<DockView>
    private(set) var shown = false
    private var pointerInside = false
    private var hiddenByKey = false   // 자동 숨김을 꺼도 ⌃⌥D로 숨긴 상태는 유지한다
    private var showWork: DispatchWorkItem?
    private var hideWork: DispatchWorkItem?
    private var monitors: [Any] = []
    private var bag = Set<AnyCancellable>()
    private let model = DockModel.shared
    private let st = DockSettings.shared
    private let reserver = WindowReserver()
    private var fadeTimer: Timer?
    static func displayID(_ s: NSScreen) -> CGDirectDisplayID {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    init(screen: NSScreen) {
        id = Self.displayID(screen)
        initialScreen = screen
        hosting = NSHostingView(rootView: DockView())
        panel = DockPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 80),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false      // 유리 질감 자체의 그림자를 쓴다
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.sharingType = st.hideFromSharing ? .none : .readOnly
        panel.orderFrontRegardless()
        st.$hideFromSharing.sink { [weak self] h in self?.panel.sharingType = h ? .none : .readOnly }.store(in: &bag)

        Publishers.Merge3(model.objectWillChange.map { _ in () }, st.objectWillChange.map { _ in () }, DevServersModel.shared.objectWillChange.map { _ in () })
            .debounce(for: .milliseconds(30), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.relayout() }.store(in: &bag)
        relayout()

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.mouseChanged() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.mouseChanged(); return e }) { monitors.append(m) }
    }

    // MARK: 위치
    private func shownFrame(_ s: NSSize) -> NSRect {
        let f = screen.frame, v = screen.visibleFrame
        let gap: CGFloat = st.layout == .floating ? 8 : 0
        switch st.position {
        case .bottom: return NSRect(x: f.midX - s.width / 2, y: f.minY + gap, width: s.width, height: s.height)
        case .top: return NSRect(x: f.midX - s.width / 2, y: v.maxY - s.height - gap, width: s.width, height: s.height)
        case .left: return NSRect(x: f.minX + gap, y: v.midY - s.height / 2, width: s.width, height: s.height)
        case .right: return NSRect(x: f.maxX - s.width - gap, y: v.midY - s.height / 2, width: s.width, height: s.height)
        }
    }
    private func hiddenFrame(_ s: NSSize) -> NSRect {
        var r = shownFrame(s)
        let f = screen.frame
        switch st.position {
        case .bottom: r.origin.y = f.minY - s.height - 30
        case .top: r.origin.y = f.maxY + 30
        case .left: r.origin.x = f.minX - s.width - 30
        case .right: r.origin.x = f.maxX + 30
        }
        return r
    }

    func relayout() {
        model.updateIconSize(screenLength: NSScreen.screens.map { st.position.vertical ? $0.frame.height : $0.frame.width }.min() ?? 1000)
        let size = hosting.fittingSize
        guard size.width > 0 else { return }
        updateReserve()
        if st.autoHide { hiddenByKey = false }
        if !st.autoHide && !shown && !hiddenByKey { show(animated: false); return }
        panel.setFrame(shown ? shownFrame(size) : hiddenFrame(size), display: true)
    }

    /// 고정 레이아웃 + 자동 숨김 끔: 창이 Dock 자리를 피하게 한다
    private func updateReserve() {
        let t = CGFloat(model.iconSize) + 22          // Dock 두께(아이콘 + 점 + 안쪽 여백)
        let f = screen.frame, v = screen.visibleFrame
        let band: NSRect
        switch st.position {
        case .bottom: band = NSRect(x: f.minX, y: f.minY, width: f.width, height: t)
        case .top: band = NSRect(x: f.minX, y: v.maxY - t, width: f.width, height: t)
        case .left: band = NSRect(x: f.minX, y: f.minY, width: t, height: f.height)
        case .right: band = NSRect(x: f.maxX - t, y: f.minY, width: t, height: f.height)
        }
        reserver.configure(active: st.layout == .fixed && !st.autoHide && !hiddenByKey, band: band, position: st.position)
    }

    func show(animated: Bool = true) {
        hideWork?.cancel()
        if hiddenByKey { hiddenByKey = false; updateReserve() }
        guard !shown else { return }
        shown = true
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.updateOverlapFade() }
        fadeTimer?.tolerance = 0.1
        TrashModel.shared.refresh()
        DevServersModel.shared.scanIfEnabled()
        model.refreshBadges()
        model.objectWillChange.send()   // 숨은 동안 바뀐 앱 파일(삭제·이름)을 보일 때 반영한다
        let size = hosting.fittingSize
        panel.ignoresMouseEvents = false
        NSAnimationContext.runAnimationGroup { c in
            c.duration = animated ? 0.18 : 0
            panel.animator().setFrame(shownFrame(size), display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide(byKey: Bool = false) {
        showWork?.cancel()
        guard st.autoHide || byKey, shown, model.uiLocks <= 0 else { return }
        if !st.autoHide { hiddenByKey = true; updateReserve() }
        shown = false
        fadeTimer?.invalidate(); fadeTimer = nil
        let size = hosting.fittingSize
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.2
            panel.animator().setFrame(hiddenFrame(size), display: true)
            panel.animator().alphaValue = 0
        })
    }

    func close() {
        fadeTimer?.invalidate(); monitors.forEach { NSEvent.removeMonitor($0) }; monitors = []
        bag.removeAll()
        reserver.configure(active: false, band: .zero, position: st.position)
        panel.orderOut(nil)
    }

    /// F5.2: 떠 있는 Dock이 창과 겹치면 30%로 흐리게, 커서가 가장자리 근처에 오면 복귀
    private func updateOverlapFade() {
        guard shown else { return }
        guard !st.autoHide, st.layout == .floating else { if panel.alphaValue != 1 { panel.alphaValue = 1 }; return }
        let loc = NSEvent.mouseLocation
        let near = keepZone().contains(loc) || atEdge(loc) || model.uiLocks > 0
        let primaryH = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let p = panel.frame
        let cg = CGRect(x: p.minX + 24, y: primaryH - p.maxY + 8, width: max(1, p.width - 48), height: max(1, p.height - 16))   // 투명한 여백은 뺀 실제 Dock 부분
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
        let me = ProcessInfo.processInfo.processIdentifier
        let overlap = list.contains { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowOwnerPID as String] as? Int32) != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            return r.width > 60 && r.height > 60 && r.intersects(cg)
        }
        let target: CGFloat = (overlap && !near) ? 0.3 : 1
        if abs(panel.alphaValue - target) > 0.01 {
            NSAnimationContext.runAnimationGroup { c in c.duration = 0.2; panel.animator().alphaValue = target }
        }
    }

    // MARK: 마우스
    private func atEdge(_ loc: NSPoint) -> Bool {
        let f = screen.frame
        guard f.contains(NSPoint(x: min(max(loc.x, f.minX), f.maxX - 1), y: min(max(loc.y, f.minY), f.maxY - 1))) else { return false }
        switch st.position {
        case .bottom: return loc.y <= f.minY + 2 && loc.x >= f.minX && loc.x <= f.maxX
        case .top: return loc.y >= f.maxY - 2 && loc.x >= f.minX && loc.x <= f.maxX
        case .left: return loc.x <= f.minX + 2 && loc.y >= f.minY && loc.y <= f.maxY
        case .right: return loc.x >= f.maxX - 2 && loc.y >= f.minY && loc.y <= f.maxY
        }
    }

    private func keepZone() -> NSRect {
        let f = screen.frame, p = panel.frame
        let body = p.insetBy(dx: -24, dy: -24)
        let strip: NSRect
        switch st.position {
        case .bottom: strip = NSRect(x: p.minX - 24, y: f.minY, width: p.width + 48, height: 3)
        case .top: strip = NSRect(x: p.minX - 24, y: f.maxY - 3, width: p.width + 48, height: 3)
        case .left: strip = NSRect(x: f.minX, y: p.minY - 24, width: 3, height: p.height + 48)
        case .right: strip = NSRect(x: f.maxX - 3, y: p.minY - 24, width: 3, height: p.height + 48)
        }
        return body.union(strip)
    }

    private func mouseChanged() {
        let loc = NSEvent.mouseLocation
        guard st.autoHide else {
            // 항상 보이는 Dock은 show()가 다시 불리지 않아, 커서가 들어올 때 창 목록·아이콘을 새로 그린다
            let inside = shown && keepZone().contains(loc)
            if inside && !pointerInside { model.objectWillChange.send() }
            pointerInside = inside
            return
        }
        if !shown {
            if atEdge(loc) {
                if showWork == nil {
                    let w = DispatchWorkItem { [weak self] in
                        guard let self else { return }
                        self.showWork = nil
                        if self.atEdge(NSEvent.mouseLocation) { self.show() }
                    }
                    showWork = w
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: w)
                }
            } else { showWork?.cancel(); showWork = nil }
        } else {
            if keepZone().contains(loc) || model.uiLocks > 0 {
                hideWork?.cancel(); hideWork = nil
            } else if hideWork == nil {
                let w = DispatchWorkItem { [weak self] in self?.hideWork = nil; self?.hide() }
                hideWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
            }
        }
    }

    deinit { monitors.forEach { NSEvent.removeMonitor($0) } }
}
