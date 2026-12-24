// DockMine — 순정 Dock을 가리고 직접 그리는 개인용 Dock 대체 앱. 이 맥에서만 쓴다.
import AppKit
import ServiceManagement
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var controllers: [DockController] = []
    var usagePanel: UsagePanelController?
    var widgetBag = Set<AnyCancellable>()
    var signalSources: [DispatchSourceSignal] = []
    var badgeTimer: Timer?
    let settingsWindow = SettingsWindowController()
    private var tookOver = false      // 두 번째 인스턴스는 종료할 때 원복·저장하면 안 된다

    func applicationDidFinishLaunching(_ n: Notification) {
        // 1) 가장 먼저: 이전 비정상 종료 복구 / 이미 실행 중인지 확인
        switch DockState.startup() {
        case .otherInstanceRunning: NSApp.terminate(nil); return
        case .recovered: NSLog("DockMine: 이전 비정상 종료를 원복했습니다")
        case .fresh: break
        }
        // 2) 신호를 받으면 원복하고 종료
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler { NSApp.terminate(nil) }
            s.resume()
            signalSources.append(s)
        }
        // 터미널에서 `pkill -USR1 DockMine`으로 Dock을 바로 띄울 수 있다(점검용)
        signal(SIGUSR1, SIG_IGN)
        let u = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        u.setEventHandler { [weak self] in
            // 점검용: 6초 동안 숨지 않게 붙잡아 둔다
            DockModel.shared.uiLocks += 1
            self?.controllers.forEach { $0.show() }
            if DockSettings.shared.isOn(.usage) {
                self?.usagePanel?.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self?.usagePanel?.hide() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { DockModel.shared.uiLocks -= 1 }
        }
        u.resume()
        signalSources.append(u)
        signal(SIGUSR2, SIG_IGN)   // 점검용: 설정 창 열기
        let u2 = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
        u2.setEventHandler { [weak self] in self?.openSettings() }
        u2.resume()
        signalSources.append(u2)
        // 3) 손쉬운 사용 허용 요청 (창 복원·배지)
        if !AXIsProcessTrusted() {
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        // 4) 순정 Dock 숨김 + DockMine Dock 표시
        tookOver = true
        // 응답 없는 앱에 거는 AX 호출이 Dock을 멈추지 않게 한다(시스템 전체 요소에 걸면 이 프로세스 전체에 적용)
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        DockState.hideNative()
        setupStatusItem()
        installMainMenu()
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            usagePanel = UsagePanelController(screen: screen)
            syncControllers()
            controllers.forEach { $0.show() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { self.controllers.forEach { $0.hide() } }
        }
        DockSettings.shared.$primaryOnly.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.syncControllers() }.store(in: &widgetBag)
        // 위젯 켜기/끄기에 맞춰 각 위젯의 데이터 수집을 시작·중지한다
        DockSettings.shared.$widgets.receive(on: DispatchQueue.main).sink { _ in
            NowPlayingMonitor.shared.sync(); NextEventModel.shared.sync(); DevServersModel.shared.sync()
        }.store(in: &widgetBag)
        DockSettings.shared.$position.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.usagePanel?.relayoutIfNeeded() }.store(in: &widgetBag)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.syncControllers()
            self?.usagePanel?.relayoutIfNeeded()
        }
        NotificationCenter.default.addObserver(forName: .dockShowRequest, object: nil, queue: .main) { [weak self] _ in self?.controllers.forEach { $0.show() } }
        for (i, code) in HotKeys.digitCodes.enumerated() {
            HotKeys.register(key: code, id: UInt32(i + 1)) { [weak self] in
                let ps = DockModel.shared.profiles
                if i < ps.count { DockModel.shared.switchProfile(ps[i].id); self?.controllers.forEach { $0.show() } }
            }
        }
        HotKeys.register(key: HotKeys.keyD, id: 100) { [weak self] in
            if self?.controllers.contains(where: { $0.shown }) == true { self?.controllers.forEach { $0.hide(byKey: true) } } else { self?.controllers.forEach { $0.show() } }
        }
        badgeTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in DockModel.shared.refreshBadges() }
        badgeTimer?.tolerance = 0.4
        registerLoginItemOnFirstRun()
    }

    /// 모니터마다 Dock 창 하나(F5.5). 연결·해제나 "주 모니터만" 설정이 바뀌면 맞춘다.
    func syncControllers() {
        let all = NSScreen.screens
        let wanted = DockSettings.shared.primaryOnly ? Array(all.prefix(1)) : all
        let ids = Set(wanted.map(DockController.displayID))
        controllers.filter { !ids.contains($0.id) }.forEach { $0.close() }
        controllers.removeAll { !ids.contains($0.id) }
        for sc in wanted where !controllers.contains(where: { $0.id == DockController.displayID(sc) }) {
            let c = DockController(screen: sc)
            controllers.append(c)
            c.show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { c.hide() }
        }
        controllers.forEach { $0.relayout() }
    }

    func applicationWillTerminate(_ n: Notification) {
        guard tookOver else { return }
        DockModel.shared.snapshotActive(); DockModel.shared.save()
        KeyboardLock.shared.unlock()
        DockState.restore()
    }

    // MARK: 메뉴 막대 (F1.8)
    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Ledge")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// 메뉴를 열 때만 채운다(프로필·손쉬운 사용·로그인 항목 상태)
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if !AXIsProcessTrusted() {
            let w = NSMenuItem(title: "손쉬운 사용 허용 필요…", action: #selector(openAccessibility), keyEquivalent: "")
            w.target = self
            w.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "주의")
            m.addItem(w)
            m.addItem(.separator())
        }
        let model = DockModel.shared
        let head = NSMenuItem(title: "프로필", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        for (i, p) in model.profiles.enumerated() {
            let it = NSMenuItem(title: p.name, action: #selector(pickProfile(_:)), keyEquivalent: i < 9 ? "\(i + 1)" : "")
            it.keyEquivalentModifierMask = [.control, .option]
            it.representedObject = p.id
            it.target = self
            it.state = p.id == model.activeID ? .on : .off
            m.addItem(it)
        }
        m.addItem(.separator())
        let prefs = NSMenuItem(title: "설정…", action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        m.addItem(prefs)
        let show = NSMenuItem(title: "Dock 보이기", action: #selector(showDock), keyEquivalent: "")
        show.target = self
        m.addItem(show)
        let login = NSMenuItem(title: "로그인 시 자동 실행", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(login)
        m.addItem(.separator())
        let restore = NSMenuItem(title: "순정 Dock 복구 (Ledge 종료)", action: #selector(restoreAndQuit), keyEquivalent: "")
        restore.target = self
        m.addItem(restore)
        let quit = NSMenuItem(title: "Ledge 종료", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)
    }

    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func showDock() { controllers.forEach { $0.show() } }
    @objc func pickProfile(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { DockModel.shared.switchProfile(id) }
    }
    @objc func openSettings() { settingsWindow.open { NSApp.terminate(nil) } }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSLog("DockMine 로그인 항목 변경 실패: \(error)") }
    }
    @objc func restoreAndQuit() { NSApp.terminate(nil) }     // 종료하면 원복된다
    @objc func quit() { NSApp.terminate(nil) }
    @objc func closeFrontWindow() { NSApp.keyWindow?.performClose(nil) }

    /// 보조(accessory) 앱은 메뉴 막대가 없어 ⌘Q·⌘W·⌘C/V가 안 먹는다. 보이지 않는 메인 메뉴로 단축키만 살린다.
    func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "설정…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        // ⌘Q는 앱 종료가 아니라 설정 창만 닫는다(종료하면 Dock도 같이 사라지므로). 종료는 메뉴 막대 아이콘의 "종료".
        appMenu.addItem(withTitle: "설정 창 닫기", action: #selector(closeFrontWindow), keyEquivalent: "q").target = self
        let fileItem = NSMenuItem(); main.addItem(fileItem)
        let fileMenu = NSMenu(title: "파일"); fileItem.submenu = fileMenu
        fileMenu.addItem(withTitle: "창 닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let editItem = NSMenuItem(); main.addItem(editItem)
        let editMenu = NSMenu(title: "편집"); editItem.submenu = editMenu
        editMenu.addItem(withTitle: "잘라내기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }

    /// 응용 프로그램 폴더에 설치된 상태에서 처음 실행할 때만 로그인 시 자동 실행을 켠다
    func registerLoginItemOnFirstRun() {
        let path = Bundle.main.bundlePath
        guard path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/"),
              !UserDefaults.standard.bool(forKey: "loginItemInitialized") else { return }
        UserDefaults.standard.set(true, forKey: "loginItemInitialized")
        try? SMAppService.mainApp.register()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
