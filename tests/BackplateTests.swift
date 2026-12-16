import AppKit
import SwiftUI

// Build with Glass.swift, Owl.swift and Status.swift. No desktop capture or real preferences.
@main
enum BackplateTests {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        precondition(CompanionMaterial.resolve(enabled:false,clear:true,reduceTransparency:false) == .plain)
        precondition(CompanionMaterial.resolve(enabled:true,clear:false,reduceTransparency:true) == .plain)
        if #available(macOS 26.0, *) {
            checkNativeSurfaces()
        } else {
            precondition(CompanionMaterial.resolve(enabled:true,clear:true,reduceTransparency:false) == .plain)
        }
    }

    @available(macOS 26.0, *)
    @MainActor static func checkNativeSurfaces() {
        let suite = "local.claudemem.glass-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        func fixture(reduceTransparency:Bool) -> some View {
            HStack {
                CompanionSurface(radius:24).frame(width:301,height:87)
                CompanionSurface().frame(width:442,height:590)
            }.modifier(CompanionAppearance(reduceTransparency:reduceTransparency))
                .defaultAppStorage(defaults)
        }
        let host = NSHostingView(rootView:fixture(reduceTransparency:false))
        let window = NSPanel(contentRect:NSRect(x:0,y:0,width:780,height:610),
                             styleMask:.borderless,backing:.buffered,defer:false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.setFrameOrigin(NSPoint(x:-10000,y:-10000))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        func find(_ view:NSView) -> [NSGlassEffectView] {
            if let glass = view as? NSGlassEffectView { return [glass] }
            return view.subviews.flatMap(find)
        }
        func check(_ style:NSGlassEffectView.Style?,opacity:Double = 0.85,line:UInt = #line) {
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            repeat {
                RunLoop.current.run(until:Date(timeIntervalSinceNow:0.05))
                host.layoutSubtreeIfNeeded()
                let surfaces = find(host)
                guard host.alphaValue == 1 && window.alphaValue == 1 else { continue }
                if let style {
                    if surfaces.count == 2,
                       surfaces.allSatisfy({ $0.style == style && abs($0.alphaValue-opacity) < 0.01 }),
                       Set(surfaces.map(\.cornerRadius)) == [22,24],
                       surfaces.contains(where:{ $0.frame.size == NSSize(width:301,height:87) }),
                       surfaces.contains(where:{ $0.frame.size == NSSize(width:442,height:590) }) { return }
                } else if surfaces.isEmpty { return }
            } while ProcessInfo.processInfo.systemUptime < deadline
            let observed = find(host).map { ($0.style.rawValue,$0.alphaValue,$0.cornerRadius,$0.frame) }
            fatalError("Glass at line \(line): expected \(String(describing:style)) / \(opacity), got \(observed)")
        }
        check(.regular)
        host.rootView = fixture(reduceTransparency:true)
        check(nil)
        host.rootView = fixture(reduceTransparency:false)
        check(.regular)
        defaults.set(true,forKey:CompanionMaterial.clearKey)
        check(.clear)
        defaults.set(false,forKey:CompanionMaterial.enabledKey)
        check(nil)
        defaults.set(true,forKey:CompanionMaterial.enabledKey)
        check(.clear)
        defaults.set(false,forKey:CompanionMaterial.clearKey)
        check(.regular)
        defaults.set(0.8,forKey:"liquidGlassBackplateTransparency")
        check(.regular,opacity:0.2)
        defaults.set(1.0,forKey:"liquidGlassButtonTransparency")
        check(.regular,opacity:0.2)
        defaults.set(true,forKey:"liquidGlassButtonsOnly")
        check(nil)
        defaults.set(false,forKey:"liquidGlassButtonsOnly")
        check(.regular,opacity:0.2)
        defaults.set(1.0,forKey:"liquidGlassBackplateTransparency")
        check(.regular,opacity:0)
        defaults.set(0.0,forKey:"liquidGlassBackplateTransparency")
        check(.regular,opacity:1)
        let independent = GlassLevels(buttonsOnly:true,backplate:0.75,buttons:0.50)
        precondition(independent.background == 0.25 && independent.controls == 0.50)
        let clamped = GlassLevels(backplate:2,buttons:-0.1)
        precondition(clamped.background == 0 && clamped.controls == 1)
        print("PASS: native glass, two scopes, transparency boundaries, switching and restoration.")
    }
}
