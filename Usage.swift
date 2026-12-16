import SwiftUI

enum SummaryDetail: String, CaseIterable, Decodable {
    case brief, standard, memory

    var title: String {
        switch self {
        case .brief: return ui("精简")
        case .standard: return ui("标准")
        case .memory: return "Memory"
        }
    }

    var hint: String {
        switch self {
        case .brief: return ui("用一两句话概括结果和最重要的待办。")
        case .standard: return ui("用 1 至 3 条摘要记录结果、决定和待办。")
        case .memory: return ui("先列要点，再保留背景、决策依据、参数和验证结果。可能增加输出 token。")
        }
    }
}

struct SummaryUsage: Decodable {
    let model, provider, requested: String
    let input, cached, output, total: Int?
    var detail: SummaryDetail? = nil
}

struct ModelUsage: Decodable, Identifiable {
    let model, provider: String
    let count, missing: Int
    let input, cached, output, total: Int?
    var id: String { provider + ":" + model }
}

struct UsageReport: Decodable {
    let today, all: [ModelUsage]
}

struct UsageTotals {
    let count, missing: Int
    let total: Int?

    init(_ models: [ModelUsage]) {
        count = models.reduce(0) { $0 + $1.count }
        missing = models.reduce(0) { $0 + $1.missing }
        total = count > 0 && missing == count ? nil : models.compactMap(\.total).reduce(0, +)
    }
}

func tokenText(_ value: Int?) -> String {
    guard let value else { return ui("用量未返回") }
    return value.formatted() + " tokens"
}

private func sourceName(_ provider: String) -> String {
    provider == "codex" ? "Codex" : ui("自定义 API")
}

/// Keep the version visible, even when two releases share a family icon.
struct ModelMark {
    let title, symbol: String
    let tint: Color

    init(_ model: String) {
        let parts = model.split(separator:"-", omittingEmptySubsequences:false)
        if parts.count == 3, parts[0] == "gpt", let family = parts.last,
           ["sol","astra","luna","terra"].contains(family) {
            title = String(parts[1]) + " " + family.capitalized
        } else {
            title = model
        }
        switch parts.last {
        case "sol":
            symbol = "sun.max.fill"
            tint = model == "gpt-6-sol" ? .pink : model == "gpt-6.1-sol" ? .red : .orange
        case "astra":
            symbol = "sparkles"
            tint = model == "gpt-6-astra" ? .teal : model == "gpt-6.2-astra" ? .indigo : .purple
        case "luna":  (symbol,tint) = ("moon.stars.fill", model == "gpt-5.6-luna" ? .cyan : .blue)
        case "terra": (symbol,tint) = ("leaf.fill", .green)
        default:
            // Swift's hashValue changes on relaunch. An ID must keep its color.
            let colors: [Color] = [.teal,.blue,.pink,.purple,.indigo,.orange,.mint,.cyan]
            let slot = model.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
            (symbol,tint) = ("cpu", colors[slot & (colors.count-1)])
        }
    }
}

struct ModelBadge: View {
    let model: String
    var body: some View {
        let mark = ModelMark(model)
        HStack(spacing:4) {
            Image(systemName:mark.symbol).foregroundStyle(mark.tint).accessibilityHidden(true)
            Text(verbatim:mark.title).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(.primary)
        }
        .font(.system(size:11,weight:.semibold))
        .padding(.horizontal,7).padding(.vertical,3)
        .background(mark.tint.opacity(0.14),in:Capsule())
        .accessibilityElement(children:.ignore).accessibilityLabel(model)
        .help(model)
    }
}

private struct TokenBreakdown: View {
    let input, cached, output: Int?
    var body: some View {
        HStack(spacing:8) {
            metric(ui("输入"),input)
            metric(ui("其中缓存命中"),cached)
            metric(ui("输出"),output)
        }
    }
    private func metric(_ title:String,_ count:Int?) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(count?.formatted() ?? "—")
                .font(.system(size:13,weight:.medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth:.infinity,alignment:.leading)
         .accessibilityElement(children:.combine)
    }
}

