import AppKit
import SwiftUI

extension ChatChoice {
    var hasSummary: Bool { !saved.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    var savedAt: String {
        guard last > 0 else { return "" }
        let date = Date(timeIntervalSince1970:last)
        let format = DateFormatter()
        format.locale = LanguageSettings.shared.locale
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { format.dateFormat = ui("今天 HH:mm") }
        else if calendar.isDateInYesterday(date) { format.dateFormat = ui("昨天 HH:mm") }
        else { format.dateFormat = calendar.isDate(date,equalTo:Date(),toGranularity:.year) ? ui("M月d日 HH:mm") : ui("yyyy年M月d日 HH:mm") }
        return format.string(from:date)
    }
}

private struct SummaryPoints: View {
    let lines: [SummaryLine]
    var compact = false
    var body: some View {
        VStack(alignment:.leading,spacing:compact ? 6 : 15) {
            ForEach(Array(lines.enumerated()),id:\.element.id) { index,line in
                HStack(alignment:.firstTextBaseline,spacing:8) {
                    if !compact {
                        Image(systemName:line.pending ? "clock.badge" : "\(index+1).circle.fill")
                            .font(.system(size:15,weight:.semibold))
                            .foregroundStyle(line.pending ? Color.orange : Theme.accent)
                            .frame(width:18)
                    } else if !line.heading {
                        Image(systemName:line.pending ? "circle.dashed" : "circle.fill")
                            .font(.system(size:line.pending ? 11 : 6,weight:.bold))
                            .foregroundStyle(line.pending ? Color.orange : Theme.accent)
                            .frame(width:11).baselineOffset(line.pending ? 0 : 2)
                    }
                    Text(line.content)
                        .font(.system(size:compact ? 13 : 15,weight:line.heading ? .bold : .regular))
                        .lineSpacing(compact ? 2 : 5)
                        .lineLimit(compact ? (lines.count == 1 ? 3 : 2) : nil)
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }
                .padding(compact ? 0 : 11)
                .background((line.pending ? Color.orange : Theme.mint).opacity(compact ? 0 : 0.13),
                            in:RoundedRectangle(cornerRadius:12))
            }
        }
    }
}

private struct CopySummary: View {
    let text:String
    var label = ui("复制")
    @State private var copied = false
    var body: some View {
        Button {
            let board = NSPasteboard.general
            board.clearContents()
            copied = board.setString(text,forType:.string)
        } label: {
            Label(copied ? ui("已复制") : label,systemImage:copied ? "checkmark" : "doc.on.doc")
                .padding(.horizontal,10).frame(height:28).contentShape(Capsule())
                .controlGlass(in:Capsule())
        }.buttonStyle(PressFeedback()).foregroundStyle(Theme.accent)
         .help(label == ui("复制") ? ui("复制完整摘要") : label).disabled(copied)
         .task(id:copied) {
            guard copied else { return }
            try? await Task.sleep(for:.seconds(1.6))
            if !Task.isCancelled { copied = false }
         }
    }
}

private struct SummarySource: View {
    let row: ChatChoice
    var body: some View {
        HStack(spacing:5) {
            Image(systemName:row.project.isEmpty ? "bubble.left" : "folder")
            Text(row.project.isEmpty ? ui("独立会话") : row.project).lineLimit(1)
            Spacer(minLength:4)
            Text(row.savedAt).monospacedDigit().fixedSize()
        }.font(.system(size:11)).foregroundStyle(.secondary)
    }
}

struct SummaryCard: View {
    let row: ChatChoice
    var recent = false
    let read: () -> Void
    var body: some View {
        let digest = SummaryDigest(row.saved)
        let lines = digest.points
        VStack(alignment:.leading,spacing:8) {
            if recent {
                Button(action:read) {
                    Text(row.title).font(.system(size:15,weight:.semibold)).lineLimit(1)
                        .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(.plain).help(row.title)
            }
            SummarySource(row:row)
            SummaryUsageView(usage:row.usage,showPrevious:!recent)
            SummaryPoints(lines:Array(lines.prefix(2)),compact:true)
                .textSelection(.enabled)
            GlassGroup {
                HStack {
                    Button(action:read) {
                        HStack(spacing:5) {
                            Text(ui("阅读全文"))
                            Image(systemName:"chevron.right").font(.caption2.bold())
                        }.padding(.horizontal,10).frame(height:28).contentShape(Capsule())
                         .controlGlass(in:Capsule(),tint:Theme.mint.opacity(0.15))
                    }.buttonStyle(PressFeedback()).foregroundStyle(Theme.accent)
                    if lines.count > 2 {
                        Text(lines.dropFirst(2).contains(where:\.pending) ? ui("还有待办") : localized("另有 \(lines.count-2) 条", "\(lines.count-2) more"))
                            .font(.caption).foregroundStyle(.secondary)
                    } else if digest.shortened {
                        Text(ui("含详细记录")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    CopySummary(text:row.saved).id(row.saved)
                }.font(.system(size:12,weight:.semibold))
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct RecentSummaries: View {
    let rows:[ChatChoice]
    let open:Bool
    let toggle:() -> Void
    let read:(ChatChoice) -> Void
    @State private var selected:String?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let available = rows.filter { $0.on && $0.hasSummary }.sorted { $0.last > $1.last }
        let index = available.firstIndex { $0.id == selected } ?? 0
        if !available.isEmpty {
            let current = available[index]
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:6) {
                    FoldButton(title:ui("最近摘要"),open:open,toggle:toggle) {
                        Image(systemName:"sparkles")
                            .symbolEffect(.bounce,options:.nonRepeating,value:reduced ? 0 : current.last)
                        Text(ui("最近摘要")).font(.system(size:12,weight:.bold))
                        if !open {
                            Text(String(available.count)).font(.caption.monospacedDigit())
                        }
                    }
                    if open && available.count > 1 {
                        GlassGroup {
                            HStack(spacing:7) {
                                arrow("chevron.left",ui("上一条摘要"),index > 0) {
                                    selected = index == 1 ? nil : available[index-1].id
                                }
                                Text("\(index+1) / \(available.count)").font(.caption.monospacedDigit())
                                arrow("chevron.right",ui("下一条摘要"),index+1 < available.count) {
                                    selected = available[index+1].id
                                }
                            }
                        }
                    }
                }.foregroundStyle(Theme.accent).frame(height:28)
                if open {
                    SummaryCard(row:current,recent:true) { read(current) }
                        .id(current.id).transition(.opacity)
                }
            }
            .padding(.horizontal,14).padding(.vertical,10)
            .background(LinearGradient(colors:[Theme.mint.opacity(0.23),Theme.surface.opacity(0.80)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),
                        in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Theme.accent.opacity(0.15)))
            .onChange(of:available.map(\.id)) { _,ids in
                if let selected, !ids.contains(selected) { self.selected = nil }
            }
        }
    }

    private func arrow(_ icon:String,_ label:String,_ enabled:Bool, action:@escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration:0.16)) { action() }
        } label: {
            Image(systemName:icon).font(.system(size:10,weight:.bold))
                .frame(width:26,height:26).contentShape(Circle()).controlGlass(in:Circle())
        }.buttonStyle(PressFeedback()).help(label).accessibilityLabel(label).disabled(!enabled).opacity(enabled ? 1 : 0.4)
    }
}

struct SummaryReader: View {
    let row:ChatChoice
    let close:() -> Void
    @State private var original = false
    var body: some View {
        let digest = SummaryDigest(row.saved)
        VStack(alignment:.leading,spacing:14) {
            GlassGroup {
                HStack {
                    Button(action:close) { Label(ui("返回"),systemImage:"chevron.left") }.glassAction()
                    Spacer()
                    Picker(ui("显示方式"),selection:$original) {
                        Text(ui("要点")).tag(false)
                        Text(ui("原文")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:130)
                    Spacer()
                    CopySummary(text:original ? row.saved : digest.copyText,label:original ? ui("复制原文") : ui("复制要点"))
                        .id(original)
                }.foregroundStyle(Theme.accent)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    Text(row.title).font(.system(size:19,weight:.bold))
                        .fixedSize(horizontal:false,vertical:true)
                    SummarySource(row:row)
                    SummaryUsageView(usage:row.usage,detailed:true)
                    Divider()
                    if original {
                        Label(localized("摘要原文 · \(row.saved.count) 字符", "Full text · \(row.saved.count) characters"),systemImage:"doc.text")
                            .font(.callout.weight(.semibold)).foregroundStyle(Theme.accent)
                        Text(verbatim:row.saved).font(.system(size:15)).lineSpacing(5)
                            .fixedSize(horizontal:false,vertical:true)
                    } else {
                        SummaryPoints(lines:digest.points)
                        if digest.shortened {
                            Button { original = true } label: {
                                Label(ui("查看完整摘要"),systemImage:"doc.text.magnifyingglass")
                            }.buttonStyle(.link).foregroundStyle(Theme.accent)
                        }
                    }
                }.textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                 .padding(16)
                 .background(Theme.surface.opacity(0.86),in:RoundedRectangle(cornerRadius:16))
            }.id(original).transition(.opacity)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
         .animation(.easeInOut(duration:0.16),value:original)
    }
}
