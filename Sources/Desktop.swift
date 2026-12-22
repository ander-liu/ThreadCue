import AppKit
import SwiftUI

final class ThreadCuePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
func codexBounds(_ pid: pid_t) -> CGRect? {
    guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else { return nil }
    for w in windows where w[kCGWindowOwnerPID as String] as? Int32 == pid && w[kCGWindowLayer as String] as? Int == 0 {
        guard let b = w[kCGWindowBounds as String] as? NSDictionary,
              var rect = CGRect(dictionaryRepresentation:b), rect.width > 400, rect.height > 320 else { continue }
        rect.origin.y = (NSScreen.screens.first?.frame.height ?? 0) - rect.maxY
        return rect
    }
    return nil
}

final class Desktop: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = Store()
    let queue = DispatchQueue(label:"app.threadcue.reader",qos:.userInitiated)
    let reader = SessionReader()
    let remote = Remote()
    let briefs = BriefEngine()
    var aiEnabled: Bool {
        get { UserDefaults.standard.bool(forKey:"useCodexBrief") }
        set { UserDefaults.standard.set(newValue,forKey:"useCodexBrief") }
    }
    let panel = ThreadCuePanel(contentRect:.zero, styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let view = NSHostingView(rootView:Card(state:Snapshot()))
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var timer: Timer?
    var shown = Snapshot(), overrideRoute: Route?, seen = [String:Date]()
    var pinned = false, small = false, history = false, hidden = false, hovered = false
    var accessRevision = 0
    var busy = false, inMenu = false, placing = false, needsRender = true
    var anchor: CGPoint?, base: CGPoint?, offset = CGPoint.zero
    var lastPaint = Date.distantPast, deadline = Date.distantFuture, revealUntil = Date.distantPast
    var front = false
    var autoHide: Bool { !UserDefaults.standard.bool(forKey:"allApps") }
    var host: NSRunningApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication, ["com.openai.codex","com.openai.chat"].contains(app.bundleIdentifier ?? "") else { return nil }
        return app
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let mark = ImageRenderer(content: ThreadMark(size: 22, template: true))
        mark.scale = 2
        if let image = mark.nsImage {
            image.isTemplate = true
            image.accessibilityDescription = "ThreadCue"
            status.button?.image = image
        } else {
            status.button?.title = "T"
        }
        status.button?.target = self; status.button?.action = #selector(menuClick)
        panel.isFloatingPanel = true; panel.level = .floating; panel.isOpaque = false
        panel.backgroundColor = .clear; panel.hasShadow = true; panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isReleasedWhenClosed = false
        view.sizingOptions = []; panel.contentView = view; panel.delegate = self
        pinned = UserDefaults.standard.bool(forKey:"pinned")
        offset = CGPoint(x:UserDefaults.standard.double(forKey:"dx"),y:UserDefaults.standard.double(forKey:"dy"))
        timer = Timer.scheduledTimer(withTimeInterval:0.75,repeats:true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 0.12
        tick()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool { show(); return false }
    func show() {
        hidden = false; small = false; history = false; needsRender = true
        revealUntil = Date().addingTimeInterval(18); resetDeadline(); tick()
    }
    func resetDeadline() { deadline = Date().addingTimeInterval(13) }
    func windowDidMove(_ notification:Notification) {
        guard !placing, let base, panel.isVisible, NSEvent.pressedMouseButtons & 1 != 0 else { return }
        offset = CGPoint(x:panel.frame.maxX - base.x,y:panel.frame.maxY - base.y)
        UserDefaults.standard.set(offset.x,forKey:"dx"); UserDefaults.standard.set(offset.y,forKey:"dy")
        resetDeadline()
    }
    func position(_ app: NSRunningApplication?, _ size: CGSize) {
        let rect = app.flatMap { codexBounds($0.processIdentifier) }
        guard let screen = NSScreen.screens.max(by:{ s1,s2 in
            guard let rect else { return s2 == NSScreen.main }
            return s1.frame.intersection(rect).area < s2.frame.intersection(rect).area
        }) else { return }
        let safe = screen.visibleFrame.insetBy(dx:10,dy:10)
        let target = rect ?? safe
        let pt = CGPoint(x:target.maxX-18, y:target.maxY-(rect == nil ? 12 : 63))
        base = pt
        let x = min(safe.maxX-size.width,max(safe.minX,pt.x+offset.x-size.width))
        let y = min(safe.maxY-size.height,max(safe.minY,pt.y+offset.y-size.height))
        let newFrame = CGRect(origin:CGPoint(x:x.rounded(),y:y.rounded()),size:size)
        if panel.frame != newFrame {
            placing = true; panel.setFrame(newFrame,display:true); panel.invalidateShadow(); placing = false
        }
    }
    func render() {
        let card = Card(state:shown,small:small,pinned:pinned,manual:overrideRoute != nil,history:history,
                        action:{ [weak self] in self?.act($0) },hover:{ [weak self] on in
            self?.hovered = on
            if !on { self?.resetDeadline() }
        })
        view.rootView = card
        let size = NSHostingView(rootView:card).fittingSize
        position(host,CGSize(width:ceil(size.width),height:ceil(size.height)))
        lastPaint = Date(); needsRender = false
    }
    func state(_ route: Route?) -> Snapshot {
        guard let r = route else {
            return Snapshot(key:"-",title:"等待选择会话", message:"打开一个 Codex 会话，或恢复跟随。无法确认账号时，手动选择的会话会暂停显示。",phase:.unavailable)
        }
        if r.host != nil { reader.clear(); return remote.load(r) }
        if let info = store.records(id:r.id).first, let value = try? reader.read(info,root:store.root) { return value }
        return Snapshot(key:r.key,title:"暂无会话记录", message:"还没有读到这个会话的本地记录。你可以继续等待，或手动选择会话。",phase:.unavailable)
    }
    func clearVisibleContent() {
        accessRevision += 1
        panel.orderOut(nil)
        shown = Snapshot()
        view.rootView = Card(state:shown)
        front = false
        briefs.suspend()
        remote.clearCache()
        queue.async { [reader] in reader.clear() }
    }

    func tick() {
        guard !inMenu else { return }
        let app = host
        let visible = !hidden && (app != nil || !autoHide || overrideRoute != nil || revealUntil > Date())
        if !visible {
            if front || panel.isVisible { seen[shown.key] = Date(); clearVisibleContent() }
            return
        }
        if !pinned && !small && !history && !hovered && !shown.briefPending && deadline < Date() {
            small = true; needsRender = true
        }
        if !busy {
            busy = true
            let manual = overrideRoute, revision = accessRevision
            queue.async { [self] in
                let route: Route?
                if let manual { route = store.permitsManual(manual) ? manual : nil }
                else { route = store.current() }
                let result = state(route)
                let unchanged: Bool
                if let manual { unchanged = route == nil || store.permitsManual(manual) }
                else { unchanged = route == store.current() }
                DispatchQueue.main.async { [self] in
                    busy = false
                    guard unchanged, revision == accessRevision, !hidden, !inMenu, manual == overrideRoute, host != nil || !autoHide || manual != nil || revealUntil > Date() else { return }
                    var next = result
                    if !front || next.key != shown.key {
                        if front { seen[shown.key] = Date() }
                        next.since = seen[next.key]
                        small = false; history = false; resetDeadline(); needsRender = true
                    } else { next.since = shown.since }
                    front = true
                    if let route, next.key == route.key, remote.canSummarize(route,enabled:aiEnabled) {
                        briefs.apply(to:&next,allowNew:!small && !history)
                        if shown.briefPending && !next.briefPending { resetDeadline() }
                    } else { briefs.suspend() }
                    if shown != next { shown = next; needsRender = true }
                    if needsRender || -lastPaint.timeIntervalSinceNow > 30 { render() }
                    if !panel.isVisible { panel.orderFrontRegardless() }
                }
            }
        }
        if panel.isVisible && NSEvent.pressedMouseButtons == 0 { position(app,panel.frame.size) }
    }
    func act(_ key:String) {
        resetDeadline()
        switch key {
        case "pin": pinned.toggle(); UserDefaults.standard.set(pinned,forKey:"pinned")
        case "retry": briefs.retry(); show(); return
        case "expand": small = false
        case "fold": small = true; history = false
        case "history": history.toggle()
        case "hide": hidden = true; seen[shown.key] = Date(); clearVisibleContent(); return
        case "auto": overrideRoute = nil; clearVisibleContent(); show(); return
        case "choose": openMenu(false); return
        default: return
        }
        render()
    }
    @objc func menuClick() { openMenu(true) }
    func openMenu(_ fromBar:Bool) {
        inMenu = true
        let menu = NSMenu()
        func add(_ title:String,_ key:String,_ checked:Bool = false) {
            let item = NSMenuItem(title:title,action:#selector(choose(_:)),keyEquivalent:"")
            item.target = self; item.representedObject = key
            if checked { item.state = .on }
            menu.addItem(item)
        }
        add("显示并展开 ThreadCue","show")
        if panel.isVisible { add("隐藏悬浮窗","hide") }
        add("跟随 Codex 当前会话","auto",overrideRoute == nil)
        add("切到其他应用时仍显示","all",!autoHide)
        add("保持展开","pin",pinned)
        add("重置悬浮窗位置","reset")
        menu.addItem(.separator())
        add("使用 Codex 生成摘要","brief",aiEnabled)
        if shown.summarizing { add("重新生成本轮摘要","retry") }
        if let route = store.current(), let alias = route.ssh, overrideRoute == nil {
            add(remote.allowed(alias) ? "停止读取 \(alias)" : "允许只读连接 \(alias)…","ssh:"+alias)
            if remote.allowed(alias) && aiEnabled {
                add("允许此主机使用 Codex 摘要","send:"+alias,remote.canSummarize(route,enabled:true))
            }
        }
        menu.addItem(.separator())
        let recent = NSMenu()
        for info in store.records() {
            let item = NSMenuItem(title:String(info.label.prefix(32)),action:#selector(choose(_:)),keyEquivalent:"")
            item.target = self; item.representedObject = "id:"+info.id
            if overrideRoute?.id == info.id { item.state = .on }
            recent.addItem(item)
        }
        let list = NSMenuItem(title:"同账号本地会话",action:nil,keyEquivalent:""); list.submenu = recent; menu.addItem(list)
        menu.addItem(.separator()); add("退出 ThreadCue","quit")
        if fromBar, let b = status.button { menu.popUp(positioning:nil,at:NSPoint(x:0,y:b.bounds.maxY+4),in:b) }
        else { menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil) }
        inMenu = false; hovered = false; resetDeadline(); tick()
    }
    @objc func choose(_ item:NSMenuItem) {
        guard let key = item.representedObject as? String else { return }
        switch key {
        case "show": show()
        case "quit": NSApp.terminate(nil)
        case "brief":
            if !aiEnabled {
                let alert = NSAlert()
                alert.messageText = "启用 Codex 摘要？"
                alert.informativeText = "停留在展开的本地会话时，ThreadCue 会把标题、最初目标、本轮请求、上轮和当前回复片段发给已登录的 Codex 临时会话，并消耗额度。可能包含敏感内容。每台 SSH 主机需另行授权。"
                alert.addButton(withTitle:"启用"); alert.addButton(withTitle:"取消")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
            aiEnabled.toggle(); remote.clearSummaries(); briefs.reset(); clearVisibleContent(); show()
        case "reset": offset = .zero; ["dx","dy"].forEach { UserDefaults.standard.removeObject(forKey:$0) }; show()
        case "all": UserDefaults.standard.set(autoHide,forKey:"allApps"); show()
        case let k where k.hasPrefix("id:"): overrideRoute = Route("/local/"+String(k.dropFirst(3))); clearVisibleContent(); show()
        case let k where k.hasPrefix("send:"):
            let alias = String(k.dropFirst(5))
            guard let route = store.current(), route.ssh == alias, remote.allowed(alias), aiEnabled else { return }
            let enable = !remote.canSummarize(route,enabled:true)
            if enable {
                let alert = NSAlert()
                alert.messageText = "允许将 \(alias) 的会话片段发送给 Codex？"
                alert.informativeText = "本次运行期间，查看该主机上的会话会自动提交标题、目标、本轮请求和回复片段，由本机登录的 Codex 在线总结并消耗额度。请先确认你有权提交这些内容。"
                alert.addButton(withTitle:"允许本次运行"); alert.addButton(withTitle:"取消")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
            remote.allowSummaries(alias,enabled:enable)
            briefs.reset(); clearVisibleContent(); show()
        case let k where k.hasPrefix("ssh:"):
            let alias = String(k.dropFirst(4))
            guard store.current()?.ssh == alias else { return }
            if remote.allowed(alias) { remote.disable(alias) }
            else {
                let alert = NSAlert(); alert.messageText = "只读访问 \(alias) 上的 Codex 会话？"
                alert.informativeText = "仅在查看该主机的会话时，使用系统 SSH 配置运行只读 Python 脚本。标题、初始目标、最近两轮消息片段和操作类型会传回这台 Mac。默认不转交 Codex，在线摘要需另行授权。退出后授权失效。"
                alert.addButton(withTitle:"允许本次运行"); alert.addButton(withTitle:"取消")
                if alert.runModal() == .alertFirstButtonReturn { remote.enable(alias) }
            }
            briefs.reset(); clearVisibleContent(); show()
        default: act(key)
        }
    }
}
extension CGRect { var area: CGFloat { isNull ? 0 : width * height } }
