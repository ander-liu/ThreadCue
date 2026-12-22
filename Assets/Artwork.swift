import AppKit
import SwiftUI

// Documentation uses only synthetic content and the real floating card.
private struct Cover: View {
    let mint = Color(red: 0.45, green: 1, blue: 0.85)
    let lilac = Color(red: 0.78, green: 0.74, blue: 1)
    var sample: Snapshot {
        let now = Date()
        let moments = ["复现了切换页面后进度丢失的问题。", "已保存滚动位置。", "正在验证刷新后的恢复行为。"]
        return Snapshot(key: "demo", title: "阅读器 · 记住阅读位置", phase: .active,
            stamp: now, tools: 8, edits: 2,
            moments: moments.map { Moment(time: now, text: $0) },
            brief: Brief(goal: "让读者回到上次读到的段落。", request: "修复刷新页面后跳回开头的问题。",
                         result: "已修复刷新后的位置恢复，正在验证切换章节时能否分别记住进度。", previous: ""),
            since: now.addingTimeInterval(-60))
    }

    var threads: some View {
        Canvas { context, _ in
            for i in 0...36 {
                let n = CGFloat(i)
                var path = Path()
                path.move(to: CGPoint(x: -20, y: 362 + n * 5))
                path.addCurve(to: CGPoint(x: 540, y: 385 - n * 2),
                    control1: CGPoint(x: 230, y: 507 + n * 3),
                    control2: CGPoint(x: 315, y: 274 + n * 6))
                path.addCurve(to: CGPoint(x: 1110, y: 10 + n * 8),
                    control1: CGPoint(x: 772, y: 497 - n * 11),
                    control2: CGPoint(x: 887, y: 50 - n * 3))
                let color = i == 12 ? mint : lilac
                context.stroke(path, with: .color(color.opacity(i == 12 ? 0.92 : 0.2)), lineWidth: i == 12 ? 1.8 : 0.8)
            }
            context.fill(Path(ellipseIn: CGRect(x: 534, y: 355, width: 12, height: 12)), with: .color(mint))
        }
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.51, green: 0.40, blue: 0.99),
                                    Color(red: 0.21, green: 0.16, blue: 0.52),
                                    Color(red: 0.065, green: 0.063, blue: 0.15)],
                           center: UnitPoint(x: 0.81, y: 0.8), startRadius: 10, endRadius: 670)
            threads
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 17) {
                    ThreadMark(size: 78)
                    Text("ThreadCue").font(.system(size: 56, weight: .bold)).tracking(-1)
                }
                Text("Pick up where\nyou left off.")
                    .font(.system(size: 45, weight: .medium)).tracking(-0.6)
                    .foregroundStyle(lilac).padding(.top, 28)
                Text("随时切换，思路不断。").font(.system(size: 20, weight: .medium))
                    .tracking(2).foregroundStyle(.white.opacity(0.87)).padding(.top, 15)
            }.foregroundStyle(.white).frame(width: 470, alignment: .leading).position(x: 313, y: 211)
            Card(state: sample).environment(\.colorScheme, .light)
                .shadow(color: .black.opacity(0.34), radius: 26, y: 15)
                .scaleEffect(1.1).position(x: 785, y: 233)
        }
        .frame(width: 1060, height: 466)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

@main struct Artwork {
    @MainActor static func save<V: View>(_ view: V, _ file: String, scale: CGFloat) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: URL(fileURLWithPath: file))
    }

    @MainActor static func main() throws {
        try save(ThreadMark(size: 512), "Assets/logo.png", scale: 1)
        try save(Cover(), "Assets/cover.png", scale: 1.5)
    }
}
