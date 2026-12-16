import AppKit
import SwiftUI

enum CompanionMaterial: Equatable {
    case plain, regular, clear
    static let enabledKey = "liquidGlassEnabled"
    static let clearKey = "liquidGlassClear"
    static var supported: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }
    static func resolve(enabled:Bool, clear:Bool, reduceTransparency:Bool) -> Self {
        guard supported, enabled, !reduceTransparency else { return .plain }
        return clear ? .clear : .regular
    }
}

private struct CompanionMaterialKey: EnvironmentKey {
    static let defaultValue = CompanionMaterial.plain
}

extension EnvironmentValues {
    var companionMaterial: CompanionMaterial {
        get { self[CompanionMaterialKey.self] }
        set { self[CompanionMaterialKey.self] = newValue }
    }
}

struct GlassLevels: Equatable {
    let buttonsOnly:Bool
    let background:Double
    let controls:Double

    init(buttonsOnly:Bool = false,backplate:Double = 0,buttons:Double = 0) {
        self.buttonsOnly = buttonsOnly
        background = 1 - min(1,max(0,backplate))
        controls = 1 - min(1,max(0,buttons))
    }
}

private struct GlassLevelsKey: EnvironmentKey {
    static let defaultValue = GlassLevels()
}

extension EnvironmentValues {
    var glassLevels: GlassLevels {
        get { self[GlassLevelsKey.self] }
        set { self[GlassLevelsKey.self] = newValue }
    }
}

struct GlassOptions: DynamicProperty {
    static let defaultBackplate = 0.15
    static let defaultButtons = 0.10
    @AppStorage(CompanionMaterial.enabledKey) var enabled = true
    @AppStorage(CompanionMaterial.clearKey) var clear = false
    @AppStorage("liquidGlassButtonsOnly") var buttonsOnly = false
    @AppStorage("liquidGlassBackplateTransparency") var backplate = GlassOptions.defaultBackplate
    @AppStorage("liquidGlassButtonTransparency") var buttons = GlassOptions.defaultButtons
    @Environment(\.accessibilityReduceTransparency) var solid

    var material:CompanionMaterial {
        material(reduceTransparency:solid)
    }

    func material(reduceTransparency:Bool) -> CompanionMaterial {
        CompanionMaterial.resolve(enabled:enabled,clear:clear,reduceTransparency:reduceTransparency)
    }

    var levels:GlassLevels {
        GlassLevels(buttonsOnly:buttonsOnly,backplate:backplate,buttons:buttons)
    }

    var summary:String {
        if !enabled { return ui("已关闭") }
        if material == .plain { return ui("普通外观") }
        return (buttonsOnly ? ui("仅按钮") : ui("全界面")) + " · " + (clear ? ui("通透") : ui("标准"))
    }

    func restore() {
        enabled = true
        clear = false
        buttonsOnly = false
        backplate = Self.defaultBackplate
        buttons = Self.defaultButtons
    }
}

/// Keep the settings form mounted so changing materials cannot discard unsaved inputs.
struct CompanionAppearance: ViewModifier {
    private var options = GlassOptions()
    // By default follow the user's setting. Offscreen tests can exercise both modes.
    private let reduceTransparency:Bool?
    init(reduceTransparency:Bool? = nil) {
        self.reduceTransparency = reduceTransparency
    }
    func body(content:Content) -> some View {
        content.environment(\.companionMaterial,options.material(reduceTransparency:reduceTransparency ?? options.solid))
            .environment(\.glassLevels,options.levels)
    }
}

/// Keep AppKit's native glass in the window background, separate from controls.
/// The noninteractive surface never intercepts a click meant for the owl.
@available(macOS 26.0, *)
private struct WindowGlass: NSViewRepresentable {
    let radius:CGFloat
    let clear:Bool
    let opacity:Double
    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.contentView = NSView()
        return view
    }
    func updateNSView(_ view:NSGlassEffectView, context:Context) {
        view.cornerRadius = radius
        view.alphaValue = opacity
        view.style = clear ? .clear : .regular
        view.tintColor = clear ? nil : NSColor(srgbRed:0.48,green:0.84,blue:0.77,alpha:0.09)
    }
}

