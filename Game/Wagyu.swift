import Foundation
import CoreGraphics

// Local coordinates are centred between the paws, positive Y up.
struct WagyuRig {
    private static let angusScale=1.25
    // Cache only the small eye strip at a fixed number of lid positions.
    static let lidSteps=10
    static func eyeStep(_ time:Double)->Int {
        let phase=time.truncatingRemainder(dividingBy:8.6)
        let awake=eased(phase,1.15,1.58)*(1-eased(phase,3.08,3.72))
        let blink=eased(phase,2.32,2.42)*(1-eased(phase,2.47,2.63))
        return Int((Double(lidSteps)*awake*(1-blink)).rounded())
    }
    // Include the rider's extra height in tap and sticker clearance only.
    static let riddenHeight=1.05+(angusScale-1)*289*0.84/PetKind.wagyu.artHeight
    let game:Game
    let x,y,scale,face,opacity:Double

    private func world(_ p:Joint)->Joint {Joint(x+p.x*scale*face,y+p.y*scale)}
    private func piece(_ part:PetPart,_ pivot:Joint,_ anchor:Joint,_ width:Double,_ height:Double,_ angle:Double) {
        let point=world(pivot+Joint((0.5-anchor.x)*width,(0.5-anchor.y)*height).rotated(angle))
        game.send(.pet(.wagyu,part),point.x,point.y,width*scale,height*scale,opacity,angle*face,face<0)
    }

    // The contact point follows the spine, including its tilt and recoil.
    // Angus breathes around that point and swings the tail from the hip.
    private func rider(_ seat:Joint,_ rock:Double,_ time:Double,_ stride:Double,_ run:Double) {
        let sleep=sin(time*2.05)
        let size=Self.angusScale
        let tilt=rock+0.074+0.009*sleep+0.012*run*sin(stride-0.55)
        let width=640*size,height=(289+4*sleep)*size
        let anchor=Joint(0.47,0.16)
        let hip=seat+Joint((0.087-anchor.x)*width,(0.33-anchor.y)*height).rotated(tilt)
        let phase=3.28*time+0.40*sin(time*1.54)
        let flick=0.31*sin(phase)+0.035*sin(2*phase-0.45)+0.014*run*sin(stride-0.74)
        let shadow=world(seat)
        game.light("haze",0x1a1029,shadow.x,shadow.y,675*size*scale,0.61*opacity,tilt*face,0.23,false,false)
        piece(.angusTail,hip,Joint(0.90,0.51),366*size,139*size,tilt+1.73+flick)
        piece(.angus,seat,anchor,width,height,tilt)
        let step=Self.eyeStep(time)
        if step>0 {
            let eyes=PetPart.angusEyes(step)
            let rider=PetArt.frame(.wagyu,.angus),strip=PetArt.frame(.wagyu,eyes)
            let sx=width/rider.width,sy=height/rider.height
            let offset=Joint((strip.midX-rider.minX)*sx-anchor.x*width,
                             (rider.maxY-strip.midY)*sy-anchor.y*height)
            piece(eyes,seat+offset.rotated(tilt),Joint(0.5,0.5),strip.width*sx,strip.height*sy,tilt)
        }
    }

    func draw(time:Double,gait:Gait,run:Double,blink:Bool,breath:BreathPose?) {
        let reduced=game.p.reduced
        let windup=reduced ? 0:breath?.windup ?? 0
        let recoil=reduced ? 0:breath?.recoil ?? 0
        let stride=gait.phase*2*Double.pi
        let settle=sin(2.45*time)
        let rock=0.008*settle+0.019*run*sin(stride)+0.035*windup-0.039*recoil
        let bob=4*settle+run*(12-12*cos(2*stride))
        let center=Joint(-18-24*windup-32*recoil,425+bob-17*windup-12*recoil)
        func joint(_ dx:Double,_ dy:Double)->Joint {center+Joint(dx,dy).rotated(rock)}
        let fx=breath.map{PetBreathEffect(game:game,pose:$0,face:face,
                                    scale:scale*PetKind.wagyu.artHeight/PetKind.wagyu.fieldHeight,opacity:opacity,reduced:reduced)}
        fx?.gatherWater(world(Joint(center.x,638)))
        // Sweep back from the rump. Keep the curl upright even at full recoil,
        // with Angus's hanging tail swinging forward over the flank.
        let sway=0.115*sin(2.9*time)+0.055*run*sin(stride)
        let tailTurn=rock+1.43+sway-0.09*windup+0.07*recoil
        piece(.tail,joint(-469,46),Joint(0.52,0.13),427,453,tailTurn)

        func leg(front:Bool,near:Bool) {
            let part:PetPart=front ? (near ? .front:.farFront):(near ? .back:.farBack)
            let phase:Double=front ? (near ? 0.50:0):(near ? 0.04:0.54)
            let step=gait.foot(phase,338,0.44,62)*run
            let footX:Double=front ? (near ? 180:501):(near ? -481:-230)
            let shoulderX:Double=front ? (near ? 168:390):(near ? -410:-276)
            let root=joint(shoulderX,-88)
            let target=Joint(footX+step.x,step.y+abs(step.x)*0.044)
            let angle=(atan2(target.x-root.x,root.y-target.y)-(front ? 0.035:0.23))*0.56
            let size=near ? 1.0:0.94
            // Plant the paws even when the shoulders brace against the stream.
            piece(part,target,Joint(front ? 0.57:0.73,0.028),(front ? 242:295)*size,427*size,angle)
        }
        leg(front:false,near:false);leg(front:true,near:false)
        let middle=Joint(0.5,0.5)
        piece(.body,center,middle,1220,716,rock)
        leg(front:false,near:true);leg(front:true,near:true)

        rider(joint(-98,267),rock,time,stride,run)
        let headTurn=rock+0.012*settle+0.13*windup-0.075*recoil
        let head=joint(447-22*windup+26*recoil,119+36*windup-6*recoil)
        piece(.head,head,middle,553,546,headTurn)
        guard let fx else {
            if blink {piece(.eyes,head,middle,553,546,headTurn)}
            return
        }
        func onHead(_ dx:Double,_ dy:Double)->Joint {world(head+Joint(dx,dy).rotated(headTurn))}
        let near=onHead(12,60),far=onHead(136,67)
        fx.releaseWater(near:near,far:far,tilt:headTurn)
    }
}

