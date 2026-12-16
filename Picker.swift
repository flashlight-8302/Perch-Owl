import AppKit
import SwiftUI

struct ChatChoice: Identifiable, Decodable {
    let id, title, project, phase, saved: String
    let projectID: String?
    let on: Bool
    let retryPending: Bool
    let last: Double
    var usage: SummaryUsage? = nil
    var archived = false
    var active: Bool { on && !archived }
}

struct ProjectGroup: Decodable, Identifiable {
    let id, name: String
}

struct PanelData: Decodable {
    let rows: [ChatChoice]
    let projects: [ProjectGroup]
    let models: [String]
    let prefs: [String:String]
    let defaultModel: String
    var usageReport: UsageReport? = nil
    var detailPrefs: [String:SummaryDetail]? = nil
}

struct SessionFailure: Decodable, LocalizedError {
    let error: String
    var errorDescription: String? { serviceText(error) }
}

enum Sessions {
    static func run(_ args: [String], input: Data? = nil, resource: String = "sessions") async throws -> Data {
        try await Task.detached(priority: .utility) {
            guard let script = Bundle.main.url(forResource: resource, withExtension: "py") else { throw CocoaError(.fileNoSuchFile) }
            let proc = Process(), pipe = Pipe()
            #if BUNDLED_PYTHON
            guard let runtime = Bundle.main.resourceURL?.appendingPathComponent("Runtime/bin/python3.13"),
                  FileManager.default.isExecutableFile(atPath:runtime.path) else { throw CocoaError(.fileNoSuchFile) }
            proc.executableURL = runtime
            #else
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            #endif
            proc.arguments = ["-I", "-B", script.path] + args
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            let channel = Pipe()
            var env = ProcessInfo.processInfo.environment
            env["PERCH_OWL_LANGUAGE"] = LanguageSettings.shared.current.rawValue
            if input != nil {
                env["OWL_API_INPUT"] = "1"
                proc.standardInput = channel
            }
            proc.environment = env
            try proc.run()
            if let input {
                try channel.fileHandleForWriting.write(contentsOf: input)
                try channel.fileHandleForWriting.close()
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else {
                if let failure = try? JSONDecoder().decode(SessionFailure.self, from: data) { throw failure }
                throw CocoaError(.fileReadUnknown)
            }
            return data
        }.value
    }
    static func rows(_ mode: String) async throws -> [ChatChoice] {
        try JSONDecoder().decode([ChatChoice].self, from: await run([mode]))
    }
}

@MainActor
final class Choices: ObservableObject {
    @Published var showSettings = false
    @Published var showUsage = false
    @Published var showExperiments = false
    @Published var reading: ChatChoice?
    @Published var provider = (try? APIProfile.load()) ?? APIProfile()
    @Published var panel = PanelData(rows: [], projects: [], models: [], prefs: [:], defaultModel: "gpt-6.2-sol")
    var rows: [ChatChoice] { panel.rows }
    func model(for row: ChatChoice) -> String {
        panel.prefs["chat:"+row.id] ?? row.projectID.flatMap { panel.prefs["project:"+$0] } ?? defaultModel
    }
    var defaultModel: String { provider.enabled ? provider.model : (panel.prefs["default"] ?? panel.defaultModel) }
    var defaultDetail: SummaryDetail { panel.detailPrefs?["default"] ?? .standard }
    func projectDetail(_ id:String?) -> SummaryDetail {
        id.flatMap { panel.detailPrefs?["project:"+$0] } ?? defaultDetail
    }
    func detail(for row:ChatChoice) -> SummaryDetail {
        panel.detailPrefs?["chat:"+row.id] ?? projectDetail(row.projectID)
    }
    func saveDetail(_ detail:SummaryDetail?, scope:String) async throws {
        let token = "detail:" + scope
        guard changing.insert(token).inserted else { return }
        defer { changing.remove(token) }
        do {
            _ = try await Sessions.run(["choose-detail",scope,detail?.rawValue ?? ""])
        } catch { throw SessionFailure(error:ui("未能保存摘要档位，请重试")) }
        await refresh()
    }
    func select(_ model: String, scope: String) {
        if scope == "default" {
            guard !model.isEmpty, model != defaultModel, panel.models.contains(model) else { return }
        }
        guard changing.insert(scope).inserted else { return }
        Task {
            defer { changing.remove(scope) }
            do {
                if provider.enabled && scope == "default" {
                    var next = provider
                    next.model = model
                    next.generation = UUID().uuidString
                    try next.save()
                    provider = next
                } else {
                    _ = try await Sessions.run(["choose-model", scope, model], input: provider.enabled ? provider.input() : nil)
                }
                await refresh()
                message = scope == "default" ? ui("已保存默认模型。独立选择的模型保持不变。") : ui("已保存模型。下次生成时生效。")
            } catch { message = ui("未能保存模型，请重新选择") }
        }
    }
    @Published var message = ""
    @Published var backup: BackupStatus?
    @Published private(set) var backupPhase: BackupPhase = .ready
    var backingUp: Bool { backupPhase == .running }
    @Published var refreshing = false
    private var backupRevision = 0

