import SwiftUI

enum Perch: String, CaseIterable {
    case stars = "星星秋千"
    case branch = "树枝倒挂"

    static let key = "owlPerch"
    static let preferred = Perch.stars
    static func current(_ defaults: UserDefaults = .standard) -> Perch {
        defaults.string(forKey:key).flatMap(Perch.init(rawValue:)) ?? preferred
    }

    // Screen coordinates are independent of the inverted owl's local drawing space.
    static let width = 80.0
    static let height = 66.0
    static let grip = CGPoint(x:34,y:6)

    /// A crooked perch with a leaf bud and a separately suspended star.
    static func drawSwing(_ ctx:inout GraphicsContext,time:Double,amplitude:Double,
                          impulse:Double,outline:Color) {
        let bark = Color(red:0.67,green:0.39,blue:0.22)
        let leaf = Color(red:0.47,green:0.82,blue:0.48)
        let yellow = Color(red:1,green:0.81,blue:0.24)
        let stem = Path { p in
            p.move(to:CGPoint(x:7,y:5))
            p.addCurve(to:CGPoint(x:74,y:4),control1:CGPoint(x:30,y:7),control2:CGPoint(x:52,y:6))
        }
        func stroke(_ path:Path,_ color:Color,_ width:Double) {
            ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
        }
        func fill(_ path:Path,_ color:Color,_ line:Double) {
            ctx.fill(path,with:.color(color))
            stroke(path,outline,line)
        }

        stroke(stem,outline,7.2)
        stroke(stem,bark,3.4)
        for x:Double in [13,32,54] {
            let line = Path { p in
                let y = x == 32 ? 5.1 : 4.7
                p.move(to:CGPoint(x:x,y:y))
                p.addLine(to:CGPoint(x:x+4,y:y))
            }
            stroke(line,Theme.apricot,1.3)
        }
        let pinned = ctx.transform
        ctx.translateBy(x:13,y:6)
        ctx.rotate(by:.degrees(amplitude*5*sin(2.2*time)))
        let sprout = Path { p in
            p.move(to:.zero)
            p.addQuadCurve(to:.init(x:-10,y:9),control:.init(x:-11,y:-1))
            p.addQuadCurve(to:.zero,control:.init(x:0,y:10))
        }
        fill(sprout,leaf,1.9)
        let bud = Path { p in
            p.move(to:.zero)
            p.addQuadCurve(to:.init(x:3,y:9),control:.init(x:-3,y:6))
            p.addQuadCurve(to:.zero,control:.init(x:8,y:2))
        }
        fill(bud,Theme.mint,1.7)

        ctx.transform = pinned
        ctx.translateBy(x:70,y:4.6)
        // The shorter cord has a higher natural frequency than the owl.
        ctx.rotate(by:.degrees(amplitude*7.0*sin(4.0*time)+6.0*impulse))
        let cord = Path { p in
            p.move(to:.zero)
            p.addLine(to:CGPoint(x:0,y:14))
        }
        stroke(cord,outline,3.1)
        stroke(cord,Theme.apricot,1.45)
        fill(Path(ellipseIn:CGRect(x:-2.2,y:-2.2,width:4.4,height:4.4)),yellow,1.3)
        ctx.translateBy(x:0,y:17)
        ctx.rotate(by:.degrees(amplitude*9*sin(time*3.3)))
        let star = Path { p in
            for i in 0..<10 {
                let a = Double(i) * .pi/5 - .pi/2
                let r = i.isMultiple(of:2) ? 7.7 : 4.1
                let v = CGPoint(x:cos(a)*r,y:sin(a)*r)
                if i == 0 { p.move(to:v) } else { p.addLine(to:v) }
            }
            p.closeSubpath()
        }
        fill(star,yellow,1.9)
        ctx.fill(Path(ellipseIn:CGRect(x:-2.6,y:-2.9,width:2.9,height:2.9)),with:.color(.white))
        ctx.transform = pinned
    }
}
