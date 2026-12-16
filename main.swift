import AppKit
import SwiftUI

@MainActor
final class Model: ObservableObject {
    let lab = ExperimentMonitor()
    @Published var state = Status.connecting
    @Published var tuckedEdge: String?
    @Published var hanging = false
    @Published var pickerOpen = false
    @Published var reaction: Reaction?
    @Published var revealAnchor: UnitPoint = .center
    private var lastSave = Date().timeIntervalSince1970
    func noticeSave(_ timestamp: Double) {
        guard timestamp > lastSave else { return }
        lastSave = timestamp
        reaction = Reaction(.saved)
    }
    @Published var scale = CGFloat(UserDefaults.standard.object(forKey: "owlScale") as? Double ?? 1)
    @Published var perch = Perch.current() {
        didSet { UserDefaults.standard.set(perch.rawValue,forKey:Perch.key) }
    }
    @Published var tuckDelay = TuckTiming.delay() {
        didSet { UserDefaults.standard.set(tuckDelay,forKey:TuckTiming.key) }
    }
    var side: CGFloat { (50 * scale).rounded() }
    var full: NSSize { NSSize(width: 228 + side, height: max(76, side + 14)) }
    func peekSize(_ edge:String) -> NSSize {
        if edge == "top" {
            let width = perch == .stars ? (side * Perch.width / Perch.height).rounded() : side
            return NSSize(width:width,height:side)
        }
        let depth = (side * 46 / 64).rounded()
        return edge == "left" || edge == "right" ? NSSize(width:depth,height:side) : NSSize(width:side,height:depth)
    }
}

struct Card: View {
    @ObservedObject var model: Model
    @State private var gaze: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var right: Bool { model.revealAnchor == .trailing }
    private var alignment: Alignment {
        switch model.revealAnchor {
        case .leading: return .leading
        case .trailing: return .trailing
        case .top: return .top
        case .bottom: return .bottom
        default: return .center
        }
    }
    private var manage: some View {
        ManageButton(opened:model.pickerOpen) {
            (NSApp.delegate as? Companion)?.toggleFromCard()
        }
    }
    private var owlWidth:CGFloat { model.hanging ? model.peekSize("top").width : model.side }
    private var owl: some View {
        Owl(mode:model.state.mode, edge:model.hanging ? "top" : "", gaze:gaze, reaction:model.reaction,perch:model.perch)
            .frame(width:owlWidth,height:model.side)
    }
    private var status: some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:3) {
                let mark = model.state.modelID.map(ModelMark.init)
                let narrow = model.hanging && owlWidth > model.side + 12
                Image(systemName:mark?.symbol ?? "circle.fill").font(.system(size:mark == nil ? 7 : 11))
                    .foregroundStyle(mark?.tint ?? (model.state.mode == .offline ? Theme.apricot : Theme.accent))
                    .symbolEffect(.pulse,isActive:model.state.mode == .busy && !reduced)
                    .shadow(color:Theme.mint.opacity(model.state.mode == .busy ? 0.85 : 0),radius:4)
                    .accessibilityHidden(true)
                if let mark {
                    Text(verbatim:mark.title).font(.system(size:narrow ? 10 : 11,weight:.bold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.middle)
                    Spacer(minLength:0)
                }
                Text("Perch Owl").font(.system(size:mark == nil ? 11 : (narrow ? 9.5 : 10),weight:.bold,design:.rounded))
                    .foregroundStyle(Theme.accent)
                    .fixedSize()
            }
            Text(model.state.title).font(.system(size:14,weight:.semibold))
                .lineLimit(1).minimumScaleFactor(0.82)
            Text(model.state.detail).font(.system(size:11)).foregroundStyle(.primary.opacity(0.82))
                .lineLimit(1).truncationMode(.middle)
        }
        .contentTransition(.opacity)
        .animation(.easeInOut(duration:0.20),value:model.state)
        .frame(maxWidth:.infinity,alignment:.leading)
    }
    private var expanded: some View {
        HStack(spacing:5) {
            if right { manage }
            HStack(spacing:10) {
                if right { desktopInfo; owl } else { owl; desktopInfo }
            }
            .frame(maxHeight:.infinity)
            .overlay(DragRegion())
            if !right { manage }
        }
        .padding(.horizontal,10)
        .frame(width:model.full.width,height:model.full.height)
        .foregroundStyle(.primary)
        .background(CompanionSurface(radius:24))
        .onContinuousHover { phase in
            guard case .active(let point) = phase else { gaze = nil; return }
            let inset = 10 + owlWidth / 2
            let dx = point.x - (right ? model.full.width - inset : inset)
            let dy = point.y - model.full.height / 2
            let distance = max(18, hypot(dx,dy)) * (model.hanging ? -1 : 1)
            gaze = CGPoint(x:dx/distance,y:dy/distance)
        }
        .onDisappear { gaze = nil }
    }
    @ViewBuilder private var desktopInfo: some View {
        if model.state.mode == .busy || model.state.mode == .offline {
            status
        } else {
            ExperimentStrip(lab:model.lab) { status }
        }
    }
    var body: some View {
        ZStack(alignment:alignment) {
            if let edge = model.tuckedEdge {
                let size = model.peekSize(edge)
                Owl(mode:model.state.mode,edge:edge,reaction:model.reaction,perch:model.perch)
                    .frame(width:size.width,height:size.height)
                    .overlay(alignment:.topTrailing) {
                        ExperimentDot(lab:model.lab).allowsHitTesting(false)
                    }
                    .overlay(DragRegion())
                    .transition(.opacity)
            } else {
                expanded.transition(reduced ? .opacity :
                    .opacity.combined(with:.scale(scale:0.78,anchor:model.revealAnchor)))
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:alignment)
        .animation(model.tuckedEdge != nil
                   ? .easeOut(duration:TuckTiming.animationDuration(reduced:reduced))
                   : (reduced ? .easeInOut(duration:0.14) : .spring(duration:0.26,bounce:0.10)),
                   value:model.tuckedEdge)
        .modifier(CompanionAppearance())
    }
}

