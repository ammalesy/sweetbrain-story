import Foundation
import CoreGraphics
import AVFoundation

// All timing belongs to the deployed follower. No battle hits, targets or save state.
struct PetBreath {
    private var owner:PetKind?
    private var release:Cue {owner == .wagyu ? .wagyuWater:.dragonFire}
    static let interval=60.0,charge=1.55,duration=2.95
    private var clock=0.0
    private(set) var pose:BreathPose?

    // Manual casts share the pose and cues, without restarting the minute timer.
    mutating func start(_ pet:PetKind)->Cue? {
        guard pet == .dragon || pet == .wagyu else {return nil}
        if owner != pet {self=PetBreath();owner=pet}
        guard pose==nil else {return nil}
        pose=BreathPose(age:0)
        return .dragonCharge
    }
    mutating func advance(_ kind:PetKind?,_ dt:Double,automatic:Bool=true)->Cue? {
        if owner != kind {self=PetBreath();owner=kind}
        guard kind == .dragon || kind == .wagyu else {return nil}
        guard dt>0 else {return nil}
        let before=pose?.age
        if let before {
            let age=before+dt
            pose=age+1e-9<Self.duration ? BreathPose(age:age):nil
        }
        if automatic {clock+=dt}
        if clock+1e-9>=Self.interval {
            clock=max(0,clock-Self.interval).truncatingRemainder(dividingBy:Self.interval)
            if pose==nil && clock<Self.duration {
                pose=BreathPose(age:clock)
                return clock+1e-9>=Self.charge ? release:.dragonCharge
            }
        }
        guard let before,let pose else {return nil}
        return before+1e-9<Self.charge && pose.age+1e-9>=Self.charge ? release:nil
    }

    // Rising turbine whine and two bands of air, built once in the game's mono format.
    static func chargeSound()->AVAudioPCMBuffer? {
        let hz=44100.0,n=Int(charge*hz)
        guard let format=AVAudioFormat(standardFormatWithSampleRate:hz,channels:1),
              let clip=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(n)),
              let samples=clip.floatChannelData?[0] else {return nil}
        clip.frameLength=AVAudioFrameCount(n)
        var seed:UInt32=719,whine=0.0,rumble=0.0,air=0.0,low=0.0
        for i in 0..<n {
            let t=Double(i)/Double(n)
            seed=seed &* 1664525 &+ 1013904223
            let noise=Double(seed)/2147483648-1
            air+=(noise-air)*(0.08+0.28*t)
            low+=(noise-low)*0.016
            whine+=2*Double.pi*(180+1050*t*t)/hz
            rumble+=2*Double.pi*(55+85*t)/hz
            let rise=eased(t,0,0.16)*(1-eased(t,0.94,1))
            let pulse=0.76+0.24*sin(16*t+48*t*t)
            let engine=sin(rumble+low)*0.072+sin(whine+air*0.65)*0.056*pulse
            let rush=low*0.49+(air-low)*0.29+sin(whine*1.017)*0.025
            samples[i]=Float((engine+rush)*rise*(0.5+0.5*t))
        }
        return clip
    }
}

struct BreathPose {
    let age:Double
    var fired:Double {age-PetBreath.charge}
    // Same world-space reach and extension curve for both pets, independent of sprite height.
    func length(reduced:Bool)->Double {
        let flutter=reduced ? 0:6*sin(fired*36)+3*sin(fired*74)
        return (202+flutter)*eased(fired,-0.02,0.18)
    }
    var windup:Double {eased(age,0,1.36)*(1-eased(fired,-0.13,0.08))}
    var recoil:Double {eased(fired,-0.05,0.1)*(1-eased(fired,0.16,0.8))}
    var open:Double {(0.84*eased(age,0.2,1.22)+0.16*eased(fired,-0.1,0.04))*(1-eased(fired,0.59,1.04))}
    var energy:Double {eased(age,0,1.23)*(1-eased(fired,0.03,0.86))}
}