    func loadBackup(_ monitor: Monitor) async {
        guard backupPhase.canStart else { return }
        backupRevision += 1
        let token = backupRevision
        let result = try? await monitor.backupStatus()
        if token == backupRevision { backup = result }
    }

    func backupNow(_ monitor: Monitor) async {
        guard backupPhase.canStart && !refreshing else { return }
        backupRevision += 1
        backupPhase = .running
        let previous = backup?.lastSnapshotAt
        do {
            let receipt = try await monitor.runBackup()
            let status = try? await monitor.backupStatus()
            backup = .confirmed(receipt, status:status, previous:previous)
            backupPhase = .success
            // Until the confirmation clears, repeat clicks must not rotate older backups.
            try? await Task.sleep(for:.milliseconds(2400))
            backupPhase = .ready
            return
        } catch Monitor.BackupError.busy {
            backupPhase = .issue(ui("已有备份在运行，请稍后刷新"))
        } catch Monitor.BackupError.disabled {
            backupPhase = .issue(ui("请先启用 Claude-Mem 本地备份"))
        } catch {
            backupPhase = .issue(ui("未能确认备份结果，请刷新查看"))
        }
        await loadBackup(monitor)
    }

    func refreshNow(_ monitor: Monitor) async {
        guard !refreshing && !backingUp else { return }
        refreshing = true
        defer { refreshing = false }
        if case .issue = backupPhase { backupPhase = .ready }
        message = ""
        if !provider.enabled {
            do { _ = try await Sessions.run(["refresh-models"]) }
            catch let failure as SessionFailure { message = serviceText(failure.error) }
            catch { message = ui("未能刷新 Codex 模型列表") }
        }
        await loadBackup(monitor)
        await refresh()
        if message.isEmpty { message = ui("已刷新会话和备份状态") }
    }

