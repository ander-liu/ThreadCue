import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        ThreadMark(size: 824)
            .shadow(color: .black.opacity(0.22), radius: 18, y: 16)
            .frame(width: 1024, height: 1024)
    }
}

@main struct IconBuilder {
    static func record(_ type: String, _ body: Data) -> Data {
        var length = UInt32(body.count + 8).bigEndian
        return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + body
    }

    @MainActor static func main() throws {
        let renderer = ImageRenderer(content: Icon())
        let types = ["icp4","ic11","icp5","ic12","ic07","ic13","ic08","ic14","ic09","ic10"]
        var content = Data()
        for (i, type) in types.enumerated() {
            let n = [16,32,128,256,512][i / 2]
            renderer.scale = CGFloat(n * (1 + i % 2)) / 1024
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.fileWriteUnknown) }
            content += record(type, png)
        }
        let output = URL(fileURLWithPath: "ThreadCue.app/Contents/Resources/ThreadCue.icns")
        try record("icns", content).write(to: output)
    }
}
