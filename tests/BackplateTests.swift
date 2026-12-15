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
        let root = HStack {
            CompanionSurface(radius:24).frame(width:301,height:87).modifier(CompanionAppearance())
            CompanionSurface().frame(width:442,height:590).modifier(CompanionAppearance())
        }.defaultAppStorage(defaults)
        let host = NSHostingView(rootView:root)
        let window = NSPanel(contentRect:NSRect(x:0,y:0,width:780,height:610),
                             styleMask:.borderless,backing:.buffered,defer:false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        func find(_ view:NSView) -> [NSGlassEffectView] {
            if let glass = view as? NSGlassEffectView { return [glass] }
            return view.subviews.flatMap(find)
        }
        func check(_ style:NSGlassEffectView.Style?,opacity:Double = 0.85) {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.32))
            host.layoutSubtreeIfNeeded()
            let surfaces = find(host)
            if let style {
                precondition(surfaces.count == 2)
                precondition(surfaces.allSatisfy { $0.style == style && abs($0.alphaValue-opacity) < 0.01 })
                precondition(Set(surfaces.map(\.cornerRadius)) == [22,24])
                precondition(surfaces.contains { $0.frame.size == NSSize(width:301,height:87) })
                precondition(surfaces.contains { $0.frame.size == NSSize(width:442,height:590) })
            } else {
                precondition(surfaces.isEmpty)
            }
            precondition(host.alphaValue == 1 && window.alphaValue == 1)
        }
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
