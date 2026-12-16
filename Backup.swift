import SwiftUI

enum BackupPhase: Equatable {
    case ready, running, success, issue(String)

    var canStart: Bool { self != .running && self != .success }
    var buttonTitle: String {
        switch self {
        case .running: return ui("备份中…")
        case .success: return ui("备份成功")
        default: return ui("立即备份")
        }
    }
}

struct BackupCaption {
    let title, detail: String
    let warning: Bool

    init(status: BackupStatus?, phase: BackupPhase) {
        if let stamp = status?.lastSnapshotAt, stamp > 0, status?.configured == true {
            let date = Date(timeIntervalSince1970:stamp/1000)
            let calendar = Calendar.current
            let format = DateFormatter()
            format.locale = LanguageSettings.shared.locale
            if calendar.isDateInToday(date) { format.dateFormat = ui("今天 HH:mm:ss") }
            else if calendar.isDateInYesterday(date) { format.dateFormat = ui("昨天 HH:mm:ss") }
            else { format.dateFormat = "yyyy-MM-dd HH:mm:ss" }
            title = (phase == .success ? ui("本次备份  ") : ui("最近备份  ")) + format.string(from:date)
        } else if phase == .success {
            title = ui("已生成本地备份")
        } else if let status {
            title = status.configured ? ui("尚无备份") : ui("本地备份未启用")
        } else {
            title = ui("无法读取本地备份状态")
        }

        if case let .issue(message) = phase {
            warning = true
            detail = message
        } else if phase == .ready, let error = status?.lastError, !error.isEmpty {
            warning = true
            detail = ui("上次备份失败")
        } else {
            warning = false
            var info = [String]()
            if let count = status?.snapshotCount { info.append(localized("本机保留 \(count) 份", "Local copies: \(count)")) }
            if let bytes = status?.lastSnapshotBytes, bytes > 0 {
                let size = ByteCountFormatter.string(fromByteCount:bytes, countStyle:.file)
                info.append(ui("最新 ") + size)
            }
            detail = info.isEmpty ? ui("Claude-Mem 本地数据库") : info.joined(separator:" · ")
        }
    }
}

private struct BackupCheckmark: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var expanded = false

    var body: some View {
        ZStack {
            if !reduced {
                Circle().stroke(lineWidth:1.5)
                    .scaleEffect(expanded ? 1.7 : 0.6).opacity(expanded ? 0 : 0.75)
                    .animation(.easeOut(duration:0.58),value:expanded)
            }
            Image(systemName:"checkmark.circle.fill").font(.system(size:16,weight:.semibold))
                .scaleEffect(reduced || expanded ? 1 : 0.35)
                .animation(reduced ? nil : .spring(duration:0.42,bounce:0.4),value:expanded)
        }
        .frame(width:16,height:16)
        .onAppear { expanded = true }
    }
}

struct BackupRow: View {
    let status: BackupStatus?
    let phase: BackupPhase
    let refreshing: Bool
    let start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let caption = BackupCaption(status:status,phase:phase)
        let success = phase == .success
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:3) {
                Text(caption.title).font(.callout.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(success ? Theme.accent : Color.primary)
                    .contentTransition(reduced ? .identity : .numericText())
                    .lineLimit(1).minimumScaleFactor(0.85)
                Text(caption.detail).font(.caption)
                    .foregroundStyle(caption.warning ? Color.orange : Color.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
            .accessibilityElement(children:.combine)
            .help(caption.warning ? (status?.lastError ?? caption.detail) : caption.title)
            Button(action:start) {
                HStack(spacing:6) {
                    Group {
                        switch phase {
                        case .running: ProgressView().controlSize(.small)
                        case .success: BackupCheckmark()
                        default: Image(systemName:"arrow.down.to.line")
                        }
                    }.frame(width:16,height:16).accessibilityHidden(true)
                    Text(phase.buttonTitle).font(.callout.weight(.semibold))
                }
                .foregroundStyle(Theme.accent)
                .frame(width:106,height:34)
                .contentShape(Capsule())
                .controlGlass(in:Capsule(),tint:Theme.mint.opacity(success ? 0.52 : 0.12))
                .overlay(Capsule().strokeBorder(Theme.accent.opacity(success ? 0.35 : 0)))
            }
            .buttonStyle(PressFeedback())
            .disabled(!phase.canStart || refreshing)
            .opacity(refreshing && !success ? 0.48 : 1)
            .accessibilityIdentifier("backup-now")
            .accessibilityLabel(phase.buttonTitle)
            .accessibilityValue(caption.title)
            .help(success ? caption.title : ui("将 Claude-Mem 数据库备份到本机"))
        }
        .animation(reduced ? nil : .easeInOut(duration:0.18),value:phase)
    }
}
