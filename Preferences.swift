import AppKit
import SwiftUI
import Security

struct APIProfile: Codable, Equatable {
    var enabled = false
    var address = ""
    var model = ""
    var models: [String] = []
    var credential: String?
    var generation = UUID().uuidString

    static var file: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Perch Owl/provider.json")
    }

    static func load() throws -> APIProfile {
        guard FileManager.default.fileExists(atPath: file.path) else { return APIProfile() }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
    }

    func input(secret: String = "") throws -> Data {
        guard var data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String:Any] else {
            throw SessionFailure(error: ui("无法读取接口配置"))
        }
        data["key"] = secret
        return try JSONSerialization.data(withJSONObject: data)
    }
}

enum KeyStore {
    static func query(_ id: String) -> [String:Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "io.github.baijia-yu.perchowl.api",
         kSecAttrAccount as String: id]
    }

    static func add(_ key: String) throws -> String {
        let id = UUID().uuidString
        var item = query(id)
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrLabel as String] = "Perch Owl · API Key"
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw SessionFailure(error: ui("无法写入钥匙串，请检查访问权限"))
        }
        return id
    }

    static func read(_ id: String?) throws -> String {
        guard let id else { return "" }
        var item = query(id)
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw SessionFailure(error: ui("无法读取钥匙串，请重新填写 API Key"))
        }
        return key
    }

    static func remove(_ id: String?) {
        if let id { SecItemDelete(query(id) as CFDictionary) }
    }
}

