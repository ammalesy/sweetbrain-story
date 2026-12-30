import Foundation
import CoreGraphics

// Raw values are the existing campEmoji protocol. The twelve keyframes of
// each sticker are shared between the picker, the local hero and all guests.
enum CampSticker:Int,CaseIterable {
    case wave=0,heart=1,like=2,party=3,laugh=4,wow=5,fire=6,thanks=7
    static let frames=12
    static let duration=4.0
    var period:Double {
        switch self {
        case .wave,.laugh:return 0.82
        case .heart,.like:return 1.12
        case .fire:return 0.72
        default:return 1.38
        }
    }

    func texture(_ frame:Int)->CGImage {
        let t=Double(frame)/Double(Self.frames),angle=t*2*Double.pi
        let beat=sin(angle),lift=cos(angle)
        return canvas(100,100,1.5) {g,_ in
            let art=StickerArt(g)
            switch self {
            case .wave:
                art.star(41,49,0.78,0.11,.wave)
                art.glove(64,30,-0.15+0.45*beat)
                for i in 0...1 {
                    let x=72+Double(i)*10
                    art.line([(x,83+3*beat),(x+3,87+3*beat)],0xffee93,4)
                }
            case .heart:
                for side in [-1.0,1.0] {
                    g.saveGState();g.translateBy(x:50,y:42)
                    g.scaleBy(x:side*0.87,y:1);g.rotate(by:beat*0.30)
                    let wing=CGMutablePath()
                    wing.move(to:CGPoint(x:20,y:8))
                    wing.addQuadCurve(to:CGPoint(x:45,y:25),control:CGPoint(x:38,y:11))
                    wing.addQuadCurve(to:CGPoint(x:39,y:6),control:CGPoint(x:48,y:12))
                    wing.addQuadCurve(to:CGPoint(x:32,y:-4),control:CGPoint(x:46,y:4))
                    wing.addQuadCurve(to:CGPoint(x:18,y:-9),control:CGPoint(x:35,y:-12))
                    wing.closeSubpath()
                    art.paint(wing,0xffffff,0x74cbff,24,5)
                    g.restoreGState()
                }
                g.saveGState();g.translateBy(x:50,y:49)
                let pulse=1-0.11*abs(beat)
                g.scaleBy(x:pulse,y:pulse)
                let gem=CGMutablePath()
                gem.move(to:CGPoint(x:0,y:-30))
                gem.addCurve(to:CGPoint(x:0,y:21),control1:CGPoint(x:-63,y:11),control2:CGPoint(x:-22,y:50))
                gem.addCurve(to:CGPoint(x:0,y:-30),control1:CGPoint(x:22,y:50),control2:CGPoint(x:63,y:11))
                art.paint(gem,0xff98a5,0xdc064a,28,5)
                art.poly([(-23,8),(0,-22),(0,-6)],0xff88a8)
                art.poly([(0,-22),(24,11),(0,-6)],0xad1655)
                art.oval(-15,19,13,7,0xffefec)
                art.spark(17,17,9+3*beat,0xfffbe2)
                g.restoreGState()
                art.spark(26,86,6-2*beat,0xffdf63)
            case .like:
                g.saveGState();g.translateBy(x:50,y:42+4*lift);g.rotate(by:beat*0.11)
                let thumb=CGMutablePath()
                thumb.move(to:CGPoint(x:-21,y:-16))
                thumb.addLine(to:CGPoint(x:-21,y:10))
                thumb.addCurve(to:CGPoint(x:-6,y:37),control1:CGPoint(x:-7,y:19),control2:CGPoint(x:-9,y:31))
                thumb.addCurve(to:CGPoint(x:7,y:13),control1:CGPoint(x:9,y:48),control2:CGPoint(x:14,y:28))
                thumb.addLine(to:CGPoint(x:26,y:13))
                for n in 0..<4 {
                    let x=26-Double(n)*1.7,y=13-Double(n)*10
                    thumb.addCurve(to:CGPoint(x:x-1.7,y:y-10),control1:CGPoint(x:x+9,y:y),control2:CGPoint(x:x+8,y:y-10))
                }
                thumb.addQuadCurve(to:CGPoint(x:-21,y:-16),control:CGPoint(x:-6,y:-31));thumb.closeSubpath()
                art.paint(thumb,0xfffce9,0x9cc8ff,37,5)
                for n in 0..<3 {
                    let y=3-Double(n)*10
                    art.line([(14,y),(24-Double(n)*1.7,y)],0x604771,2.8)
                }
                art.cuff(-25,-6,20,39)
                g.restoreGState()
                art.spark(77,75,12+3*beat,0xffeb6c);art.spark(28,68,6,0x93f6ff)
            case .party:
                art.star(48,43,0.88,beat*0.19,.party)
                for i in 0..<10 {
                    let n=Double(i),p=(t+n*0.31).truncatingRemainder(dividingBy:1)
                    let x=50+(i%2==0 ? 1.0:-1.0)*(18+20*p+6*cos(n))
                    let y=78+10*sin(n*3)+13*sin(p*3.14)-59*p*p
                    let c=[0x7dfff5,0xff709c,0xfff579,0xcba2ff][i%4]
                    g.saveGState();g.translateBy(x:x,y:y);g.rotate(by:angle+n)
                    art.line([(-2,-3),(2,3)],c,4.4);g.restoreGState()
                }
                g.saveGState();g.translateBy(x:46,y:66);g.rotate(by:0.32+beat*0.17)
                let hat=CGMutablePath()
                hat.addLines(between:[CGPoint(x:-15,y:0),CGPoint(x:0,y:25),CGPoint(x:15,y:0)])
                hat.closeSubpath()
                art.paint(hat,0xff9cf7,0xa626da,23,3.4)
                art.line([(-9,6),(5,13)],0xfff295,4)
                art.oval(0,25,11,11,0xfff78c)
                g.restoreGState()
                art.spark(68,84,6+2*beat,0xafffff)
            case .laugh:
                art.star(50,47+3*abs(beat),0.96,beat*0.11,.laugh)
                for side in [-1.0,1.0] {
                    let x=50+side*(34+6*lift)
                    art.oval(x,43+6*beat,10,13,0x273e6f)
                    art.oval(x,44+6*beat,7,9,0x66ebff)
                    art.oval(x,46+6*beat,4,4,0xffffff)
                }
            case .wow:
                art.star(48,44,0.94,beat*0.08,.wow)
                g.saveGState();g.translateBy(x:78,y:75+5*lift);g.rotate(by:-0.32)
                art.line([(0,-3),(0,10)],0x361b4f,14)
                art.line([(0,-3),(0,10)],0xfffaaa,8)
                art.oval(0,-14,12,12,0x361b4f);art.oval(0,-14,7,7,0xffef94)
                g.restoreGState()
            case .fire:
                let fire=CGMutablePath()
                fire.move(to:CGPoint(x:47,y:11))
                fire.addCurve(to:CGPoint(x:21,y:65),control1:CGPoint(x:15,y:12),control2:CGPoint(x:4,y:41))
                fire.addQuadCurve(to:CGPoint(x:31,y:50),control:CGPoint(x:21,y:54))
                fire.addCurve(to:CGPoint(x:49+9*beat,y:92),control1:CGPoint(x:27,y:69),control2:CGPoint(x:51+10*beat,y:74))
                fire.addQuadCurve(to:CGPoint(x:68,y:57),control:CGPoint(x:69,y:79))
                fire.addQuadCurve(to:CGPoint(x:76,y:71+5*lift),control:CGPoint(x:76,y:61))
                fire.addCurve(to:CGPoint(x:47,y:11),control1:CGPoint(x:97,y:42),control2:CGPoint(x:80,y:10))
                art.paint(fire,0xffca31,0xf22d12,87,5)
                art.star(50,37,0.61,beat*0.11,.fire)
                art.spark(21,77+7*lift,6,0xffc232)
            case .thanks:
                art.star(50,50+4*lift,0.89,0,.thanks)
                for side in [-1.0,1.0] {
                    g.saveGState();g.translateBy(x:50,y:12+3*lift);g.scaleBy(x:side,y:1)
                    let hand=CGMutablePath()
                    hand.move(to:CGPoint(x:0,y:27))
                    hand.addQuadCurve(to:CGPoint(x:10,y:26),control:CGPoint(x:4,y:37))
                    hand.addLine(to:CGPoint(x:20,y:10))
                    hand.addLine(to:CGPoint(x:10,y:1))
                    hand.addQuadCurve(to:CGPoint(x:0,y:27),control:CGPoint(x:0,y:6))
                    art.paint(hand,0xffffff,0xb6dafe,30,3)
                    art.cuff(16,5,18,11)
                    g.restoreGState()
                    art.spark(50+side*35,72+5*lift,8,0xfff8a2)
                }
            }
        }
    }
}

