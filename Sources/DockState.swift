// 순정 Dock 숨김과 원복 (F1.1, F1.2)
// 방식: 순정 Dock을 "자동 숨김 + 아주 긴 지연"으로 사실상 가린다. 순정 Dock 코드는 건드리지 않는다.
// 바꾸는 값은 autohide, autohide-delay 두 개뿐이고, 바꾸기 전에 원래 값을 state.env에 저장한다.
import Foundation

enum DockState {
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/DockMine")
    static let file = dir.appendingPathComponent("state.env")
    static let hiddenDelay = "1000"

    enum Startup { case fresh, recovered, otherInstanceRunning }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return (-1, "") }
        p.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func readKey(_ key: String) -> String? {
        let r = run("/usr/bin/defaults", ["read", "com.apple.dock", key])
        return r.status == 0 ? r.out : nil
    }

    static func parseState() -> [String: String]? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        var d: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let kv = line.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { d[kv[0]] = kv[1] }
        }
        return d["PID"] != nil && d["AUTOHIDE"] != nil && d["DELAY"] != nil ? d : nil
    }

    static func restartDock() { run("/usr/bin/killall", ["Dock"]) }

    /// 시작할 때 가장 먼저 부른다. 이전에 비정상 종료했다면 여기서 원복한다.
    static func startup() -> Startup {
        guard FileManager.default.fileExists(atPath: file.path) else { return .fresh }
        if let s = parseState(), let pid = Int32(s["PID"] ?? ""), pid != getpid(), kill(pid, 0) == 0,
           run("/bin/ps", ["-p", "\(pid)", "-o", "comm="]).out.contains("DockMine") {
            return .otherInstanceRunning
        }
        if restore() { return .recovered }
        // 상태 파일이 손상됨: 자동 숨김만 켜진 기본 상태로 되돌린다(F1.1 예외)
        run("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
        run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
        try? FileManager.default.removeItem(at: file)
        restartDock()
        return .recovered
    }

    static func hideNative() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) {
            let ah = readKey("autohide") ?? "none"
            let dl = readKey("autohide-delay") ?? "none"
            let text = "PID=\(getpid())\nAUTOHIDE=\(ah)\nDELAY=\(dl)\n"
            try? text.write(to: file, atomically: true, encoding: .utf8)
        } else if var s = parseState() {  // 복구 직후 재시작: PID만 갱신
            s["PID"] = "\(getpid())"
            let text = "PID=\(s["PID"]!)\nAUTOHIDE=\(s["AUTOHIDE"]!)\nDELAY=\(s["DELAY"]!)\n"
            try? text.write(to: file, atomically: true, encoding: .utf8)
        }
        run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
        run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", hiddenDelay])
        restartDock()
    }

    /// 저장된 값으로 되돌린다. 값이 없던 키는 지운다. 성공하면 true.
    @discardableResult
    static func restore() -> Bool {
        guard let s = parseState() else { return false }
        let ah = s["AUTOHIDE"]!, dl = s["DELAY"]!
        if ah == "none" { run("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide"]) }
        else { run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", ah == "1" ? "true" : "false"]) }
        if dl == "none" { run("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"]) }
        else { run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", dl]) }
        try? FileManager.default.removeItem(at: file)
        restartDock()
        return true
    }
}
