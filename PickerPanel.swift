import AppKit
import SwiftUI

// Place both the window and its content in points on the owl's screen.
// Changing the mascot size must never move a slider under the pointer.
enum PickerPlacement {
    static func frame(near owl: NSRect, edge: String, visible: NSRect) -> NSRect {
        let area = visible.insetBy(dx:10,dy:10)
        let width = min(442,area.width), height = min(590,area.height)
        let gap: CGFloat = 10
        let centerX = owl.midX - width/2, centerY = owl.midY - height/2
        let right = NSPoint(x:owl.maxX + gap,y:centerY)
        let left = NSPoint(x:owl.minX - gap - width,y:centerY)
        let above = NSPoint(x:centerX,y:owl.maxY + gap)
        let below = NSPoint(x:centerX,y:owl.minY - gap - height)
        let options: [NSPoint]
        switch edge {
        case "left": options = [right,below,above,left]
        case "right": options = [left,below,above,right]
        case "top": options = [below,right,left,above]
        default: options = [above,below,right,left]
        }
        let frames = options.map { point in
            NSRect(x:min(max(point.x.rounded(),area.minX),area.maxX-width),
                   y:min(max(point.y.rounded(),area.minY),area.maxY-height),
                   width:width,height:height)
        }
        return frames.first { !$0.intersects(owl) } ?? frames[0]
    }
}

@MainActor
final class PickerPanel: NSPanel {
    private var presentation = 0
    private(set) var dismissing = false
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismiss() }

    func present() {
        presentation += 1
        dismissing = false
        ignoresMouseEvents = false
        if !isVisible { alphaValue = 0 }
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name:.easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard isVisible, !dismissing else { return }
        dismissing = true
        ignoresMouseEvents = true
        let token = presentation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.presentation == token else { return }
                self.close()
                self.dismissing = false
            }
        }
    }

    init(root: PickerView) {
        super.init(contentRect:NSRect(x:0,y:0,width:442,height:590),
                   styleMask:[.borderless],backing:.buffered,defer:false)
        title = ui("Perch Owl 会话与设置")
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary,.ignoresCycle]
        animationBehavior = .none
        let host = NSHostingView(rootView:root)
        host.sizingOptions = []
        host.autoresizingMask = [.width,.height]
        contentView = host
    }

    func position(near owl:NSPanel, edge:String) {
        guard let screen = owl.screen ?? NSScreen.main else { return }
        let target = PickerPlacement.frame(near:owl.frame,edge:edge,visible:screen.visibleFrame)
        setFrame(target,display:false,animate:false)
        contentView?.layoutSubtreeIfNeeded()
    }
}
