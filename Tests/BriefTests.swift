import Foundation

@main struct BriefTests {
    static func main() throws {
        var snapshot = Snapshot(key:"a",title:"迭代",goal:"找出回归问题",request:"继续检查",previous:"初步确认了原因",message:"已通过 3 个测试，仍有 1 个失败。",phase:.done)
        var clarified = snapshot
        clarified.consume(["type":"item_completed","item":["type":"UserMessage","content":[["text":#"<send_user_message_question_reply>[{"answer":"用本地数据"}]</send_user_message_question_reply>"#]]]],at:Date())
        precondition(clarified.request == "继续检查 补充选择：用本地数据" && clarified.phase == .active)
        let input = BriefInput(snapshot)
        let encoded = Brief(goal:"排查回归测试失败的原因",request:"复测并确认结果",result:"3 项通过，1 项仍失败。",previous:"已初步定位原因")
        // Exercise the actual process, schema, stdin, stdout and cleanup path
        // without depending on the user's installed model during offline tests.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:dir) }
        let tool = dir.appendingPathComponent("fixture")
        let script = """
        #!/bin/sh
        set -eu
        case "$*" in
          *"--ephemeral"*"--sandbox read-only"*"--output-schema"*) ;;
          *) exit 4 ;;
        esac
        test -f "\(FileManager.default.currentDirectoryPath)/brief.schema.json"
        test ! -e diagnostic
        grep -q '继续检查'
        printf 'test note' >&2
        echo '\(String(decoding:try JSONEncoder().encode(encoded),as:UTF8.self))'
        """
        try script.write(to:tool,atomically:true,encoding:.utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:tool.path)
        let runner = CodexBrief(schema:URL(fileURLWithPath:"brief.schema.json"),binary:tool)
        let received = try runner.generate(input)
        precondition(received == encoded)
        let child = Process()
        child.executableURL = URL(fileURLWithPath:"/usr/bin/printf")
        child.arguments = ["123456789"]
        do {
            _ = try ChildOutput.run(child,input:Data(),limit:3,timeout:2)
            fatalError("accepted oversized output")
        } catch BriefError.invalid {}
        let decoded = try input.decode(JSONEncoder().encode(encoded))
        precondition(decoded == encoded)
        let str = summarySource("请总结。\n```txt\nPRIVATE\n```\napi_key=PRIVATE\nhttps://example.com/PRIVATE")
        precondition(!str.contains("PRIVATE") && !str.contains("example.com"))
        precondition(summarySource(String(repeating:"原文",count:1400)+"未通过").hasSuffix("未通过"))
        var privateSample = snapshot
        privateSample.host = "host-private"
        privateSample.request = "user@example.invalid 192.0.2.4 /home/anonymous/private"
        privateSample.message = "access_token=private"
        let prompt = String(decoding:BriefInput(privateSample).prompt,as:UTF8.self)
        precondition(!prompt.contains("private") && !prompt.contains("@") && !prompt.contains("192.0.2.4"))
        var count = 0
        let engine = BriefEngine { data in
            count += 1
            if data.request == "fail" { throw BriefError.login }
            return Brief(goal:encoded.goal,request:encoded.request,result:data.title+" 已检查",previous:encoded.previous)
        }
        let begin = Date()
        func step(_ raw:Snapshot, _ second:Double) -> Snapshot {
            var copy = raw
            engine.apply(to:&copy,now:begin.addingTimeInterval(second))
            return copy
        }
        func finish() { RunLoop.current.run(until:Date().addingTimeInterval(0.08)) }
        precondition(step(snapshot,0).briefPending && count == 0)
        _ = step(snapshot,2)
        var other = snapshot
        other.key = "b"; other.title = "另一个项目"
        _ = step(other,2.1)
        finish()
        precondition(step(other,2.2).brief == nil && count == 1)
        _ = step(other,4); finish()
        precondition(step(other,5).detail == "另一个项目 已检查")
        precondition(step(snapshot,6).detail == "迭代 已检查" && count == 2)
        snapshot.tools += 2
        precondition(step(snapshot,7).brief != nil && count == 2)
        snapshot.request = "fail"
        _ = step(snapshot,8); _ = step(snapshot,10); finish()
        let error = step(snapshot,11)
        precondition(error.briefFailure == .login && !error.detail.contains("测试"))
        _ = step(snapshot,20)
        precondition(count == 3)
        engine.retry(); _ = step(snapshot,21); finish()
        precondition(count == 4)
        engine.reset()
        snapshot.phase = .active; snapshot.request = "继续"
        _ = step(snapshot,22); _ = step(snapshot,24); finish()
        snapshot.message = "处理中"
        let active = step(snapshot,25)
        precondition(active.brief?.goal == encoded.goal && active.brief?.result == "" && count == 5)
        snapshot.phase = .done
        _ = step(snapshot,26); _ = step(snapshot,28); finish()
        precondition(step(snapshot,29).brief != nil && count == 6)
        print("PASS structured summaries, redaction, cache isolation, no stale results, retry, final refresh")
    }
}
