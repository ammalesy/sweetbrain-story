import Foundation
import CoreGraphics

// A shared skeleton, with independent cached layers and no per-frame rasterization.
enum PetPart:Hashable {case head,blink,body,tail,wing,leg,foot}

struct PetArt {
    let g:CGContext
    let ink=0x34233b
    static func texture(_ kind:PetKind,_ part:PetPart)->CGImage {
        canvas(128,128,2){g,_ in
            g.translateBy(x:64,y:64);g.setLineCap(.round);g.setLineJoin(.round)
            PetArt(g:g).paint(kind,part)
        }
    }
    private func shade(_ path:CGPath,_ hi:Int,_ lo:Int,_ edge:Double=2.6) {
        let r=path.boundingBoxOfPath
        g.saveGState();g.addPath(path);g.clip()
        g.drawLinearGradient(gradient(rgb(hi),rgb(lo)),start:CGPoint(x:r.midX,y:r.maxY),
                             end:CGPoint(x:r.midX+3,y:r.minY),options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
        g.restoreGState()
        if edge>0 {g.addPath(path);g.setLineWidth(edge);g.setStrokeColor(rgb(ink));g.strokePath()}
    }
    private func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ hi:Int,_ lo:Int?=nil,_ edge:Double=0) {
        shade(CGPath(ellipseIn:rect(x,y,w,h),transform:nil),hi,lo ?? hi,edge)
    }
    private func shape(_ points:[Double],_ hi:Int,_ lo:Int,_ edge:Double=2.6) {
        let p=CGMutablePath()
        p.move(to:CGPoint(x:points[0],y:points[1]))
        for i in stride(from:2,to:points.count,by:4) {
            p.addQuadCurve(to:CGPoint(x:points[i+2],y:points[i+3]),control:CGPoint(x:points[i],y:points[i+1]))
        }
        p.closeSubpath();shade(p,hi,lo,edge)
    }
    private func arc(_ x:Double,_ y:Double,_ cx:Double,_ cy:Double,_ u:Double,_ v:Double,_ color:Int,_ w:Double) {
        g.beginPath();g.move(to:CGPoint(x:x,y:y));g.addQuadCurve(to:CGPoint(x:u,y:v),control:CGPoint(x:cx,y:cy))
        g.setStrokeColor(rgb(color));g.setLineWidth(w);g.strokePath()
    }
    private func paint(_ k:PetKind,_ part:PetPart) {
        let cat=k == .siamese,owl=k == .owl,dragon=k == .dragon
        let hi=dragon ? 0xffd568:cat ? 0xfff0ce:0xffffff
        let lo=dragon ? 0xf15a26:cat ? 0xcd976e:0xadc2e2
        let dark=cat ? 0x503247:dragon ? 0xb83722:0x7595bb
        let white=0xfffdf6
        switch part {
        case .body:
            oval(0,0,owl ? 67:72,owl ? 64:55,hi,lo,3)
            oval(7,-3,owl ? 54:53,owl ? 51:45,white,dragon ? 0xffbd53:cat ? 0xffdbb3:0xe9edff)
            if owl || dragon {
                for i in -1...1 {
                    let x=Double(i)*12+6
                    if owl {arc(x-3,-12,x,-17,x+3,-12,0x9bafd3,2.4)}
                    else {arc(-11,Double(i)*7-9,4,Double(i)*7-14,22,Double(i)*7-6,0xe89340,1.5)}
                }
            }
            arc(-17,17,1,-3,30,12,ink,8)
            arc(-17,17,1,-3,30,12,dragon ? 0x1cbab4:cat ? 0xe44261:0x365baf,5)
            oval(18,4,13,14,0xfff5b6,0xe9922b,1.8)
            oval(18,4,6,7,0x85fffb,0x1e66b0,1)
        case .leg:
            // Long axis points down at rest. Both ends overlap the joints.
            let path=CGPath(roundedRect:rect(0,0,14,24),cornerWidth:7,cornerHeight:7,transform:nil)
            shade(path,owl ? 0xffdf72:hi,owl ? 0xe79042:lo,1.7)
        case .foot:
            oval(2,0,20,12,owl ? 0xffe57c:cat ? 0x9c7270:hi,owl ? 0xf8a13a:cat ? dark:lo,2.1)
            for x in [3.0,7] {arc(x,-4,x+1,-2,x,0,cat ? ink:dark,1.3)}
        case .tail:
            if cat {
                for (color,width) in [(ink,16.0),(dark,12.0),(0x906465,3.0)] {
                    arc(1,-2,-43,-2,-37,28,color,width)
                    arc(-37,28,-33,46,-24,35,color,width)
                }
            } else if dragon {
                shape([2,-12,-29,-14,-47,18,-28,3,1,10],hi,lo)
                shape([-43,11,-64,12,-52,33,-49,25,-45,26,-38,28,-43,11],0xffcf42,0xff5421)
                oval(-48,18,6,9,white,0xffdb42)
            } else {
                shape([4,-7,-21,-15,-38,4,-45,11,-44,28,-40,25,-36,23,-35,41,-14,40,3,36,-8,20,-21,25,-19,15,-12,4,4,9],hi,lo)
                arc(-36,17,-35,32,-21,34,white,4)
            }
        case .wing:
            if owl {
                shape([0,11,-26,11,-27,-23,-24,-27,-18,-20,-16,-30,-9,-24,3,-14,0,11],white,0xb1c4e5)
                arc(-18,-6,-19,-14,-20,-16,0x94aacf,2)
            } else {
                shape([2,-2,-11,44,-56,46,-42,31,-52,13,-38,20,-31,5,-24,14,-15,0,-5,-6,2,-2],0xffac44,0xb92f33)
                arc(0,0,-18,40,-55,46,0xffde68,3)
                arc(-16,20,-24,19,-31,6,0xffc65a,2.5)
                arc(-22,26,-39,29,-50,14,0xffc65a,2.5)
            }
        case .head,.blink:
            if !owl {
                for dir in [-1.0,1] {
                    g.saveGState();g.scaleBy(x:dir,y:1)
                    if dragon {
                        shape([12,20,22,28,25,44,40,38,30,16,26,12,12,20],white,0xf5ab45)
                        shape([25,9,35,26,52,24,45,16,48,6,37,2,25,9],0xffc75a,0xeb4524)
                    } else {
                        shape([8,21,23,47,34,45,42,36,35,5,26,2,8,21],cat ? 0x966352:hi,cat ? dark:lo)
                        shape([16,21,25,37,31,38,35,32,31,15,25,14,16,21],0xffc1b2,0xd96a7f,1)
                    }
                    g.restoreGState()
                }
            }
            if dragon {shape([-10,23,-15,34,-11,42,2,36,7,24,-2,17,-10,23],0xffdd5d,0xdf4926)}
            shape([-38,-4,-41,30,-1,31,36,31,38,1,46,-25,9,-28,-36,-32,-38,-4],hi,lo,3)
            if owl {
                for x in [-15.0,17] {
                    oval(x,1,38,45,0x819ec7,0xffffff)
                    oval(x,0,34,39,white,0xd6e6fb)
                    arc(x-11,18,x,29,x+14,19,white,5)
                }
            } else if cat {
                shape([-32,7,-24,20,-6,14,0,9,7,14,25,23,33,9,41,-15,15,-23,-11,-33,-30,-13,-34,-4,-32,7],0x815456,0x432a40,0)
            } else if !dragon {
                shape([-36,2,-24,26,1,27,28,26,36,3,22,19,7,5,4,1,1,6,-17,19,-36,2],0xd0e1f1,0x94b2d2,0)
                oval(3,-12,64,30,white,0xe1efff)
            } else {
                for d in [-1.0,1] {
                    oval(2+29*d,9,6,6,0xffef90);oval(2+32*d,1,4,4,0xffdc55)
                }
            }
            for d in [-1.0,1] {
                let x=3+16*d,y=owl ? 1.0:0
                oval(x+d*6,-10,11,5,cat ? 0xd78283:0xffac9d)
                if part == .blink {
                    arc(x-6,y-1,x,y+4,x+6,y-1,ink,3.5)
                } else {
                    let size=owl ? 24.0:15
                    oval(x,y,size,size+4,ink,0x382039,1)
                    oval(x,y-2,size-4,size-2,owl ? 0xf6a227:dragon ? 0x00948f:0x2062ab,owl ? 0xffec81:0x91fbff)
                    oval(x,y+1,size-7,size-5,0x241a37)
                    oval(x-3,y+4,5.6,5.6,white);oval(x+3,y-3,2.7,2.7,white)
                }
            }
            if owl {
                shape([-3,-7,2,0,9,-7,8,-12,3,-16,-1,-14,-3,-7],0xffec79,0xeb8634,1.6)
            } else {
                if !cat {oval(4,-14,29,16,white,dragon ? 0xffce7c:0xe8f2ff)}
                if !cat && !dragon {oval(5,-18,7,9,0xf67989,0xe84969,1.4)}
                let lips=cat ? 0xffdbc3:ink
                arc(-3,-13,0,-17,4,-12,lips,1.9);arc(4,-12,7,-17,11,-13,lips,1.9)
                if dragon {oval(0,-9,3,3,dark);oval(8,-9,3,3,dark)}
                else {oval(4,-9,cat ? 7:11,6,cat ? 0xffbdad:0x644154,cat ? 0xdb7777:ink)}
                if cat {
                    for d in [-1.0,1] {for j in 0...1 {let y=Double(j)*5;arc(d*25,-12-y,d*35,-11-y,d*43,-10-y*1.6,ink,1.4)}}
                }
            }
        }
    }
}

