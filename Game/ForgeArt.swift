import Foundation
import CoreGraphics

// Small, reusable Core Graphics sprites. All motion uses cached textures.
enum SmithArt {
    static let colors=[0x62ebff,0xff7965,0x77ffc6,0xc79aff,0xffd264,0xff4257,0xe0ebff]
    private static func face(_ g:CGContext,_ points:[(Double,Double)],_ c:Int,_ edge:Int?=nil,_ alpha:Double=1) {
        g.beginPath()
        for (i,p) in points.enumerated() {
            let v=CGPoint(x:p.0,y:p.1)
            if i==0 {g.move(to:v)} else {g.addLine(to:v)}
        }
        g.closePath();g.setFillColor(rgb(c,alpha))
        if let edge {g.setStrokeColor(rgb(edge));g.drawPath(using:.fillStroke)}
        else {g.fillPath()}
    }
    static func jewel(_ i:Int)->CGImage {
        let tone=colors[i]
        return canvas(100,100) {g,_ in
            g.setLineJoin(.round);g.setLineWidth(4)
            let p=[(50.0,96.0),(82,78),(91,45),(69,15),(50,5),(31,15),(9,45),(18,78)]
            face(g,p,0x1a1639,0x14162d)
            g.translateBy(x:50,y:50)
            if i>0 && i<5 {g.rotate(by:Double(i-1)*Double.pi/16)}
            g.translateBy(x:-50,y:-50);g.setLineWidth(2)
            face(g,p,tone,i==0 ? 0xaaf9ff:0xffdb85)
            for n in p.indices {
                let a=p[n],b=p[(n+1)%8]
                let f:(Double,Double)->(Double,Double)={(24+0.52*$0,25+0.52*$1)}
                face(g,[a,b,f(b.0,b.1),f(a.0,a.1)],n==0 || n==6 || n==7 || n==3 ? 0xffffff:0x180d4b,nil,[0.43,0.22,0.58,0.19,0.38,0.19,0.26,0.76][n])
            }
            face(g,[(24,51),(50,82),(76,51),(50,18)],0x15123d,nil,0.48)
            if i==0 {
                face(g,[(55,81),(30,45),(46,45),(43,21),(70,56),(54,56)],0xf8ffff)
            } else if i==5 {
                face(g,[(30,21),(22,30),(39,45),(30,55),(36,61),(43,54),(62,76),(77,78),(75,63),(53,44),(59,37),(53,31),(44,40)],0xffedbb,0x79102c)
                face(g,[(44,52),(65,74),(75,76),(49,47)],0xffffff)
                face(g,[(30,26),(26,30),(39,42),(43,38)],0x902749)
            } else if i==6 {
                face(g,[(50,79),(75,69),(72,43),(62,29),(50,20),(38,29),(28,43),(25,69)],0xf9ffff,0x324063)
                face(g,[(50,72),(68,65),(65,45),(58,34),(50,28),(42,34),(35,45),(32,65)],0x576c96)
                face(g,[(50,72),(68,65),(65,45),(58,34),(50,28)],0xa7bfdd)
                face(g,[(50,65),(54,55),(63,52),(54,48),(50,37),(46,48),(37,52),(46,55)],0xffffff)
            } else {
                face(g,[(18,58),(50,29),(82,58),(80,40),(50,15),(20,40)],0x99521f,0x573054)
                face(g,[(18,58),(50,32),(82,58),(78,48),(50,24),(22,48)],0xffd768,0xffeca8)
                face(g,[(50,79),(64,59),(50,40),(36,59)],tone,0xfff1b6)
                face(g,[(50,75),(51,55),(41,59)],0xffffff)
            }
            face(g,[(28,88),(31,78),(42,75),(31,72),(28,61),(25,72),(14,75),(25,78)],0xffffff)
        }
    }
    static func tool(_ tool:ForgeTool)->CGImage {
        canvas(100,100) {g,_ in
            g.setLineJoin(.round);g.setLineWidth(3)
            if tool == .chisel {
                g.translateBy(x:50,y:50);g.rotate(by:-0.74);g.translateBy(x:-50,y:-50)
                face(g,[(40,62),(60,62),(58,25),(65,7),(35,7),(42,25)],0x85b7d2,0x172645)
                face(g,[(43,52),(52,52),(50,23),(40,12)],0xe7fbff)
                face(g,[(41,15),(59,15),(64,8),(36,8)],0xffffff)
                face(g,[(36,88),(39,57),(61,57),(64,88),(58,94),(42,94)],0xad4430,0x402039)
                face(g,[(40,88),(44,58),(49,58),(48,91)],0xff9960)
                for y in [52.0,86] {
                    face(g,[(34,y),(66,y),(66,y+8),(34,y+8)],0xffb548,0x603520)
                    face(g,[(36,y+4),(64,y+4),(64,y+7),(36,y+7)],0xffefaa)
                }
            } else {
                for (x,y) in [(6.0,17.0),(40.0,12.0),(23.0,42.0)] {
                    g.saveGState();g.translateBy(x:x,y:y)
                    face(g,[(0,9),(27,0),(54,15),(47,34),(27,40),(6,27)],0x96b4cf,0x223350)
                    face(g,[(6,27),(27,40),(47,34),(26,20)],0xf2ffff)
                    face(g,[(26,20),(47,34),(54,15),(27,0)],0x537498)
                    face(g,[(6,27),(26,20),(27,16),(5,23)],0xd3f9ff)
                    face(g,[(10,12),(13,19),(21,16),(19,9)],0x51688d)
                    g.restoreGState()
                }
            }
            face(g,[(19,87),(22,76),(33,73),(22,70),(19,59),(16,70),(5,73),(16,76)],0xfff9be)
        }
    }
    // The two halves of the handle have a wide, jagged break at icon scale.
    static func brokenHammer()->CGImage {
        canvas(100,100) {g,b in
            let shape=CGPath(roundedRect:b.insetBy(dx:4,dy:4),cornerWidth:23,cornerHeight:23,transform:nil)
            g.saveGState();g.addPath(shape);g.clip()
            g.drawLinearGradient(gradient(rgb(0x830d29),rgb(0xf13a4b)),start:.zero,end:CGPoint(x:0,y:100),options:[])
            g.restoreGState()
            g.setLineWidth(6);g.addPath(shape);g.setStrokeColor(rgb(0xff9991));g.strokePath()
            g.setLineJoin(.round);g.setLineWidth(4)
            face(g,[(14,28),(32,45),(37,35),(50,39),(27,14),(18,16)],0xffecac,0x581024)
            face(g,[(41,57),(55,71),(69,57),(52,43),(50,54),(39,50)],0xffedbc,0x581024)
            face(g,[(28,75),(42,90),(54,84),(77,61),(84,59),(88,49),(74,35),(63,45),
                    (64,50),(46,68),(40,65)],0xfff8e8,0x581024)
            face(g,[(35,75),(43,83),(51,79),(74,56),(70,52),(47,75)],0xffffff)
            face(g,[(17,55),(29,53),(19,64)],0xffdb64)
            face(g,[(57,29),(66,16),(65,32)],0xffdb64)
        }
    }
    static func anvil()->CGImage {
        canvas(244,114) {g,_ in
            g.setLineWidth(3);g.setLineJoin(.round)
            face(g,[(38,7),(42,25),(71,38),(78,60),(29,74),(6,97),(52,97),(62,107),(210,107),(210,68),(174,60),(177,35),(201,25),(206,7)],0x382d53,0xffc070)
            face(g,[(16,93),(63,93),(63,73),(41,75)],0xad8b8d)
            face(g,[(70,98),(202,98),(202,74),(170,65),(84,65)],0x635078)
            face(g,[(62,107),(210,107),(204,94),(74,94)],0xffe2a0)
            face(g,[(74,94),(203,94),(201,88),(76,88)],0xe28647)
            face(g,[(75,65),(168,65),(172,38),(75,38)],0x171839)
            face(g,[(45,21),(79,37),(173,37),(197,21)],0x8d6281)
            face(g,[(44,20),(199,20),(201,12),(42,12)],0xf7ab4c)
            for x in [91.0,127,163] {
                face(g,[(x,77),(x+14,54),(x,32),(x-14,54)],0x973e33,0xfeb561)
                face(g,[(x,68),(x+8,54),(x,40),(x-8,54)],0xffda68)
                face(g,[(x,65),(x,51),(x-6,54)],0xfffbc1)
            }
        }
    }

}

