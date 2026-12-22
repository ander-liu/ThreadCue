import Foundation

/// Drain both streams concurrently. Prompts and diagnostics never go to a ThreadCue log file.
struct ChildOutput {
    let stdout: Data
    let stderr: Data
    let status: Int32

    private final class Capture: @unchecked Sendable {
        var bytes = Data()
        var overflow = false
        func drain(_ handle: FileHandle, limit: Int, stop: (() -> Void)? = nil) {
            while true {
                let data = handle.availableData
                if data.isEmpty { return }
                let room = limit - bytes.count
                bytes.append(data.prefix(room))
                if data.count > room && !overflow {
                    overflow = true
                    stop?()
                }
            }
        }
    }

    static func run(_ process: Process, input: Data, limit: Int, timeout: TimeInterval) throws -> ChildOutput {
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        let out = Capture(), err = Capture()
        let group = DispatchGroup()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let queue = DispatchQueue.global(qos:.utility)
        queue.async(group:group) {
            out.drain(stdout.fileHandleForReading,limit:limit) {
                if process.isRunning { process.terminate() }
            }
        }
        queue.async(group:group) {
            err.drain(stderr.fileHandleForReading,limit:32_768)
        }
        queue.async(group:group) {
            defer { try? stdin.fileHandleForWriting.close() }
            try? stdin.fileHandleForWriting.write(contentsOf:input)
        }
        queue.async(group:group) { process.waitUntilExit() }
        if group.wait(timeout:.now()+timeout) == .timedOut {
            if process.isRunning { process.terminate() }
            throw BriefError.timeout
        }
        guard !out.overflow else { throw BriefError.invalid }
        return ChildOutput(stdout:out.bytes,stderr:err.bytes,status:process.terminationStatus)
    }
}
