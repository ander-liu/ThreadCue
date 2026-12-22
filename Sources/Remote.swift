import Foundation

/// Remote access is opt-in, restricted to an alias in the current desktop route.
/// The UI thread changes permissions; the reader never waits for a connection.
final class Remote {
    private let lock = NSLock()
    private var hosts = Set<String>()
    private var summaryHosts = Set<String>()
    private var cached: Snapshot?
    private var last = Date.distantPast
    private var connecting = false
    private var generation = 0
    func allowed(_ alias:String) -> Bool { lock.withLock { hosts.contains(alias) } }
    func enable(_ alias:String) { lock.withLock { _ = hosts.insert(alias); last = .distantPast } }
    func allowSummaries(_ alias:String, enabled:Bool) {
        lock.withLock {
            if enabled && hosts.contains(alias) { summaryHosts.insert(alias) }
            else { summaryHosts.remove(alias) }
        }
    }
    func canSummarize(_ route:Route, enabled:Bool) -> Bool {
        guard enabled else { return false }
        if route.host == nil { return true }
        guard let alias = route.ssh else { return false }
        return lock.withLock { hosts.contains(alias) && summaryHosts.contains(alias) }
    }
    func clearSummaries() { lock.withLock { summaryHosts.removeAll() } }
    func clearCache() { lock.withLock { generation += 1; cached = nil; last = .distantPast } }
    func disable(_ alias:String) {
        lock.withLock { hosts.remove(alias); summaryHosts.remove(alias); generation += 1; cached = nil; last = .distantPast }
    }
    func load(_ route:Route) -> Snapshot {
        var empty = Snapshot(key:route.key,title:"远程会话",message:"当前会话不在本机。请从菜单选择一个本地会话。",phase:.unavailable)
        guard let alias = route.ssh else { return empty }
        empty.host = alias
        return lock.withLock {
            guard hosts.contains(alias) else {
                empty.message = "这条会话保存在 \(alias)。如需查看摘要，可从菜单允许本次运行通过 SSH 只读访问。"
                return empty
            }
            if !connecting && (cached?.key != route.key || -last.timeIntervalSinceNow >= 12) {
                connecting = true
                let version = generation
                DispatchQueue.global(qos:.utility).async { [self] in
                    let value = Self.fetch(route, alias)
                    lock.withLock {
                        if version == generation { cached = value; last = Date() }
                        connecting = false
                    }
                }
            }
            if let cached, cached.key == route.key { return cached }
            empty.phase = .loading; empty.message = "正在读取远程会话…"; return empty
        }
    }
    private static func fetch(_ route: Route, _ alias:String) -> Snapshot {
        let result = Snapshot(key:route.key,title:"远程会话",message:"无法读取远程记录。请检查 SSH 连接、Python 3 和远程 Codex 数据目录。",phase:.unavailable,host:alias)
        guard let script = Bundle.main.url(forResource:"remote",withExtension:"py"),
              let input = try? Data(contentsOf:script) else { return result }
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/ssh")
        process.arguments = ["-T","-oBatchMode=yes","-oStrictHostKeyChecking=yes","-oConnectTimeout=5","-oClearAllForwardings=yes","-oForwardAgent=no","-oForwardX11=no","-oUpdateHostKeys=no","--",alias,"python3","-B","-",route.id]
        guard let reply = try? ChildOutput.run(process,input:input,limit:1_500_000,timeout:12),
              reply.status == 0 else { return result }
        return decode(reply.stdout,route:route) ?? result
    }

    static func decode(_ data:Data,route:Route) -> Snapshot? {
        guard let alias = route.ssh,
              let obj = try? JSONSerialization.jsonObject(with:data) as? JSON,
              obj["id"] as? String == route.id.lowercased(),
              let rows = obj["rows"] as? [JSON], let goal = obj["goal"] as? String, rows.count <= 160 else { return nil }
        let thread = ThreadInfo(id:route.id,path:"",name:obj["name"] as? String ?? "",goal:goal)
        let reader = SessionReader()
        reader.snapshot = Snapshot(key:route.key,title:thread.label,goal:summarySource(goal),host:alias)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        for row in rows {
            if let payload = row["payload"] as? JSON, let stamp = row["timestamp"] as? String {
                reader.snapshot.consume(payload, at:iso.date(from:stamp) ?? .distantPast)
            }
        }
        var result = reader.snapshot
        if result.phase == .loading || (result.phase == .active && -result.stamp.timeIntervalSinceNow > 600) { result.phase = .idle }
        return result
    }
}