@MainActor
struct PreferencesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("owlMotion") private var motion = ""
    @ObservedObject var choices: Choices
    @ObservedObject var mascot: Model
    let close: () -> Void
    private enum Detail { case glass, docking }
    @State private var detail: Detail?
    @State private var profile = APIProfile()
    @State private var key = ""
    @State private var busy = false
    @State private var note = ""
    @State private var failed = false
    @State private var useStoredKey = false
    @State private var codexModel = ""
    @State private var codexModels: [String] = []
    @State private var selectedDetail: SummaryDetail?
    private var summaryDetail: SummaryDetail { selectedDetail ?? choices.defaultDetail }

    private var canReuse: Bool {
        useStoredKey && profile.address == choices.provider.address && choices.provider.credential != nil
    }
    private var sizeBinding: Binding<Double> {
        Binding(get: { Double(mascot.scale) }, set: { value in
            mascot.scale = CGFloat(value)
            UserDefaults.standard.set(value, forKey: "owlScale")
            (NSApp.delegate as? Companion)?.resizeOwl()
        })
    }

    var body: some View {
        ZStack {
            form
                .opacity(detail == nil ? 1 : 0)
                .disabled(detail != nil)
                .accessibilityHidden(detail != nil)
            if let detail {
                Group {
                    switch detail {
                    case .glass: GlassPreferences { self.detail = nil }
                    case .docking: DockingPreferences(mascot:mascot) { self.detail = nil }
                    }
                }.transition(reduceMotion ? .opacity : .opacity.combined(with:.offset(x:24)))
            }
        }.animation(.easeInOut(duration:reduceMotion ? 0.12 : 0.22),value:detail)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassGroup {
                HStack {
                    Button(action:close) { Label(ui("会话"),systemImage:"chevron.left") }
                        .glassAction().disabled(busy)
                    Spacer()
                    Text(ui("设置")).font(.headline)
                    Spacer()
                    Button(ui("保存")) { perform(.save) }.glassAction(prominent:true).disabled(busy)
                }.controlSize(.large)
            }
            ScrollView {
            VStack(alignment:.leading, spacing:14) {
            VStack(spacing: 8) {
                HStack {
                    Label(localized("语言", "Language"),systemImage:"globe").fontWeight(.semibold)
                    Spacer()
                    Picker(localized("语言", "Language"), selection:Binding(
                        get:{ LanguageSettings.shared.selection },
                        set:{ choice in
                            LanguageSettings.shared.selection = choice
                            note = ""
                            choices.message = ""
                        })) {
                        ForEach(AppLanguage.allCases,id:\.self) { language in
                            Text(language.label).tag(language)
                        }
                    }.pickerStyle(.segmented).labelsHidden().frame(width:248)
                }
                Divider()
                GlassSettingsLink { detail = .glass }
                Divider()
                DockingLink(mascot:mascot) { detail = .docking }
                Divider().padding(.vertical,3)
                HStack {
                    Owl(mode: .idle,reaction:mascot.reaction).frame(width: 34, height: 34)
                    Text(ui("猫头鹰大小")).fontWeight(.medium)
                    Spacer()
                    Text(sizeBinding.wrappedValue, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    Button(ui("还原")) { sizeBinding.wrappedValue = 1 }.glassAction().controlSize(.small)
                }
                Slider(value: sizeBinding, in: 0.75...1.75, step: 0.05)
                    .accessibilityLabel(ui("猫头鹰大小"))
                HStack {
                    Text(ui("猫头鹰动效")).fontWeight(.medium)
                    Spacer()
                    Picker(ui("猫头鹰动效"),selection:Binding(
                        get: { OwlMotion.preference(motion,reduced:reduceMotion) },
                        set: { choice in
                            motion = choice.rawValue
                            mascot.reaction = Reaction(.pet)
                        })) {
                        ForEach(OwlMotion.allCases,id:\.self) { choice in Text(ui(choice.rawValue)).tag(choice) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width:228)
                }
            }.padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Label(ui("默认摘要档位"),systemImage:"text.alignleft").fontWeight(.semibold)
                    Spacer()
                    Picker(ui("默认摘要档位"),selection:Binding(
                        get:{ summaryDetail },set:{ selectedDetail = $0 })) {
                        ForEach(SummaryDetail.allCases,id:\.self) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width:228)
                    .accessibilityIdentifier("summary-detail")
                }
                Text(summaryDetail.hint)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Text(ui("仅处理当前答复。会话档位优先于项目档位。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(14).background(Theme.surface,in:RoundedRectangle(cornerRadius:15))
            .disabled(busy)
            .animation(reduceMotion ? nil : .easeInOut(duration:0.18), value:summaryDetail)
            VStack(alignment: .leading, spacing: 10) {
                Picker(ui("摘要服务"), selection: $profile.enabled) {
                    Text(ui("Codex 账户")).tag(false)
                    Text(ui("自定义 API")).tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth:.infinity)
                 .onChange(of:profile.enabled) { _,custom in
                     note = ""
                     if !custom && codexModels.isEmpty { Task { await loadCodexModels() } }
                 }
                if profile.enabled {
                    Text(ui("API 地址")).fontWeight(.medium)
                    TextField("https://example.com/v1", text: Binding(
                        get: { profile.address },
                        set: { address in
                            if profile.address != address {
                                profile.address = address
                                profile.models = []
                                profile.model = ""
                                note = ""
                            }
                        }
                    )).accessibilityLabel(ui("API 地址"))
                    HStack {
                        Text("API Key").fontWeight(.medium)
                        Spacer()
                        if canReuse {
                            Button(ui("移除密钥")) { useStoredKey = false; key = ""; note = ui("保存后移除密钥") }
                                .glassAction().controlSize(.small)
                        }
                    }
                    SecureField(canReuse ? ui("已保存在钥匙串，留空沿用") : ui("无需密钥时可留空"), text: $key)
                        .accessibilityLabel("API Key").onChange(of: key) { _,_ in note = "" }
                    HStack {
                        Text(ui("默认模型")).fontWeight(.medium)
                        Spacer()
                        GlassGroup {
                            HStack(spacing:8) {
                                Button(ui("获取模型")) { perform(.fetch) }.glassAction()
                                Button(ui("测试模型")) { perform(.test) }.glassAction().disabled(profile.model.isEmpty)
                            }
                        }
                    }
                    HStack {
                        TextField(ui("输入模型 ID 或从列表选择"),text: $profile.model).accessibilityLabel(ui("自定义默认模型"))
                        if !profile.models.isEmpty {
                            Menu(ui("选择模型")) {
                                ForEach(profile.models, id: \.self) { id in
                                    Button {
                                        profile.model = id
                                        note = ""
                                    } label: {
                                        if profile.model == id { Label(id,systemImage:"checkmark") }
                                        else { Text(verbatim:id) }
                                    }
                                }
                            }.glassAction().fixedSize()
                        }
                    }
                    Text(ui("兼容 OpenAI 的 Chat Completions 接口。测试会发送一次简短请求。"))
                        .font(.caption).foregroundStyle(.primary.opacity(0.80)).fixedSize(horizontal:false,vertical:true)
                } else if codexModels.isEmpty {
                    HStack {
                        Text(ui("默认模型"))
                        Spacer()
                        Text(failed ? ui("暂时不可用") : ui("正在加载…")).foregroundStyle(.secondary)
                    }
                } else {
                    DefaultModelPicker(models:codexModels,selection:$codexModel)
                    Text(ui("使用本机 Codex 账户。会话模型优先于项目模型。未单独选择时使用默认模型。"))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).disabled(busy).textFieldStyle(.roundedBorder)
             .padding(14).background(Theme.surface,in:RoundedRectangle(cornerRadius:15))
             .animation(.easeInOut(duration:0.18),value:profile.enabled)
            if busy {
                HStack { ProgressView().controlSize(.small); Text(ui("正在处理…")) }
            } else if !note.isEmpty {
                Text(note).font(.callout).foregroundStyle(failed ? Color.red : Theme.accent)
                    .fixedSize(horizontal:false,vertical:true)
            }
            }.frame(maxWidth:.infinity,alignment:.leading)
             .animation(.easeInOut(duration:0.16),value:busy)
            }
            Text(localized("当前有 \(choices.rows.filter(\.active).count) 个会话启用摘要。归档期间暂停生成。", "Active chats: \(choices.rows.filter(\.active).count). Archiving pauses summaries."))
                .font(.caption).foregroundStyle(.primary.opacity(0.80)).fixedSize(horizontal:false,vertical:true)
        }
        .task {
            profile = choices.provider
            useStoredKey = profile.credential != nil
            if !profile.enabled { await loadCodexModels() }
        }
    }

    private func loadCodexModels() async {
        if !choices.provider.enabled && !choices.panel.models.isEmpty {
            codexModels = choices.panel.models
            codexModel = choices.defaultModel
            return
        }
        do {
            let original = try JSONDecoder().decode(PanelData.self, from: await Sessions.run(["panel"]))
            codexModels = original.models
            codexModel = original.prefs["default"] ?? original.defaultModel
        } catch { failed = true; note = ui("无法加载 Codex 模型") }
    }

    enum Action { case fetch, test, save }

    private func perform(_ action: Action) {
        guard !busy else { return }
        busy = true
        note = ""
        failed = false
        Task {
            defer { busy = false }
            do {
                var next = profile
                let changedDetail = selectedDetail != nil && summaryDetail != choices.defaultDetail
                let sameModel = next.enabled || codexModel.isEmpty || codexModel == choices.defaultModel
                let sameKey = !next.enabled || (key.isEmpty && (next.credential == nil || canReuse))
                if action == .save && changedDetail && next == choices.provider && sameModel && sameKey {
                    // A detail-only edit must not read or rotate an API credential.
                    try await choices.saveDetail(summaryDetail,scope:"default")
                    choices.message = ui("默认档位已设为") + summaryDetail.title + ui("。下次生成时生效。")
                    close()
                    return
                }
                if next.enabled {
                    next.address = next.address.trimmingCharacters(in:.whitespacesAndNewlines)
                    next.model = next.model.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !next.address.isEmpty else { throw SessionFailure(error:ui("请填写 API 地址")) }
                    if action != .fetch && next.model.isEmpty { throw SessionFailure(error:ui("请先选择或填写模型")) }
                    let secret = key.isEmpty && canReuse && action != .save ? try KeyStore.read(profile.credential) : key
                    if action == .fetch {
                        let data = try await Sessions.run(["api-models"], input: next.input(secret:secret))
                        let ids = try JSONDecoder().decode([String].self, from:data)
                        profile.models = ids
                        if !ids.contains(profile.model) { profile.model = ids.first ?? "" }
                        note = localized("已获取 \(ids.count) 个模型，可选择后测试", "Found \(ids.count) models. Select one to test.")
                        return
                    }
                    if action == .test {
                        _ = try await Sessions.run(["api-test"], input: next.input(secret:secret))
                        note = ui("模型已返回测试答复")
                        return
                    }
                    _ = try await Sessions.run(["api-validate"], input: next.input())
                    if !next.models.contains(next.model) { next.models.insert(next.model,at:0) }
                    if !key.isEmpty { next.credential = try KeyStore.add(key) }
                    else if !canReuse { next.credential = nil }
                } else {
                    if !codexModel.isEmpty {
                        _ = try await Sessions.run(["choose-model","default",codexModel])
                    }
                    next = choices.provider
                    next.enabled = false
                }
                let previous = choices.provider.credential
                next.generation = UUID().uuidString
                do { try next.save() } catch {
                    if next.credential != previous { KeyStore.remove(next.credential) }
                    throw error
                }
                choices.provider = next
                if next.credential != previous { KeyStore.remove(previous) }
                key = ""
                if changedDetail {
                    try await choices.saveDetail(summaryDetail,scope:"default")
                } else {
                    await choices.refresh()
                }
                choices.message = ui("设置已保存")
                close()
            } catch {
                failed = true
                note = error.localizedDescription
            }
        }
    }
}
