// 사용량 데이터 (F4.4). Claude는 Claude Code 로그인 토큰으로 사용량 주소를 조회하고,
// Codex는 Codex가 Mac에 남긴 세션 기록의 한도 값을 읽는다. 읽기 전용, 수치만 가져온다.
import Foundation
import Combine

struct LimitInfo: Equatable {
    var percent: Double
    var resetsAt: Date?
}

struct ToolUsage: Equatable {
    var five: LimitInfo?
    var week: LimitInfo?
    var error: String?        // 칸에 보일 문구("로그인 필요" 등)
    var stale = false         // 조회 실패로 마지막 값을 흐리게 보일 때
}

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()
    @Published private(set) var claude = ToolUsage()
    @Published private(set) var codex = ToolUsage()
    @Published private(set) var loadedOnce = false

    private var lastFetch = Date.distantPast
    private var rateLimitedUntil: Date?
    private var rateLimitStreak = 0
    private var fetching = false
    private let minInterval: TimeInterval = 60

    /// 패널이 열릴 때와 열려 있는 동안 1분마다 부른다. 닫혀 있으면 부르지 않는다.
    func refresh(force: Bool = false) {
        guard !fetching else { return }
        guard Date().timeIntervalSince(lastFetch) >= minInterval || force && Date().timeIntervalSince(lastFetch) >= 10 else { return }
        fetching = true
        lastFetch = Date()
        Task {
            async let c = fetchClaude()
            if let cl = await c { claude = cl }
            loadedOnce = true
            fetching = false
        }
    }

    // MARK: Claude
    private func fetchClaude() async -> ToolUsage? {
        var out = claude
        if let until = rateLimitedUntil, until > Date() {
            out.stale = out.five != nil || out.week != nil
            if !out.stale { out.error = "잠시 후 다시" }
            return out
        }
        let tok = await Task.detached { ClaudeToken.read() }.value
        guard let tok else { return ToolUsage(error: "로그인 필요") }
        if tok.expired { return ToolUsage(five: out.five, week: out.week, error: "토큰 만료 — Claude Code 실행", stale: out.five != nil) }

        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        req.setValue("Bearer \(tok.token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "accept")
        req.timeoutInterval = 15
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            switch http.statusCode {
            case 200...299: break
            case 401: return ToolUsage(five: out.five, week: out.week, error: "로그인 필요", stale: out.five != nil)
            case 429:
                rateLimitStreak += 1
                let ra = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
                let back = ra.map { $0 + 5 } ?? min(7200, 1800 * pow(2, Double(rateLimitStreak - 1)))
                rateLimitedUntil = Date().addingTimeInterval(back)
                out.stale = out.five != nil
                if !out.stale { out.error = "잠시 후 다시" }
                return out
            default: throw URLError(.badServerResponse)
            }
            rateLimitedUntil = nil; rateLimitStreak = 0
            guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
            return ToolUsage(five: Self.limit(j["five_hour"]), week: Self.limit(j["seven_day"]))
        } catch {
            out.stale = out.five != nil
            if !out.stale { out.error = "조회 실패" }
            return out
        }
    }

    private static func limit(_ v: Any?) -> LimitInfo? {
        guard let d = v as? [String: Any], let u = (d["utilization"] as? NSNumber)?.doubleValue else { return nil }
        return LimitInfo(percent: u, resetsAt: date(d["resets_at"] as? String))
    }
    private static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

/// Claude Code 로그인 토큰 읽기. 파일 → 키체인 순. 키체인은 `/usr/bin/security`로 읽어 허용 창이 뜨지 않는다.
/// 토큰 갱신은 Claude Code가 한다(여기서는 읽기만).
enum ClaudeToken {
    struct Tok { let token: String; let expired: Bool }

    static func read() -> Tok? {
        if let t = fromFile(), !t.expired { return t }
        if let t = fromKeychain() { return t }
        return fromFile()
    }
    private static func parse(_ data: Data) -> Tok? {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let o = j["claudeAiOauth"] as? [String: Any],
              let t = o["accessToken"] as? String, !t.isEmpty else { return nil }
        let exp = (o["expiresAt"] as? NSNumber)?.doubleValue ?? 0
        return Tok(token: t, expired: exp > 0 && exp < Date().timeIntervalSince1970 * 1000)
    }
    private static func fromFile() -> Tok? {
        FileManager.default.contents(atPath: NSHomeDirectory() + "/.claude/.credentials.json").flatMap(parse)
    }
    private static func fromKeychain() -> Tok? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-a", NSUserName(), "-s", "Claude Code-credentials", "-w"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        let s = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : parse(Data(s.utf8))
    }
}

/// Codex 한도: ~/.codex/sessions 의 가장 최근 기록에서 마지막 rate_limits 를 읽는다.
enum CodexReader {
    static func read() -> ToolUsage {
        let root = URL(fileURLWithPath: NSHomeDirectory() + "/.codex/sessions")
        guard FileManager.default.fileExists(atPath: root.path) else { return ToolUsage(error: "로그인 필요") }
        var files: [(URL, Date)] = []
        if let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            for case let u as URL in en where u.lastPathComponent.hasPrefix("rollout-") && u.pathExtension == "jsonl" {
                let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                files.append((u, m))
            }
        }
        for (u, _) in files.sorted(by: { $0.1 > $1.1 }).prefix(5) {
            if let r = lastLimits(in: u) { return r }
        }
        return ToolUsage(error: "기록 없음")
    }

    private static func lastLimits(in url: URL) -> ToolUsage? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        let chunk: UInt64 = 512 * 1024
        try? h.seek(toOffset: size > chunk ? size - chunk : 0)
        guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
            guard let j = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let p = j["payload"] as? [String: Any],
                  let rl = p["rate_limits"] as? [String: Any],
                  rl["limit_id"] as? String == "codex" else { continue }
            let wins = ["primary", "secondary"].compactMap { window(rl[$0] as? [String: Any]) }
            // primary/secondary 의미는 고정이 아니므로 창 길이로 가른다(5시간 < 24시간 ≤ 주간)
            let five = wins.first { $0.minutes < 1440 }?.info
            let week = wins.first { $0.minutes >= 1440 }?.info
            if five != nil || week != nil {
                // 리셋 시각이 이미 지났으면 그 창은 새로 시작된 것(사용 0%)
                return ToolUsage(five: fresh(five), week: fresh(week))
            }
        }
        return nil
    }
    private static func fresh(_ l: LimitInfo?) -> LimitInfo? {
        guard let l else { return nil }
        if let r = l.resetsAt, r < Date() { return LimitInfo(percent: 0, resetsAt: nil) }
        return l
    }
    private static func window(_ d: [String: Any]?) -> (minutes: Int, info: LimitInfo)? {
        guard let d, let used = (d["used_percent"] as? NSNumber)?.doubleValue,
              let m = (d["window_minutes"] as? NSNumber)?.intValue else { return nil }
        let r = (d["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return (m, LimitInfo(percent: used, resetsAt: r))
    }
}