    func retrySummaries() async {
        guard changing.insert("retry").inserted else { return }
        defer { changing.remove("retry") }
        do {
            let result = try await Sessions.run(["retry"])
            let count = String(decoding: result, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            message = count == "0" ? ui("暂无待重试的摘要") : localized("已安排重试，共 \(count) 个会话","Retries scheduled: \(count)")
            await refresh()
        } catch {
            message = ui("无法安排重试，请刷新会话列表")
        }
    }
    @Published var changing: Set<String> = []
    private var revision = 0
    func refresh() async {
        revision += 1
        let token = revision
        do {
            let result = try JSONDecoder().decode(PanelData.self, from: await Sessions.run(["panel"], input: provider.enabled ? provider.input() : nil))
            if token == revision { panel = result }
        } catch { message = ui("未读取到 Codex 会话。隔夜实验可独立使用。") }
    }
    func toggle(_ row: ChatChoice) {
        guard changing.insert(row.id).inserted else { return }
        Task {
            defer { changing.remove(row.id) }
            do {
                _ = try await Sessions.run([row.on ? "disable" : "enable", row.id])
                message = row.on ? ui("已停止此会话的后续摘要") : ui("已开启，从下一轮完整答复开始")
                await refresh()
            } catch { message = ui("切换失败：") + error.localizedDescription }
        }
    }
}

/// A default must always be a specific model. Only projects and chats can inherit.
struct DefaultModelPicker: View {
    let models: [String]
    @Binding var selection: String
    var provider: String? = nil
    var body: some View {
        HStack(spacing:8) {
            let mark = ModelMark(selection)
            Image(systemName:mark.symbol).foregroundStyle(mark.tint)
                .font(.system(size:15,weight:.medium)).frame(width:18)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:1) {
                Text(ui("默认模型")).font(.system(size:13,weight:.semibold))
                if let provider {
                    Text(provider + " · " + String(models.count) + ui(" 个模型"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.fixedSize()
            Spacer(minLength:0)
            if models.isEmpty {
                Text(ui("暂无可选模型")).font(.callout).foregroundStyle(.secondary)
            } else {
                Picker(ui("默认模型"),selection:$selection) {
                    if !models.contains(selection) {
                        Text(ui("未找到 · ") + selection).tag(selection).disabled(true)
                    }
                    ForEach(models,id:\.self) { id in
                        Text(verbatim:id).tag(id)
                    }
                }
                .labelsHidden().pickerStyle(.menu).controlSize(.regular).glassAction()
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth:240,alignment:.trailing)
                .accessibilityLabel(ui("默认模型"))
                .accessibilityIdentifier("default-summary-model")
                .help(ui("默认模型 · ") + selection)
            }
        }
    }
}

/// The chevron and title share one hit target. Model menus and switches stay outside it.
struct FoldButton<Content: View>: View {
    let title: String
    let open: Bool
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Button {
            withAnimation(reduced ? .easeOut(duration:0.14) : .spring(duration:0.24,bounce:0.06)) { toggle() }
        } label: {
            HStack(spacing:6) {
                Image(systemName:"chevron.right")
                    .font(.system(size:10,weight:.bold))
                    .frame(width:14,height:18)
                    .foregroundStyle(open || hovering ? Theme.accent : Color.secondary)
                    .rotationEffect(.degrees(open ? 90 : 0))
                content()
            }
            .frame(maxWidth:.infinity,minHeight:24,alignment:.leading)
            .contentShape(Rectangle())
            .background(Theme.mint.opacity(hovering ? 0.14 : 0),in:RoundedRectangle(cornerRadius:7))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(open ? ui("已展开") : ui("已收起"))
        .help((open ? ui("收起") : ui("展开")) + title)
    }
}

struct PickerView: View {
    @ObservedObject var choices: Choices
    let monitor: Monitor
    @ObservedObject var mascot: Model
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var motion: Animation { reduced ? .easeInOut(duration:0.15) : .spring(duration:0.28,bounce:0.10) }
    private var reveal: AnyTransition {
        reduced ? .opacity : .opacity.combined(with:.offset(y:-5))
    }
    @Namespace private var tools
    @FocusState private var owlFocused: Bool
    @State private var search = ""
    @State private var onlySelected = false
    @State private var folds = SessionFolds()
    private var query: String { search.trimmingCharacters(in:.whitespacesAndNewlines) }
    var filtered: [ChatChoice] {
        let needle = query
        return choices.rows.filter { row in
            (!onlySelected || row.on) && (needle.isEmpty || [row.title,row.project,row.id].contains { $0.localizedCaseInsensitiveContains(needle) })
        }
    }

    func modelMenu(_ scope: String, inheriting inherited: String, label: String) -> some View {
        let selected = choices.panel.prefs[scope] ?? ""
        return Menu {
            Button {
                choices.select("", scope: scope)
            } label: {
                if selected.isEmpty { Label(ui("继承 · ")+inherited, systemImage:"checkmark") }
                else { Text(ui("继承 · ")+inherited) }
            }
            Divider()
            ForEach(choices.panel.models, id: \.self) { model in
                Button {
                    choices.select(model, scope: scope)
                } label: {
                    if selected == model { Label(model, systemImage:"checkmark") }
                    else { Text(model) }
                }
            }
        } label: {
            Text(label).font(.caption).lineLimit(1)
        }.menuStyle(.borderlessButton)
         .frame(maxWidth: scope.hasPrefix("project:") ? 120 : 220, alignment: .trailing)
         .help(selected.isEmpty ? ui("继承 · ") + inherited : selected)
         .disabled(choices.changing.contains(scope))
    }

    private func detailMenu(_ scope:String, inheriting inherited:SummaryDetail) -> some View {
        let explicit = choices.panel.detailPrefs?[scope]
        let current = explicit ?? inherited
        let name = scope.hasPrefix("project:") ? ui("项目摘要档位") : ui("会话摘要档位")
        let selection = Binding<String>(get:{ explicit?.rawValue ?? "" },set:{ raw in
            Task {
                do {
                    try await choices.saveDetail(SummaryDetail(rawValue:raw),scope:scope)
                    choices.message = ui("已保存摘要档位。下次生成时生效。")
                } catch { choices.message = error.localizedDescription }
            }
        })
        return Menu {
            Picker(name,selection:selection) {
                Text(ui("继承 · ") + inherited.title).tag("")
                Divider()
                ForEach(SummaryDetail.allCases,id:\.self) { level in
                    Text(level.title).tag(level.rawValue)
                }
            }.pickerStyle(.inline).labelsHidden()
        } label: {
            Text(ui("档位 · ") + current.title).font(.caption).lineLimit(1)
        }
        .menuStyle(.borderlessButton).frame(width:100,alignment:.trailing)
        .accessibilityLabel(name).accessibilityValue(current.title)
        .help((explicit == nil ? ui("继承 · ") : "") + current.title + "\n" + current.hint)
        .disabled(choices.changing.contains("detail:"+scope))
    }

    func chat(_ row: ChatChoice) -> some View {
        let item = SessionFolds.Item.chat(row.id)
        let open = folds.isOpen(item)
        let model = choices.model(for:row)
        let status = row.archived ? (row.on ? ui("已归档 · 摘要暂停") : ui("已归档"))
                                  : (row.phase == model + " 正在总结" ? ui("正在总结") : serviceText(row.phase))
        return VStack(alignment:.leading,spacing:6) {
            HStack {
                FoldButton(title:ui("会话 ") + row.title,open:open,toggle:{ folds.toggle(item) }) {
                    VStack(alignment:.leading,spacing:3) {
                        Text(row.title).font(.system(size:13,weight:.medium)).lineLimit(open ? nil : 2)
                            .fixedSize(horizontal:false,vertical:true)
                        HStack(spacing:6) {
                            if row.on && row.hasSummary && status.isEmpty {
                                Text(ui("下次")).font(.caption).foregroundStyle(.secondary).fixedSize()
                            }
                            ModelBadge(model:model)
                            if choices.detail(for:row) != .standard && status.isEmpty {
                                Text(choices.detail(for:row).title).font(.caption.weight(.medium))
                                    .foregroundStyle(Theme.accent).fixedSize()
                            }
                            if row.archived {
                                Label(status,systemImage:"archivebox").font(.caption)
                                    .foregroundStyle(.secondary).fixedSize()
                            } else {
                                Text(status.isEmpty ? String(row.id.suffix(7)) : status)
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
                Toggle(ui("总结此会话"),isOn:Binding(get:{row.on},set:{_ in choices.toggle(row)}))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .disabled(choices.changing.contains(row.id) || (row.archived && !row.on))
                    .accessibilityLabel(ui("总结 ")+row.title)
            }
            if open {
                let inherited = row.projectID.flatMap { choices.panel.prefs["project:"+$0] } ?? choices.defaultModel
                VStack(alignment:.leading,spacing:6) {
                    if row.archived {
                        Text(row.on ? ui("取消归档后自动恢复。关闭开关可停止自动恢复。") : ui("请先在 Codex 取消归档。"))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                    HStack(spacing:6) {
                        modelMenu("chat:"+row.id, inheriting:inherited,
                                  label:ui("会话模型 · ")+(choices.panel.prefs["chat:"+row.id] ?? ui("继承")))
                        detailMenu("chat:"+row.id,inheriting:choices.projectDetail(row.projectID))
                    }
                    if row.hasSummary {
                        SummaryCard(row:row) { choices.reading = row }
                    } else {
                        Text(ui("此会话还没有摘要"))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(10)
                 .background(Theme.mint.opacity(0.14),in:RoundedRectangle(cornerRadius:12))
                 .padding(.leading,20)
                 .transition(reveal)
            }
        }.padding(.vertical,7)
    }

    private func sectionTitle(_ title:String, count:Int, item:SessionFolds.Item) -> some View {
        FoldButton(title:title,open:folds.isOpen(item),toggle:{ folds.toggle(item) }) {
            Text(title).font(.system(size:12,weight:.bold))
            Text(String(count)).font(.caption.monospacedDigit().weight(.medium))
                .padding(.horizontal,6).padding(.vertical,1)
                .background(Theme.mint.opacity(0.22),in:Capsule())
        }.foregroundStyle(Theme.accent)
         .padding(.horizontal,6).padding(.vertical,4)
         .background(Theme.mint.opacity(0.12),in:RoundedRectangle(cornerRadius:9))
    }

    @ViewBuilder private func project(_ group:ProjectGroup, children:[ChatChoice]) -> some View {
        let item = SessionFolds.Item.project(group.id)
        let open = folds.isOpen(item)
        HStack(spacing:6) {
            FoldButton(title:ui("项目 ") + group.name,open:open,toggle:{ folds.toggle(item) }) {
                Image(systemName:"folder.fill").foregroundStyle(Theme.accent)
                Text(group.name).font(.system(size:13,weight:.semibold)).lineLimit(open ? nil : 1)
                    .fixedSize(horizontal:false,vertical:true)
                Text(String(children.count)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
            }
            modelMenu("project:"+group.id,inheriting:choices.defaultModel,
                      label:choices.panel.prefs["project:"+group.id] ?? ui("继承默认"))
            if open { detailMenu("project:"+group.id,inheriting:choices.defaultDetail).transition(reveal) }
        }.padding(.vertical,6).padding(.leading,6)
        if open {
            ForEach(children) { row in
                chat(row).padding(.leading,26).transition(reveal)
            }
        }
        Divider()
    }

    private func visibleProjects(in rows: [ChatChoice]) -> [ProjectGroup] {
        // Rows are newest first. The first visible chat determines each project's place.
        var seen = Set<String>()
        return rows.compactMap { chat in
            guard let id = chat.projectID, !id.isEmpty, seen.insert(id).inserted else { return nil }
            return ProjectGroup(id: id, name: chat.project)
        }
    }

    private func visibleSections(recent:Bool, projects:Bool, standalone:Bool) -> Set<SessionFolds.Item> {
        var items: Set<SessionFolds.Item> = []
        if recent { items.insert(.recent) }
        if projects { items.insert(.projects) }
        if standalone { items.insert(.standalone) }
        return items
    }

    var body: some View {
        let covered = choices.reading != nil || choices.showUsage || choices.showExperiments
        ZStack {
            if choices.showExperiments {
                ExperimentView(lab:mascot.lab) {
                    choices.showExperiments = false
                    Task { await choices.refresh(); await choices.loadBackup(monitor) }
                }
                    .transition(reduced ? .opacity : .opacity.combined(with:.offset(x:24)))
            } else if choices.showSettings {
                PreferencesView(choices:choices,mascot:mascot) { choices.showSettings = false }
                    .transition(reduced ? .opacity : .opacity.combined(with:.offset(x:30)))
            } else {
                sessionList
                    .opacity(covered ? 0 : 1)
                    .disabled(covered)
                    .allowsHitTesting(!covered)
                    .accessibilityHidden(covered)
                    .transition(reduced ? .opacity : .opacity.combined(with:.offset(x:-30)))
                if choices.showUsage {
                    UsageView(report:choices.panel.usageReport) { choices.showUsage = false }
                        .transition(reduced ? .opacity : .opacity.combined(with:.offset(x:24)))
                } else if let row = choices.reading {
                    SummaryReader(row:row) { choices.reading = nil }
                        .transition(reduced ? .opacity : .opacity.combined(with:.offset(x:24)))
                }
            }
        }
        .animation(motion,value:choices.reading?.id)
        .animation(motion,value:choices.showUsage)
        .animation(motion,value:choices.showExperiments)
        .animation(motion,value:choices.showSettings)
        .onChange(of:query) { _,_ in folds.resetFilter(active:!query.isEmpty || onlySelected) }
        .onChange(of:onlySelected) { _,_ in folds.resetFilter(active:!query.isEmpty || onlySelected) }
        .fontDesign(.rounded)
        .tint(Theme.accent)
        .padding(16)
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .background(CompanionSurface())
        .modifier(CompanionAppearance())
        .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
        .task {
            guard !choices.showExperiments else { return }
            await choices.refresh()
            await choices.loadBackup(monitor)
        }
    }

    private var toolbar: some View {
        GlassGroup {
            HStack(spacing:9) {
                HStack(spacing:0) {
                    Button {
                        Task { await choices.refreshNow(monitor) }
                    } label: {
                        ZStack {
                            if choices.refreshing { ProgressView().controlSize(.small) }
                            else { Image(systemName:"arrow.clockwise") }
                        }
                        .frame(width:38,height:36).contentShape(Rectangle())
                        .sharedToolbarGlass(in:tools)
                    }.help(choices.provider.enabled ? ui("刷新会话和备份") : ui("刷新会话、模型和备份")).accessibilityLabel(ui("刷新"))
                     .disabled(choices.refreshing || choices.backingUp)
                    Button {
                        if let url = URL(string:"http://127.0.0.1:\(monitor.port)/viewer") { NSWorkspace.shared.open(url) }
                    } label: {
                        Label(ui("网页版"),systemImage:"arrow.up.right.square")
                            .font(.callout.weight(.medium))
                            .padding(.leading,5).padding(.trailing,12).frame(height:36)
                            .contentShape(Rectangle()).sharedToolbarGlass(in:tools)
                    }
                }
                Button {
                    withAnimation(motion) { choices.showSettings = true }
                } label: {
                    Image(systemName:"gearshape").font(.system(size:16,weight:.medium))
                        .frame(width:36,height:36).contentShape(Circle())
                        .controlGlass(in:Circle(),tint:Theme.mint.opacity(0.15))
                }.accessibilityLabel(ui("设置")).help(ui("设置"))
            }.buttonStyle(PressFeedback()).foregroundStyle(Theme.accent)
        }
    }

    @ViewBuilder private var sessionList: some View {
        let rows = filtered
        let grouped = Dictionary(grouping:rows, by: { $0.projectID ?? "" })
        let groups = visibleProjects(in:rows)
        let standalone = grouped[""] ?? []
        let recent = query.isEmpty && rows.contains(where:{ $0.on && $0.hasSummary })
        let sections = visibleSections(recent:recent, projects:!groups.isEmpty, standalone:!standalone.isEmpty)
        let someOpen = sections.contains(where:folds.isOpen)
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:10) {
                Button { mascot.reaction = Reaction(.pet) } label: {
                    Owl(mode:choices.backingUp ? .busy : mascot.state.mode,reaction:mascot.reaction)
                        .frame(width:46,height:46)
                }.buttonStyle(.plain)
                 .focused($owlFocused)
                 .focusEffectDisabled()
                 .overlay(Circle().strokeBorder(Theme.accent.opacity(owlFocused ? 0.55 : 0),lineWidth:1)
                    .padding(-3).allowsHitTesting(false))
                 .help(ui("摸摸猫头鹰")).accessibilityLabel(ui("摸摸猫头鹰"))
                VStack(alignment:.leading, spacing:3) {
                    Text(ui("会话摘要")).font(.system(size:19,weight:.bold,design:.rounded))
                    let selected = choices.rows.filter(\.on).count
                    let paused = choices.rows.filter { $0.on && $0.archived }.count
                    Text(paused == 0 ? localized("已选 \(selected) 个会话", "Selected: \(selected)") : localized("已选 \(selected) · 归档暂停 \(paused)", "Selected: \(selected) · Paused: \(paused)"))
                        .font(.callout).foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .animation(motion,value:selected)
                }
                Spacer(minLength:2)
                toolbar
            }
            VStack(spacing:6) {
                DefaultModelPicker(models:choices.panel.models,selection:Binding(
                    get:{ choices.defaultModel },
                    set:{ choices.select($0,scope:"default") }),
                    provider:choices.provider.enabled ? ui("自定义 API") : ui("Codex 账户"))
                    .disabled(choices.changing.contains("default"))
                    .padding(.horizontal,5)
                UsageButton(report:choices.panel.usageReport) { choices.showUsage = true }
            }.padding(8).background(Theme.surface,in:RoundedRectangle(cornerRadius:16))
            ExperimentLink(lab:mascot.lab) { choices.showExperiments = true }
            HStack(spacing:8) {
                SessionSearch(text:$search)
                GlassGroup {
                    HStack(spacing:8) {
                        Button {
                            withAnimation(motion) { onlySelected.toggle() }
                        } label: {
                            HStack(spacing:4) {
                                Image(systemName:onlySelected ? "checkmark.circle.fill" : "circle")
                                Text(ui("只看已选"))
                            }
                            .padding(.horizontal,10).frame(height:34).contentShape(Capsule())
                            .controlGlass(in:Capsule(),tint:onlySelected ? Theme.mint.opacity(0.4) : nil)
                        }.accessibilityLabel(ui("只看已选")).accessibilityValue(onlySelected ? ui("已开启") : ui("已关闭"))
                         .accessibilityAddTraits(onlySelected ? .isSelected : [])
                        Button {
                            withAnimation(motion) { folds.setSections(sections,open:!someOpen) }
                        } label: {
                            Text(someOpen ? ui("收起分组") : ui("展开分组"))
                                .padding(.horizontal,10).frame(height:34).contentShape(Capsule())
                                .controlGlass(in:Capsule())
                        }.disabled(sections.isEmpty)
                         .help(someOpen ? ui("收起所有分组，保留展开位置") : ui("展开所有分组"))
                    }.buttonStyle(PressFeedback()).font(.callout.weight(.medium))
                     .foregroundStyle(Theme.accent).fixedSize()
                }
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:0) {
                    if recent {
                        RecentSummaries(rows:rows,open:folds.isOpen(.recent),toggle:{ folds.toggle(.recent) }) {
                            choices.reading = $0
                        }
                            .padding(.bottom,8)
                    }
                    if rows.isEmpty { Text(ui("没有匹配的会话")).foregroundStyle(.secondary).padding() }
                    if !groups.isEmpty {
                        sectionTitle(ui("项目"),count:groups.count,item:.projects)
                        if folds.isOpen(.projects) {
                            ForEach(groups) { group in
                                if let children = grouped[group.id] {
                                    project(group,children:children)
                                }
                            }
                        }
                    }
                    if !standalone.isEmpty {
                        sectionTitle(ui("独立会话"),count:standalone.count,item:.standalone)
                            .padding(.top,groups.isEmpty ? 0 : 8)
                        if folds.isOpen(.standalone) {
                            ForEach(standalone) { row in
                                chat(row).padding(.leading,6)
                                Divider()
                            }
                        }
                    }
                }
            }
            if !choices.message.isEmpty { Text(choices.message).font(.caption).foregroundStyle(.secondary) }
            Divider()
            BackupRow(status:choices.backup,phase:choices.backupPhase,refreshing:choices.refreshing) {
                Task { await choices.backupNow(monitor) }
            }
            .onChange(of:choices.backupPhase) { _,phase in
                if phase == .success && !reduced { mascot.reaction = Reaction(.saved) }
            }
            HStack(spacing: 6) {
                let database = monitor.root.appendingPathComponent("claude-mem.db")
                Text(ui("摘要存储位置")).foregroundStyle(.secondary)
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([database])
                } label: {
                    Text((database.path as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1).truncationMode(.middle)
                }
                .buttonStyle(.link)
                .help(ui("在访达中显示 ") + database.path)
                Spacer(minLength: 0)
                if choices.rows.contains(where: { $0.on && $0.retryPending }) {
                    Button(ui("重试摘要")) {
                        Task { await choices.retrySummaries() }
                    }.glassAction().controlSize(.small).disabled(choices.changing.contains("retry"))
                }
            }.font(.caption)

        }
    }
}
