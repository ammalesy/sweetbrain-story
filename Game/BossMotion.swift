import Foundation
import CoreGraphics

// Split each moving muzzle (or trunk) from its original head once, in
// source pixels measured from top left. The large foreground tusk stays fixed.
enum FaceLayer:Hashable {case head,jaw,voice}
private struct JawMount {
    let pivot:Joint,outline:[Joint]
    let closed,open,travel:Double
    let glow:Joint
    init(_ id:Int) {
        switch id {
        case 25: // The trunk pivots above the two ivory tusks.
            pivot=Joint(85,240)
            outline=[Joint(0,151),Joint(70,151),Joint(76,217),Joint(65,242),Joint(89,238),
                     Joint(106,259),Joint(90,277),Joint(74,271),Joint(60,266),Joint(66,284),
                     Joint(80,298),Joint(91,314),Joint(0,314)]
            closed=0;open = -0.43;travel=0;glow=Joint(17,187)
        case 26: // Garuda beak
            pivot=Joint(110,216)
            outline=[Joint(35,219),Joint(65,221),Joint(86,210),Joint(104,208),
                     Joint(137,233),Joint(111,243),Joint(52,294),Joint(38,292)]
            closed = -0.40;open=0.12;travel=1;glow=Joint(84,217)
        case 27: // Oni chin, lower fangs and beard
            pivot=Joint(114,219)
            outline=[Joint(0,168),Joint(11,169),Joint(30,206),Joint(42,208),
                     Joint(78,208),Joint(92,211),Joint(103,169),Joint(116,177),
                     Joint(129,225),Joint(128,250),Joint(104,280),Joint(79,308),Joint(0,308)]
            closed = -0.18;open=0.12;travel=8;glow=Joint(68,206)
        default: // Dragon mandible
            pivot=Joint(133,189)
            outline=[Joint(43,200),Joint(84,193),Joint(105,186),Joint(134,174),
                     Joint(148,203),Joint(118,229),Joint(77,299),Joint(37,295)]
            closed = -0.49;open=0.10;travel=0;glow=Joint(99,184)
        }
    }
}
extension Paint {
    func faceLayer(_ id:Int,_ layer:FaceLayer)->CGImage {
        let source=fetch(.art("foe\(id)_0"))
        let w=Double(source.width),h=Double(source.height)
        let jaw=JawMount(id)
        return canvas(w,h,1) { g,b in
            let path=CGMutablePath()
            for (i,v) in jaw.outline.enumerated() {
                let pt=CGPoint(x:v.x,y:h-v.y)
                if i==0 {path.move(to:pt)} else {path.addLine(to:pt)}
            }
            path.closeSubpath()
            if layer == .voice {
                let hue=Species.all[id].color
                let center=CGPoint(x:jaw.glow.x,y:h-jaw.glow.y)
                g.drawRadialGradient(gradient(rgb(0xffffff),rgb(hue,0)),startCenter:center,startRadius:2,endCenter:center,endRadius:27,options:[])
            } else if layer == .jaw {
                g.addPath(path);g.clip();g.draw(source,in:b)
            } else {
                g.draw(source,in:b)
                g.setBlendMode(.clear);g.addPath(path);g.fillPath()
                g.setBlendMode(.destinationOver)
                func cover(_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ color:Int) {
                    g.setFillColor(rgb(color));g.fillEllipse(in:rect(x,h-y,width,height))
                }
                switch id {
                case 25:cover(85,249,49,46,0xa97380)
                case 26:cover(101,217,63,40,0x53152d)
                case 27:cover(76,219,103,51,0x411426)
                default:cover(116,191,59,47,0x470b45)
                }
            }
        }
    }
}

extension RigPainter {
    func bossHead(_ id:Int,_ center:Joint,_ height:Double,_ turn:Double,_ opening:Double) {
        let mount=JawMount(id),image=game.paint.fetch(.bossFace(id,.head))
        let w=Double(image.width),h=Double(image.height)
        let u=mount.pivot.x/w,v=1-mount.pivot.y/h
        let offset=Joint((u-0.5)*w,(v-0.5)*h-mount.travel*opening)*(height/h)
        let hinge=center+offset.rotated(turn)
        let jawAngle=turn+mount.closed+(mount.open-mount.closed)*opening
        layer(.bossFace(id,.head),center,height,turn)
        layer(.bossFace(id,.jaw),hinge,height,jawAngle,u,v)
        let strength=0.001+0.999*eased(opening,0.08,0.65)
        if id==25 {layer(.bossFace(id,.voice),hinge,height,jawAngle,u,v,strength)}
        else {layer(.bossFace(id,.voice),center,height,turn,0.5,0.5,strength)}
    }
}