// Only the textures below are rasterized. The ribbons, core and trailing
// tongues of flame move independently using the same sprite batch as skills.
enum BreathArt:Hashable {
    case throat,ribbon,flame,ember,waterFlame,spray
    func texture()->CGImage {
        switch self {
        case .throat:
            return canvas(107,66,2){c,_ in
                c.move(to:CGPoint(x:1,y:33))
                c.addQuadCurve(to:CGPoint(x:105,y:64),control:CGPoint(x:37,y:73))
                c.addLine(to:CGPoint(x:91,y:3))
                c.addQuadCurve(to:CGPoint(x:1,y:33),control:CGPoint(x:35,y:2))
                c.closePath();c.clip()
                c.drawLinearGradient(gradient(rgb(0x451128),rgb(0xe6371a)),
                    start:CGPoint(x:19,y:33),end:CGPoint(x:100,y:34),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                c.setFillColor(rgb(0xff9a50))
                c.fillEllipse(in:rect(72,12,44,13))
                for x in [54.0,79.0] {
                    c.move(to:CGPoint(x:x-6,y:64));c.addLine(to:CGPoint(x:x+7,y:64))
                    c.addLine(to:CGPoint(x:x+3,y:45));c.setFillColor(rgb(0xffefc5));c.fillPath()
                }
            }
        case .ribbon:
            return canvas(240,240,1.5){c,_ in
                c.translateBy(x:120,y:120)
                // Taper the trails to flame tips. Each orbit leaves a gap
                // instead of tracing a stationary hoop around the pet.
                func lick(_ start:Double,_ arc:Double,_ r:Double,_ bend:Double,_ width:Double,_ hue:Int) {
                    for j in 0...120 {
                        let t=Double(j<=60 ? j:120-j)/60
                        let angle=start+t*arc
                        let curve=bend*sin(.pi*t)+3*sin(7*t)*sin(.pi*t)
                        let edge=width*pow(sin(.pi*t),1.2)*(j<=60 ? 0.68: -0.32)
                        let radius=r-18*t+curve+edge
                        let p=CGPoint(x:radius*cos(angle),y:radius*sin(angle))
                        if j==0 {c.move(to:p)} else {c.addLine(to:p)}
                    }
                    c.closePath();c.setFillColor(rgb(hue));c.fillPath()
                }
                c.setShadow(offset:.zero,blur:14,color:rgb(0xff1215))
                lick(0,1.98,104,2,10,0xcc071e)
                lick(0.48,1.5,107,-7,7,0xff1d09)
                lick(0.16,1.8,105,1,4,0xff6b15)
                lick(0.67,1.25,101,2,2,0xffef9c)
                lick(1.13,0.63,105,-1,4,0xff380e)
                lick(0.22,1.25,94,0,2,0xff3417)
            }
        case .flame,.waterFlame:
            let blue=self == .waterFlame
            return canvas(384,100,1.5){c,_ in
                c.translateBy(x:0,y:50)
                // Asymmetric, hooked wisps on either edge of the jet.
                let layers:[(Double,Double,Int)]=[
                    (1,1,blue ? 0x0748d8:0xd91116),
                    (0.97,0.78,blue ? 0x008aff:0xff460b),
                    (0.92,0.56,blue ? 0x00d6ff:0xffa50e),
                    (0.89,0.34,blue ? 0x86faff:0xfff19a),
                    (0.79,0.19,blue ? 0xf5ffff:0xfffef1)
                ]
                for (sx,sy,hue) in layers {
                    c.saveGState();c.scaleBy(x:sx,y:sy)
                    c.move(to:CGPoint(x:0,y:0))
                    func curve(_ x:Double,_ y:Double,_ a:Double,_ b:Double,_ d:Double,_ e:Double) {
                        c.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:a,y:b),control2:CGPoint(x:d,y:e))
                    }
                    curve(128,37,34,17,58,8)
                    curve(102,21,116,27,115,28)
                    curve(286,48,191,15,195,49)
                    curve(256,34,273,47,270,40)
                    curve(374,33,288,37,320,15)
                    curve(326,15,362,23,342,16)
                    curve(384,3,351,17,364,9)
                    curve(286,-16,344,1,324,-19)
                    curve(340,-36,304,-22,313,-35)
                    curve(220,-29,291,-43,254,-21)
                    curve(246,-48,225,-36,234,-46)
                    curve(93,-17,188,-40,170,-14)
                    curve(136,-30,111,-19,124,-28)
                    curve(0,0,74,-13,31,-21)
                    c.setFillColor(rgb(hue));c.fillPath();c.restoreGState()
                }
            }
        case .ember,.spray:
            return canvas(60,16,2){c,_ in
                c.move(to:CGPoint(x:0,y:8))
                c.addQuadCurve(to:CGPoint(x:58,y:9),control:CGPoint(x:47,y:-7))
                c.addQuadCurve(to:CGPoint(x:0,y:8),control:CGPoint(x:54,y:24))
                c.setFillColor(rgb(self == .spray ? 0x159dff:0xff5311));c.fillPath()
                c.setFillColor(rgb(self == .spray ? 0xc4ffff:0xffed92));c.fillEllipse(in:rect(40,9,28,6))
            }
        }
    }
}

struct PetBreathEffect {
    let game:Game,pose:BreathPose,face:Double,scale:Double,opacity:Double,reduced:Bool
    func spot(_ from:Joint,_ dx:Double,_ dy:Double)->Joint {
        from+Joint(dx*face,dy)*scale
    }
    private func piece(_ art:BreathArt,_ pt:Joint,_ width:Double,_ height:Double,_ angle:Double,_ alpha:Double) {
        game.send(.breath(art),pt.x,pt.y,width*scale,height*scale,alpha*opacity,angle*face,face<0)
    }
    func glow(_ pt:Joint,_ color:Int,_ size:Double,_ alpha:Double,_ ratio:Double=1,_ angle:Double=0) {
        game.light("haze",color,pt.x,pt.y,size*scale,opacity*alpha,angle*face,ratio)
    }

