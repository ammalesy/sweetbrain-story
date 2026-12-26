import Foundation
import CoreGraphics

// One finger owns the stick until it lifts, even outside the circle. Game physics
// and the peer protocol both consume a direction and one drop per down stroke.
struct WalkStick {
    static let radius=100.0, travel=68.0
    let finger:Int
    private(set) var offset=CGPoint.zero
    private(set) var axis=0
    private(set) var down=false

    mutating func drag(_ vector:CGPoint) {
        let length=hypot(vector.x,vector.y)
        let scale=Self.travel/max(Self.travel,length)
        offset=CGPoint(x:vector.x*scale,y:vector.y*scale)
        let x=offset.x,y=offset.y
        // Hysteresis prevents jitter around the center and repeated drops on landing.
        if down {
            if y > -20 || abs(x) > -y {down=false}
        } else if y < -42 && abs(x) < -y*0.62 {
            down=true
        }
        let threshold=axis==0 ? 16.0:10.0
        axis=down || abs(x)<max(threshold,abs(y)*0.62) ? 0:(x<0 ? -1:1)
    }
}

extension Game {
    var stickCenter:CGPoint {CGPoint(x:inset+106,y:max(132,bottom+114))}

    func moveStick(_ id:Int,_ point:CGPoint) {
        let center=stickCenter
        let vector=CGPoint(x:point.x-center.x,y:point.y-center.y)
        if stick==nil {
            guard hypot(vector.x,vector.y)<=WalkStick.radius else {return}
            stick=WalkStick(finger:id)
        }
        guard var input=stick,input.finger==id else {return}
        let oldAxis=input.axis,wasDown=input.down
        input.drag(vector)
        stick=input
        if oldAxis != input.axis {
            if duel==nil && input.axis != 0 {b.manualMovement()}
            sync()
        }
        if input.down && !wasDown {
            if let duel {duel.control(.down)}
            else if b.canDescend {b.descend()}
        }
    }
    func drawStick(_ canDescend:Bool) {
        let center=stickCenter,r=WalkStick.radius
        let delta=stick?.offset ?? .zero
        send(.stickPlate,center.x,center.y,2*r,2*r,stick==nil ? 0.86:1)
        if let input=stick,input.axis != 0 || input.down || canDescend {
            let x=center.x+Double(input.axis)*82
            let y=center.y-(input.axis==0 ? 82:0)
            light("haze",gold,x,y,32,0.85)
            box(x,y,8,8,4,0xfff8da,0xffcb77)
        } else if canDescend {
            light("haze",gold,center.x,center.y-82,28,0.6)
        }
        send(.stickKnob,center.x+delta.x,center.y+delta.y,62,62,stick==nil ? 0.92:1)
        button(.joystick,center.x,center.y,2*r,2*r)
    }
}

extension Paint {
    // Draw at texture creation only. The knob moves independently of the cached base.
    static func stickPlate()->CGImage {
        canvas(200,200) {g,b in
            let center=CGPoint(x:100,y:100)
            let shade=gradient(rgb(0x15182c,0.12),rgb(0x150f1d,0.45))
            g.drawRadialGradient(shade,startCenter:center,startRadius:15,endCenter:center,endRadius:99,options:.drawsBeforeStartLocation)
            func ring(_ inset:Double,_ width:Double,_ color:CGColor) {
                g.setStrokeColor(color);g.setLineWidth(width)
                g.strokeEllipse(in:b.insetBy(dx:inset,dy:inset))
            }
            ring(4.5,8,rgb(0x151428,0.29))
            ring(1,1.6,rgb(0xfff5cf,0.54))
            ring(8,1.4,rgb(0xfff7e1,0.72))
            for (x,y) in [(18.0,100.0),(182,100),(100,18),(100,182)] {
                g.setFillColor(rgb(0x15101f,0.58));g.fillEllipse(in:rect(x,y-0.5,8.8,8.8))
                g.setFillColor(rgb(0xfff2db,0.89));g.fillEllipse(in:rect(x,y,6,6))
            }
        }
    }
    static func stickKnob()->CGImage {
        canvas(62,62) {g,b in
            let disk=b.insetBy(dx:6,dy:6)
            g.setShadow(offset:CGSize(width:0,height:-2),blur:5,color:rgb(0x0a0b1e,0.68))
            g.setFillColor(rgb(0x181727,0.71));g.fillEllipse(in:disk)
            g.setShadow(offset:.zero,blur:0,color:nil)
            g.saveGState()
            g.addEllipse(in:disk);g.clip()
            let top=CGPoint(x:31,y:56),bottom=CGPoint(x:31,y:6)
            g.drawLinearGradient(gradient(rgb(0xffecce,0.22),rgb(0x17182d,0.16)),start:top,end:bottom,options:[])
            g.restoreGState()
            g.setLineWidth(4);g.setStrokeColor(rgb(0xffefcf,0.62));g.strokeEllipse(in:disk)
            g.setLineWidth(1.25);g.setStrokeColor(rgb(0xfffcf2,0.87))
            g.strokeEllipse(in:disk.insetBy(dx:-2,dy:-2))
        }
    }
}
