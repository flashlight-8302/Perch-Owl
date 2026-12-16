import AppKit
import SwiftUI

enum TuckTiming {
    static let key = "owlTuckDelay"
    static let defaultDelay = 0.15
    static let range = 0.05...1.0

    static func delay(_ defaults: UserDefaults = .standard) -> TimeInterval {
        guard let value = defaults.object(forKey:key) as? Double,
              value.isFinite, range.contains(value) else { return defaultDelay }
        return value
    }

    static func animationDuration(reduced:Bool) -> TimeInterval {
        reduced ? 0.10 : 0.16
    }

    static func label(_ seconds:Double) -> String {
        String(format:ui("%.2f 秒"),seconds)
    }
}

struct DockingLink: View {
    @ObservedObject var mascot: Model
    let open: () -> Void

    var body: some View {
        Button(action:open) {
            HStack(spacing:8) {
                Image(systemName:"rectangle.topthird.inset.filled").foregroundStyle(Theme.accent)
                Text(ui("边缘停靠")).fontWeight(.semibold)
                Spacer()
                Text(ui(mascot.perch.rawValue) + " · " + TuckTiming.label(mascot.tuckDelay))
                    .font(.callout).foregroundStyle(.secondary)
                Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }.frame(minHeight:30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(ui("边缘停靠设置"))
         .accessibilityValue(ui(mascot.perch.rawValue) + localized("，", ", ") + TuckTiming.label(mascot.tuckDelay))
    }
}

struct DockingPreferences: View {
    @ObservedObject var mascot:Model
    let close:() -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var reaction:Reaction?

    var body: some View {
        VStack(spacing:14) {
            GlassGroup {
                HStack {
                    Button(action:close) { Label(ui("设置"),systemImage:"chevron.left") }
                        .glassAction().accessibilityLabel(ui("返回设置"))
                    Spacer()
                    Button(ui("还原")) {
                        mascot.tuckDelay = TuckTiming.defaultDelay
                        mascot.perch = .preferred
                    }.glassAction().help(ui("只还原边缘停靠设置"))
                }.controlSize(.large)
            }.overlay(Text(ui("边缘停靠")).font(.headline))
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    VStack(alignment:.leading,spacing:10) {
                        HStack {
                            Label(ui("收起延迟"),systemImage:"timer").font(.headline)
                            Spacer()
                            Text(TuckTiming.label(mascot.tuckDelay)).monospacedDigit()
                                .fontWeight(.semibold).foregroundStyle(Theme.accent)
                        }
                        Slider(value:$mascot.tuckDelay,in:TuckTiming.range,step:0.05)
                            .accessibilityLabel(ui("收起延迟"))
                            .accessibilityValue(TuckTiming.label(mascot.tuckDelay))
                        Text(ui("鼠标移开后，猫头鹰会等这段时间再收起。"))
                            .font(.callout).foregroundStyle(.secondary)
                    }.padding(15).background(Theme.surface,in:RoundedRectangle(cornerRadius:16))
                    Text(ui("顶部倒挂")).font(.headline).padding(.leading,3)
                    HStack(spacing:12) {
                        ForEach(Perch.allCases,id:\.self) { style in
                            preview(style)
                        }
                    }
                    Button {
                        (NSApp.delegate as? Companion)?.hangAtTop()
                    } label: {
                        Label(ui("移到顶部倒挂"),systemImage:"arrow.up.to.line")
                            .frame(maxWidth:.infinity,minHeight:25)
                    }.glassAction(prominent:true).controlSize(.large)
                    Text(ui("也可以把猫头鹰拖到屏幕上沿。"))
                        .font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth:.infinity)
                }.padding(.horizontal,2)
            }
            Text(ui("调整后立即生效。应用会自动保存停靠设置。"))
                .font(.caption).foregroundStyle(.primary.opacity(0.80))
        }
    }

    private func preview(_ style:Perch) -> some View {
        let selected = mascot.perch == style
        return Button {
            mascot.perch = style
            reaction = Reaction(.land)
        } label: {
            VStack(spacing:9) {
                Owl(mode:.idle,edge:"top",reaction:selected ? reaction : nil,perch:style)
                    .frame(width:134,height:110)
                HStack(spacing:6) {
                    Image(systemName:selected ? "checkmark.circle.fill" : "circle")
                    Text(ui(style.rawValue)).fontWeight(.semibold)
                }.foregroundStyle(selected ? Theme.accent : Color.primary)
            }.padding(.vertical,14)
             .frame(maxWidth:.infinity)
             .background(Theme.surface,in:RoundedRectangle(cornerRadius:17))
             .background(Theme.mint.opacity(selected ? 0.47 : 0.06),in:RoundedRectangle(cornerRadius:17))
             .overlay(RoundedRectangle(cornerRadius:17)
                .strokeBorder(Theme.accent.opacity(selected ? 0.84 : 0.11),lineWidth:selected ? 1.7 : 1))
             .contentShape(RoundedRectangle(cornerRadius:17))
             .animation(.easeInOut(duration:reduced ? 0.10 : 0.18),value:selected)
        }.buttonStyle(PressFeedback())
         .accessibilityLabel(ui(style.rawValue)).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
