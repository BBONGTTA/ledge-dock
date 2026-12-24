// 고정 레이아웃 + 자동 숨김 끔일 때, 창이 Dock 자리를 침범하면 줄여서 피하게 한다 (F2.4).
// 손쉬운 사용(AX)으로 다른 앱 창의 크기·위치를 바꾼다. 사용자가 창을 끌어 옮길 때는 건드리지 않고,
// 창이 새로 열리거나 크기가 바뀔 때(최대화 버튼 포함)만 맞춘다.
import AppKit

private func axReserveCallback(_ obs: AXObserver, _ el: AXUIElement, _ note: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    Unmanaged<WindowReserver>.fromOpaque(refcon).takeUnretainedValue().clamp(el)
}

final class WindowReserver {
    private var observers: [pid_t: AXObserver] = [:]
    private var band: NSRect = .zero          // NS 좌표(왼쪽 아래 기준)
    private var position: DockPosition = .bottom
    private(set) var active = false
    private var wsObservers: [Any] = []

    private static let notes = [kAXWindowCreatedNotification, kAXWindowResizedNotification, kAXFocusedWindowChangedNotification]

    func configure(active: Bool, band: NSRect, position: DockPosition) {
        let changed = active != self.active || band != self.band || position != self.position
        self.band = band; self.position = position
        if active && AXIsProcessTrusted() {
            if !self.active { start() }
            self.active = true
            if changed { clampAll() }
        } else if self.active { stop() }
    }

    private func start() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { attach(app) }
        let nc = NSWorkspace.shared.notificationCenter
        wsObservers.append(nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, a.activationPolicy == .regular { self?.attach(a) }
        })
        wsObservers.append(nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.detach(a.processIdentifier) }
        })
    }

    private func stop() {
        active = false
        for pid in Array(observers.keys) { detach(pid) }
        wsObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        wsObservers = []
    }

    private func attach(_ app: NSRunningApplication, attempt: Int = 1) {
        let pid = app.processIdentifier
        guard pid != getpid(), observers[pid] == nil else { return }
        var obs: AXObserver?
        guard AXObserverCreate(pid, axReserveCallback, &obs) == .success, let obs else { return }
        let el = AXUIElementCreateApplication(pid)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for n in Self.notes where AXObserverAddNotification(obs, el, n as CFString, me) == .cannotComplete {
            // 막 켜진 앱은 아직 응답하지 않는다. 등록된 것으로 치지 않고 잠시 뒤 다시 한다
            guard attempt < 4 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                if let self, self.active, !app.isTerminated { self.attach(app, attempt: attempt + 1) }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        observers[pid] = obs
        // 다시 등록하는 사이에 열린 창도 맞춘다
        if attempt > 1 { Actions.axWindows(pid).forEach { clamp($0) } }
    }

    private func detach(_ pid: pid_t) {
        guard let obs = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
    }

    private func clampAll() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != getpid() {
            for w in Actions.axWindows(app.processIdentifier) { clamp(w) }
        }
    }

    // MARK: AX 값 읽기·쓰기
    private func get<T>(_ w: AXUIElement, _ name: String, _ type: AXValueType, _ zero: T) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, name as CFString, &v) == .success, let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var out = zero
        return withUnsafeMutablePointer(to: &out) { AXValueGetValue(v as! AXValue, type, $0) } ? out : nil
    }
    private func str(_ w: AXUIElement, _ name: String) -> String? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(w, name as CFString, &v) == .success ? v as? String : nil
    }
    private func set(_ w: AXUIElement, size: CGSize) {
        var s = size
        if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, "AXSize" as CFString, v) }
    }
    private func set(_ w: AXUIElement, origin: CGPoint) {
        var p = origin
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, "AXPosition" as CFString, v) }
    }

    /// 창 하나를 Dock 띠 밖으로 맞춘다. AX 좌표는 주 화면 왼쪽 위가 원점이다.
    func clamp(_ w: AXUIElement) {
        guard active, str(w, "AXRole") == "AXWindow", str(w, "AXSubrole") == "AXStandardWindow" else { return }
        var fs: CFTypeRef?
        if AXUIElementCopyAttributeValue(w, "AXFullScreen" as CFString, &fs) == .success, (fs as? Bool) == true { return }
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(w, "AXSize" as CFString, &settable)
        guard settable.boolValue,
              let p: CGPoint = get(w, "AXPosition", .cgPoint, .zero),
              let sz: CGSize = get(w, "AXSize", .cgSize, .zero) else { return }

        let H = NSScreen.screens.first?.frame.height ?? 0
        let b = CGRect(x: band.minX, y: H - band.maxY, width: band.width, height: band.height)   // AX 좌표의 띠
        let r = CGRect(origin: p, size: sz)
        guard r.intersects(b) else { return }
        let minLen: CGFloat = 200
        switch position {
        case .bottom:
            let h = b.minY - r.minY
            if r.maxY > b.minY + 1, h >= minLen { set(w, size: CGSize(width: sz.width, height: h)) }
        case .top:
            if r.minY < b.maxY - 1, r.maxY > b.maxY {
                let h = r.maxY - b.maxY
                if h >= minLen { set(w, origin: CGPoint(x: p.x, y: b.maxY)); set(w, size: CGSize(width: sz.width, height: h)) }
            }
        case .left:
            if r.minX < b.maxX - 1, r.maxX > b.maxX {
                let wd = r.maxX - b.maxX
                if wd >= minLen { set(w, origin: CGPoint(x: b.maxX, y: p.y)); set(w, size: CGSize(width: wd, height: sz.height)) }
            }
        case .right:
            let wd = b.minX - r.minX
            if r.maxX > b.minX + 1, wd >= minLen { set(w, size: CGSize(width: wd, height: sz.height)) }
        }
    }
}
