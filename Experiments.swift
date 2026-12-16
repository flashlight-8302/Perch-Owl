import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ExperimentRow: Identifiable, Decodable, Equatable {
    let id, title, folder, unit, kind, note, action: String
    let done, total: Int?
    let updated: Double?
    let details: [String]
    let project: String
    let sources: [String]

    var progress: String {
        guard let done else { return badge }
        return total.map { "\(done)/\($0)" } ?? "\(done) \(serviceText(unit))"
    }
    var badge: String {
        switch kind {
        case "done": return ui("已完成")
        case "error": return ui("异常")
        case "stale": return ui("更新超时")
        case "running": return ui("运行中")
        case "waiting": return ui("等待中")
        case "stopped": return ui("已停止")
        case "partial": return ui("未完成")
        case "snapshot": return ui("本地快照")
        case "preview": return ui("仅预演")
        case "pending": return ui("待核对")
        default: return ui("待核实")
        }
    }
    var urgent: Bool { ["error","stale","unknown"].contains(kind) }
    var needsReview: Bool { urgent || ["pending","waiting","partial"].contains(kind) }
    var priority: Int {
        if urgent { return 0 }
        if kind == "running" { return 1 }
        if needsReview { return 2 }
        if kind == "preview" { return 3 }
        if kind == "done" { return 4 }
        if kind == "stopped" { return 5 }
        return 6
    }
    var compact: String {
        let name = title.replacingOccurrences(of:" · ",with:" ")
        let state = badge
        return name + (done == nil || total == nil ? "" : " " + progress) + " · " + state
    }
    var color: Color {
        if urgent { return .red }
        switch kind {
        case "done": return Theme.accent
        case "running": return .blue
        case "stopped","snapshot": return .secondary
        case "preview": return .indigo
        default: return .orange
        }
    }
    var icon: String {
        if urgent { return "exclamationmark.triangle.fill" }
        switch kind {
        case "done": return "checkmark.circle.fill"
        case "running": return "waveform.path.ecg"
        case "stopped": return "pause.circle.fill"
        case "snapshot": return "doc.text"
        case "preview": return "testtube.2"
        default: return "clock.fill"
        }
    }
    var updatedText: String {
        guard let updated else { return ui("更新时间未知") }
        return Date(timeIntervalSince1970:updated).formatted(.dateTime.locale(LanguageSettings.shared.locale).month(.twoDigits).day(.twoDigits).hour().minute().second())
    }
}

struct ExperimentReport: Decodable {
    let checked: Double
    let rows: [ExperimentRow]
    var checkedText: String {
        Date(timeIntervalSince1970:checked).formatted(.dateTime.locale(LanguageSettings.shared.locale).hour().minute().second())
    }
    var primary: String {
        let liveRows = rows.filter { $0.kind == "running" }
        if liveRows.count>1 {
            return liveRows.prefix(2).map { row in
                let label = row.title.split(separator:" ").first ?? ""
                if let done=row.done, let total=row.total, total>0 {
                    return String(label) + " " + String(format:"%.1f%%",100.0*Double(done)/Double(total))
                }
                return String(label)
            }.joined(separator:" · ")
        }
        if let live = rows.first(where:{ $0.kind == "running" }) {
            return live.title + " " + live.progress
        }
        return rows.isEmpty ? ui("添加实验以开始监控") : localized("\(rows.count) 项记录", "Runs: \(rows.count)")
    }
    var projects: [String] {
        var seen = Set<String>()
        return rows.filter { seen.insert($0.project).inserted }.map(\.project)
    }
    func filtered(_ project:String, _ mode:String) -> Self {
        let subset = rows.filter { row in
            (project.isEmpty || row.project == project) &&
            (mode == "all" || (mode == "live" && row.kind == "running") ||
                (mode == "issues" && row.needsReview) ||
                (mode == "history" && row.priority >= 3))
        }.sorted {
            if $0.priority != $1.priority { return $0.priority < $1.priority }
            if $0.project != $1.project { return $0.project < $1.project }
            return ($0.updated ?? 0) > ($1.updated ?? 0)
        }
        return Self(checked:checked,rows:subset)
    }
    var attention: ExperimentRow? {
        rows.first(where:\.urgent) ?? rows.first(where:\.needsReview)
    }
    var handoff: String {
        ([localized("实验交接 · \(Date(timeIntervalSince1970:checked).formatted(.dateTime.locale(LanguageSettings.shared.locale)))", "Run report · \(Date(timeIntervalSince1970:checked).formatted(.dateTime.locale(LanguageSettings.shared.locale)))")] + rows.map {
            "[\($0.project)] \($0.title) · \($0.badge)" + ($0.done == nil ? "" : " · " + $0.progress)
            + localized("\n\($0.note)\n记录时间：\($0.updatedText)\n\($0.action)", "\n\(serviceText($0.note))\nUpdated: \($0.updatedText)\n\(serviceText($0.action))")
        } + [ui("请先核对待确认项。未经确认不要重跑。")]).joined(separator:"\n\n")
    }
}