    func gatherFire(_ base:Joint) {
        let aura=spot(base,6,68),energy=pose.energy
        glow(aura,0xff0c16,231,energy*(reduced ? 0.35:0.75))
        guard !reduced else {return}
        let t=pose.age
        for i in 0..<3 {
            let r=Double(i),angle=r*2.1+t*1.75+1.8*t*t
            let size=227+24*sin(t*5+r)-55*pose.recoil
            piece(.ribbon,aura,size,size*0.93,angle,energy)
            glow(spot(aura,0.37*size*cos(angle+1.57),0.37*size*sin(angle+1.57)),
                 0xff1005,101,energy*0.7)
        }
    }

    func releaseFire(_ lip:Joint,_ pitch:Double) {
        let t=pose.age,f=pose.fired
        let power=eased(t,0.26,1.52)*(1-eased(f,0.41,0.95))
        let convergence=eased(t,0,0.42)*(1-eased(f,-0.07,0.18))
        let core=spot(lip,6*pose.open,0)
        if !reduced && convergence>0 {
            for j in 0..<18 {
                let i=Double(j),u=(i*0.618+t*0.82+t*t*0.26).truncatingRemainder(dividingBy:1)
                let angle=i*2.4+u*2.2+i*i*0.677
                let radius=(1-u)*(83+25*cos(i))
                let p=spot(core,radius*cos(angle)-128*(1-u),radius*sin(angle)-47*(1-u))
                let a=convergence*sin(u*Double.pi)
                piece(.ember,p,9+9*u,3.4,atan2(core.y-p.y,(core.x-p.x)*face)-0.5,a)
                glow(p,0xff2205,16,a*0.7)
            }
        }
        if f>0 {jet(core,axis:reduced ? 0.025:pitch*0.55+0.053,element:.fire)}
        let size=2+power*19+pose.recoil*6
        glow(core,0xff1308,size*4.3,power*0.93)
        glow(core,0xff5d0d,size*2.1,power*1.2)
        glow(core,0xffeda6,size,power*1.85)
        if !reduced {
            let gleam=power*power*(0.76+0.12*sin(26*t))
            game.light("star",0xffdf79,core.x,core.y,scale*size*2.25,gleam*opacity,t*2.2*face)
            glow(core,0xff7f14,size*4,gleam,0.065,0.03)
        }
    }

    enum Element {case fire,water}

    // The dragon and Wagyu share the silhouette, reach and motion of the jet.
    func jet(_ core:Joint,axis:Double,element:Element) {
        let blue=element == .water
        let flame:BreathArt=blue ? .waterFlame:.flame
        let f=pose.fired
        let length=pose.length(reduced:reduced)
        let energy=(1-eased(f,0.49,0.84))
        func at(_ x:Double,_ y:Double)->Joint {
            let p=Joint(x,y).rotated(axis)
            return spot(core,p.x,p.y)
        }
        if energy>0 {
            let width=(40+(reduced ? 0:4*sin(f*41)))*energy
            let mid=at(length/2,0)
            glow(mid,blue ? 0x006dff:0xff1a03,length*1.45,energy,0.37,axis)
            piece(flame,mid,length,width,axis,energy)
            if !reduced {
                // Advect small, independently curling flames towards the tip.
                for j in 0..<9 {
                    let i=Double(j),side=j%2==0 ? -1.0:1.0
                    let u=(i*0.73+f*2.9).truncatingRemainder(dividingBy:1)
                    let alpha=energy*sin(.pi*u)
                    let center=at((0.14+0.82*u)*length,side*width*(0.05+0.52*u))
                    piece(flame,center,length*0.36,width*0.47,axis+side*(0.28*sin(i+f*17)+0.14),alpha)
                }
            }
            glow(mid,blue ? 0x3beaff:0xffd73f,length*1.08,0.9*energy,0.089,axis)
            glow(at(length*0.31,0),blue ? 0xc7ffff:0xfffbdc,length*0.65,energy,0.078,axis)
        }
        guard !reduced else {return}
        for j in 0..<20 {
            let i=Double(j),u=(f-0.48*(i*0.618).truncatingRemainder(dividingBy:1))/0.85
            guard u>0,u<1 else {continue}
            let side=sin(4.3*i)
            let travel=(170+90*cos(0.33*i))*pow(u,0.68)
            let p=at(travel,(49*side+32*u)*u)
            let fade=sin(.pi*u)
            glow(p,blue ? 0x009dff:0xff3806,17,fade*0.7)
            piece(blue ? .spray:.ember,p,3+12*(1-u),3.5,axis+side*u*0.56+0.4*u,fade)
        }
    }
}