// Follow in world coordinates. Phase depends on distance, so walking stops
// when the pet catches up, even if the hero keeps attacking.
struct PetTrail {
    var kind:PetKind?,point=Joint.zero,face=1.0,gait=Gait()
    mutating func advance(_ b:Battle,_ dt:Double) {
        guard let k=b.p.activePet else {kind=nil;return}
        let goal=Joint(b.x-b.face*73,b.y)
        if kind != k || (point-goal).length>450 {point=goal;face=b.face;gait=Gait()}
        kind=k
        let next=point.toward(goal,1-exp(-dt*(k == .dragon ? 8:15)))
        let distance=next.x-point.x
        if abs(distance)>0.12 {face=distance>0 ? 1:-1}
        else {face=b.face}
        gait.advance(abs(distance)>0.08 ? abs(distance):0,max(58,abs(distance)/max(0.001,dt*3.2)),dt)
        point=next
    }
}

extension Game {
    func petFollower(_ scroll:Double,_ base:Double) {
        guard let k=p.activePet else {return}
        let same=petTrail.kind==k && (petTrail.point-Joint(b.x,b.y)).length<480
        let foot=same ? petTrail.point:Joint(b.x-b.face*73,b.y)
        let x=foot.x-scroll,y=foot.y+base
        if b.grounded {light("haze",0x120c29,x,base+b.y,65,0.57,0,0.21,false,false)}
        drawPet(k,x,y+(k == .dragon ? 45:0),k == .dragon ? 63:53,same ? petTrail.face:b.face,b.clock,
                gait:same ? petTrail.gait:Gait(),opacity:b.heroOpacity)
    }
    func drawPet(_ k:PetKind,_ x:Double,_ y:Double,_ height:Double,_ face:Double,_ time:Double,
                 gait:Gait=Gait(),opacity:Double=1) {
        let dragon=k == .dragon,owl=k == .owl
        let t=p.reduced ? 0:time
        let wave=sin(t*2.65),phase=gait.phase*2*Double.pi,w=gait.weight
        let bob=dragon ? 5*sin(t*3.6):w*2.4*cos(phase*2)
        let size=height/108
        let body=Joint(owl ? 0:-5,(owl ? 39.0:36)+bob+wave*1.1)
        func part(_ a:PetPart,_ at:Joint,_ angle:Double=0,_ scale:Double=1,_ alpha:Double=1,_ length:Double=1) {
            send(.pet(k,a),x+at.x*size*face,y+at.y*size,128*size*scale,128*size*scale*length,
                 opacity*alpha,angle*face,face<0)
        }
        let flap=sin(t*7.5)*0.57
        if dragon {part(.wing,body+Joint(12,15),-0.13+flap,0.98)}
        if !owl {part(.tail,body+Joint(-23,0),0.13*wave+(dragon ? 0.2:0.28*w*sin(phase)),dragon ? 1:0.88)}
        func leg(_ side:Double,_ fore:Double) {
            let offset=owl ? side*13:fore*17+side*4
            let a=phase+(owl ? side:side*fore)*Double.pi/2
            let lift=max(0,sin(a))*w
            let hip=body+Joint(offset,-10)
            let foot=Joint(body.x+offset+3+w*12*cos(a),dragon ? body.y-27+wave*2:6+lift*10)
            let chain=Chain(hip,foot,13,13,fore)
            let alpha=side<0 ? 0.92:1.0
            part(.leg,(hip+chain.joint)*0.5,chain.upperTurn,0.96,alpha)
            part(.leg,(chain.joint+chain.end)*0.5,chain.lowerTurn,0.88,alpha)
            part(.foot,chain.end,lift*0.26,0.94,alpha)
        }
        if !owl {leg(-1,-1);leg(-1,1)}
        part(.body,body,0.02*wave)
        if owl {leg(-1,1);leg(1,1)}
        else {leg(1,-1);leg(1,1)}
        if dragon {part(.wing,body+Joint(-5,11),flap,1.02)}
        if owl {part(.wing,body+Joint(-14,6),0.07*wave-0.18*w)}
        let blink=(t+Double(k.rawValue)*0.41).truncatingRemainder(dividingBy:3.87)
        let head=body+Joint(owl ? 0:12,owl ? 31:27+0.9*wave+w*sin(phase))
        part(blink>3.72 ? .blink:.head,head,0.034*sin(t*1.9)+0.04*w*cos(phase),owl ? 1.10:1)
    }
}
