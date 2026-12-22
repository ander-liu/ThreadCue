import Foundation
import SQLite3

@main struct Tests {
    static func main() throws {
        let id = "11111111-1111-1111-1111-111111111111"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("threadcue-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at:dir.appendingPathComponent("sessions"),withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        func sql(_ file:String,_ q:String) {
            var db: OpaquePointer?
            precondition(sqlite3_open(dir.appendingPathComponent(file).path,&db) == SQLITE_OK)
            defer { sqlite3_close(db) }
            precondition(sqlite3_exec(db,q,nil,nil,nil)==SQLITE_OK)
        }
        let file = dir.appendingPathComponent("sessions/rollout-\(id).jsonl")
        let store = Store(root:dir)
        let meta = ".codex-global-state.sqlite"
        sql(meta,"CREATE TABLE settings(key TEXT,value TEXT);INSERT INTO settings VALUES('desktop-last-route-v1','\"/local/\(id)\"');")
        precondition(store.current()?.id == id)
        sql(meta,"UPDATE settings SET value='{\"route\":\"/local/\(id)?hostId=remote-ssh-discovered%3Awork\"}'")
        precondition(store.current()?.ssh == "work")
        precondition(Route("/local/\(id)?hostId=remote-ssh-discovered%3A-x")?.ssh == nil)
        precondition(Route("/local/\(id)?hostId=local&hostId=other") == nil)
        precondition(Route("/local/\(id)?hostId=") == nil)
        precondition(Route("/local/unknown/\(id)") == nil)
        let remote = Remote()
        let remoteRoute = store.current()!
        let localRoute = Route("/local/\(id)")!
        precondition(remote.canSummarize(localRoute,enabled:true))
        precondition(!remote.canSummarize(localRoute,enabled:false))
        remote.allowSummaries("work",enabled:true)
        precondition(!remote.canSummarize(remoteRoute,enabled:true))
        remote.enable("work")
        precondition(!remote.canSummarize(remoteRoute,enabled:true))
        remote.allowSummaries("work",enabled:true)
        precondition(remote.canSummarize(remoteRoute,enabled:true))
        precondition(!remote.canSummarize(remoteRoute,enabled:false))
        remote.disable("work")
        remote.enable("work")
        precondition(!remote.canSummarize(remoteRoute,enabled:true))
        let response:JSON = ["id":id,"name":"Demo","goal":"汇总进度","rows":[
            ["timestamp":"2025-01-01T00:00:00.000Z","payload":["type":"task_started"]],
            ["timestamp":"2025-01-01T00:00:01.000Z","payload":["type":"user_message","message":"请求"]],
            ["timestamp":"2025-01-01T00:00:02.000Z","payload":["type":"task_complete","last_agent_message":"结果"]]
        ]]
        let rawResponse = try JSONSerialization.data(withJSONObject:response)
        let remoteSnapshot = Remote.decode(rawResponse,route:remoteRoute)!
        precondition(remoteSnapshot.key == remoteRoute.key && remoteSnapshot.request == "请求" && remoteSnapshot.message == "结果")
        precondition(Remote.decode(rawResponse,route:localRoute) == nil)
        var wrong = response
        wrong["id"] = UUID().uuidString
        let wrongResponse = try JSONSerialization.data(withJSONObject:wrong)
        precondition(Remote.decode(wrongResponse,route:remoteRoute) == nil)
        sql(meta,"DELETE FROM settings")
        precondition(store.current() == nil)
        sql("state_5.sqlite","CREATE TABLE threads(id TEXT,rollout_path TEXT,name TEXT,title TEXT);INSERT INTO threads VALUES('\(id)','\(file.path)','20261220-ThreadCue-测试','目标');")
        sql(meta,"INSERT INTO settings VALUES('desktop-last-route-v1','\"/local/\(id)\"')")
        sql("state_5.sqlite","""
            ALTER TABLE threads ADD COLUMN creator_account_id TEXT DEFAULT 'first';
            ALTER TABLE threads ADD COLUMN creator_user_id TEXT DEFAULT 'person';
            ALTER TABLE threads ADD COLUMN source TEXT DEFAULT 'vscode';
            ALTER TABLE threads ADD COLUMN attached_thread_parent_id TEXT;
            ALTER TABLE threads ADD COLUMN updated_at_ms INTEGER DEFAULT 1;
            ALTER TABLE threads ADD COLUMN archived INTEGER DEFAULT 0;
            INSERT INTO threads(id,name,creator_account_id) VALUES ('other','hidden','second');
            INSERT INTO threads(id,name,archived) VALUES ('archive','archive',1);
            """)
        precondition(store.permitsManual(localRoute) && store.records().map(\.id) == [id])
        precondition(store.records(id:"archive").isEmpty)
        let info = store.records(id:id).first!
        precondition(info.label == "ThreadCue · 测试")
        func row(_ payload:JSON) throws -> Data {
            var data = try JSONSerialization.data(withJSONObject:["type":"event_msg","timestamp":"2026-12-22T06:55:00.123Z","payload":payload],options:[.sortedKeys])
            data.append(10); return data
        }
        var data = try row(["type":"task_started"])
        data += try row(["type":"item_completed","item":["type":"UserMessage","content":[["text":"测试请求"]]]])
        data += try row(["type":"item_completed","item":["type":"AgentMessage","content":[["text":"正在**核对**"]]]])
        data += try row(["type":"item_completed","item":["type":"CommandExecution","command":"pytest","aggregated_output":"DO NOT SHOW"]])
        data += try row(["type":"item_completed","item":["type":"Reasoning","content":[["text":"DO NOT SHOW"]]]])
        try data.write(to:file)
        let reader = SessionReader()
        let first = try reader.read(info,root:dir)
        precondition(first.message=="正在核对" && first.request == "测试请求" && first.tools == 1 && first.action == "运行测试")
        let end = try row(["type":"task_complete","last_agent_message":"测试通过"])
        let f = try FileHandle(forWritingTo:file); try f.seekToEnd()
        try f.write(contentsOf:end.prefix(20))
        let second = try reader.read(info,root:dir)
        precondition(first == second)
        try f.write(contentsOf:end.dropFirst(20))
        var finished = try reader.read(info,root:dir)
        finished.since = finished.stamp.addingTimeInterval(-1)
        precondition(finished.phase == .done && finished.message == "测试通过" && finished.updates.count == 2)
        try f.write(contentsOf:row(["type":"task_started"]) + row(["type":"turn_aborted"]))
        try f.close()
        let stopped = try reader.read(info,root:dir)
        precondition(stopped.previous=="测试通过" && stopped.phase == .halted && stopped.tools == 0)
        precondition(excerpt("看[测试](file:///tmp/test)\n\u{60}\u{60}\u{60}swift\n秘密\n\u{60}\u{60}\u{60}")=="看测试")
        print("PASS route, SSH alias, incremental read, incomplete JSON, summaries, activity, interruption, updates")
    }
}
