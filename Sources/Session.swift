import Foundation
import SQLite3

typealias JSON = [String: Any]

struct Route: Equatable {
    var id: String
    var host: String?
    init?(_ path: String) {
        guard let u = URLComponents(string:path), u.scheme == nil, u.host == nil,
              let s = u.path.split(separator:"/").last, u.path == "/local/" + String(s),
              UUID(uuidString:String(s)) != nil else { return nil }
        let hosts = (u.queryItems ?? []).filter { $0.name == "hostId" }
        guard hosts.count <= 1 else { return nil }
        id = String(s)
        if let field = hosts.first {
            guard let value = field.value, !value.isEmpty else { return nil }
            host = value == "local" ? nil : value
        }
    }
    var key: String { (host ?? "local") + "/" + id }
    var ssh: String? {
        guard let host, host.hasPrefix("remote-ssh-discovered:") else { return nil }
        let name = String(host.dropFirst("remote-ssh-discovered:".count))
        return name.utf8.count <= 128 && !name.contains(where: { $0.isWhitespace }) && name.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$"#, options: .regularExpression) != nil ? name : nil
    }
}
struct ThreadInfo {
    let id: String, path: String, name: String, goal: String
    var label: String {
        var pretty = name.replacingOccurrences(of: #"^\d{8}-"#, with: "", options: .regularExpression)
        if pretty != name, let divider = pretty.lastIndex(of: "-") { pretty.replaceSubrange(divider...divider, with: " · ") }
        return excerpt(summarySource(pretty.isEmpty ? "未命名会话" : pretty), 55).replacingOccurrences(of: " - ", with: " · ")
    }
}
final class Database {
    private var db: OpaquePointer?
    init?(_ url: URL) {
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(db); db = nil; return nil
        }
        sqlite3_busy_timeout(db, 80)
    }
    deinit { sqlite3_close(db) }
    func rows(_ query: String, _ id: String? = nil) -> [[String]]? {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        if let id { sqlite3_bind_text(st, 1, id, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        var result = [[String]]()
        while true {
            switch sqlite3_step(st) {
            case SQLITE_ROW: result.append((0..<sqlite3_column_count(st)).map { i in
                sqlite3_column_text(st, i).map { String(cString: $0) } ?? ""
            })
            case SQLITE_DONE: return result
            default: return nil
            }
        }
    }
}
struct Store {
    var root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    func current() -> Route? {
        let db = Database(root.appendingPathComponent(".codex-global-state.sqlite"))
        guard let values = db?.rows("SELECT value FROM settings WHERE key='desktop-last-route-v1'"),
              values.count == 1, let raw = values.first?.first,
              let json = try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed),
              let route = json as? String ?? (json as? JSON)?["route"] as? String else { return nil }
        return Route(route)
    }
    func permitsManual(_ selected: Route) -> Bool {
        guard selected.host == nil else { return false }
        return records().contains { $0.id == selected.id }
    }
    func records(id: String? = nil) -> [ThreadInfo] {
        let db = Database(root.appendingPathComponent("state_5.sqlite"))
        let columns = Set((db?.rows("PRAGMA table_info(threads)") ?? []).compactMap { $0.dropFirst().first })
        let name = columns.contains("name") ? "name" : "NULL"
        let select = "SELECT id,rollout_path,\(name),title FROM threads WHERE "
        let active = columns.contains("archived") ? "archived=0 AND " : ""
        let rows: [[String]]
        if let id {
            rows = db?.rows(select + active + "id=?",id) ?? []
        } else {
            // Never enumerate other accounts when the active identity is ambiguous.
            guard columns.isSuperset(of:["creator_account_id","creator_user_id","attached_thread_parent_id","source","updated_at_ms"]),
                  let route = current(), route.host == nil else { return [] }
            let filter = """
                source IN ('vscode','cli') AND attached_thread_parent_id IS NULL
                AND (creator_account_id,creator_user_id) IN
                (SELECT creator_account_id,creator_user_id FROM threads WHERE id=?
                 AND creator_account_id!='' AND creator_user_id!='')
                ORDER BY updated_at_ms DESC LIMIT 24
                """
            rows = db?.rows(select + active + filter,route.id) ?? []
        }
        return rows.map { ThreadInfo(id: $0[0], path: $0[1], name: $0[2], goal: $0[3]) }
    }
}

func excerpt(_ input: String, _ n: Int = 120) -> String {
    var text = String(input.prefix(4000))
    for (pattern, replacement) in [
        (#"(?s)```.*?(?:```|$)"#, " "),
        (#"!?\[([^\]]*)\]\([^)]+\)"#, "$1"),
        (#"(?m)^\s*(?:#+|>|[-*]|\d+\.)\s+"#, ""),
        (#"(?i)(?:sk-[a-z0-9_-]{14,}|(?:token|password|api[_-]?key)\s*[:=]\s*[^\s,]+)"#, "•••"),
        (#"[\u0060*]|::browser-complete\{[^}]*\}"#, ""),
        (#"\s+"#, " ")
    ] { text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression) }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.count <= n { return text }
    let prefix = text.prefix(n)
    if let cut = prefix.lastIndex(where: { "。！？!?".contains($0) }), prefix[...cut].count >= n/3 {
        return String(prefix[...cut])
    }
    return String(prefix) + "…"
}
enum Phase: String { case active = "进行中", done = "已回复", halted = "已中断", idle = "暂无更新", loading = "读取中", unavailable = "未连接" }
struct Moment: Equatable {
    var time: Date
    var text: String
}
struct Snapshot: Equatable {
    var key = "", title = "", goal = "", request = "", previous = "", message = "", action = ""
    var phase: Phase = .loading
    var stamp = Date.distantPast
    var tools = 0, edits = 0, turns = 0
    var moments = [Moment]()
    // Keep the source for the timeline separate from what the compact card presents.
    var brief: Brief?
    var briefPending = false
    var briefFailure: BriefError?
    var turnID = ""
    var summarizing: Bool { brief != nil || briefPending || briefFailure != nil }
    var since: Date?
    var host: String?
    var updates: [Moment] { guard let since else { return [] }; return moments.filter { $0.time > since } }
    var heading: String {
        switch phase {
        case .active: return "正在进行"
        case .done: return "最新结论"
        case .halted: return "中断前"
        case .unavailable: return "会话状态"
        case .loading: return "正在读取"
        case .idle: return "上次进展"
        }
    }
    var detail: String {
        if let failure = briefFailure { return failure.rawValue + "。可重试或查看进展记录。" }
        if let brief, !brief.result.isEmpty { return brief.result }
        if briefPending { return "正在整理会话目标、本轮请求和进展…" }
        if !summarizing && !message.isEmpty { return excerpt(message,155) }
        if brief != nil && phase == .active { return "本轮任务还在进行，完成后将更新结论。" }
        switch phase {
        case .active: return "正在处理本轮请求，等待下一条进展。"
        case .loading: return "正在读取本地会话…"
        case .halted: return "这一轮已停止。"
        default: return "暂时没有可显示的进展。"
        }
    }
    mutating func consume(_ p: JSON, at now: Date) {
        guard let type = p["type"] as? String else { return }
        func note(_ s: String) {
            guard !s.isEmpty else { return }
            let line = excerpt(s, 220)
            if moments.last?.text != line {
                moments.append(Moment(time: now, text: line))
                if moments.count > 60 { moments.removeFirst() }
            }
        }
        func input(_ raw:String, prior:String) -> String {
            let value = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            let tag = "<send_user_message_question_reply>"
            if value.hasPrefix(tag) {
                let json = value.dropFirst(tag.count).components(separatedBy:"</")[0]
                guard let answers = try? JSONSerialization.jsonObject(with:Data(json.utf8)) as? [JSON] else { return prior }
                let choice = answers.compactMap { $0["answer"] as? String }.joined(separator:"、")
                return choice.isEmpty ? prior : summarySource(prior + " 补充选择：" + choice)
            }
            let additional = summarySource(value)
            if additional.isEmpty || prior == additional { return prior }
            return prior.isEmpty ? additional : summarySource(prior + " 补充要求：" + additional)
        }
        func tool(_ name: String) {
            tools += 1; action = name
        }
        switch type {
        case "task_started", "turn_started":
            turnID = p["turn_id"] as? String ?? String(now.timeIntervalSince1970)
            if phase == .done { previous = message }
            phase = .active; tools = 0; edits = 0; action = ""; message = ""; request = ""; turns += 1
        case "task_complete", "turn_complete":
            if let s = p["last_agent_message"] as? String, !s.isEmpty { message = summarySource(s) }
            phase = .done; action = ""; note(message)
        case "turn_aborted", "task_aborted":
            phase = .halted; action = ""; note("本轮已中断")
        case "user_message": request = input(p["message"] as? String ?? "",prior:request); phase = .active
        case "agent_message":
            message = summarySource(p["message"] as? String ?? ""); action = ""; note(message)
        case "item_completed":
            guard let i = p["item"] as? JSON, let kind = i["type"] as? String else { return }
            switch kind {
            case "UserMessage", "AgentMessage":
                let text = (i["content"] as? [JSON] ?? []).compactMap { $0["text"] as? String }.joined(separator: " ")
                if kind == "UserMessage" { request = input(text,prior:request); phase = .active }
                else {
                    let value = summarySource(text)
                    if !value.isEmpty { message = value; action = ""; note(message) }
                    if i["phase"] as? String == "commentary" { phase = .active }
                }
            case "CommandExecution":
                let cmd = (i["command"] as? String ?? "").lowercased()
                let name = ["pytest","swift test","npm test","cargo test"].contains(where:cmd.contains) ? "运行测试" :
                    ["swiftc ","xcodebuild ","npm run build"].contains(where:cmd.contains) ? "构建应用" : "执行终端命令"
                tool(name + ((i["exit_code"] as? Int ?? 0) != 0 ? " · 返回非零状态" : ""))
            case "FileChange":
                let count = (i["changes"] as? [Any])?.count ?? (i["changes"] as? JSON)?.count ?? 1
                if (i["status"] as? String)?.lowercased() == "failed" { tool("文件修改未成功") }
                else { edits += count; tool("修改文件"); note("修改了 \(count) 个文件") }
            case "McpToolCall": tool("调用 " + excerpt(i["tool"] as? String ?? "工具", 30))
            case "Extension": tool("检索资料")
            case "ImageView": tool("查看图片")
            case "ContextCompaction": action = "整理上下文"
            default: return
            }
        default: return
        }
        stamp = now
    }
}
final class SessionReader {
    var snapshot = Snapshot()
    private var path = ""
    private var offset: UInt64 = 0
    private var modified: Date?
    private var skippingLongLine = false
    func clear() {
        path = ""; offset = 0; modified = nil; skippingLongLine = false
        snapshot = Snapshot()
    }
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    func parse(_ data: Data) {
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let bytes = raw.bindMemory(to: UInt8.self)
            var start = 0
            for end in bytes.indices where bytes[end] == 10 {
                defer { start = end + 1 }
                let line = bytes[start..<end]
                guard line.count < 4_000_000, (String(decoding: line.prefix(110), as: UTF8.self) + String(decoding: line.suffix(60), as: UTF8.self)).contains("\"event_msg\""),
                      let r = try? JSONSerialization.jsonObject(with: Data(line)) as? JSON,
                      r["type"] as? String == "event_msg", let p = r["payload"] as? JSON,
                      let ts = r["timestamp"] as? String else { continue }
                snapshot.consume(p, at: iso.date(from: ts) ?? ISO8601DateFormatter().date(from: ts) ?? .distantPast)
            }
        }
    }
    func read(_ info: ThreadInfo, root: URL) throws -> Snapshot {
        let file = URL(fileURLWithPath: info.path).resolvingSymlinksInPath()
        guard file.path.hasPrefix(root.appendingPathComponent("sessions").resolvingSymlinksInPath().path + "/"),
              file.pathExtension == "jsonl", file.lastPathComponent.contains(info.id) else { throw CocoaError(.fileReadNoPermission) }
        let a = try FileManager.default.attributesOfItem(atPath: file.path)
        let size = (a[.size] as? NSNumber)?.uint64Value ?? 0
        let date = a[.modificationDate] as? Date
        if path != file.path || offset > size || (size == offset && modified != date) {
            clear(); path = file.path
        }
        snapshot.key = "local/" + info.id; snapshot.title = info.label; if snapshot.goal.isEmpty { snapshot.goal = summarySource(info.goal) }
        if size > offset {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            try handle.seek(toOffset: offset)
            var buf = Data()
            while var chunk = try handle.read(upToCount: 1024 * 512), !chunk.isEmpty {
                if skippingLongLine {
                    if let end = chunk.firstIndex(of:10) {
                        offset += UInt64(end+1)
                        chunk = Data(chunk.dropFirst(end+1))
                        skippingLongLine = false
                    } else {
                        offset += UInt64(chunk.count)
                        continue
                    }
                }
                buf.append(chunk)
                if let end = buf.lastIndex(of: 10) {
                    parse(Data(buf[...end])); offset += UInt64(end + 1); buf = Data(buf.dropFirst(end+1))
                }
                if buf.count > 4_000_000 {
                    offset += UInt64(buf.count)
                    buf = Data(); skippingLongLine = true
                }
            }
        }
        modified = date
        var result = snapshot
        if result.phase == .loading || (result.phase == .active && -result.stamp.timeIntervalSinceNow > 600) { result.phase = .idle }
        return result
    }
}