// Only the charge and the two short rays are specific to Wagyu.
enum WaterArt:Hashable {
    case ray,orbit,drop
    func texture()->CGImage {
        switch self {
        case .ray:
            return canvas(96,24) {c,_ in
                for (height,color) in [(23.0,0x0060e4),(15,0x00caff),(7,0xecffff)] {
                    c.setFillColor(rgb(color))
                    c.fill(rect(48,12,96,height))
                }
            }
        case .orbit:
            return canvas(142,142){c,_ in
                c.translateBy(x:71,y:71)
                for (r,w,hue) in [(61.0,10.0,0x0068e8),(62,6,0x00ceff),(64,2.3,0xe4ffff),(53,1.8,0x8bffff)] {
                    for i in 0...96 {
                        let u=Double(i<=48 ? i:96-i)/48
                        let a=2.58*u,radius=r-17*u+(i<=48 ? 1.0:-1.0)*w*u*sqrt(1-u)
                        let point=CGPoint(x:radius*cos(a),y:radius*sin(a))
                        if i==0 {c.move(to:point)} else {c.addLine(to:point)}
                    }
                    c.closePath();c.setFillColor(rgb(hue));c.fillPath()
                }
                c.setFillColor(rgb(0xd4ffff))
                for i in 1...6 {
                    let a=2.53+Double(i)*0.088,r=44+sin(Double(i)*4)*4
                    c.fillEllipse(in:rect(r*cos(a),r*sin(a),4,3))
                }
            }
        case .drop:
            return canvas(42,20){c,_ in
                c.move(to:CGPoint(x:0,y:10))
                c.addCurve(to:CGPoint(x:41,y:10),control1:CGPoint(x:16,y:10),control2:CGPoint(x:39,y:30))
                c.addCurve(to:CGPoint(x:0,y:10),control1:CGPoint(x:39,y:-10),control2:CGPoint(x:16,y:10))
                c.setFillColor(rgb(0x21caff));c.fillPath()
                c.setFillColor(rgb(0xeeffff));c.fillEllipse(in:rect(29,13,14,5))
            }
        }
    }
}

extension PetBreathEffect {
    private func piece(_ key:WaterArt,_ p:Joint,_ w:Double,_ h:Double,_ angle:Double,_ alpha:Double) {
        game.send(.water(key),p.x,p.y,w*scale,h*scale,opacity*alpha,angle*face,face<0)
    }
    func gatherWater(_ p:Joint) {
        let energy=pose.energy
        glow(p,0x008fff,149,energy*(reduced ? 0.25:0.79))
        guard !reduced else {return}
        for i in 0..<3 {
            let t=pose.age,a=Double(i)*2.094+t*2.8+t*t*1.38
            let size=120+5*sin(t*5+Double(i))-24*pose.recoil
            // Tilted crescents stay above the paws even when they face down.
            let lift=max(0,-sin(a+1.13))*12
            piece(.orbit,spot(p,0,lift),size,size*0.87,a,energy)
        }
    }
    // Two world-space rays meet just beyond the far eye. Align each origin
    // with its pupil every frame, including head tilt, recoil and mirroring.
    func releaseWater(near:Joint,far:Joint,tilt:Double) {
        let t=pose.age,f=pose.fired
        // Leave the original golden eyes completely visible until the beam fires.
        let flash=eased(f,0,0.025)*(1-eased(f,0.46,0.84))
        let convergence=eased(t,0.07,0.5)*(1-eased(f,-0.09,0.12))
        let middle=near.toward(far,0.5)
        if convergence>0 && !reduced {
            for j in 0..<16 {
                let i=Double(j),u=(i*0.618+t*0.85+t*t*0.29).truncatingRemainder(dividingBy:1)
                let a=i*2.4+u*2.95+0.73*i*i
                let dx=(1-u)*(63*cos(a)-44),dy=(1-u)*(36*sin(a)-3)
                let pt=spot(j%2==0 ? near:far,dx,dy)
                let fade=convergence*sin(.pi*u)*eased((pt-middle).length/scale,9,19)
                piece(.drop,pt,9-4*u,4.2-2*u,atan2(-dy,-dx),fade)
                glow(pt,0x06d5ff,9,fade*0.65)
            }
        }
        let axis=reduced ? 0:0.035+tilt*0.23
        let focus=spot(far,7,0.7)
        if f>0 {jet(focus,axis:axis,element:.water)}
        if flash>0 {
            for eye in [near,far] {
                let delta=focus-eye,angle=atan2(delta.y,delta.x*face)
                let mid=eye.toward(focus,0.5)
                piece(.ray,mid,delta.length/scale,3.9*flash,angle,flash)
            }
            glow(focus,0x009bff,18,flash*0.88)
            glow(focus,0xaaffff,10,flash)
        }
    }
}
