import SwiftUI
import AppKit

extension Color {
    init(_ n:Int) { self.init(.sRGB,red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255,opacity:1) }
}
struct Base:View {
    let bg=RoundedRectangle(cornerRadius:186,style:.continuous)
    var body: some View {
        bg.fill(LinearGradient(colors:[Color(0x293648),Color(0x0B111F)],startPoint:.top,endPoint:.bottom))
        .overlay(bg.strokeBorder(LinearGradient(colors:[.white.opacity(0.21),.white.opacity(0.01)],startPoint:.top,endPoint:.bottom),lineWidth:6))
        .frame(width:824,height:824)
        .shadow(color:.black.opacity(0.23),radius:17,x:0,y:16)
    }
}
struct Artwork:View {
    let pixels: Int
    var small:Bool { pixels <= 32 }
    var tiny:Bool { pixels <= 16 }
    func module(_ x:CGFloat,_ width:CGFloat,_ height:CGFloat,_ hue:Int,_ depth:Int) -> some View {
        let p = Path(ClusterMark.module(x,512,width,height,width*0.495,width*0.33))
        return ZStack {
            if !small {
                p.fill(Color(depth)).offset(y:11).shadow(color:.black.opacity(0.35),radius:11,y:11)
            }
            p.fill(Color(hue))
            if !small {
                p.fill(LinearGradient(colors:[.white.opacity(0.14),.white.opacity(0.00),.black.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing))
                p.stroke(LinearGradient(colors:[.white.opacity(0.45),.white.opacity(0.07),.white.opacity(0.25)],startPoint:.top,endPoint:.bottom),lineWidth:9).clipShape(p)
            }
        }
    }
    var body:some View {
        let x:CGFloat = tiny ? 320 : (small ? 304 : 327)
        let w:CGFloat = tiny ? 128 : (small ? 160 : 162)
        let d:CGFloat = small ? 72 : 55
        return ZStack {
            Base()
            ZStack {
                module(x,w,small ? 486:465,0x359AFF,0x1965BE)
                module(512,small ? 128:116,small ? 156:146,0xDAE3EF,0x8799B0)
                module(1024-x,w,small ? 486:465,0x27D29B,0x0E8967)
                if !tiny {
                    Circle().fill(.white).frame(width:d,height:d).position(x:x,y:small ? 368:384)
                }
            }.frame(width:1024,height:1024).offset(y:small ? 0:-5)
        }.frame(width:1024,height:1024)
    }
}
@MainActor func png<V:View>(_ view:V,_ scale:CGFloat,_ file:String) throws {
    let renderer=ImageRenderer(content:view)
    renderer.scale=scale
    let rep=NSBitmapImageRep(cgImage:renderer.cgImage!)
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}
@main struct Export {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        try FileManager.default.createDirectory(atPath:"Cluster.iconset",withIntermediateDirectories:true)
        for size in [16,32,128,256,512] {
            for multiple in [1,2] {
                let file="Cluster.iconset/icon_\(size)x\(size)"+(multiple==2 ? "@2x":"")+".png"
                try png(Artwork(pixels:size*multiple),CGFloat(size*multiple)/1024,file)
            }
        }
    }
}
