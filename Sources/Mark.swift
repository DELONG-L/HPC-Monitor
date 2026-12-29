import AppKit

enum ClusterMark {
    // Coordinates are measured from the upper left corner.
    static func module(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                       _ rise: CGFloat, _ radius: CGFloat) -> CGPath {
        let left = x - w/2, right = x + w/2, top = y - h/2, bottom = y + h/2
        let corners = [
            CGPoint(x:left,y:top + rise/2), CGPoint(x:right,y:top - rise/2),
            CGPoint(x:right,y:bottom - rise/2), CGPoint(x:left,y:bottom + rise/2)
        ]
        let p = CGMutablePath()
        for i in corners.indices {
            let v = corners[i]
            let d = radius * (i.isMultiple(of:2) ? 0.91 : 1.12)
            func toward(_ other:CGPoint, _ t:CGFloat) -> CGPoint {
                let length = hypot(other.x-v.x,other.y-v.y)
                let f = min(0.495, d/length)*t
                return CGPoint(x:v.x+(other.x-v.x)*f,y:v.y+(other.y-v.y)*f)
            }
            let a = corners[(i+3)%4], b = corners[(i+1)%4]
            let start = toward(a,1)
            if i == 0 { p.move(to:start) } else { p.addLine(to:start) }
            let c:CGFloat = i.isMultiple(of:2) ? 0.41 : 0.33
            p.addCurve(to:toward(b,1),control1:toward(a,c),control2:toward(b,c))
        }
        p.closeSubpath()
        return p
    }

    static func menuIcon() -> NSImage {
        let size = NSSize(width:18,height:18)
        let icon = NSImage(size:size,flipped:true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else {return false}
            let retina = abs(c.ctm.a) >= 1.5
            let width:CGFloat = retina ? 4.5 : 5
            let center = 1+width/2
            let dot: CGFloat = retina ? 2 : 2.25
            c.saveGState()
            c.setFillColor(CGColor(gray:0,alpha:1))
            c.addPath(module(center,9,width,14,2.25,1.5))
            c.addEllipse(in:CGRect(x:center-dot/2,y:5.5-dot/2,width:dot,height:dot))
            c.addPath(module(9,9,4,4.7,2,1.25))
            c.addPath(module(18-center,9,width,14,2.25,1.5))
            c.fillPath(using:.evenOdd)
            c.restoreGState()
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "HPC Monitor"
        return icon
    }
}