struct SummaryUsageView: View {
    let usage: SummaryUsage?
    var detailed = false
    var showPrevious = false
    var body: some View {
        if let usage {
            VStack(alignment:.leading,spacing:9) {
                HStack(spacing:6) {
                    if showPrevious {
                        Text(ui("上次")).font(.caption).foregroundStyle(.secondary).fixedSize()
                    }
                    ModelBadge(model:usage.model)
                    if let level = usage.detail {
                        Text(level.title).font(.caption.weight(.medium)).fixedSize()
                            .foregroundStyle(level == .memory ? Theme.accent : .secondary)
                            .help(ui("生成档位 · ") + level.title)
                    }
                    Spacer(minLength:0)
                    Text(tokenText(usage.total)).monospacedDigit().fixedSize()
                        .font(.system(size:12,weight:.semibold)).foregroundStyle(Theme.accent)
                }
                if detailed {
                    Text(sourceName(usage.provider) + " · " + usage.model)
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                    if usage.requested != usage.model {
                        Text(ui("请求模型 · ") + usage.requested).font(.caption).foregroundStyle(.secondary)
                    }
                    TokenBreakdown(input:usage.input,cached:usage.cached,output:usage.output)
                }
            }
        } else {
            Label(ui("模型和用量未记录"),systemImage:"clock")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct UsageButton: View {
    let report: UsageReport?
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let totals = UsageTotals(report?.today ?? [])
        Button(action:open) {
            HStack(spacing:7) {
                Image(systemName:"chart.bar.fill").accessibilityHidden(true)
                Text(ui("今日摘要用量"))
                Spacer(minLength:2)
                if totals.missing > 0 && totals.total != nil {
                    Text(ui("部分")).font(.caption).foregroundStyle(.secondary)
                }
                Text(report == nil ? "—" : tokenText(totals.total))
                    .monospacedDigit().fontWeight(.semibold)
                    .contentTransition(.numericText())
                    .animation(reduced ? nil : .easeOut(duration:0.2),value:totals.total)
                Image(systemName:"chevron.right").font(.caption.bold())
            }
            .font(.callout.weight(.medium)).foregroundStyle(Theme.accent)
            .padding(.horizontal,12).frame(height:30).contentShape(Capsule())
            .controlGlass(in:Capsule(),tint:Theme.mint.opacity(0.13))
        }
        .buttonStyle(PressFeedback()).accessibilityIdentifier("summary-usage")
        .help(ui("按模型查看今日和累计用量"))
    }
}

struct UsageView: View {
    let report: UsageReport?
    let close: () -> Void
    @State private var allTime = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var models: [ModelUsage] { (allTime ? report?.all : report?.today) ?? [] }
    private var totals: UsageTotals { UsageTotals(models) }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                Button(action:close) { Label(ui("返回"),systemImage:"chevron.left") }.glassAction()
                Text(ui("摘要用量")).font(.system(size:18,weight:.bold))
                Spacer()
                Picker(ui("统计时段"),selection:$allTime) {
                    Text(ui("今天")).tag(false)
                    Text(ui("累计")).tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width:132)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    overview
                    if models.isEmpty {
                        VStack(spacing:10) {
                            Image(systemName:"chart.bar.xaxis").font(.system(size:28)).foregroundStyle(Theme.accent)
                            Text(report == nil ? ui("正在读取用量…") : allTime ? ui("还没有用量记录") : ui("今天还没有用量记录"))
                                .font(.headline)
                            Text(ui("生成新摘要后，这里会按模型显示用量。"))
                                .font(.callout).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity).padding(.vertical,36)
                    } else {
                        ForEach(models) { item in modelCard(item) }
                    }
                    Text(ui("这里只统计猫头鹰生成的摘要。输入已包含缓存命中。\n统计从本次更新开始。「—」表示缺少分项数据。"))
                        .font(.caption).foregroundStyle(.secondary)
                        .lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                        .padding(.horizontal,4)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            .id(allTime).transition(.opacity)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .animation(reduced ? nil : .easeInOut(duration:0.18),value:allTime)
    }

    private var overview: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(alignment:.firstTextBaseline) {
                Text(tokenText(totals.total))
                    .font(.system(size:24,weight:.bold)).monospacedDigit()
                    .foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
                Spacer(minLength:4)
                Text(localized("\(totals.count) 次摘要", "Summaries: \(totals.count)")).font(.callout).foregroundStyle(.secondary)
            }
            if let total = totals.total, total > 0 {
                GeometryReader { proxy in
                    HStack(spacing:0) {
                        ForEach(models) { item in
                            ModelMark(item.model).tint
                                .frame(width:proxy.size.width * CGFloat(item.total ?? 0) / CGFloat(total))
                        }
                    }
                }.frame(height:7).clipShape(Capsule()).accessibilityHidden(true)
            }
            if totals.missing > 0 {
                Text(localized("有 \(totals.missing) 次摘要缺少用量。合计只含已知用量。", "Missing usage: \(totals.missing). Totals include known usage only."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16).frame(maxWidth:.infinity,alignment:.leading)
        .background(LinearGradient(colors:[Theme.mint.opacity(0.28),Theme.surface],
                                   startPoint:.topLeading,endPoint:.bottomTrailing),
                    in:RoundedRectangle(cornerRadius:16))
    }

    private func modelCard(_ item:ModelUsage) -> some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                ModelBadge(model:item.model)
                Spacer(minLength:4)
                Text(tokenText(item.total)).font(.headline).monospacedDigit().fixedSize()
            }
            HStack {
                Text(sourceName(item.provider) + " · " + item.model)
                    .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(item.model)
                Spacer(minLength:2)
                Text(localized("\(item.count) 次摘要", "Summaries: \(item.count)")).fixedSize()
            }.font(.caption).foregroundStyle(.secondary)
            TokenBreakdown(input:item.input,cached:item.cached,output:item.output)
            if item.missing > 0 && item.total != nil {
                Text(localized("其中 \(item.missing) 次缺少用量", "Missing usage: \(item.missing)")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14).background(Theme.surface,in:RoundedRectangle(cornerRadius:15))
    }
}
