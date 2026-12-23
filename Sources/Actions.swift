// 앱 클릭·창 복원·우클릭 메뉴 동작 (F1.4, F1.5)
import AppKit

enum Actions {
    static func axWindows(_ pid: pid_t) -> [AXUIElement] {
        guard AXIsProcessTrusted() else { return [] }
        let app = AXUIElementCreateApplication(pid)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXWindows" as CFString, &v) == .success else { return [] }
        return (v as? [AXUIElement]) ?? []
    }

    static func title(_ w: AXUIElement) -> String {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(w, "AXTitle" as CFString, &v)
        return (v as? String) ?? ""
    }

    static func isMinimized(_ w: AXUIElement) -> Bool {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(w, "AXMinimized" as CFString, &v)
        return (v as? Bool) ?? false
    }

    static func unminimizeAll(_ pid: pid_t) {
        for w in axWindows(pid) where isMinimized(w) {
            AXUIElementSetAttributeValue(w, "AXMinimized" as CFString, kCFBooleanFalse)
        }
    }

    /// 화면에 보이는 일반 창이 있는가(손쉬운 사용 권한 없이도 된다)
    static func hasVisibleWindow(_ pid: pid_t) -> Bool {
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (b["Width"] ?? 0) > 60 && (b["Height"] ?? 0) > 60
        }
    }

    /// 순정 Dock과 같은 클릭 동작
    static func activate(_ item: DockItem) {
        if let app = item.app {
            // 이미 맨 앞
            if app.isActive && !axWindows(app.processIdentifier).contains(where: isMinimized) && hasVisibleWindow(app.processIdentifier) { return }
            unminimizeAll(app.processIdentifier)
        } else if !FileManager.default.fileExists(atPath: item.url.path) {
            let a = NSAlert()
            a.messageText = "찾을 수 없음"
            a.informativeText = item.url.path
            a.runModal()
            return
        }
        // 실행 중이면 활성화 + reopen(창 없는 앱은 새 창), 아니면 실행
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: item.url, configuration: cfg) { _, _ in }
    }

    static func windows(of app: NSRunningApplication) -> [(String, AXUIElement)] {
        axWindows(app.processIdentifier).map { (title($0).isEmpty ? "(제목 없음)" : title($0), $0) }
    }

    static func raise(_ w: AXUIElement, app: NSRunningApplication) {
        AXUIElementSetAttributeValue(w, "AXMinimized" as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(w, "AXRaise" as CFString)
        app.activate()
    }

    /// 새 창: 앱을 맨 앞으로 보내고 ⌘N을 보낸다
    static func newWindow(_ item: DockItem) {
        guard let app = item.app else { activate(item); return }
        app.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let src = CGEventSource(stateID: .hidSystemState)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: 45, keyDown: down)   // N
                e?.flags = .maskCommand
                e?.postToPid(app.processIdentifier)
            }
        }
    }

    static func reveal(_ item: DockItem) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }

    static func emptyTrash() {
        let a = NSAlert()
        a.messageText = "휴지통을 비울까요?"
        a.informativeText = "이 작업은 되돌릴 수 없습니다."
        a.addButton(withTitle: "비우기")
        a.addButton(withTitle: "취소")
        a.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        var err: NSDictionary?
        NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&err)
        TrashModel.shared.refresh()
        // -128은 사용자가 Finder의 확인 창에서 취소한 경우
        if let err, err[NSAppleScript.errorNumber] as? Int != -128 {
            let f = NSAlert()
            f.messageText = "휴지통을 비우지 못했습니다"
            f.informativeText = "\(err[NSAppleScript.errorMessage] as? String ?? "")\n시스템 설정 → 개인정보 보호 및 보안 → 자동화에서 Finder 제어를 허용했는지 확인해 주세요."
            f.runModal()
        }
    }
}

extension Actions {
    /// 바탕화면의 설치 파일(dmg·pkg 등)과 스크린샷·화면 기록 파일을 찾는다
    static func desktopClutter() throws -> [URL] {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        let installers: Set<String> = ["dmg", "pkg", "mpkg", "iso"]
        let shotPrefix = ["스크린샷", "Screenshot", "화면 기록", "Screen Recording"]
        let shotExt: Set<String> = ["png", "jpg", "jpeg", "heic", "mov", "mp4"]
        return files.filter { u in
            let ext = u.pathExtension.lowercased(), name = u.lastPathComponent
            return installers.contains(ext) || (shotExt.contains(ext) && shotPrefix.contains { name.hasPrefix($0) })
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// 바탕화면 정리: 찾은 파일을 확인받고 휴지통으로 옮긴다(휴지통에서 되돌릴 수 있다)
    static func cleanDesktop() {
        NSApp.activate(ignoringOtherApps: true)
        let list: [URL]
        do { list = try desktopClutter() } catch {
            let a = NSAlert()
            a.messageText = "바탕화면을 읽을 수 없습니다"
            a.informativeText = "\(error.localizedDescription)\n시스템 설정 → 개인정보 보호 및 보안 → 파일 및 폴더에서 Ledge의 바탕화면 접근을 허용해 주세요."
            a.runModal()
            return
        }
        if list.isEmpty {
            let a = NSAlert()
            a.messageText = "정리할 파일이 없습니다"
            a.informativeText = "바탕화면에 설치 파일(dmg·pkg·iso)이나 스크린샷·화면 기록이 없습니다."
            a.runModal()
            return
        }
        let inst = list.filter { ["dmg", "pkg", "mpkg", "iso"].contains($0.pathExtension.lowercased()) }.count
        let names = list.prefix(8).map { "· " + $0.lastPathComponent }.joined(separator: "\n") + (list.count > 8 ? "\n… 외 \(list.count - 8)개" : "")
        guard Prompt.confirm("바탕화면 파일 \(list.count)개를 휴지통으로 옮길까요?",
                             "설치 파일 \(inst)개, 스크린샷·화면 기록 \(list.count - inst)개\n휴지통에서 되돌릴 수 있습니다.\n\n\(names)", ok: "휴지통으로") else { return }
        recycle(list)
    }
}

extension Actions {
    /// 휴지통으로 옮기고, 못 옮긴 것이 있으면 알려 준다
    static func recycle(_ urls: [URL]) {
        NSWorkspace.shared.recycle(urls) { _, error in
            DispatchQueue.main.async {
                TrashModel.shared.refresh()
                guard let error else { return }
                let a = NSAlert(error: error)
                a.messageText = "휴지통으로 옮기지 못했습니다"
                NSApp.activate(ignoringOtherApps: true)
                a.runModal()
            }
        }
    }
}

/// 간단한 입력·확인 창
enum Prompt {
    static func text(_ title: String, initial: String = "") -> String? {
        let a = NSAlert()
        a.messageText = title
        a.addButton(withTitle: "확인")
        a.addButton(withTitle: "취소")
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        f.stringValue = initial
        a.accessoryView = f
        a.window.initialFirstResponder = f
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        let v = f.stringValue.trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? nil : v
    }
    static func confirm(_ title: String, _ info: String, ok: String) -> Bool {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = info
        a.addButton(withTitle: ok)
        a.addButton(withTitle: "취소")
        a.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn
    }
}
