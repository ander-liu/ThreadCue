import SwiftUI

/// A single thread draws a T, then curls back toward the cue.
struct ThreadGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: 19, y: 34))
        p.addCurve(to: .init(x: 78, y: 24), control1: .init(x: 34, y: 18), control2: .init(x: 60, y: 33))
        p.addCurve(to: .init(x: 41, y: 65), control1: .init(x: 62, y: 31), control2: .init(x: 43, y: 48))
        p.addCurve(to: .init(x: 62, y: 72), control1: .init(x: 39, y: 79), control2: .init(x: 52, y: 81))
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 100, y: rect.height / 100))
    }
}

struct ThreadMark: View {
    var size: CGFloat
    var template = false
    var body: some View {
        let tile = RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
        ZStack {
            if !template {
                tile.fill(LinearGradient(colors: [
                    Color(red: 0.61, green: 0.55, blue: 1),
                    Color(red: 0.39, green: 0.29, blue: 0.96),
                    Color(red: 0.21, green: 0.15, blue: 0.70)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                tile.strokeBorder(.white.opacity(0.30), lineWidth: size * 0.009)
            }
            ThreadGlyph()
                .stroke(template ? Color.black : .white,
                        style: StrokeStyle(lineWidth: size * 0.111, lineCap: .round, lineJoin: .round))
            Circle().fill(template ? Color.black : Color(red: 0.42, green: 1, blue: 0.83))
                .frame(width: size * 0.18, height: size * 0.18)
                .offset(x: size * 0.245, y: size * 0.047)
        }.frame(width: size, height: size)
    }
}
