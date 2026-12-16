import SwiftUI

struct GlassSettingsLink: View {
    let open: () -> Void
    private var options = GlassOptions()
    init(open:@escaping () -> Void) { self.open = open }

    var body: some View {
        Button(action:open) {
            HStack(spacing:8) {
                Image(systemName:"drop.fill").foregroundStyle(Theme.accent)
                Text(ui("液态玻璃")).fontWeight(.semibold)
                Spacer()
                Text(options.summary).font(.callout).foregroundStyle(.secondary)
                Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }.frame(minHeight:30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ui("液态玻璃设置"))
        .accessibilityValue(options.summary)
        .help(ui("设置液态玻璃的范围和透明度"))
    }
}

private struct MaterialChoice: View {
    let title:String
    let first:String
    let second:String
    @Binding var selectedSecond:Bool
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack {
            Text(title).fontWeight(.medium)
            Spacer()
            GlassGroup {
                HStack(spacing:8) {
                    choice(first,second:false)
                    choice(second,second:true)
                }
            }
        }
    }

    private func choice(_ label:String, second:Bool) -> some View {
        let selected = second == selectedSecond
        return Button {
            withAnimation(reduced ? .easeInOut(duration:0.14) : .spring(duration:0.26,bounce:0.12)) {
                selectedSecond = second
            }
        } label: {
            HStack(spacing:5) {
                if selected { Image(systemName:"checkmark").font(.caption.bold()) }
                Text(label).fontWeight(selected ? .semibold : .regular)
            }
            .frame(width:94,height:31)
            .foregroundStyle(selected ? Theme.accent : Color.primary)
            .contentShape(Capsule())
            .choiceGlass(selected:selected,in:glass)
        }.buttonStyle(PressFeedback())
         .accessibilityLabel(label)
         .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct GlassPreferences: View {
    let close: () -> Void
    private var options = GlassOptions()
    init(close:@escaping () -> Void) { self.close = close }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var reaction:Reaction?

    private var motion:Animation { .easeInOut(duration:reduced ? 0.12 : 0.22) }

    var body: some View {
        VStack(spacing:13) {
            GlassGroup {
                HStack {
                    Button(action:close) { Label(ui("设置"),systemImage:"chevron.left") }
                        .glassAction().accessibilityLabel(ui("返回设置"))
                    Spacer()
                    Button(ui("还原")) { withAnimation(motion) { options.restore() } }
                        .glassAction().help(ui("只还原液态玻璃设置"))
                }.controlSize(.large)
            }
            .overlay(Text(ui("液态玻璃")).font(.headline))
            ScrollView {
                VStack(spacing:12) {
                    preview
                    VStack(spacing:12) {
                        HStack {
                            Label(ui("液态玻璃"),systemImage:"drop.fill").font(.headline).foregroundStyle(Theme.accent)
                            Spacer()
                            Toggle(ui("液态玻璃"),isOn:options.$enabled)
                                .labelsHidden().toggleStyle(.switch)
                                .accessibilityLabel(ui("液态玻璃"))
                                .accessibilityIdentifier("liquid-glass-enabled")
                                .disabled(!CompanionMaterial.supported)
                        }
                        if !CompanionMaterial.supported {
                            Text(ui("液态玻璃需要 macOS 26 或更高版本。")).font(.callout)
                        } else if options.solid && options.enabled {
                            Text(ui("系统已开启“减少透明度”。当前使用普通外观。")).font(.callout)
                        } else if options.enabled {
                            Divider()
                            MaterialChoice(title:ui("应用范围"),first:ui("仅按钮"),second:ui("全界面"),
                                           selectedSecond:Binding(get:{ !options.buttonsOnly },
                                                                  set:{ options.buttonsOnly = !$0 }))
                            MaterialChoice(title:ui("玻璃材质"),first:ui("标准"),second:ui("通透"),selectedSecond:options.$clear)
                        }
                    }.padding(15).background(Theme.surface,in:RoundedRectangle(cornerRadius:16))
                    if options.material != .plain {
                        VStack(spacing:10) {
                            if !options.buttonsOnly {
                                transparency(ui("背板透明度"),value:options.$backplate)
                                Divider()
                            }
                            transparency(ui("按钮透明度"),value:options.$buttons)
                        }.padding(15).background(Theme.surface,in:RoundedRectangle(cornerRadius:16))
                    }
                }.padding(.horizontal,1)
                 .animation(motion,value:options.enabled)
                 .animation(motion,value:options.buttonsOnly)
            }
            Text(ui("调整后立即生效。应用会自动保存外观设置。"))
                .font(.caption).foregroundStyle(.primary.opacity(0.80))
        }
    }

    private func transparency(_ title:String,value:Binding<Double>) -> some View {
        let percent = value.wrappedValue.formatted(.percent.precision(.fractionLength(0)))
        return VStack(spacing:5) {
            HStack {
                Text(title).fontWeight(.medium)
                Spacer()
                Text(percent).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.accent)
            }
            Slider(value:value,in:0...1,step:0.05)
                .accessibilityLabel(title).accessibilityValue(percent)
                .help(ui("向右拖动可提高透明度"))
        }
    }

    // A fixed color field makes refraction visible even against a plain desktop.
    private var preview: some View {
        ZStack {
            LinearGradient(colors:[Color(red:0.21,green:0.5,blue:0.75),Theme.mint,Color(red:1,green:0.76,blue:0.65)],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
            Circle().fill(Color.indigo.opacity(0.45)).frame(width:120,height:120).offset(x:108,y:-48)
            Circle().fill(Color.white.opacity(0.36)).frame(width:130,height:130).offset(x:-88,y:64)
            HStack(spacing:10) {
                Owl(mode:.idle,reaction:reaction).frame(width:50,height:50)
                VStack(alignment:.leading,spacing:3) {
                    Text(ui("效果预览")).font(.headline)
                    Text(options.summary).font(.callout).foregroundStyle(.primary.opacity(0.82))
                }
                Spacer(minLength:6)
                Button { reaction = Reaction(.pet) } label: {
                    Image(systemName:"heart.fill").font(.system(size:16))
                        .foregroundStyle(Color(red:0.91,green:0.28,blue:0.39))
                        .frame(width:38,height:38).contentShape(Circle())
                        .controlGlass(in:Circle(),tint:.pink.opacity(0.12))
                }.buttonStyle(PressFeedback()).accessibilityLabel(ui("摸摸预览猫头鹰"))
            }.padding(.horizontal,14).frame(maxWidth:294,minHeight:76)
             .background(CompanionSurface(radius:24))
        }.frame(height:128).clipShape(RoundedRectangle(cornerRadius:18))
    }
}