struct CompanionSurface: View {
    var radius:CGFloat = 22
    @Environment(\.companionMaterial) private var material
    @Environment(\.glassLevels) private var levels
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        ZStack {
            if #available(macOS 26.0, *), material != .plain, !levels.buttonsOnly {
                WindowGlass(radius:radius,clear:material == .clear,opacity:levels.background)
                // A light scrim on the clear variant protects foreground contrast
                // without placing an opaque fill behind Liquid Glass.
                let dark = scheme == .dark
                let scrim = material == .clear ? (dark ? 0.60 : 0.50) : (dark ? 0.28 : 0.08)
                (dark ? Color.black : Color.white)
                    .opacity(contrast == .increased ? 0.75 : scrim * levels.background)
                    .clipShape(shape)
                shape.strokeBorder(LinearGradient(
                    colors:[.white.opacity(0.65),.white.opacity(0.04),.white.opacity(0.28)],
                    startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
                    .opacity(levels.background)
            } else {
                shape.fill(Color(nsColor:.windowBackgroundColor))
                    .overlay(shape.strokeBorder(.primary.opacity(0.12)))
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration:0.18),value:material)
        .animation(.easeInOut(duration:0.18),value:levels.buttonsOnly)
    }
}

private enum GlassLink {
    case separate
    case toolbar(Namespace.ID)
    case morph(String,Namespace.ID)
}

// The native button styles draw the text and glass together. Keeping the
// material in a separate background lets the user fade only the glass.
private struct AdjustableButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.controlSize) private var size
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration:Configuration) -> some View {
        let large = size == .large || size == .extraLarge
        let small = size == .small || size == .mini
        return configuration.label
            .fontWeight(prominent ? .semibold : .medium)
            .foregroundStyle(prominent ? Theme.accent : Color.primary)
            .padding(.horizontal,large ? 14 : small ? 9 : 12)
            .frame(minHeight:large ? 32 : small ? 24 : 28)
            .contentShape(Capsule())
            .controlGlass(in:Capsule(),tint:prominent ? Theme.mint.opacity(0.52) : nil)
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !reduced ? 0.95 : 1)
            .animation(.easeOut(duration:0.12),value:configuration.isPressed)
    }
}

/// Resolve the glass shapes in one pass *behind* the controls. Putting the labels
/// inside a container with separate translucent backgrounds can refract the labels.
private struct ControlBounds: Identifiable {
    let id:Namespace.ID
    let anchor:Anchor<CGRect>
    let shape:AnyShape
    let tint:Color?
    let link:GlassLink
}

private struct ControlBoundsKey:PreferenceKey {
    static var defaultValue: [ControlBounds] { [] }
    static func reduce(value:inout [ControlBounds], nextValue:() -> [ControlBounds]) {
        value.append(contentsOf:nextValue())
    }
}

private struct GlassGroupKey:EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var inGlassGroup: Bool {
        get { self[GlassGroupKey.self] }
        set { self[GlassGroupKey.self] = newValue }
    }
}

@available(macOS 26.0, *)
private struct GroupMaterial:View {
    let spacing:CGFloat
    let items:[ControlBounds]
    @Environment(\.companionMaterial) private var material
    @Environment(\.glassLevels) private var levels
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body:some View {
        GeometryReader { proxy in
            GlassEffectContainer(spacing:spacing) {
                ZStack(alignment:.topLeading) {
                    ForEach(items) { item in
                        let bounds = proxy[item.anchor]
                        surface(item, size:bounds.size)
                            .position(x:bounds.midX,y:bounds.midY)
                    }
                }.frame(width:proxy.size.width,height:proxy.size.height,alignment:.topLeading)
            }
        }
        .opacity(levels.controls)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func surface(_ item:ControlBounds,size:CGSize) -> some View {
        let kind:Glass = material == .clear ? .clear : .regular
        let glass = Color.clear.frame(width:size.width,height:size.height)
            .glassEffect(kind.tint(item.tint).interactive(),in:item.shape)
        switch item.link {
        case .separate: glass
        case .toolbar(let space): glass.glassEffectUnion(id:"toolbar",namespace:space)
        case .morph(let id,let space):
            glass.glassEffectID(id,in:space)
                .glassEffectTransition(reduced ? .identity : .matchedGeometry)
        }
    }
}

private struct ControlMaterial<S:Shape>: ViewModifier {
    let shape:S
    var tint:Color?
    var link:GlassLink = .separate
    @Namespace private var id
    @Environment(\.inGlassGroup) private var grouped
    @Environment(\.glassLevels) private var levels
    @Environment(\.companionMaterial) private var material