private struct StickerArt {
    let g:CGContext
    let ink=0x321738
    init(_ g:CGContext) {
        self.g=g;g.setLineJoin(.round);g.setLineCap(.round)
    }
    func paint(_ path:CGPath,_ top:Int,_ base:Int,_ y:Double,_ width:Double) {
        g.saveGState()
        g.addPath(path);g.setStrokeColor(rgb(0xffffe5));g.setLineWidth(width+3.4);g.strokePath()
        g.addPath(path);g.clip()
        g.drawLinearGradient(gradient(rgb(top),rgb(base)),start:CGPoint(x:0,y:y),end:CGPoint(x:0,y:path.boundingBox.minY),
                             options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        g.restoreGState()
        g.addPath(path);g.setLineWidth(width);g.setStrokeColor(rgb(ink));g.strokePath()
    }
    func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:Int) {
        g.setFillColor(rgb(color));g.fillEllipse(in:rect(x,y,w,h))
    }
    func line(_ points:[(Double,Double)],_ color:Int,_ width:Double) {
        g.beginPath();g.addLines(between:points.map{CGPoint(x:$0.0,y:$0.1)})
        g.setStrokeColor(rgb(color));g.setLineWidth(width);g.strokePath()
    }
    func poly(_ points:[(Double,Double)],_ color:Int) {
        g.beginPath();g.addLines(between:points.map{CGPoint(x:$0.0,y:$0.1)})
        g.setFillColor(rgb(color));g.fillPath()
    }
    func spark(_ x:Double,_ y:Double,_ r:Double,_ color:Int) {
        let d=r*0.27
        poly([(x,y+r),(x+d,y+d),(x+r,y),(x+d,y-d),(x,y-r),(x-d,y-d),(x-r,y),(x-d,y+d)],color)
        oval(x,y,r*0.45,r*0.45,0xffffff)
    }
    func cuff(_ x:Double,_ y:Double,_ w:Double,_ h:Double) {
        let path=CGPath(roundedRect:rect(x,y,w,h),cornerWidth:4,cornerHeight:4,transform:nil)
        paint(path,0x51deff,0x383bb8,y+h/2,3.6)
        spark(x,y,min(w,h)*0.44,0xffea73)
    }
    func glove(_ x:Double,_ y:Double,_ turn:Double) {
        g.saveGState();g.translateBy(x:x,y:y);g.rotate(by:turn)
        let path=CGMutablePath()
        path.move(to:CGPoint(x:-10,y:0));path.addLine(to:CGPoint(x:-23,y:18))
        path.addQuadCurve(to:CGPoint(x:-13,y:20),control:CGPoint(x:-24,y:28))
        for i in 0..<4 {
            let dx = -13+7.0*Double(i),h=[34.0,39,37,31][i]
            path.addLine(to:CGPoint(x:dx,y:h))
            path.addQuadCurve(to:CGPoint(x:dx+7,y:h),control:CGPoint(x:dx+3.5,y:h+8))
            path.addLine(to:CGPoint(x:dx+7,y:22))
        }
        path.addLine(to:CGPoint(x:11,y:0));path.closeSubpath()
        paint(path,0xffffff,0x9cbefe,39,3.4)
        cuff(0,0,26,12);g.restoreGState()
    }
    func star(_ x:Double,_ y:Double,_ size:Double,_ tilt:Double,_ mood:CampSticker) {
        g.saveGState();g.translateBy(x:x,y:y);g.rotate(by:tilt);g.scaleBy(x:size,y:size)
        let star=CGMutablePath()
        for i in 0..<10 {
            let a=Double(i)*Double.pi/5,r=i%2==0 ? 46.0:29.0
            let point=CGPoint(x:r*sin(a),y:r*cos(a))
            if i==0 {star.move(to:point)} else {star.addLine(to:point)}
        }
        star.closeSubpath()
        paint(star,0xfffa91,0xff8719,33,5)
        poly([(-8,17),(0,39),(8,17),(0,25)],0xffffd0)
        spark(0,19,6,0xffffff)
        for s in [-1.0,1.0] {
            let eye=13*s
            oval(s*20,-7,11,6,0xff795b)
            switch mood {
            case .laugh,.party:
                line([(eye+5*s,8),(eye-4*s,3),(eye+6*s,0)],ink,4.5)
            case .thanks:
                line([(eye-6,2),(eye,-1),(eye+6,2)],ink,4.2)
            case .wave where s>0:
                line([(eye-5,2),(eye,6),(eye+5,2)],ink,4.3)
            default:
                let wow=mood == .wow
                oval(eye,4,wow ? 16:11,wow ? 21:16,ink)
                oval(eye-1.5,8,wow ? 6:4,wow ? 7:5,0xffffff)
                oval(eye+1,-1,4,3,0x9364cd)
                if mood == .fire {line([(eye-7*s,10),(eye+7*s,16)],ink,5)}
            }
        }
        if mood == .wow {
            oval(0,-13,11,15,ink);oval(0,-17,6,4,0xfb747f)
        } else if mood == .thanks {
            line([(-4,-7),(0,-9),(4,-7)],ink,3.5)
        } else {
            let width=mood == .laugh || mood == .party ? 24.0:16.0
            oval(0,-12,width,width*0.72,ink);oval(0,-12-width*0.15,width*0.68,width*0.31,0xff6987)
            line([(-width*0.25,-8),(width*0.25,-8)],0xfff9d2,2.5)
        }
        g.restoreGState()
    }
}

extension Game {
    func stickerBurst(_ icon:CampSticker,_ x:Double,_ y:Double,_ size:Double,_ age:Double,_ opacity:Double=1) {
        let enter=p.reduced ? 1:min(1,age/0.22)
        let pop=1+pow(enter-1,2)*(2.5*enter-1)
        sticker(icon,x,y,size*(0.55+0.45*pop),age,opacity*min(1,(CampSticker.duration-age)*5))
    }

    func sticker(_ icon:CampSticker,_ x:Double,_ y:Double,_ size:Double,_ time:Double,_ opacity:Double=1) {
        let cycle=p.reduced ? 0:(time/icon.period).truncatingRemainder(dividingBy:1)
        let frame=Int(cycle*Double(CampSticker.frames))
        let dy=p.reduced ? 0:sin(cycle*2*Double.pi)*size*0.034
        send(.campSticker(icon,frame),x,y+dy,size,size,opacity)
    }
}
