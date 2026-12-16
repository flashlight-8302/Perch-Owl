import SwiftUI

enum Theme {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.55, green: 0.91, blue: 0.81, alpha: 1)
            : NSColor(red: 0.09, green: 0.40, blue: 0.35, alpha: 1)
    })
    static let surface = Color(nsColor: .controlBackgroundColor).opacity(0.68)
    static let apricot = Color(red: 0.98, green: 0.64, blue: 0.35)
    static let mint = Color(red: 0.58, green: 0.84, blue: 0.75)
}

struct Reaction: Equatable {
    enum Kind { case hello, pet, saved, land }
    var kind: Kind = .hello
    var start: TimeInterval = -.infinity
    init(_ kind: Kind, at start: TimeInterval = Date.timeIntervalSinceReferenceDate) {
        self.kind = kind
        self.start = start
    }
}

enum OwlMotion: String, CaseIterable {
    case still = "静止", gentle = "轻柔", lively = "灵动"
    static func preference(_ value:String, reduced:Bool) -> OwlMotion {
        OwlMotion(rawValue:value) ?? (reduced ? .gentle : .lively)
    }
}

struct Owl: View {
    let mode: Status.Mode
    var edge: String = ""
    var gaze: CGPoint? = nil
    var reaction: Reaction? = nil
    var perch:Perch = .preferred
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("owlMotion") private var preference = ""
    @State private var animated = false

    var body: some View {
        let motion = OwlMotion.preference(preference,reduced:reduceMotion)
        let rate = mode == .busy || animated ? 30.0 : edge == "top" ? 20.0 : 12.0
        TimelineView(.animation(minimumInterval: 1.0/rate,
                                paused: motion == .still)) { tick in
            OwlFrame(book:mode == .busy ? 1 : 0, edge:edge, gaze:motion == .still ? nil : gaze,
                     reaction:motion == .still ? nil : reaction,
                     time:motion == .still ? 0 : tick.date.timeIntervalSinceReferenceDate,
                     amplitude:motion == .gentle ? 0.33 : 1,perch:perch)
                .animation(motion == .still ? nil : .easeInOut(duration:0.32),value:mode == .busy)
        }
        .task(id:reaction) {
            guard let reaction, Date.timeIntervalSinceReferenceDate - reaction.start < 1.5 else { return }
            animated = true
            try? await Task.sleep(for:.milliseconds(1500))
            if !Task.isCancelled { animated = false }
        }
        .accessibilityLabel(edge == "top" ? ui("倒挂的猫头鹰") : ui("猫头鹰"))
    }
}

// One deterministic drawing for the floating owl, previews and the session header.
struct OwlFrame: View, Animatable {
    var book: Double
    var animatableData: Double {
        get { book }
        set { book = newValue }
    }
    let edge: String
    let gaze: CGPoint?
    let reaction: Reaction?
    let time: Double
    var amplitude: Double = 1
    var perch: Perch = .preferred

    var body: some View {
        Canvas { context, size in
            draw(&context, size:size)
        }
    }

