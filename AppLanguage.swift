import Foundation
import Observation

enum AppLanguage: String, CaseIterable {
    case system, chinese = "zh-Hans", english = "en"

    func resolved(preferred: [String]) -> AppLanguage {
        guard self == .system else { return self }
        for code in preferred {
            switch Locale(identifier:code).language.languageCode?.identifier {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    var label: String {
        switch self {
        case .system: return localized("跟随系统", "System")
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }
}

// SwiftUI observes reads from the shared store, including those in nested
// views. Keep the view hierarchy intact so edits in Settings survive a switch.
final class LanguageSettings: Observable, @unchecked Sendable {
    static let shared = LanguageSettings()
    static let key = "interfaceLanguage"
    static let changed = Notification.Name("OwlInterfaceLanguageChanged")
    private let defaults: UserDefaults
    private let registrar = ObservationRegistrar()

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var selection: AppLanguage {
        get {
            registrar.access(self, keyPath: \.selection)
            return AppLanguage(rawValue:defaults.string(forKey:Self.key) ?? "") ?? .system
        }
        set {
            guard selection != newValue else { return }
            registrar.withMutation(of:self, keyPath: \.selection) {
                defaults.set(newValue.rawValue,forKey:Self.key)
            }
            NotificationCenter.default.post(name:Self.changed,object:self)
        }
    }

    func systemDidChange() {
        guard selection == .system else { return }
        registrar.withMutation(of:self, keyPath: \.selection) {}
        NotificationCenter.default.post(name:Self.changed,object:self)
    }

    var current: AppLanguage { selection.resolved(preferred:Locale.preferredLanguages) }
    var locale: Locale { Locale(identifier:current == .english ? "en_US" : "zh_CN") }
}

func localized(_ chinese:String, _ english:String) -> String {
    LanguageSettings.shared.current == .english ? english : chinese
}

// Translate built-in labels only. User titles, paths, model IDs and saved
// replies are never run through this lookup.
func ui(_ key:String) -> String {
    guard LanguageSettings.shared.current == .english else { return key }
    return englishLabels[key] ?? key
}

// Python stores stable status values so a language change never affects the
// work queue. Translate known messages only at the display boundary.
func serviceText(_ value:String) -> String {
    guard LanguageSettings.shared.current == .english else { return value }
    if value.hasPrefix("已记录 "), value.hasSuffix("%") {
        return "Progress: " + value.dropFirst("已记录 ".count)
    }
    if value.hasPrefix("接口请求失败（HTTP "), value.hasSuffix("）") {
        return "API request failed (HTTP " + value.dropFirst("接口请求失败（HTTP ".count).dropLast() + ")"
    }
    if value.hasSuffix(" 正在总结") {
        return "Summarizing · " + value.dropLast(" 正在总结".count)
    }
    return englishLabels[value] ?? value
}

private let englishLabels: [String:String] = [
    "设置": "Settings",
    "还原": "Reset",
    "会话": "Chats",
    "保存": "Save",
    "猫头鹰大小": "Owl size",
    "猫头鹰动效": "Motion",
    "静止": "Still",
    "轻柔": "Gentle",
    "灵动": "Lively",
    "星星秋千": "Star swing",
    "树枝倒挂": "Branch",
    "倒挂的猫头鹰": "Hanging owl",
    "猫头鹰": "Owl",
    "已关闭": "Off",
    "普通外观": "Plain",
    "仅按钮": "Buttons only",
    "全界面": "Entire app",
    "通透": "Clear",
    "标准": "Standard",
    "关闭会话面板": "Close chats",
    "打开会话面板": "Open chats",
    "搜索项目或会话": "Search projects or chats",
    "清除搜索": "Clear search",
    "液态玻璃": "Liquid Glass",
    "液态玻璃设置": "Liquid Glass settings",
    "设置液态玻璃的范围和透明度": "Change where Liquid Glass appears and how transparent it is",
    "返回设置": "Back to settings",
    "只还原液态玻璃设置": "Reset only Liquid Glass settings",
    "液态玻璃需要 macOS 26 或更高版本。": "Liquid Glass requires macOS 26 or later.",
    "系统已开启“减少透明度”。当前使用普通外观。": "Reduce Transparency is on. Using the plain appearance.",
    "应用范围": "Apply to",
    "玻璃材质": "Glass style",
    "背板透明度": "Background transparency",
    "按钮透明度": "Button transparency",
    "调整后立即生效。应用会自动保存外观设置。": "Appearance changes apply and save automatically.",
    "向右拖动可提高透明度": "Drag right for more transparency",
    "效果预览": "Preview",
    "摸摸预览猫头鹰": "Pet the preview owl",
    "%.2f 秒": "%.2f s",
    "边缘停靠": "Edge docking",
    "边缘停靠设置": "Edge docking settings",
    "只还原边缘停靠设置": "Reset only docking settings",
    "收起延迟": "Hide delay",
    "鼠标移开后，猫头鹰会等这段时间再收起。": "How long the owl waits to hide after the pointer leaves.",
    "顶部倒挂": "Hang from the top",
    "移到顶部倒挂": "Hang from the top",
    "也可以把猫头鹰拖到屏幕上沿。": "You can also drag the owl to the top edge.",
    "调整后立即生效。应用会自动保存停靠设置。": "Docking changes apply and save automatically.",
    "默认摘要档位": "Detail",
    "仅处理当前答复。会话档位优先于项目档位。": "One reply at a time. Chat settings override project settings.",
    "摘要服务": "Summary provider",
    "Codex 账户": "Codex account",
    "自定义 API": "Custom API",
    "API 地址": "API URL",
    "移除密钥": "Remove key",
    "保存后移除密钥": "Save to remove the key.",
    "已保存在钥匙串，留空沿用": "Leave blank to use the saved key",
    "无需密钥时可留空": "Optional if no key is required",
    "默认模型": "Default model",
    "获取模型": "List models",
    "测试模型": "Test model",
    "输入模型 ID 或从列表选择": "Enter a model ID or choose one",
    "自定义默认模型": "Default API model",
    "选择模型": "Choose model",
    "兼容 OpenAI 的 Chat Completions 接口。测试会发送一次简短请求。": "Use an OpenAI-compatible Chat Completions endpoint. Testing sends a short request.",
    "暂时不可用": "Unavailable",
    "正在加载…": "Loading…",
    "使用本机 Codex 账户。会话模型优先于项目模型。未单独选择时使用默认模型。": "Use your local Codex account. Chat models override project models. Otherwise the default applies.",
    "正在处理…": "Working…",
    "无法加载 Codex 模型": "Could not load Codex models.",
    "默认档位已设为": "Default detail set to ",
    "。下次生成时生效。": ". Applies to the next summary.",
    "请填写 API 地址": "Enter an API URL.",
    "请先选择或填写模型": "Select a model or enter its ID.",
    "模型已返回测试答复": "The model responded to the test.",
    "设置已保存": "Settings saved.",
    "无法读取接口配置": "Could not read API settings.",
    "无法写入钥匙串，请检查访问权限": "Cannot save to Keychain. Check access permissions.",
    "无法读取钥匙串，请重新填写 API Key": "Cannot read Keychain. Enter the API key again.",
    "Perch Owl 会话与设置": "Perch Owl · Chats and Settings",
    "Perch Owl 桌面伙伴": "Perch Owl Desktop Companion",
    "摘要服务不可用，请检查设置。": "Summary service unavailable. Check settings.",
    "正在总结": "Summarizing",
    "上次 ": "Last ",
    "最近保存 · ": "Last saved · ",
    "等待新答复 · ": "Waiting for a reply · ",
    "已选会话均已归档": "All selected chats archived",
    "取消归档后自动恢复摘要": "Unarchive to resume summaries",
    "单击摸摸它 · 双击管理会话 · 拖到屏幕边缘收起": "Click to pet · Double-click for chats · Drag to an edge to hide",
    "显示／隐藏小窗": "Show or Hide Owl",
    "移回右下角": "Move to Bottom Right",
    "选择摘要会话": "Choose Chats",
    "设置…": "Settings…",
    "退出桌面伙伴": "Quit Perch Owl",
    "隔夜实验助手…": "Experiment Monitor…",
    "未能保存摘要档位，请重试": "Could not save the detail level. Try again.",
    "已保存默认模型。独立选择的模型保持不变。": "Default model saved. Overrides are unchanged.",
    "已保存模型。下次生成时生效。": "Model saved for the next summary.",
    "未能保存模型，请重新选择": "Could not save the model. Choose it again.",
    "已有备份在运行，请稍后刷新": "Backup in progress. Refresh later.",
    "请先启用 Claude-Mem 本地备份": "Enable Claude-Mem local backups first.",
    "未能确认备份结果，请刷新查看": "Could not confirm backup. Refresh to check.",
    "未能刷新 Codex 模型列表": "Could not refresh Codex models.",
    "已刷新会话和备份状态": "Chats and backup status refreshed.",
    "暂无待重试的摘要": "No summaries to retry.",
    "无法安排重试，请刷新会话列表": "Could not schedule retries. Refresh your chats.",
    "未读取到 Codex 会话。隔夜实验可独立使用。": "Could not read Codex chats. Experiment monitoring still works.",
    "已停止此会话的后续摘要": "Summaries stopped for this chat.",
    "已开启，从下一轮完整答复开始": "Enabled for the next completed reply.",
    "切换失败：": "Could not update chat · ",
    " 个模型": " models",
    "暂无可选模型": "No models available",
    "未找到 · ": "Unavailable · ",
    "默认模型 · ": "Default model · ",
    "已展开": "Expanded",
    "已收起": "Collapsed",
    "收起": "Collapse ",
    "展开": "Expand ",
    "继承 · ": "Inherit · ",
    "项目摘要档位": "Project detail",
    "会话摘要档位": "Chat detail",
    "已保存摘要档位。下次生成时生效。": "Detail level saved for the next summary.",
    "档位 · ": "Detail · ",
    "已归档 · 摘要暂停": "Archived · Paused",
    "已归档": "Archived",
    "会话 ": "Chat ",
    "下次": "Next",
    "总结此会话": "Summarize this chat",
    "总结 ": "Summarize ",
    "取消归档后自动恢复。关闭开关可停止自动恢复。": "Unarchive to resume. Turn off to keep summaries paused.",
    "请先在 Codex 取消归档。": "Unarchive this chat in Codex first.",
    "会话模型 · ": "Chat model · ",
    "继承": "Inherit",
    "此会话还没有摘要": "No summary for this chat yet",
    "项目 ": "Project ",
    "继承默认": "Use default",
    "刷新会话和备份": "Refresh chats and backups",
    "刷新会话、模型和备份": "Refresh chats, models and backups",
    "刷新": "Refresh",
    "网页版": "Web",
    "摸摸猫头鹰": "Pet the owl",
    "会话摘要": "Chat summaries",
    "只看已选": "Selected only",
    "已开启": "On",
    "收起分组": "Collapse all",
    "展开分组": "Expand all",
    "收起所有分组，保留展开位置": "Collapse groups and remember open chats",
    "展开所有分组": "Expand all groups",
    "没有匹配的会话": "No matching chats",
    "项目": "Projects",
    "独立会话": "Standalone chats",
    "摘要存储位置": "Summary storage",
    "在访达中显示 ": "Reveal in Finder · ",
    "重试摘要": "Retry",
    "备份中…": "Backing up…",
    "备份成功": "Backed up",
    "立即备份": "Back up now",
    "今天 HH:mm:ss": "'Today' HH:mm:ss",
    "昨天 HH:mm:ss": "'Yesterday' HH:mm:ss",
    "本次备份  ": "Backed up  ",
    "最近备份  ": "Last backup  ",
    "已生成本地备份": "Local backup created",
    "尚无备份": "No backups yet",
    "本地备份未启用": "Local backups off",
    "无法读取本地备份状态": "Backup status unavailable",
    "上次备份失败": "Last backup failed",
    "最新 ": "Latest ",
    "Claude-Mem 本地数据库": "Local Claude-Mem database",
    "将 Claude-Mem 数据库备份到本机": "Back up the Claude-Mem database locally",
    "今天 HH:mm": "'Today' HH:mm",
    "昨天 HH:mm": "'Yesterday' HH:mm",
    "M月d日 HH:mm": "MMM d HH:mm",
    "yyyy年M月d日 HH:mm": "MMM d, yyyy HH:mm",
    "复制": "Copy",
    "已复制": "Copied",
    "复制完整摘要": "Copy full summary",
    "阅读全文": "Read more",
    "还有待办": "Tasks pending",
    "含详细记录": "Includes details",
    "最近摘要": "Recent summaries",
    "上一条摘要": "Previous summary",
    "下一条摘要": "Next summary",
    "返回": "Back",
    "显示方式": "Display",
    "要点": "Highlights",
    "原文": "Full text",
    "复制原文": "Copy full text",
    "复制要点": "Copy highlights",
    "查看完整摘要": "View full summary",
    "待办 · ": "To do · ",
    "正在连接": "Connecting",
    "读取本机服务状态": "Checking local service",
    "摘要": "Summary",
    "观察": "Observation",
    "最近入队 · ": "Queued · ",
    "自动摘要已关闭": "Auto-summary off",
    "没有新的摘要任务": "No new summaries",
    "有任务等待处理": "Jobs pending",
    "等待项目来源信息": "Waiting for project info",
    "等待摘要任务": "Waiting for summaries",
    "还没有已保存的摘要": "No saved summaries yet",
    "服务未连接": "Service offline",
    "稍后自动重试": "Will retry automatically",
    "已完成": "Done",
    "异常": "Error",
    "更新超时": "Stale",
    "运行中": "Running",
    "等待中": "Waiting",
    "已停止": "Stopped",
    "未完成": "Partial",
    "本地快照": "Snapshot",
    "仅预演": "Preview",
    "待核对": "Pending",
    "待核实": "Unknown",
    "更新时间未知": "Update time unknown",
    "添加实验以开始监控": "Add a run to start monitoring",
    "请先核对待确认项。未经确认不要重跑。": "Review pending items first. Confirm before rerunning.",
    "添加监控": "Start monitoring",
    "选择实验状态 JSON 文件。需包含 state、completed 和 total 字段。": "Choose a JSON status file containing state, completed and total.",
    "只读监控 SSH 实验": "Read-only SSH monitoring",
    "使用本机 SSH 配置，每两分钟读取一个 JSON 文件。请确认主机可信。远端需安装 Python 3。": "Reads one JSON file every two minutes using your SSH config. Choose a trusted host with Python 3 installed.",
    "SSH 主机别名": "SSH host alias",
    "开启监控": "Start monitoring",
    "取消": "Cancel",
    "请填写主机别名和 JSON 绝对路径。仅支持英文字母、数字、点、短横线和下划线。": "Enter a host alias and absolute JSON path. Use letters, digits, dots, hyphens, underscores and slashes.",
    "监控已暂停": "Monitoring paused",
    "扫描失败 · 请检查目录": "Scan failed · Check folder",
    "正在核对本机结果…": "Checking local results…",
    "无法核实": "Unverified",
    "检查 ": "Checked ",
    "隔夜实验": "Experiments",
    "查看各批次进度和异常": "Show progress and issues",
    "隔夜实验助手": "Experiment Monitor",
    "实时监控": "Monitor",
    "桌面显示实验": "Show on desktop",
    "筛选项目": "Filter by project",
    "筛选实验": "Filter runs",
    "记录": "History",
    "本机查询失败": "Local check failed",
    "本机 5 秒 · ": "Local 5s · ",
    "正在核对 SSH…": "Checking SSH…",
    "SSH 2 分钟 · ": "SSH 2m · ",
    "查询失败": "Check failed",
    "复制交接": "Copy report",
    "只复制当前筛选的实验": "Copy only filtered runs",
    "先看看实验进度长什么样": "Try the experiment monitor",
    "示例数据保存在应用内，无需登录。": "The sample is included. No sign-in required.",
    "载入示例": "Load demo",
    "有自己的状态文件？点击下方「添加实验」。": "Have a status file? Click Add experiment below.",
    "当前筛选下没有实验": "No matching runs",
    "暂停监控不影响实验。": "Pausing does not stop your run.",
    "取消置顶": "Unpin",
    "本机 + SSH 只读": "Local + SSH",
    "仅核对本机文件": "Local only",
    "监控来源": "Sources",
    "编辑 SSH 来源…": "Edit SSH source…",
    "添加 SSH 来源…": "Add SSH source…",
    "停止并移除 SSH 来源": "Remove SSH source",
    "移除示例": "Remove demo",
    "停止监控 · ": "Stop monitoring · ",
    "添加实验": "Add experiment",
    "取消桌面置顶": "Unpin from desktop",
    "在猫头鹰上显示此实验": "Pin to the owl",
    "桌面置顶 ": "Pin to desktop · ",
    "收起依据": "Hide details",
    "查看依据": "Show details",
    "记录 ": "Updated ",
    "SSH · 只读": "SSH · Read only",
    "查看来源": "Show source",
    "精简": "Brief",
    "用一两句话概括结果和最重要的待办。": "One or two sentences on results and the next step.",
    "用 1 至 3 条摘要记录结果、决定和待办。": "One to three bullets on results, decisions and next steps.",
    "先列要点，再保留背景、决策依据、参数和验证结果。可能增加输出 token。": "Highlights, context, decisions, parameters and checks. May use more tokens.",
    "用量未返回": "Usage unavailable",
    "输入": "Input",
    "其中缓存命中": "Cached",
    "输出": "Output",
    "上次": "Last",
    "生成档位 · ": "Summary detail · ",
    "请求模型 · ": "Requested model · ",
    "模型和用量未记录": "Model and usage unavailable",
    "今日摘要用量": "Today’s usage",
    "部分": "Partial",
    "按模型查看今日和累计用量": "View daily and total usage by model",
    "摘要用量": "Usage",
    "统计时段": "Period",
    "今天": "Today",
    "累计": "All time",
    "正在读取用量…": "Loading usage…",
    "还没有用量记录": "No usage recorded",
    "今天还没有用量记录": "No usage today",
    "生成新摘要后，这里会按模型显示用量。": "New summaries will show usage by model.",
    "这里只统计猫头鹰生成的摘要。输入已包含缓存命中。\n统计从本次更新开始。「—」表示缺少分项数据。": "Only owl summaries count. Input includes cached tokens.\nTracking starts with this update. A dash means unavailable.",
    "项": "runs",
    "本机 JSON": "Local JSON",
    "超过 30 分钟未更新": "No updates for over 30 minutes",
    "任务报告异常": "The run reported an error",
    "任务正在等待": "Waiting to start",
    "预演数据": "Preview data",
    "请核对任务日志。": "Check the run log.",
    "进度来自状态文件。": "Progress comes from the status file.",
    "无法读取有效进度": "Could not read progress",
    "请检查 SSH 连接和远程 JSON。": "Check SSH and the remote JSON file.",
    "请核对文件权限和 JSON 格式。": "Check file permissions and JSON format.",
    "请检查 Codex 客户端和登录状态": "Check the Codex client and your sign-in.",
    "模型列表刷新失败，沿用本机缓存": "Could not refresh models. Using cached results.",
    "请检查 API 地址": "Check the API URL.",
    "请填写 API 基础地址，去掉密钥和查询参数": "Enter the base URL without keys or query parameters.",
    "远程地址请使用 HTTPS，本机可用 HTTP": "Use HTTPS for remote hosts. HTTP is allowed locally.",
    "请检查 API Key 格式": "Check the API key format.",
    "API 返回内容过大": "API response too large.",
    "密钥无效，请检查 API Key": "Invalid API key.",
    "密钥没有访问权限": "This API key lacks permission.",
    "请检查接口路径和模型名": "Check the endpoint and model ID.",
    "请求受限，请检查额度": "Rate limited. Check your quota.",
    "API 请求超时": "API request timed out.",
    "无法连接 API，请检查地址和证书": "Cannot connect. Check the URL and certificate.",
    "API 响应格式异常，请检查基础地址": "Unexpected response. Check the base URL.",
    "未识别模型列表，可手动输入模型名": "Unknown model list format. Enter a model ID manually.",
    "接口未列出模型，可手动输入模型名": "No models listed. Enter a model ID manually.",
    "请确认模型支持 Chat Completions": "Check that the model supports Chat Completions.",
    "模型没有返回正文": "Empty model response.",
    "无效的设置范围": "Invalid scope.",
    "找不到项目或会话": "Project or chat not found.",
    "未知的摘要档位": "Unknown detail level.",
    "自定义模型请在设置中选择": "Choose custom models in Settings.",
    "模型未列在当前服务中": "Model unavailable from this provider.",
    "模型未列在本机 Codex 中": "Model unavailable in Codex.",
    "找不到该会话": "Chat not found.",
    "请先在 Codex 取消归档": "Unarchive the chat in Codex first.",
    "日志不在 Codex 会话目录中": "Log outside the Codex chat directory.",
    "会话日志与编号不符": "Chat log ID mismatch.",
    "尚未找到会话日志": "Chat log not found.",
    "已安排重试": "Retry scheduled",
    "正在保存": "Saving",
    "Codex 参数不兼容": "Incompatible Codex options",
    "模型用量受限": "Model usage limit reached",
    "请重新登录 Codex": "Sign in to Codex again",
    "模型未返回摘要": "No summary returned",
    "模型摘要为空": "Empty summary",
    "云同步已配置，暂停写入": "Writes paused because cloud sync is configured",
    "本机服务拒绝保存": "Local service rejected the save",
    "找不到模型，请刷新列表": "Model unavailable. Refresh models.",
    "读取会话失败": "Could not read chat",
    "读取会话超时": "Chat read timed out",
    "生成摘要失败": "Could not generate summary",
    "生成摘要超时": "Summary timed out",
    "保存摘要失败": "Could not save summary",
    "保存摘要超时": "Save timed out",
    "接口连接失败": "Connection failed",
    "无法访问会话日志或本地设置": "Cannot access chat logs or settings.",
    "找不到日志，请先在 Codex 打开这个会话": "Log missing. Open this chat in Codex first.",
    "本地数据库暂时不可用，请稍后再试": "Local database unavailable. Try later.",
    "无法读取日志或保存开关": "Could not read the log or save the switch.",
]