    @ViewBuilder func body(content:Content) -> some View {
        if #available(macOS 26.0, *), material != .plain {
            if grouped {
                content.anchorPreference(key:ControlBoundsKey.self,value:.bounds) { anchor in
                    [ControlBounds(id:id,anchor:anchor,shape:AnyShape(shape),tint:tint,link:link)]
                }
            } else {
                content.background {
                    let kind:Glass = material == .clear ? .clear : .regular
                    Color.clear.glassEffect(kind.tint(tint).interactive(),in:shape)
                        .opacity(levels.controls)
                }
            }
        } else {
            content.background(Color(nsColor:.controlBackgroundColor),in:shape)
                .overlay(shape.stroke(.primary.opacity(0.12),lineWidth:0.7).allowsHitTesting(false))
        }
    }
}

private struct ActionMaterial: ViewModifier {
    let prominent: Bool
    @Environment(\.companionMaterial) private var material
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *), material != .plain {
            content.buttonStyle(AdjustableButtonStyle(prominent:prominent))
        } else {
            if prominent { content.buttonStyle(.borderedProminent) }
            else { content.buttonStyle(.bordered) }
        }
    }
}

extension View {
    func glassAction(prominent:Bool = false) -> some View {
        modifier(ActionMaterial(prominent:prominent))
    }
    func controlGlass<S:Shape>(in shape:S, tint:Color? = nil) -> some View {
        modifier(ControlMaterial(shape:shape,tint:tint))
    }
    func sharedToolbarGlass(in space:Namespace.ID) -> some View {
        modifier(ControlMaterial(shape:Capsule(),link:.toolbar(space)))
    }
    func searchGlass(_ id:String,in space:Namespace.ID) -> some View {
        modifier(ControlMaterial(shape:Capsule(),link:.morph(id,space)))
    }
    func choiceGlass(selected:Bool,in space:Namespace.ID) -> some View {
        modifier(ControlMaterial(shape:Capsule(),tint:selected ? Theme.mint.opacity(0.45) : nil,
                                 link:.morph(selected ? "active" : "inactive",space)))
    }
}

struct ManageButton: View {
    let opened: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered = false

    var body: some View {
        Button(action:action) {
            Image(systemName:opened ? "xmark" : "slider.horizontal.3")
                .font(.system(size:17,weight:.semibold))
                .contentTransition(.opacity)
                .foregroundStyle(Theme.accent)
                .frame(width:40,height:40)
                .controlGlass(in:Circle(),tint:Theme.mint.opacity(opened ? 0.50 : hovered ? 0.35 : 0.16))
                .scaleEffect(hovered && !reduced ? 1.05 : 1)
                .frame(width:44,height:44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .onHover { hovered = $0 }
        .animation(.easeOut(duration:0.15),value:hovered)
        .animation(.easeInOut(duration:0.16),value:opened)
        .accessibilityIdentifier("session-manager")
        .accessibilityLabel(opened ? ui("关闭会话面板") : ui("打开会话面板"))
        .help(opened ? ui("关闭会话面板") : ui("打开会话面板"))
    }
}

struct PressFeedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.70 : 1)
            .animation(.easeOut(duration:0.12),value:configuration.isPressed)
    }
}

/// Each group has its own glass pass. The window material stays behind the content.
struct GlassGroup<Content: View>: View {
    @Environment(\.companionMaterial) private var material
    var spacing: CGFloat = 6
    @ViewBuilder let content: () -> Content
    var body: some View {
        if #available(macOS 26.0, *), material != .plain {
            content()
                .environment(\.inGlassGroup,true)
                .backgroundPreferenceValue(ControlBoundsKey.self) { items in
                    GroupMaterial(spacing:spacing,items:items)
                }
                .transformPreference(ControlBoundsKey.self) { $0 = [] }
        } else {
            content()
        }
    }
}

struct SessionSearch: View {
    @Binding var text: String
    @Namespace private var glass
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var motion: Animation { reduced ? .easeInOut(duration:0.14) : .spring(duration:0.28,bounce:0.12) }

    var body: some View {
        GlassGroup(spacing:6) {
            HStack(spacing:8) {
                HStack(spacing:6) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField(ui("搜索项目或会话"),text:$text).textFieldStyle(.plain).focused($focused)
                }
                .padding(.horizontal,11).frame(height:34)
                .contentShape(Capsule())
                .onTapGesture { focused = true }
                .searchGlass("search",in:glass)
                if !text.isEmpty {
                    Button {
                        withAnimation(motion) { text = "" }
                        focused = true
                    } label: {
                        Image(systemName:"xmark").font(.system(size:11,weight:.bold))
                            .frame(width:34,height:34).contentShape(Circle())
                            .searchGlass("clear",in:glass)
                    }.buttonStyle(PressFeedback()).accessibilityLabel(ui("清除搜索")).help(ui("清除搜索"))
                }
            }
        }.animation(motion,value:text.isEmpty)
    }
}