extension Game {
    // The ring of stones converges as the progress bar fills.
    func forgeStage(_ gear:Gear,_ x:Double,_ y:Double,_ work:Workshop) {
        let age=b.clock-work.started
        let animated = !p.reduced
        let elapsed=animated ? age:4
        let impact=Workshop.chargeTime
        let t=work.result == nil ? -2:elapsed-impact
        let striking=work.result != nil && t<0
        let tone=t>=0 ? work.result!.outcome.color:gear.locked ? 0xff5868:0xffba61
        let time=animated ? b.clock:0
        let r=Double.pi
        let flare=animated && t>=0 ? max(0,1-t*2.2):0
        let bounce=striking ? -8*pow(elapsed/impact,2):flare*18+sin(time*2.7)*3
        let angle=striking ? elapsed*3:time*0.21
        light("haze",tone,x,y+14,325,0.29+flare*0.45)
        light("sigil",tone,x,y+14,247,0.42,angle)
        light("ring",tone,x,y-103,284,0.66,0,0.22)
        for n in 0..<18 {
            let a=Double(n)*2*r/18+angle*0.5
            let rad=120+4*sin(a*4+time)
            send(.panel(8,8,2,tone,0xfff5d3,-1),x+rad*cos(a),y+14+rad*sin(a),n%3==0 ? 8:4,n%3==0 ? 8:4,0.88,a+r/4)
        }
        send(.anvil,x,y-80,158,74)
        light("haze",tone,x,y-46,158,0.64,0,0.19)
        picture(gear,x,y+21+bounce,131)
        if striking {
            let u=min(1,elapsed/impact)
            for n in 0..<6 {
                let spin=Double(n)*r/3+u*4
                send(.jewel(work.option.map{$0.stat+1} ?? 0),x+cos(spin)*(126-117*u),y+22+sin(spin)*(126-117*u),25,25,1-u*0.8,spin)
            }
        }
        if animated && t>=0 && t<1.15,let state=work.result?.outcome {
            let good=state != .locked && state != .unchanged
            let v=t/1.15
            light("sun",tone,x,y+14,250+80*v,flare,0.4+t*2)
            light("ring",tone,x,y+14,70+234*min(1,v*2),max(0,1-v*2))
            for n in 0..<22 {
                let seed=Double(n),a=seed*2.4,speed=77+Double(n%5)*16
                let dx=cos(a)*speed*min(1,2*v)
                let dy=sin(a)*speed*min(1,1.4*v)+(good ? 41*v:-85*v*v)
                light(good ? "star":"haze",tone,x+dx,y+21+dy,good ? 29:17,1-v,a+t*2)
            }
        }
        if gear.locked {gearRank(gear,x-119,y+119,scale:1.6)}
    }
}