@MainActor
final class ExperimentMonitor: ObservableObject {
    private var target: [String] { UserDefaults.standard.stringArray(forKey:"sshTarget") ?? [] }
    @Published private var local: ExperimentReport?
    @Published private(set) var remote: ExperimentReport?
    @Published private(set) var fetchingSSH = false
    @Published private(set) var useSSH = UserDefaults.standard.bool(forKey:"watchSSH")
    var report: ExperimentReport? {
        guard let local else { return remote }
        return ExperimentReport(checked:local.checked,rows:local.rows + (remote?.rows ?? []))
    }
    @Published private(set) var error = false
    @Published private(set) var refreshing = false
    @Published private(set) var extra = UserDefaults.standard.stringArray(forKey:"experimentFiles") ?? []
    @Published var focusID = UserDefaults.standard.string(forKey:"experimentFocus") ?? "" {
        didSet { UserDefaults.standard.set(focusID,forKey:"experimentFocus") }
    }
    var focus: ExperimentRow? { report?.rows.first { $0.id == focusID } }
    @Published var enabled = UserDefaults.standard.object(forKey:"experimentWatch") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled,forKey:"experimentWatch")
            restart()
        }
    }
    private var loop: Task<Void,Never>?
    private var sshLoop: Task<Void,Never>?
    private var generation = 0
    private var sshRevision = 0
    private(set) var selecting = false

    func start() {
        guard enabled, loop == nil else { return }
        if useSSH && sshLoop == nil { restartSSH() }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                await self?.refresh()
                try? await Task.sleep(for:.seconds(5))
            }
        }
    }
    private func restart() {
        loop?.cancel()
        loop = nil
        generation += 1
        local = nil
        refreshing = false
        error = false
        if !enabled { restartSSH() }
        start()
    }
    private func restartSSH() {
        sshRevision += 1
        sshLoop?.cancel()
        sshLoop = nil
        remote = nil
        fetchingSSH = false
        guard enabled && useSSH else { return }
        sshLoop = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                await self?.refreshSSH()
                try? await Task.sleep(for:.seconds(120))
            }
        }
    }
    func refreshSSH() async {
        guard enabled && useSSH && target.count == 2 && !fetchingSSH else { return }
        let token = sshRevision
        fetchingSSH = true
        defer { if token == sshRevision { fetchingSSH = false } }
        let data = try? await Sessions.run(["--ssh"] + target,resource:"projects")
        guard token == sshRevision && !Task.isCancelled else { return }
        remote = data.flatMap { try? JSONDecoder().decode(ExperimentReport.self, from:$0) }
    }
    func refresh() async {
        guard enabled, !refreshing else { return }
        let revision = generation
        refreshing = true
        defer { if revision == generation { refreshing = false } }
        do {
            if extra.isEmpty {
                local = ExperimentReport(checked:Date().timeIntervalSince1970, rows:[])
                error = false
                return
            }
            let data = try await Sessions.run(extra, resource:"projects")
            let fresh = try JSONDecoder().decode(ExperimentReport.self,from:data)
            guard revision == generation, !Task.isCancelled else { return }
            local = fresh
            error = false
        } catch {
            guard revision == generation else { return }
            local = nil
            self.error = true
        }
    }
    func loadExample() {
        guard let url = Bundle.main.url(forResource:"status",withExtension:"json"),
              !extra.contains(url.path) else { return }
        extra.append(url.path)
        UserDefaults.standard.set(extra,forKey:"experimentFiles")
        restart()
    }
    func addFiles() {
        selecting = true
        defer { selecting = false }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.json]
        panel.prompt = ui("添加监控")
        panel.message = ui("选择实验状态 JSON 文件。需包含 state、completed 和 total 字段。")
        guard panel.runModal() == .OK else { return }
        let known = Set((report?.rows.flatMap(\.sources) ?? []) + extra)
        let additions = panel.urls.map(\.path).filter { !known.contains($0) }
        guard !additions.isEmpty else { return }
        extra += additions
        UserDefaults.standard.set(extra,forKey:"experimentFiles")
        restart()
    }
    func stopFile(_ path:String) {
        extra.removeAll { $0 == path }
        UserDefaults.standard.set(extra,forKey:"experimentFiles")
        restart()
    }
    func stopSSH() {
        useSSH = false
        UserDefaults.standard.set(false, forKey:"watchSSH")
        UserDefaults.standard.removeObject(forKey:"sshTarget")
        restartSSH()
    }
    func configureSSH() {
        selecting = true
        defer { selecting = false }
        let alert = NSAlert()
        alert.messageText = ui("只读监控 SSH 实验")
        alert.informativeText = ui("使用本机 SSH 配置，每两分钟读取一个 JSON 文件。请确认主机可信。远端需安装 Python 3。")
        let host = NSTextField(frame:NSRect(x:0,y:36,width:300,height:24))
        let path = NSTextField(frame:NSRect(x:0,y:0,width:300,height:24))
        host.placeholderString = ui("SSH 主机别名")
        path.placeholderString = "/path/to/status.json"
        if target.count == 2 {
            host.stringValue = target[0]
            path.stringValue = target[1]
        }
        let inputs = NSView(frame:NSRect(x:0,y:0,width:300,height:60))
        inputs.addSubview(host)
        inputs.addSubview(path)
        host.nextKeyView = path
        alert.accessoryView = inputs
        alert.addButton(withTitle:ui("开启监控"))
        alert.addButton(withTitle:ui("取消"))
        alert.window.initialFirstResponder = host
        while alert.runModal() == .alertFirstButtonReturn {
            let name = host.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            let file = path.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            guard name.range(of:#"^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$"#,options:.regularExpression) != nil,
                  file.range(of:#"^/[a-zA-Z0-9_./-]{1,1000}\.json$"#,options:.regularExpression) != nil,
                  !file.split(separator:"/").contains("..") else {
                alert.informativeText = ui("请填写主机别名和 JSON 绝对路径。仅支持英文字母、数字、点、短横线和下划线。")
                continue
            }
            UserDefaults.standard.set([name,file],forKey:"sshTarget")
            UserDefaults.standard.set(true,forKey:"watchSSH")
            useSSH = true
            restartSSH()
            return
        }
    }
    var caption: String {
        if !enabled { return ui("监控已暂停") }
        if error { return ui("扫描失败 · 请检查目录") }
        if let focus { return focus.title + " " + focus.progress }
        return report?.primary ?? ui("正在核对本机结果…")
    }
}

struct ExperimentDot: View {
    @ObservedObject var lab: ExperimentMonitor
    @AppStorage("experimentOnDesktop") private var pinned = true
    var body: some View {
        if pinned && (lab.error || lab.report?.attention != nil) {
            Circle().fill(lab.report?.attention?.color ?? .red)
                .overlay(Circle().strokeBorder(.white,lineWidth:1.2))
                .frame(width:9,height:9).padding(2)
        }
    }
}

struct ExperimentStrip<Fallback:View>: View {
    @ObservedObject var lab: ExperimentMonitor
    @ViewBuilder var fallback: () -> Fallback
    @AppStorage("experimentOnDesktop") private var pinned = true
    var body: some View {
        if pinned && lab.enabled && (lab.error || lab.report?.rows.isEmpty == false) {
            let issue = lab.report?.attention
            VStack(alignment:.leading,spacing:3) {
                Label(lab.focus?.project ?? localized("隔夜实验 · \(lab.report?.projects.count ?? 0) 个项目", "Projects · \(lab.report?.projects.count ?? 0)"),
                      systemImage:lab.focus == nil ? "moon.stars.fill" : "pin.fill")
                    .font(.system(size:10,weight:.bold)).foregroundStyle(Theme.accent)
                Text(lab.caption).font(.system(size:13,weight:.bold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.75)
                if let issue = issue {
                    Label(issue.compact,systemImage:issue.icon)
                        .foregroundStyle(issue.color).font(.system(size:11,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Text(lab.error ? ui("无法核实") : ui("检查 ") + (lab.report?.checkedText ?? "…"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        } else { fallback() }
    }
}

struct ExperimentLink: View {
    @ObservedObject var lab: ExperimentMonitor
    let open: () -> Void
    var body: some View {
        Button(action:open) {
            HStack(spacing:7) {
                Image(systemName:"moon.stars.fill")
                Text(ui("隔夜实验")).fontWeight(.semibold)
                Spacer(minLength:0)
                Text(lab.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                if let issue = lab.report?.attention {
                    Image(systemName:issue.icon).foregroundStyle(issue.color)
                }
                Image(systemName:"chevron.right").font(.caption.bold())
            }
            .font(.callout).foregroundStyle(Theme.accent)
            .padding(.horizontal,12).frame(height:32).contentShape(Capsule())
            .controlGlass(in:Capsule(),tint:Theme.mint.opacity(0.20))
        }.buttonStyle(PressFeedback()).help(ui("查看各批次进度和异常"))
        .accessibilityIdentifier("overnight-experiments")
    }
}

struct ExperimentView: View {
    @ObservedObject var lab: ExperimentMonitor
    let close: () -> Void
    @AppStorage("experimentOnDesktop") private var pinned = true
    @State private var expanded: Set<String> = []
    @State private var copied = false
    @State private var project = ""
    @State private var mode = "all"
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Button(action:close) { Label(ui("返回"),systemImage:"chevron.left") }.glassAction()
                Spacer()
                Text(ui("隔夜实验助手")).font(.system(size:17,weight:.bold))
                Spacer()
                Button {
                    Task { await lab.refresh() }
                    Task { await lab.refreshSSH() }
                } label: {
                    Label(ui("刷新"),systemImage:"arrow.clockwise")
                }.glassAction().disabled(lab.refreshing || !lab.enabled)
            }
            HStack {
                Toggle(ui("实时监控"),isOn:$lab.enabled)
                Spacer()
                Toggle(ui("桌面显示实验"),isOn:$pinned).disabled(!lab.enabled)
            }.toggleStyle(.switch).controlSize(.small)
            if let full = lab.report {
                let scope = full.filtered(project,"all")
                let report = full.filtered(project,mode)
                HStack(spacing:8) {
                    Menu {
                        Button(localized("全部项目（\(full.projects.count)）", "All projects (\(full.projects.count))")) { project = ""; mode = "all" }
                        Divider()
                        ForEach(full.projects,id:\.self) { name in
                            Button {
                                project = name
                                mode = "all"
                            } label: {
                                if project == name { Label(name,systemImage:"checkmark") }
                                else { Text(name) }
                            }
                        }
                    } label: {
                        Text(project.isEmpty ? localized("全部项目 · \(full.projects.count)", "All · \(full.projects.count)") : project).lineLimit(1)
                    }.menuStyle(.borderlessButton).frame(width:112)
                     .accessibilityLabel(ui("筛选项目"))
                    Picker(ui("筛选实验"),selection:$mode) {
                        Text(localized("全部 \(scope.rows.count)", "All \(scope.rows.count)")).tag("all")
                        Text(localized("运行 \(scope.filtered("","live").rows.count)", "Live \(scope.filtered("","live").rows.count)")).tag("live")
                        Text(localized("待查 \(scope.filtered("","issues").rows.count)", "Check \(scope.filtered("","issues").rows.count)")).tag("issues")
                        Text(ui("记录")).tag("history")
                    }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
                }
                HStack {
                    VStack(alignment:.leading,spacing:2) {
                        Text(lab.error ? ui("本机查询失败") : ui("本机 5 秒 · ") + report.checkedText)
                        if lab.useSSH {
                            Text(lab.fetchingSSH ? ui("正在核对 SSH…") : ui("SSH 2 分钟 · ") + (lab.remote?.checkedText ?? ui("查询失败")))
                        }
                    }.monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(report.handoff,forType:.string)
                    } label: {
                        Label(copied ? ui("已复制") : ui("复制交接"),systemImage:copied ? "checkmark" : "doc.on.doc")
                    }.glassAction().controlSize(.small).disabled(copied || report.rows.isEmpty)
                    .help(ui("只复制当前筛选的实验"))
                    .task(id:copied) {
                        guard copied else { return }
                        try? await Task.sleep(for:.seconds(1.6))
                        copied = false
                    }
                }.font(.caption)
                ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:9) {
                        if report.rows.isEmpty {
                            if full.rows.isEmpty {
                                VStack(spacing:12) {
                                    Image(systemName:"moon.stars.fill").font(.largeTitle).foregroundStyle(Theme.accent)
                                    Text(ui("先看看实验进度长什么样")).font(.headline)
                                    Text(ui("示例数据保存在应用内，无需登录。")).foregroundStyle(.secondary)
                                    Button(ui("载入示例")) { mode = "all"; project = ""; lab.loadExample() }.glassAction()
                                    Text(ui("有自己的状态文件？点击下方「添加实验」。")).font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth:.infinity).padding(.vertical,40)
                            } else {
                                Text(ui("当前筛选下没有实验")).foregroundStyle(.secondary).padding(.vertical,32)
                            }
                        }
                        ForEach(report.rows) { row in card(row).id(row.id) }
                    }
                }
                .onChange(of:project) { _,_ in
                    if let first = report.rows.first { proxy.scrollTo(first.id,anchor:.top) }
                }
                .onChange(of:mode) { _,_ in
                    if let first = report.rows.first { proxy.scrollTo(first.id,anchor:.top) }
                }
                }
            } else {
                VStack(spacing:10) {
                    Image(systemName:lab.error ? "exclamationmark.triangle" : "moon.zzz.fill")
                        .font(.largeTitle).foregroundStyle(Theme.accent)
                    Text(lab.caption).font(.headline)
                    Text(ui("暂停监控不影响实验。")).font(.callout).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Divider()
            HStack {
                if lab.focus != nil {
                    Button(ui("取消置顶")) { lab.focusID = "" }.buttonStyle(.link).font(.caption)
                } else {
                    Text(lab.useSSH ? ui("本机 + SSH 只读") : ui("仅核对本机文件")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength:4)
                Menu(ui("监控来源")) {
                    Button(lab.useSSH ? ui("编辑 SSH 来源…") : ui("添加 SSH 来源…")) { lab.configureSSH() }
                    if lab.useSSH {
                        Button(ui("停止并移除 SSH 来源")) { lab.stopSSH() }
                    }
                    if !lab.extra.isEmpty {
                        Divider()
                        ForEach(lab.extra,id:\.self) { path in
                            Button(path == Bundle.main.url(forResource:"status",withExtension:"json")?.path ? ui("移除示例") : ui("停止监控 · ") + (path as NSString).abbreviatingWithTildeInPath) { lab.stopFile(path) }
                        }
                    }
                }.menuStyle(.borderlessButton).fixedSize()
                Button { lab.addFiles() } label: { Label(ui("添加实验"),systemImage:"plus") }
                    .glassAction().controlSize(.small)
            }
        }.task { await lab.refresh() }
         .onChange(of:lab.report?.projects) { _, projects in
             if let projects, !projects.contains(project) { project = "" }
         }
    }

    private func card(_ row:ExperimentRow) -> some View {
        let open = expanded.contains(row.id)
        return VStack(alignment:.leading,spacing:7) {
            HStack(spacing:6) {
                Text(row.project).fontWeight(.semibold).foregroundStyle(Theme.accent)
                Text(row.updatedText).monospacedDigit().foregroundStyle(.secondary)
                Spacer(minLength:2)
                Button {
                    lab.focusID = lab.focusID == row.id ? "" : row.id
                    if !lab.focusID.isEmpty { pinned = true }
                } label: {
                    Image(systemName:lab.focusID == row.id ? "pin.fill" : "pin")
                        .frame(width:24,height:18).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(lab.focusID == row.id ? Theme.accent : Color.secondary)
                 .help(lab.focusID == row.id ? ui("取消桌面置顶") : ui("在猫头鹰上显示此实验"))
                 .accessibilityLabel(ui("桌面置顶 ") + row.title)
            }.font(.caption)
            Button {
                withAnimation(reduced ? nil : .easeOut(duration:0.18)) {
                    if open { expanded.remove(row.id) } else { expanded.insert(row.id) }
                }
            } label: {
                VStack(alignment:.leading,spacing:7) {
                    HStack(spacing:7) {
                        Image(systemName:row.icon).foregroundStyle(row.color)
                        Text(row.title).font(.system(size:13,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength:2)
                        Text(row.done == nil ? "—" : row.progress + (row.total == nil ? "" : " " + serviceText(row.unit)))
                            .fontWeight(.bold).monospacedDigit().fixedSize()
                            .contentTransition(.numericText())
                        Text(row.badge).font(.caption.weight(.medium))
                            .padding(.horizontal,7).padding(.vertical,2)
                            .background(row.color.opacity(0.16),in:Capsule())
                        Image(systemName:"chevron.right").font(.caption.bold())
                            .rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
                    }
                    if let done = row.done, let total = row.total {
                        GeometryReader { bar in
                            ZStack(alignment:.leading) {
                                Capsule().fill(row.color.opacity(0.12))
                                Capsule().fill(row.color.gradient)
                                    .frame(width:bar.size.width * CGFloat(done) / CGFloat(total))
                            }
                        }.frame(height:6).accessibilityHidden(true)
                         .animation(reduced ? nil : .easeOut(duration:0.24),value:done)
                    }
                    Text(serviceText(row.note)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint(open ? ui("收起依据") : ui("查看依据"))
            if open {
                Divider()
                ForEach(row.details,id:\.self) { item in
                    Text(serviceText(item)).font(.callout.monospacedDigit()).fixedSize(horizontal:false,vertical:true)
                }
                Text(serviceText(row.action)).font(.callout.weight(.medium)).foregroundStyle(Theme.accent)
                    .fixedSize(horizontal:false,vertical:true)
                HStack {
                    Text(ui("记录 ") + row.updatedText).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if row.sources.isEmpty {
                        Text(ui("SSH · 只读")).font(.caption.weight(.medium))
                    } else {
                        Menu(ui("查看来源")) {
                            ForEach(row.sources,id:\.self) { source in
                                Button((source as NSString).abbreviatingWithTildeInPath) {
                                    let path = URL(fileURLWithPath:source)
                                    NSWorkspace.shared.activateFileViewerSelecting([path])
                                }
                            }
                        }.menuStyle(.borderlessButton).fixedSize()
                    }
                }
            }
        }
        .padding(12).background(Theme.surface,in:RoundedRectangle(cornerRadius:15))
        .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(row.color.opacity(row.urgent ? 0.45 : 0.12)))
    }
}
