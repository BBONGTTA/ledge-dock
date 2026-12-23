// 사용량 데이터 (F4.4). Claude Code 로그인 토큰으로 사용량 주소를 조회한다. 읽기 전용, 수치만 가져온다.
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
    @Published private(set) var loadedOnce = false

    private var lastFetch = Date.distantPast
    private var rateLimitedUntil: Date?
    private var rateLimitStreak = 0
    private var fetching = false
    private let minInterval: TimeInterval = 60
    /// 토큰이 실린 요청이 디스크 캐시에 남지 않게 한다
    private let session = URLSession(configuration: .ephemeral)

    /// 패널이 열릴 때와 열려 있는 동안 1분마다, 닫혀 있어도 한도 알림용으로 10분마다 부른다.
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
            let (data, resp) = try await session.data(for: req)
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
