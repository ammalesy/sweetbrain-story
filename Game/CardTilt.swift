import Foundation
import CoreGraphics

// Gesture state belongs to a single finger. Coordinates are in the same
// 600-point playfield as the HUD so travel is independent of device scale.
struct CardGesture {
    private(set) var finger:Int?
    private var start=Joint.zero,base=Joint.zero,offset=Joint.zero
    private var released=0.0,pressed=0.0
    private var moved=false
    func displacement(_ clock:Double)->Joint {
        if finger != nil {return offset}
        let t=(clock-released)*19
        return offset*((1+t)*exp(-t))
    }
    mutating func begin(_ id:Int,_ p:Joint,_ clock:Double) {
        base=displacement(clock);offset=base
        finger=id;start=p;pressed=clock;moved=false
    }
    mutating func move(_ p:Joint) {
        let delta=p-start
        if delta.length>5 {moved=true}
        if moved {offset=Joint((base.x+delta.x*0.48).clamped(-36,36),(base.y+delta.y*0.32).clamped(-10,10))}
    }
    mutating func end(_ clock:Double)->Bool {
        finger=nil;released=clock
        return !moved && clock-pressed<0.32
    }
}

struct CardPose {
    let x:Double,offset:Joint,scale:Double,angle:Double
    func center(_ px:Double,_ py:Double)->Joint {
        let local=Joint(px-x,py-300)*scale
        return Joint(x,300)+local.rotated(angle)+offset
    }
}

extension Game {
    func resetCardGesture() {
        cardGesture=CardGesture()
        b.cardDrops.held=false
    }

    func touchCard(_ id:Int,_ pt:CGPoint?,_ began:Bool)->Bool {
        let albumOpen=((b.screen == .album || b.screen == .pets) && enlargedCard != nil) || (b.screen == .bag && walking.resultCard != nil)
        let dropOpen=b.screen == .field && b.cardDrops.current != nil
        guard albumOpen || dropOpen else {
            if cardGesture.finger==id {resetCardGesture();return true}
            return false
        }
        if cardGesture.finger==id {
            if let pt=pt {
                cardGesture.move(Joint(pt.x,pt.y))
            } else {
                let tap=cardGesture.end(b.clock)
                b.cardDrops.held=false
                if tap && !(dropOpen && b.cardDrops.requiresClose) {act(dropOpen ? .skipDrop:.closeCard)}
            }
            return true
        }
        guard began,let pt=pt else {return false}
        let delta=cardGesture.displacement(b.clock)
        let local=(Joint(pt.x-mid,pt.y-panelOffset-300)-delta).rotated(p.reduced ? 0:delta.x*0.0018)
        guard abs(local.x)<=198 && abs(local.y)<=277 else {return false}
        if cardGesture.finger==nil {
            cardGesture.begin(id,Joint(pt.x,pt.y),b.clock)
            b.cardDrops.held=dropOpen
        }
        return true
    }
}

// Highlight, polished face, recess, reflection and backing for each realm.
// Boss frames have an extra raised gold rail and a second filigree border.
struct CardMetal {
    let light,face,shadow,inner,base:Int
    static let realms=[
        CardMetal(light:0xfff1c4,face:0x63dbb3,shadow:0x24826e,inner:0x1b534a,base:0x0d2133),
        CardMetal(light:0xc9f5ff,face:0x6fc1f5,shadow:0x3851a1,inner:0x20386c,base:0x101330),
        CardMetal(light:0xffe8cd,face:0xf0a372,shadow:0x904439,inner:0x673938,base:0x24111b),
        CardMetal(light:0xffcdfe,face:0xf679e2,shadow:0x9639ac,inner:0x582470,base:0x170e3a),
        CardMetal(light:0xf7dcff,face:0xcb95fa,shadow:0x783f9e,inner:0x563567,base:0x1d0e32),
        CardMetal(light:0xfff2b8,face:0xffc345,shadow:0xa25412,inner:0x67364a,base:0x210f25)
    ]
    func frame(_ boss:Bool)->CGImage {
        canvas(396,552) { g,bounds in
            func rail(_ inset:Double,_ colors:[Int],_ reverse:Bool=false) {
                let r=bounds.insetBy(dx:inset,dy:inset),radius=32-inset
                g.saveGState()
                g.addPath(CGPath(roundedRect:r,cornerWidth:radius,cornerHeight:radius,transform:nil))
                g.clip()
                let stops=colors.map{rgb($0)} as CFArray
                let gloss=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:stops,locations:nil)!
                g.drawLinearGradient(gloss,start:CGPoint(x:reverse ? 396:0,y:0),end:CGPoint(x:reverse ? 0:396,y:552),options:[])
                g.restoreGState()
            }
            rail(0,[base,shadow,base])
            rail(2,[face,light,shadow,face,0xffffff,face,shadow,light,face])
            rail(4,[shadow,base,shadow])
            let d=boss ? 14.0:9.0
            rail(5,[light,face,shadow,face,light,0xffffff,face,shadow,face,light,shadow,face,light],true)
            rail(d,[base,shadow,base])
            rail(d+2,[face,light,face,light,shadow,light])
            rail(d+3.5,[inner,base,base,inner],true)
            for dx in [-1.0,1] {
                for dy in [-1.0,1] {
                    g.saveGState()
                    g.translateBy(x:dx<0 ? 396:0,y:dy<0 ? 552:0)
                    g.scaleBy(x:dx,y:dy)
                    g.setLineWidth(1.4);g.setStrokeColor(rgb(light))
                    g.move(to:CGPoint(x:11,y:81))
                    g.addCurve(to:CGPoint(x:81,y:11),control1:CGPoint(x:14,y:18),control2:CGPoint(x:18,y:14))
                    g.strokePath()
                    for (x,y,r) in [(19.0,19.0,boss ? 10.0:7.0),(11,54,3),(54,11,3)] {
                        g.move(to:CGPoint(x:x,y:y+r*1.3));g.addLine(to:CGPoint(x:x+r,y:y))
                        g.addLine(to:CGPoint(x:x,y:y-r*1.3));g.addLine(to:CGPoint(x:x-r,y:y));g.closePath()
                        g.setFillColor(rgb(shadow));g.drawPath(using:.fillStroke)
                        g.setFillColor(rgb(light));g.fillEllipse(in:rect(x,y,r*0.85,r*1.3))
                    }
                    g.restoreGState()
                }
            }
        }
    }
}
