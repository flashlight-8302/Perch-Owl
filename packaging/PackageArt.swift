import SwiftUI

let ink = Color(red:0.055,green:0.225,blue:0.231)
let pale = Color(red:0.82,green:0.96,blue:0.9)
let snow = Color(red:0.984,green:0.99,blue:0.964)
let teal = Color(red:0.06,green:0.44,blue:0.4)
struct AppIcon:View {
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:95,style:.continuous)
                .fill(LinearGradient(colors:[pale,snow],startPoint:.top,endPoint:.bottom))
                .overlay(RoundedRectangle(cornerRadius:95,style:.continuous).stroke(.white.opacity(0.9),lineWidth:4))
                .shadow(color:ink.opacity(0.23),radius:10,y:10)
                .frame(width:412,height:412)
            OwlFrame(book:1,edge:"",gaze:nil,reaction:nil,time:1,perch:.stars)
                .frame(width:382,height:382)
        }.frame(width:512,height:512)
    }
}
struct Background: View {
    var body: some View {
        ZStack {
            LinearGradient(colors:[pale,snow],startPoint:.topLeading,endPoint:.bottomTrailing)
            VStack(spacing:6) {
                Text("Perch Owl").font(.system(size:30,weight:.bold,design:.rounded)).foregroundStyle(ink)
                Text("把猫头鹰拖到「应用程序」").font(.system(size:15,weight:.medium)).foregroundStyle(teal)
            }.position(x:300,y:56)
            OwlFrame(book:0,edge:"top",gaze:nil,reaction:nil,time:1.7,perch:.stars)
                .frame(width:100,height:83).position(x:519,y:41)
            Path { p in
                p.move(to:CGPoint(x:252,y:185)); p.addLine(to:CGPoint(x:348,y:185))
                p.move(to:CGPoint(x:331,y:168)); p.addLine(to:CGPoint(x:348,y:185));p.addLine(to:CGPoint(x:331,y:202))
            }.stroke(teal,style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
            Text("Drag Perch Owl to Applications").font(.system(size:14,weight:.medium,design:.rounded)).foregroundStyle(ink.opacity(0.75)).position(x:300,y:308)
        }.frame(width:600,height:350)
    }
}
@main
enum Render {
 @MainActor static func save(_ view:some View,_ filename:String,_ scale:Double) throws {
    let renderer = ImageRenderer(content:view)
    renderer.scale = scale
    guard let image = renderer.cgImage else { fatalError() }
    let rep = NSBitmapImageRep(cgImage:image)
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:filename))
 }
 @MainActor static func main() throws {
    for size in [16,32,128,256,512] {
        for scale in [1,2] {
           let name = "art/PerchOwl.iconset/icon_\(size)x\(size)" + (scale==2 ? "@2x" : "") + ".png"
           try save(AppIcon(),name,Double(size*scale)/512)
        }
    }
    try save(Background(),"art/install.png",1)
 }
}
