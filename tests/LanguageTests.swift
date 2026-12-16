import Foundation
import Observation

@main
enum LanguageTests {
    static func main() {
        if CommandLine.arguments.contains("--labels") {
            precondition(LanguageSettings.shared.current == .english)
            precondition(ui("载入示例") == "Load demo" && ui("设置") == "Settings")
            precondition(serviceText("已记录 45.0%") == "Progress: 45.0%")
            precondition(serviceText("读取会话失败") == "Could not read chat")
            precondition(serviceText("task α / 记录") == "task α / 记录")
            let saved = "## Highlights\n- A\n- B\n- C\n## Next steps\n- Check D"
            let digest = SummaryDigest(saved)
            precondition(digest.points.map(\.plain) == ["A","B","To do · Check D"])
            print("PASS: English interface, service messages and Memory highlights")
            return
        }
        let suite = "PerchOwl.LanguageTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let store = LanguageSettings(defaults:defaults)
        precondition(store.selection == .system)
        precondition(AppLanguage.system.resolved(preferred:["zh-Hans-CN","en"]) == .chinese)
        precondition(AppLanguage.system.resolved(preferred:["en-GB","zh-CN"]) == .english)
        precondition(AppLanguage.system.resolved(preferred:["fr","zh-Hant"]) == .chinese)
        precondition(AppLanguage.system.resolved(preferred:["fr"]) == .english)
        precondition(AppLanguage.chinese.resolved(preferred:["en"]) == .chinese)
        precondition(AppLanguage.english.resolved(preferred:["zh"]) == .english)
        let notified = DispatchSemaphore(value:0)
        withObservationTracking {
            _ = store.current
        } onChange: {
            notified.signal()
        }
        store.selection = .english
        precondition(notified.wait(timeout:.now()+1) == .success)
        precondition(LanguageSettings(defaults:defaults).selection == .english)
        store.selection = .chinese
        precondition(LanguageSettings(defaults:defaults).selection == .chinese)
        store.selection = .system
        precondition(LanguageSettings(defaults:defaults).selection == .system)
        print("PASS: system selection, manual overrides, observation and persistence")
    }
}