// Only the owl and status accept drags. The adjacent SwiftUI button owns its
// complete click sequence, including the first click in an inactive window.
private struct DragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> OwlDragView { OwlDragView() }
    func updateNSView(_ view: OwlDragView, context: Context) {}
}

@MainActor
final class DragView: NSHostingView<Card> {
    private var tracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect:.zero, options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(t); tracking=t
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { (NSApp.delegate as? Companion)?.reveal() }
    override func mouseExited(with event: NSEvent) { (NSApp.delegate as? Companion)?.scheduleTuck() }
}

@MainActor
private final class OwlDragView: NSView {
    var down = NSPoint.zero, origin = NSPoint.zero, dragged = false
    override func mouseDown(with event: NSEvent) {
        down=NSEvent.mouseLocation; origin=window?.frame.origin ?? .zero; dragged=false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let app=NSApp.delegate as? Companion else { return }
        let mouse=NSEvent.mouseLocation, dx=mouse.x-down.x, dy=mouse.y-down.y
        guard dragged || hypot(dx,dy)>4 else { return }
        if !dragged && app.picker.isVisible { app.picker.dismiss() }
        dragged=true; app.dragging=true
        window?.setFrameOrigin(.init(x:origin.x+dx,y:origin.y+dy))
    }
    override func mouseUp(with event: NSEvent) {
        guard let app=NSApp.delegate as? Companion else { return }
        if dragged { app.dragging=false; app.snap(); return }
        if event.clickCount == 2 { app.showPicker() }
        else if event.clickCount == 1 {
            if app.model.tuckedEdge != nil {
                app.reveal()
                app.scheduleTuck()
            }
            app.model.reaction = Reaction(.pet)
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let menu = (NSApp.delegate as? Companion)?.makeMenu() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
@MainActor
final class Companion: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model(), monitor = Monitor()
    let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 248, height: 70), styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
    var item: NSStatusItem!
    var polling: Task<Void,Never>?
    let choices = Choices()
    lazy var picker = PickerPanel(root:PickerView(choices:choices,monitor:monitor,mascot:model))
    var full: NSSize { model.full }
    var edge = "", anchor = NSPoint.zero, dragging=false
    var tuckJob: DispatchWorkItem?
    var runner: Task<Void,Never>?
    func applicationDidFinishLaunching(_ note: Notification) {
        NotificationCenter.default.addObserver(self,selector:#selector(languageChanged),
            name:LanguageSettings.changed,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(systemLocaleChanged),
            name:NSLocale.currentLocaleDidChangeNotification,object:nil)
        panel.title = ui("Perch Owl 桌面伙伴")
        panel.identifier = NSUserInterfaceItemIdentifier("PerchOwl")
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .floating; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        let view = DragView(rootView: Card(model: model))
        view.sizingOptions = []
        panel.contentView = view
        picker.delegate = self
        restorePosition()
        panel.orderFrontRegardless()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "eyes", accessibilityDescription: ui("Perch Owl 桌面伙伴"))
        item.menu = makeMenu()
        model.lab.start()
        scheduleTuck()
        let firstLaunch = !UserDefaults.standard.bool(forKey:"didShowWelcome")
        if firstLaunch { UserDefaults.standard.set(true,forKey:"didShowWelcome") }
        if firstLaunch || CommandLine.arguments.contains("--show-experiments") {
            showExperiments()
        } else if CommandLine.arguments.contains("--show-latest-summary") {
            Task { @MainActor in
                await choices.refresh()
                showPicker()
            }
        }
        runner = Task {
            while !Task.isCancelled {
                do {
                    let provider = try APIProfile.load()
                    let input = provider.enabled ? try provider.input(secret: KeyStore.read(provider.credential)) : nil
                    _ = try await Sessions.run(["cycle",String(monitor.port)],input:input)
                } catch {
                    choices.message = ui("摘要服务不可用，请检查设置。")
                }
                try? await Task.sleep(nanoseconds:5_000_000_000)
            }
        }
        polling = Task {
            while !Task.isCancelled {
                var state = await monitor.read()
                let selected = (try? await Sessions.rows("status")) ?? []
                let rows = selected.filter(\.active)
                if let first=rows.first {
                    let last = rows.filter { !$0.saved.isEmpty }.max { $0.last < $1.last }
                    if let last { model.noticeSave(last.last) }
                    if let active=rows.first(where:{ $0.phase.hasSuffix(" 正在总结") || $0.phase=="正在保存" }) {
                        let saving = active.phase == "正在保存"
                        let id = saving ? nil : String(active.phase.dropLast(" 正在总结".count))
                        state=Status(mode:.busy,title:saving ? serviceText(active.phase) : ui("正在总结"),detail:active.title,modelID:id)
                    } else if let blocked=rows.first(where:{ !$0.phase.isEmpty }) {
                        state=Status(mode:.offline,title:blocked.phase,detail:blocked.title)
                    } else if let last, let usage = last.usage {
                        state=Status(mode:.idle,title:ui("上次 ") + tokenText(usage.total),detail:last.title,modelID:usage.model)
                    } else {
                        state=Status(mode:.idle,title:localized("已选 \(rows.count) 个会话","Selected: \(rows.count)"),detail:last.map { ui("最近保存 · ")+$0.title } ?? ui("等待新答复 · ")+first.title)
                    }
                } else if !selected.isEmpty {
                    state=Status(mode:.idle,title:ui("已选会话均已归档"),detail:ui("取消归档后自动恢复摘要"))
                }
                if picker.isVisible && !choices.showExperiments {
                    await choices.refresh()
                    if !choices.backingUp { await choices.loadBackup(monitor) }
                }
                if state != model.state { model.state = state }
                let title = (state.modelID.map { $0 + " · " } ?? "") + state.title
                let labInfo = model.lab.report.map { [$0.primary, $0.attention.map { serviceText($0.note) }].compactMap { $0 } } ?? []
                view.toolTip = (labInfo + [title, state.detail, ui("单击摸摸它 · 双击管理会话 · 拖到屏幕边缘收起")]).joined(separator: "\n")
                item.button?.toolTip = title + " · " + state.detail
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
    }
    @objc private func systemLocaleChanged() {
        LanguageSettings.shared.systemDidChange()
    }
    @objc private func languageChanged() {
        item.menu = makeMenu()
        panel.title = ui("Perch Owl 桌面伙伴")
        picker.title = ui("Perch Owl 会话与设置")
        item.button?.image?.accessibilityDescription = panel.title
    }
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        for (name, action) in [(ui("显示／隐藏小窗"),#selector(toggle)),(ui("移到顶部倒挂"),#selector(hangAtTop)),(ui("移回右下角"),#selector(reset)),(ui("选择摘要会话"),#selector(showPicker)),(ui("设置…"),#selector(showSettings)),(ui("退出桌面伙伴"),#selector(quit))] {
            let entry = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
            entry.target = self
        }
        let experiments = NSMenuItem(title:ui("隔夜实验助手…"),action:#selector(showExperiments),keyEquivalent:"")
        experiments.target = self
        menu.insertItem(experiments,at:1)
        return menu
    }
    func savePosition() {
        UserDefaults.standard.set(NSStringFromPoint(anchor),forKey:"windowOrigin")
        UserDefaults.standard.set(edge,forKey:"dockEdge")
    }
    var screen: NSScreen? {
        let center=NSPoint(x:anchor.x+full.width/2,y:anchor.y+full.height/2)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? panel.screen ?? NSScreen.main
    }
    func layout(tucked:Bool) {
        guard let f=screen?.visibleFrame else { return }
        var r=NSRect(origin:anchor,size:full)
        r.origin.x=min(max(r.minX,f.minX),max(f.minX,f.maxX-r.width))
        r.origin.y=min(max(r.minY,f.minY),max(f.minY,f.maxY-r.height))
        if edge=="left" { r.origin.x=f.minX }
        if edge=="right" { r.origin.x=f.maxX-r.width }
        if edge=="top" { r.origin.y=f.maxY-r.height }
        if edge=="bottom" { r.origin.y=f.minY }
        anchor=r.origin
        if tucked && !edge.isEmpty {
            let side = edge == "left" || edge == "right"
            let size = model.peekSize(edge)
            let x = side ? (edge == "left" ? r.minX : r.maxX - size.width) : r.midX - size.width / 2
            let y = side ? r.midY - size.height / 2 : (edge == "bottom" ? r.minY : r.maxY - size.height)
            r = NSRect(origin: NSPoint(x: x, y: y), size: size)
        }
        model.hanging = edge == "top"
        model.revealAnchor = ["left":UnitPoint.leading, "right":.trailing, "bottom":.bottom, "top":.top][edge] ?? .center
        model.tuckedEdge = tucked && !edge.isEmpty ? edge : nil
        panel.setFrame(r,display:true)
    }
    func resizeOwl() {
        layout(tucked:model.tuckedEdge != nil)
        savePosition()
    }
    func reveal() {
        tuckJob?.cancel()
        if model.tuckedEdge != nil {
            if Date.timeIntervalSinceReferenceDate - (model.reaction?.start ?? -.infinity) > 1.35 {
                model.reaction = Reaction(.hello)
            }
            layout(tucked:false)
        }
    }
    func scheduleTuck() {
        // A second mouse-exit notification must not delay a tuck already in progress.
        guard !edge.isEmpty, model.tuckedEdge == nil else { return }
        tuckJob?.cancel()
        let job=DispatchWorkItem { [weak self] in
            guard let self, !self.edge.isEmpty, !self.dragging, !self.picker.isVisible,
                  !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
            // Shrink the actual hit region only after the edge transition finishes.
            self.model.tuckedEdge = self.edge
            let finish = DispatchWorkItem { [weak self] in
                guard let self, self.model.tuckedEdge != nil, !self.picker.isVisible,
                      !self.dragging else { return }
                if self.panel.frame.contains(NSEvent.mouseLocation) { self.reveal(); return }
                self.layout(tucked:true)
            }
            self.tuckJob = finish
            let duration = TuckTiming.animationDuration(reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            DispatchQueue.main.asyncAfter(deadline:.now()+duration+0.02,execute:finish)
        }
        tuckJob=job
        DispatchQueue.main.asyncAfter(deadline:.now()+model.tuckDelay,execute:job)
    }
    func snap() {
        anchor=panel.frame.origin
        guard let f=screen?.visibleFrame else {return}
        let r=panel.frame
        let distances=[("left",abs(r.minX-f.minX)),("right",abs(r.maxX-f.maxX)),("top",abs(r.maxY-f.maxY)),("bottom",abs(r.minY-f.minY))]
        // A drag past the visible boundary also docks, including on a screen with a Dock.
        if r.minX < f.minX { edge="left" } else if r.maxX > f.maxX { edge="right" }
        else if r.minY < f.minY { edge="bottom" } else if r.maxY > f.maxY { edge="top" }
        else if let near=distances.min(by:{$0.1<$1.1}),near.1<=28 {edge=near.0} else {edge=""}
        model.reaction = Reaction(.land)
        layout(tucked:false); savePosition(); scheduleTuck()
    }
    func restorePosition() {
        let defaults=UserDefaults.standard
        if let v=defaults.string(forKey:"windowOrigin") {
            anchor=NSPointFromString(v)
            if NSScreen.screens.contains(where:{$0.frame.intersects(NSRect(origin:anchor,size:full))}) {
                edge=defaults.string(forKey:"dockEdge") ?? "right"
                layout(tucked:false); savePosition(); scheduleTuck(); return
            }
        }
        reset()
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        restorePosition()
        if picker.isVisible { picker.position(near:panel,edge:edge) }
    }
    @objc func hangAtTop() {
        guard let frame = screen?.visibleFrame else { return }
        tuckJob?.cancel()
        edge = "top"
        anchor = NSPoint(x:(frame.midX-full.width/2).rounded(),y:frame.maxY-full.height)
        model.reaction = Reaction(.land)
        layout(tucked:false)
        savePosition()
        panel.orderFrontRegardless()
        if picker.isVisible { picker.position(near:panel,edge:edge) }
        else { scheduleTuck() }
    }
    @objc func reset() {
        guard let f=NSScreen.screens.first?.visibleFrame else{return}
        edge="right"; anchor=NSPoint(x:f.maxX-full.width,y:f.minY+20)
        layout(tucked:false);savePosition();scheduleTuck()
        if picker.isVisible { picker.position(near:panel,edge:edge) }
    }
    @objc func toggle() {
        if panel.isVisible { picker.dismiss(); panel.orderOut(nil) }
        else { reveal();panel.orderFrontRegardless();scheduleTuck() }
    }
    @objc func showExperiments() {
        choices.reading = nil
        choices.showUsage = false
        choices.showSettings = false
        choices.showExperiments = true
        if !picker.isVisible || picker.dismissing { showPicker() }
    }
    @objc func showSettings() {
        choices.showExperiments = false
        choices.reading = nil
        choices.showUsage = false
        choices.showSettings = true
        if !picker.isVisible || picker.dismissing { showPicker() }
    }
    func toggleFromCard() {
        if let event = NSApp.currentEvent, event.type == .leftMouseUp, event.clickCount > 1 { return }
        showPicker()
    }
    @objc func showPicker() {
        if picker.isVisible && !picker.dismissing { picker.dismiss();return }
        reveal();panel.orderFrontRegardless()
        picker.position(near:panel,edge:edge)
        NSApp.activate(ignoringOtherApps:true)
        model.pickerOpen = true
        picker.present()
        if !choices.showExperiments { Task { await choices.refresh() } }
    }
    func windowDidResignKey(_ notification: Notification) {
        // Menu tracking and app activation can briefly transfer key status.
        // An interaction inside either companion window should never dismiss it.
        let pointer = NSEvent.mouseLocation
        guard !model.lab.selecting, !picker.frame.contains(pointer), !panel.frame.contains(pointer) else { return }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { [weak self] in
            guard let window = self?.picker, window.isVisible, !window.isKeyWindow else { return }
            window.dismiss()
        }
    }
    func windowWillClose(_ notification: Notification) {
        model.pickerOpen = false
        choices.showExperiments = false
        choices.reading = nil
        choices.showUsage = false
        choices.showSettings = false
        scheduleTuck()
    }
    @objc func quit() { NSApp.terminate(nil) }
}
if CommandLine.arguments.contains("--check-install") {
    Task {
        do {
            guard let url = Bundle.main.url(forResource:"status",withExtension:"json") else { throw CocoaError(.fileNoSuchFile) }
            let data = try await Sessions.run([url.path],resource:"projects")
            let report = try JSONDecoder().decode(ExperimentReport.self,from:data)
            guard report.rows.count == 1, report.rows.first?.progress == "12/40" else { throw CocoaError(.fileReadCorruptFile) }
            _ = try await Sessions.run(["--help"])
            print("PASS: Python, session imports and demo 12/40")
            exit(0)
        } catch { print("Install check failed"); exit(1) }
    }
    dispatchMain()
}
if CommandLine.arguments.contains("--status") {
    Task {
        let s = await Monitor().read()
        print(s.title + " / " + s.detail)
        exit(0)
    }
    dispatchMain()
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = Companion()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