    private func draw(_ canvas: inout GraphicsContext, size: CGSize) {
        let side = edge == "left" || edge == "right"
        let peek = side || edge == "bottom"
        let top = edge == "top"
        let angle: Double = top ? 180 : edge == "left" ? 90 : edge == "right" ? -90 : 0
        let swing = top && perch == .stars
        if swing {
            let scale = min(size.width/Perch.width,size.height/Perch.height)
            canvas.translateBy(x:(size.width-Perch.width*scale)/2,y:(size.height-Perch.height*scale)/2)
            canvas.scaleBy(x:scale,y:scale)
        } else {
            let scale = min((side ? size.height : size.width)/64, (side ? size.width : size.height)/(peek ? 46 : 64))
            canvas.translateBy(x:size.width/2, y:size.height/2)
            canvas.rotate(by:.degrees(angle))
            canvas.scaleBy(x:scale,y:scale)
            canvas.translateBy(x:-32,y:peek ? -23 : -32)
        }

        let outline = Color(red:0.09,green:0.23,blue:0.24)
        let feathers = Color(red:0.32,green:0.63,blue:0.57)
        let cream = Color(red:1,green:0.96,blue:0.82)
        let coral = Color(red:1,green:0.41,blue:0.48)
        let gold = Color(red:1,green:0.81,blue:0.30)
        func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:Color) {
            canvas.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),with:.color(color))
        }
        func capsule(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:Color) {
            canvas.fill(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:min(w,h)/2),with:.color(color))
        }
        func turn(_ degrees:Double, _ x:Double, _ y:Double) {
            canvas.translateBy(x:x,y:y)
            canvas.rotate(by:.degrees(degrees))
            canvas.translateBy(x:-x,y:-y)
        }
        // Each gesture decays to the same resting pose. No timers run per gesture.
        let age = time - (reaction?.start ?? -.infinity)
        let progress = min(1,max(0,age/1.35))
        let live = age >= 0 && progress < 1
        let joy = live && (reaction?.kind == .pet || reaction?.kind == .saved)
        let bounce = live ? amplitude*sin(progress * .pi * 3.5) * pow(1-progress,2) : 0
        // A pat briefly interrupts reading. Open the book again as the heart fades.
        let pause = joy ? min(1,progress/0.12,(1-progress)/0.18) : 0
        let reading = min(1,max(0,book)) * (1-pause)
        let breath = amplitude*sin(time*1.82)
        let scan = time.truncatingRemainder(dividingBy:13)
        func pulse(_ start:Double,_ duration:Double) -> Double {
            let x = max(0,min(1,(scan-start)/duration))
            return pow(sin(x * .pi), 2)
        }
        let curious = pulse(2.3,2.1) - pulse(7.5,2.8)
        let blink = max(pulse(1.1,0.32),pulse(5.1,0.34),pulse(5.48,0.28),pulse(10.9,0.38))
        let smile = joy && progress < 0.68
        let gazeX = sin(time*5)*2.35*reading + (gaze.map { Double($0.x) } ?? curious)*2.8*(1-reading)
        let gazeY = 3.25*reading + Double(gaze?.y ?? 0)*2.3*(1-reading)
        if swing {
            Perch.drawSwing(&canvas,time:time,amplitude:amplitude,impulse:bounce,outline:outline)
            canvas.translateBy(x:Perch.grip.x,y:Perch.grip.y)
            canvas.rotate(by:.degrees(180))
            canvas.translateBy(x:-32,y:-58)
        } else if top {
            capsule(3,57,58,6,outline)
            capsule(4,58,56,3,Color(red:0.62,green:0.40,blue:0.26))
            capsule(8,60,8,1.3,Theme.apricot)
        }
        let base = canvas.transform
        if top {
            canvas.translateBy(x:32,y:58)
            let sway = swing ? 5.6*sin(2.18*time) : 3.8*sin(time*2.25)
            canvas.rotate(by:.degrees(amplitude*sway + (swing ? 5 : 3)*bounce))
            canvas.scaleBy(x:swing ? 0.96 : 0.94,y:swing ? 0.98 : 0.95)
            canvas.translateBy(x:-32,y:-58)
        }
        if !peek {
            oval(9,18,46,42,outline)
            oval(11,19,42,39,feathers)
            oval(16,27,32,30,cream)
            for x:Double in [23,31,39] { oval(x-1,46+breath*0.55,3,4,Theme.mint) }
            for sign:Double in [-1,1] {
                let x = 32+sign*19
                let wing = canvas.transform
                let flap = joy ? amplitude*abs(sin(progress*4 * .pi))*62*(1-progress) : 0
                if swing {
                    // Relaxed, downward-pointing wings counterbalance the swing.
                    turn(sign*(12+breath*5+flap*0.48),x,39)
                    oval(x-6.5,24,13,24,outline)
                    oval(x-4.5,26,9,20,feathers)
                    oval(x-2,29,4,10,Theme.mint)
                } else {
                    turn(-sign*(10+flap+breath*3),x,36)
                    oval(x-5.7,31,11.4,21,outline)
                    oval(x-4,32,8,17,feathers)
                    oval(x-2,40,3.5,6,Theme.mint)
                }
                canvas.transform = wing
            }
        }
        let torso = canvas.transform
        let nod = reading*amplitude*sin(time*5)*0.8
        canvas.translateBy(x:0,y:0.8*breath+nod-2.2*bounce+(smile ? 1.2 : 0))
        let tilt = (1-reading)*amplitude*(1.35*sin(time*1.1) + 1.25*gazeX)
        let counterTilt = swing ? amplitude*(-2.5*sin(2.18*time-0.4)+2.8*curious) : 0
        let lean = tilt+(joy ? -7 : 5)*bounce+counterTilt
        canvas.translateBy(x:0,y:max(0,abs(lean)*0.44+2.2*bounce-1.2))
        turn(lean,32,30)
        var head = Path()
        head.move(to:.init(x:32,y:3))
        head.addQuadCurve(to:.init(x:18,y:6.5),control:.init(x:24,y:3))
        head.addCurve(to:.init(x:10,y:13),control1:.init(x:11,y:3),control2:.init(x:8,y:4))
        head.addCurve(to:.init(x:32,y:46),control1:.init(x:-3,y:32),control2:.init(x:12,y:46))
        head.addCurve(to:.init(x:54,y:13),control1:.init(x:52,y:46),control2:.init(x:67,y:32))
        head.addCurve(to:.init(x:46,y:6.5),control1:.init(x:56,y:4),control2:.init(x:53,y:3))
        head.addQuadCurve(to:.init(x:32,y:3),control:.init(x:40,y:3))
        head.closeSubpath()
        canvas.fill(head,with:.linearGradient(Gradient(colors:[Color(red:0.74,green:0.93,blue:0.80),Theme.mint,feathers]),
                                               startPoint:.init(x:30,y:4),endPoint:.init(x:34,y:42)))
        canvas.stroke(head,with:.color(outline),style:StrokeStyle(lineWidth:2.6,lineJoin:.round))
        for x:Double in [27,32,37] { oval(x-1.5,x==32 ? 7 : 8,3,4,feathers) }
        for x:Double in [21,43] {
            oval(x-13,13.5,26,27,cream)
            let wink = swing && x == 21 && reading < 0.1 && pulse(3.05,0.52) > 0.40
            if smile || wink || blink > 0.73 {
                var eye = Path()
                eye.move(to:.init(x:x-6,y:28))
                eye.addQuadCurve(to:.init(x:x+6,y:28),control:.init(x:x,y:smile || wink ? 17 : 30))
                canvas.stroke(eye,with:.color(outline),style:StrokeStyle(lineWidth:3.4,lineCap:.round))
            } else {
                let h = (16-2.6*reading)*(1-blink)
                let px = x+gazeX, py = 26+gazeY
                oval(px-7,py-h/2,14,h,outline)
                if blink < 0.5 {
                    oval(px-4.5,py-h*0.38,5,5,.white)
                    oval(px+1.7,py+1.7,2.6,2.6,.white.opacity(0.9))
                }
            }
            let cheek = x == 21 ? 17.0 : 47.0
            oval(cheek-5,34+reading*1.5,10,smile ? 5.3 : 3.8,smile ? coral : Color(red:1,green:0.63,blue:0.54))
        }
        let beak = Path { p in
            p.move(to:.init(x:27,y:29))
            p.addQuadCurve(to:.init(x:37,y:29),control:.init(x:32,y:25))
            p.addQuadCurve(to:.init(x:32,y:36),control:.init(x:36,y:33))
            p.closeSubpath()
        }
        canvas.fill(beak,with:.color(Theme.apricot))
        canvas.transform = torso
        if reading > 0.001 {
            let opacity = canvas.opacity
            canvas.opacity *= min(1,reading*2)
            canvas.translateBy(x:32,y:(peek ? 38 : 45) + 4*(1-reading))
            canvas.scaleBy(x:0.08+0.92*reading,y:0.70+0.30*reading)
            if peek { canvas.scaleBy(x:0.82,y:0.72) }
            func page(_ width:Double, _ lift:Double, _ paper:Color) {
                let shape = Path { p in
                    p.move(to:.init(x:0,y:0))
                    p.addQuadCurve(to:.init(x:width,y:-3-lift),control:.init(x:width*0.6,y:-5-lift))
                    p.addLine(to:.init(x:width,y:9-lift))
                    p.addQuadCurve(to:.init(x:0,y:12),control:.init(x:width*0.6,y:7-lift))
                    p.closeSubpath()
                }
                canvas.fill(shape,with:.color(paper))
                canvas.stroke(shape,with:.color(outline),style:StrokeStyle(lineWidth:1.8,lineJoin:.round))
            }
            for sign:Double in [-1,1] {
                page(17*sign,0,cream)
                for y:Double in [1,4] { capsule(sign*9-4.5,y,9,1.6,feathers) }
            }
            let flip = min(1,time.truncatingRemainder(dividingBy:1.6)*1.6) * Double.pi
            if flip < .pi { page(15*cos(flip),5*sin(flip),.white) }
            capsule(-2,6,4,8,coral)
            canvas.opacity = opacity
        }
        canvas.transform = base
        if peek {
            for x:Double in [10,42] {
                oval(x,38,12,10,outline)
                oval(x+1.5,39.5,9,8,feathers)
            }
        } else if swing {
            for x:Double in [22,42] {
                for finger in [-3.5,0.0,3.5] {
                    let y = finger == 0 ? 53.5 : 54.8
                    capsule(x+finger-2.8,y,5.6,63-y,outline)
                    capsule(x+finger-1.6,y+1.5,3.2,60.5-y,Theme.apricot)
                }
            }
        } else {
            for x:Double in [18,37] {
                capsule(x-1,54,12,9,outline)
                for i in 0...2 { capsule(x+Double(i)*3,55,3,6,Theme.apricot) }
            }
        }
        if joy {
            let heart = reaction?.kind == .pet
            for i in 0...2 {
                let p = min(1,max(0,(progress-Double(i)*0.08)*1.22))
                let radius = (i == 0 ? 7.4 : 4.4)*sin(.pi*pow(p,0.76))
                guard radius > 0.1 else { continue }
                canvas.transform = base
                let x = [32.0,9,55][i]+sin(6*p)*2
                canvas.translateBy(x:x,y:(i == 0 ? 18 : 26) - p*17)
                turn(-angle,0,0)
                canvas.scaleBy(x:radius,y:radius)
                let shape = Path { path in
                    if heart && i == 0 {
                        path.move(to:.init(x:0,y:1))
                        path.addCurve(to:.init(x:0,y:-0.6),control1:.init(x:-2.1,y:-0.4),control2:.init(x:-0.7,y:-1.5))
                        path.addCurve(to:.init(x:0,y:1),control1:.init(x:0.7,y:-1.5),control2:.init(x:2.1,y:-0.4))
                    } else {
                        path.move(to:.init(x:0,y:-1.2))
                        for point in [CGPoint(x:0.8,y:0),CGPoint(x:0,y:1.2),CGPoint(x:-0.8,y:0),CGPoint(x:0,y:-1.2)] {
                            path.addQuadCurve(to:point,control:.zero)
                        }
                    }
                }
                canvas.stroke(shape,with:.color(.white),style:StrokeStyle(lineWidth:0.33,lineJoin:.round))
                canvas.fill(shape,with:.color(heart && i == 0 ? coral : gold))
            }
        }
    }
}
