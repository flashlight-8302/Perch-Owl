import Foundation
import SQLite3

struct Status: Equatable {
    enum Mode { case off, idle, busy, offline }
    let mode: Mode
    let title: String
    let detail: String
    var modelID: String? = nil
    static var connecting: Status { Status(mode: .offline, title: ui("正在连接"), detail: ui("读取本机服务状态")) }
}

struct QueueInfo: Decodable {
    let isProcessing: Bool
    let queueDepth: Int
    let parkedSessions: Int?
}

struct Enqueued {
    let session: Int64
    let isSummary: Bool
    let time: Date
}

// A queue entry identifies a source, but is not a model-start event.
func recentEntry(in text: String, now: Date) -> Enqueued? {
    let pattern = #"^\[([0-9:. -]+)\] \[INFO *\] \[QUEUE\] (?:\[session-[0-9]+\] )?ENQUEUED \| sessionDbId=([0-9]+) \| messageId=-?[0-9]+ \| type=(summarize|observation) \|"#
    let re = try! NSRegularExpression(pattern: pattern)
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    for line in text.split(separator: "\n").reversed() where line.contains("ENQUEUED") {
        let s = String(line) as NSString
        guard let match = re.firstMatch(in: s as String, range: NSRange(location: 0, length: s.length)),
              let time = fmt.date(from: s.substring(with: match.range(at: 1))),
              let id = Int64(s.substring(with: match.range(at: 2))) else { continue }
        guard (0...600).contains(now.timeIntervalSince(time)) else { return nil }
        return Enqueued(session: id, isSummary: s.substring(with: match.range(at: 3)) == "summarize", time: time)
    }
    return nil
}

struct SourceStore {
    let root: URL
    private func field(_ sql: String, id: Int64? = nil) -> String? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(root.appendingPathComponent("claude-mem.db").path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        if let id { sqlite3_bind_int64(stmt, 1, id) }
        guard sqlite3_step(stmt) == SQLITE_ROW, let col = sqlite3_column_text(stmt, 0) else { return nil }
        let name = (String(cString: col) as NSString).lastPathComponent
        return name.isEmpty ? nil : name
    }
    func saved() -> String? {
        field("SELECT project FROM session_summaries WHERE project <> '' ORDER BY id DESC LIMIT 1")
    }
    func latest(_ now: Date) -> String? {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        for day in [now, now.addingTimeInterval(-86400)] {
            let file = root.appendingPathComponent("logs/claude-mem-" + fmt.string(from: day) + ".log")
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd() else { continue }
            let start = size > 131072 ? size - 131072 : 0
            guard (try? handle.seek(toOffset: start)) != nil,
                  let data = try? handle.read(upToCount: 131072),
                  let entry = recentEntry(in: String(decoding: data, as: UTF8.self), now: now) else { continue }
            let project = field("SELECT COALESCE(NULLIF(project,''),cwd) FROM sdk_sessions WHERE id=?", id: entry.session)
            let kind = entry.isSummary ? ui("摘要") : ui("观察")
            return ui("最近入队 · ") + kind + " · " + (project ?? ui("会话")) + " #" + String(entry.session)
        }
        return nil
    }
}

final class LoopbackOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct BackupSnapshot: Decodable {
    let createdAt: Double?
    let bytes: Int64?
}

struct BackupStatus: Decodable {
    let configured: Bool
    let lastSnapshotAt: Double?
    let snapshotCount: Int?
    let lastError: String?
    var lastSnapshotBytes: Int64? = nil

    // The retention limit can keep the count unchanged. The POST receipt identifies
    // this snapshot even if the following status request times out or is stale.
    static func confirmed(_ receipt: BackupSnapshot?, status: BackupStatus?, previous: Double?) -> Self {
        let created = receipt?.createdAt.flatMap { $0 > 0 ? $0 : nil }
        if let status, status.configured, let modified = status.lastSnapshotAt,
           modified > (previous ?? 0), modified >= (created ?? 0) {
            return status
        }
        return Self(configured:true, lastSnapshotAt:created, snapshotCount:nil,
                    lastError:nil, lastSnapshotBytes:receipt?.bytes)
    }
}

final class Monitor {
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude-mem")
    let client: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        config.connectionProxyDictionary = [:]
        client = URLSession(configuration: config, delegate: LoopbackOnly(), delegateQueue: nil)
    }
    var port: Int {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("settings.json")),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = dict["CLAUDE_MEM_WORKER_PORT"], let n = Int(String(describing: value)),
              (1...65535).contains(n) else { return 37700 + Int(getuid()) % 100 }
        return n
    }
    func get<T: Decodable>(_ path: String, port: Int, as type: T.Type) async throws -> T {
        let url = URL(string: "http://127.0.0.1:\(port)/api/\(path)")!
        let (data, response) = try await client.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(type, from: data)
    }
    func backupStatus() async throws -> BackupStatus {
        try await get("backup/status", port:port, as:BackupStatus.self)
    }
    func runBackup() async throws -> BackupSnapshot? {
        struct Result: Decodable {
            let success: Bool
            let snapshot: BackupSnapshot?
        }
        let url = URL(string: "http://127.0.0.1:\(port)/api/backup/run")!
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = "POST"
        let (data, response) = try await client.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200:
            let result = try JSONDecoder().decode(Result.self, from: data)
            guard result.success else { throw URLError(.badServerResponse) }
            return result.snapshot
        case 409: throw BackupError.busy
        case 400: throw BackupError.disabled
        default: throw URLError(.badServerResponse)
        }
    }
    enum BackupError: Error { case busy, disabled }
    struct Settings: Decodable { let CLAUDE_MEM_OBSERVER_ENABLED: String }
    func read() async -> Status {
        do {
            let p = port
            let settings = try await get("settings", port: p, as: Settings.self)
            if settings.CLAUDE_MEM_OBSERVER_ENABLED == "false" {
                return Status(mode: .off, title: ui("自动摘要已关闭"), detail: ui("没有新的摘要任务"))
            }
            let q = try await get("processing-status", port: p, as: QueueInfo.self)
            let sources = SourceStore(root: root)
            if q.isProcessing || q.queueDepth > 0 {
                let waiting = (q.parkedSessions ?? 0) > 0
                return Status(mode: .busy, title: waiting ? ui("有任务等待处理") : localized("摘要队列 · \(q.queueDepth) 项", "Queued: \(q.queueDepth)"),
                              detail: sources.latest(Date()) ?? ui("等待项目来源信息"))
            }
            return Status(mode: .idle, title: ui("等待摘要任务"), detail: sources.saved().map { ui("最近保存 · ") + $0 } ?? ui("还没有已保存的摘要"))
        } catch {
            return Status(mode: .offline, title: ui("服务未连接"), detail: ui("稍后自动重试"))
        }
    }
}
