import SwiftUI
import AppKit

let iris = Color(red: 0.39, green: 0.35, blue: 0.90)
func elapsed(_ date: Date) -> String {
    let delta = max(0, Int(-date.timeIntervalSinceNow))
    if date == .distantPast { return "" }
    if delta < 60 { return "刚刚" }
    if delta < 3600 { return "\(delta/60) 分钟前" }
    if delta < 86400 { return "\(delta/3600) 小时前" }
    return "\(delta/86400) 天前"
}

struct Card: View {
    var state: Snapshot
    var small = false, pinned = false, manual = false, history = false
    var action: (String) -> Void = { _ in }
    var hover: (Bool) -> Void = { _ in }
    @Environment(\.colorScheme) var scheme
    var dark: Bool { scheme == .dark }
    var accent: Color { dark ? Color(red:0.69, green:0.66, blue:1) : iris }
    var tint: Color {
        switch state.phase {
        case .active: return dark ? .mint : Color(red:0.02,green:0.49,blue:0.38)
        case .halted,.unavailable: return dark ? .orange : Color(red:0.73,green:0.37,blue:0.08)
        case .done: return accent
        default: return .secondary
        }
    }
    var surface: Color { dark ? Color(red:0.118, green:0.122, blue:0.15) : Color(red:0.995, green:0.995, blue:1) }
    var badge: some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(state.phase.rawValue).font(.system(size: 11, weight:.medium))
        }.foregroundStyle(tint).padding(.horizontal,8).padding(.vertical,4).background(tint.opacity(0.095),in: Capsule())
    }
    func icon(_ name: String,_ key: String,_ hint: String, highlighted: Bool = false) -> some View {
        Button { action(key) } label: {
            Image(systemName: name).font(.system(size: 12, weight:.medium))
                .foregroundStyle(highlighted ? accent : Color.secondary)
                .frame(width: 24,height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint)
    }
    var top: some View {
        HStack(spacing: 5) {
            ThreadMark(size: 21)
            Text("ThreadCue").font(.system(size: 14, weight: .semibold, design: .rounded))
            Spacer()
            Button { action(manual ? "auto" : "choose") } label: {
                HStack(spacing: 4) {
                    Image(systemName: manual ? "arrow.uturn.left" : "arrow.triangle.branch")
                    Text(manual ? "恢复跟随" : (state.host ?? "跟随会话")).lineLimit(1)
                    if !manual { Image(systemName: "chevron.down").font(.system(size: 9)) }
                }.font(.system(size:11.5,weight:.medium)).foregroundStyle(manual ? accent : .secondary)
                    .padding(.horizontal,4).frame(height:24).contentShape(Rectangle())
            }.buttonStyle(.plain).help(manual ? "恢复跟随 Codex" : "选择会话或调整设置")
            Divider().frame(height: 12).padding(.horizontal, 2)
            icon(pinned ? "pin.fill" : "pin", "pin", pinned ? "恢复自动收起" : "保持展开", highlighted:pinned)
            icon("chevron.up","fold","收起为状态条")
            icon("xmark","hide","隐藏，可从菜单栏重新显示")
        }
    }
    var compact: some View {
        HStack(spacing: 8) {
            ThreadMark(size: 21)
            Button { action("expand") } label: {
                HStack(spacing: 9) {
                    Text(state.title).font(.system(size:12.5,weight:.medium)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength:0)
                    badge
                    Image(systemName:"chevron.down").font(.system(size:10,weight:.semibold)).foregroundStyle(.secondary)
                }.contentShape(Rectangle()).frame(height:36)
            }.buttonStyle(.plain)
            icon("xmark","hide","隐藏，可从菜单栏重新显示")
        }.padding(.leading,13).padding(.trailing,8).frame(height:44)
    }
    func block(_ name: String, _ text: String, count: Int = 3) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(name).font(.system(size:11.5,weight:.medium)).foregroundStyle(.secondary)
            Text(text).font(.system(size:13)).lineSpacing(3).foregroundStyle(.primary.opacity(0.84))
                .lineLimit(count).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    var context: some View {
        VStack(alignment:.leading,spacing:14) {
            let goal = state.summarizing ? (state.brief?.goal ?? "") : excerpt(state.goal,110)
            let request = state.summarizing ? (state.brief?.request ?? "") : excerpt(state.request)
            let previous = state.summarizing ? (state.brief?.previous ?? "") : excerpt(state.previous,120)
            if state.host != nil && !state.summarizing && ![Phase.loading,.unavailable].contains(state.phase) {
                Button("仅 SSH 读取 · 设置远程摘要…") { action("choose") }
                    .buttonStyle(.plain).font(.system(size:12)).foregroundStyle(accent)
            }
            if !goal.isEmpty || !request.isEmpty {
                block(state.summarizing ? "会话目标" : "会话目标 · 摘录",goal.isEmpty ? request : goal, count: 3)
            }
            if !goal.isEmpty && !request.isEmpty && goal != request { block("这次请求",request, count: 3) }
            if !state.updates.isEmpty {
                Button("离开后新增 \(state.updates.count) 条进展  ›") { action("history") }
                    .buttonStyle(.plain).foregroundStyle(accent).font(.system(size:12))
            } else if !previous.isEmpty && state.phase == .active {
                block("上轮摘要",previous,count:3)
            }
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing:6) {
                    Image(systemName: state.phase == .done ? "checkmark.circle.fill" : "waveform.path.ecg")
                    Text(state.briefFailure != nil ? "摘要生成失败" : (state.briefPending ? "Codex 正在总结" : state.heading))
                    Spacer()
                    Text(elapsed(state.stamp)).font(.system(size:11)).foregroundStyle(.secondary)
                }.font(.system(size:12,weight:.semibold)).foregroundStyle(accent)
                Text(state.detail).font(.system(size:13.5)).lineSpacing(3.5)
                    .lineLimit(6).fixedSize(horizontal:false,vertical:true)
                if state.briefFailure != nil {
                    Button("重新生成摘要") { action("retry") }.buttonStyle(.plain)
                        .foregroundStyle(accent).font(.system(size:12,weight:.medium))
                }
                if !state.action.isEmpty {
                    Text("最近操作 · " + state.action).font(.system(size:11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
                if state.phase == .unavailable {
                    Button(state.host == nil ? "选取本地会话" : "查看连接选项") { action("choose") }
                        .buttonStyle(.plain).font(.system(size:12,weight:.medium)).foregroundStyle(accent)
                }
            }.padding(13).frame(maxWidth:.infinity,alignment:.leading)
                .background(accent.opacity(dark ? 0.10 : 0.065),in: RoundedRectangle(cornerRadius:13,style:.continuous))
        }
    }
    @ViewBuilder var timelineRows: some View {
        if !state.goal.isEmpty && state.goal != state.request { block("最初请求 · 原文",state.goal,count:10) }
        if !state.request.isEmpty { block("本轮请求 · 原文",state.request,count:10) }
        if state.moments.isEmpty { Text("还没有记录到进展").foregroundStyle(.secondary) }
        ForEach(Array(state.moments.indices.reversed()), id:\.self) { i in
            let line = state.moments[i]
            HStack(alignment:.firstTextBaseline, spacing:10) {
                Text(line.time,format:.dateTime.hour().minute()).monospacedDigit().foregroundStyle(accent).font(.system(size:11))
                Text(line.text).font(.system(size:13)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    var timeline: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:15) {
                timelineRows
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,8)
        }.frame(height:250)
    }
    var expanded: some View {
        VStack(alignment:.leading,spacing:15) {
            top
            HStack(alignment:.center,spacing:8) {
                Text(state.title).font(.system(size:17,weight:.semibold)).lineLimit(2)
                Spacer(minLength:0)
                badge.fixedSize()
            }
            if history { timeline } else { context }
            HStack(spacing:5) {
                if state.phase != .unavailable {
                    Image(systemName:"terminal").font(.system(size:11))
                    Text("本轮 \(state.tools) 次工具调用")
                    if state.edits > 0 { Text(" · \(state.edits) 次文件变更") }
                } else { Text("只读模式") }
                Spacer()
                Button { action("history") } label: {
                    HStack(spacing:4) {
                        Text(history ? "返回摘要" : "进展记录")
                        Image(systemName:history ? "arrow.uturn.left" : "chevron.right").font(.system(size:10,weight:.medium))
                    }.foregroundStyle(accent).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(state.phase == .unavailable)
            }.font(.system(size:11.5)).foregroundStyle(.secondary)
        }.padding(.horizontal,18).padding(.top,14).padding(.bottom,16)
    }
    var body: some View {
        Group {
            if small { compact } else { expanded }
        }.frame(width: small ? 290 : 362)
            .fixedSize(horizontal:false,vertical:true)
            .background(surface)
            .background(LinearGradient(colors:[accent.opacity(0.04),.clear],startPoint:.topLeading,endPoint:.bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius:small ? 22 : 20,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:small ? 22 : 20,style:.continuous).strokeBorder(Color.primary.opacity(0.10),lineWidth:1))
            .onHover(perform:hover)
    }
}
