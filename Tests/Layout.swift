import SwiftUI
import AppKit

// Exercise the card body at both sizes with no access to the user's desktop.
// Scroll containers use AppKit, so this test renders the exact row builder in a static stack.
@main struct LayoutTest {
    @MainActor static func main() throws {
        let sample = Moment(time:Date(),text:"已通过 8 项示例测试，正在核对输出目录。")
        let example = Snapshot(key:"sample",title:"检查生成结果",goal:"检查生成结果",request:"验证导出的六份样例。",message:sample.text,phase:.active,stamp:Date(),tools:4,moments:[sample])
        let live = Card(state:example)
        let rows = ImageRenderer(content:VStack(alignment:.leading,spacing:15) {
            live.timelineRows
        }.padding(14).frame(width:362).background(.white).environment(\.colorScheme,.light))
        rows.scale = 2
        guard let image = rows.cgImage, image.height > 120 else { fatalError("missing progress rows") }
        try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/layout/rows.png"))
        let expanded = ImageRenderer(content:live)
        let folded = ImageRenderer(content:Card(state:example,small:true))
        guard let e = expanded.cgImage,let f = folded.cgImage else { fatalError("render failed") }
        precondition(e.width == 362 && e.height > 200 && f.width == 290 && f.height == 44)
        print("PASS card geometry",e.width,e.height,f.width,f.height)
    }
}
