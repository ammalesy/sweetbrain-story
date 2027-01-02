import Foundation

// Monster sheets are drawn facing left. Shared transforms and the same
// contact solver as the hero, with a different skeleton per anatomy.
enum Anatomy {
    case quadruped,biped,winged,crab,octopus,serpent,hover,garuda,dragon
    static let all:[Self]=[
        .quadruped,.winged,.quadruped,.quadruped,.quadruped,
        .hover,.winged,.quadruped,.winged,.quadruped,
        .biped,.quadruped,.octopus,.biped,.quadruped,
        .biped,.quadruped,.crab,.quadruped,.winged,
        .winged,.biped,.biped,.winged,.serpent,
        .quadruped,.garuda,.biped,.dragon,.biped
    ]
}

// Benja and the hunting falcon use the same shoulder stroke. The far
// wing is mirrored and travels through a slightly smaller arc.
struct WingBeat {
    let near:Double
    var far:Double {-near*0.86}
    init(_ time:Double,fish:Bool=false) {
        near=sin(time*(fish ? 5:8))*(fish ? 0.21:0.40)
    }
}

// Only presentation retains the final pose. The battle clock pauses both
// living and defeated rigs while a modal or the pause menu is open.
struct DefeatMotion {
    let foe:Foe
    let began,direction,duration:Double
    init(_ foe:Foe,_ now:Double,_ direction:Double) {
        self.foe=foe;began=now
        self.direction=direction==0 ? -foe.face:direction
        duration=foe.boss ? 1.68:foe.info.air ? 0.78:0.66
    }
}

// Offsets in hundredths of standing height. Keep the feet and hitbox fixed.
private struct RestPose {
    var chest=Joint.zero,head=Joint.zero
    var nod=0.0,swing=0.0
    init(_ f:Foe,_ time:Double,_ reduced:Bool) {
        guard !reduced,f.idleWeight>0,f.hp>0 else {return}
        let strength=eased(f.idleWeight)*(f.boss ? 0.76:1)
        let phase=time*((f.boss ? 1.85:2.55)+Double(f.species%5)*0.13)
        let breath=sin(phase)*strength
        let drift=sin(phase*0.51)*strength
        // The head follows the rib cage a little later, with a slower shift in balance.
        chest=Joint(0.38*drift,0.9*breath)
        head=Joint(0.82*drift,1.38*sin(phase-0.31)*strength)
        nod=0.018*breath+0.013*drift
        swing=0.045*sin(phase-0.58)*strength
    }
}

// Both shoulders share one pauldron. Only the fists have separate views.
// Calibrate the joint centres once in source pixels, measured from top left.
private struct AxiomLimb {
    static let upperLength=15.0,lowerLength=18.6
    static let upperArm=AxiomLimb(2,250,Joint(130,163),Joint(111,351),1.12,upperLength)
    static let outerFist=AxiomLimb(3,182,Joint(119,40),Joint(75,302),1.26,lowerLength)
    static let innerFist=AxiomLimb(7,174,Joint(103,39),Joint(69,317),1.10,lowerLength)
    let texture:String
    let u,v,height,aspect,offset:Double
    init(_ index:Int,_ width:Double,_ start:Joint,_ end:Joint,_ aspect:Double,_ length:Double) {
        texture="foe\(Species.axiom)_\(index)"
        let axis=Joint((end.x-start.x)*aspect,start.y-end.y)
        self.aspect=aspect
        u=start.x/width;v=1-start.y/380
        height=380*length/axis.length
        offset=atan2(axis.x,-axis.y)
    }
    func draw(_ rig:RigPainter,_ pivot:Joint,_ angle:Double,reverse:Bool=false) {
        // Mirror the plate about the shoulder-to-elbow axis, keeping both sockets fixed.
        rig.part(texture,pivot,height,angle+(reverse ? offset:-offset),u,v,1,reverse,aspect)
    }
}

private struct CreaturePose {
    let id:Int
    let gait:Gait
    let contact,span,time,wind,hit,tuck:Double
    let air,voice,collapse,recoil:Double
    let rig:RigPainter
    let rest:RestPose
    let prefix:String
    let beamHold:Double
    init(_ f:Foe,_ rig:RigPainter,_ now:Double,defeat t:Double=0) {
        collapse=eased(t,0.19,0.56)
        recoil=sin(.pi*min(1,t/0.38))
        id=f.species;gait=f.gait
        beamHold=f.pattern == .beam && f.duration>0 ? 1-eased(f.moveAge/f.duration,0.52,1):0
        air=f.flight?.tuck ?? 0
        var skeleton=rig
        if let flight=f.flight {skeleton.bank+=air*(-0.21-0.19*cos(flight.t*Double.pi))*(1-eased(t,0,0.34))}
        self.rig=skeleton
        prefix="foe\(f.species)_"
        span=(Foe.strides[f.species] ?? 0)*100
        contact=Anatomy.all[f.species] == .biped ? 0.51:0.55
        time=now+f.home*0.013
        rest=RestPose(f,time,rig.game.p.reduced)
        let follow=f.strike>0 ? (1-f.strike/0.28).clamped(0,1):1
        let relax=1-eased(t,0,0.32)
        wind=(f.cast>0 ? eased(1-f.cast/max(f.charge,0.01)):1-eased(follow,0,0.25))*relax
        hit=eased(follow,0,0.25)*(1-eased(follow,0.38,1))*relax
        let jumping=f.pattern == .leap && f.duration>0 ? sin(.pi*f.moveAge/f.duration):0
        tuck=max(air,jumping)*relax+0.65*collapse+0.32*recoil
        // Open during the warning. Keep the mouth open across the handoff
        // to impact and close it gradually through the recovery.
        let chant=id==26 ? 0.35+0.40*abs(sin(time*9)):0.68
        let open=f.cast>0 ? wind*chant:chant+(1-chant)*eased(follow,0,0.24)
        let mouth=max(air*0.30,open*(f.cast>0 ? 1:1-eased(follow,0.37,1)))
        voice=max(mouth*relax,recoil)
    }
    func part(_ i:Int,_ at:Joint,_ height:Double,_ angle:Double=0,_ u:Double=0.5,_ v:Double=0.5,_ flip:Bool=false,inner:Bool=false) {
        var pivot=at,turn=angle
        if i==0 {pivot=pivot+rest.head;turn+=rest.nod}
        if i==1 {pivot=pivot+rest.chest}
        if collapse>0 || recoil>0 {
            let side=at.x<0 ? -1.0:1.0
            if i==0 {
                // Throw the head back on the hit, then bow towards the chest.
                pivot=pivot+Joint(3*recoil,4*recoil-10*collapse)
                turn+=0.25*collapse-0.16*recoil
            } else if i==1 {
                pivot=pivot+Joint(0,-5*collapse)
            } else {
                switch Anatomy.all[id] {
                case .winged,.garuda,.dragon:
                    if i==2 {
                        turn+=(flip ? -1:1)*(0.50*recoil-0.84*collapse)
                        pivot=pivot+Joint(0,-7*collapse)
                    } else {turn+=side*0.42*collapse}
                case .biped:
                    if i==2 {turn+=side*(0.62*recoil-0.43*collapse)}
                    else {turn-=side*0.58*collapse}
                case .crab,.octopus:
                    turn+=side*(0.47*recoil-0.91*collapse)
                    pivot=pivot+Joint(-side*6*collapse,5*recoil)
                case .quadruped:turn-=side*0.54*collapse
                case .serpent,.hover:turn+=side*(0.53*collapse-0.32*recoil)
                }
            }
        }
        if i==0 && id>=25 && id != Species.axiom {
            rig.bossHead(id,pivot,height,turn,voice)
        } else {rig.part(prefix+(inner ? "inner":String(i)),pivot,height,turn,u,v,1,flip)}
    }
    var sway:Double {sin(gait.phase*2*Double.pi)*gait.weight}
    var tilt:Double {0.041*sway-0.12*wind+0.17*hit}
    var reach:Double {4*wind-7*hit}

    // Pivot the rounded proximal end behind the trunk while the contact
    // patch stays locked to world ground. Stagger diagonal pairs at a trot.
    func foot(_ i:Int,_ x:Double,_ off:Double,_ size:Double,_ lift:Double,
              _ u:Double=0.44,_ rest:Double=0,_ flip:Bool=false) {
        let p=gait.foot(off,span,contact,lift)*gait.weight
        let turn=asin((-p.x/(size*0.92)).clamped(-0.64,0.64))
        let knee=id==27 ? (x>0 ? 0.29+0.13*hit:0.02):0
        let fold=id==27 ? 0.18:(x<0 ? 0.56:-0.49)
        let roll=turn*(0.79+0.12*eased(p.y,0,4))+tuck*fold+knee
        let paw=id==25 && x<0
        let floor=rest+p.y+abs(sin(roll))*size*0.17+tuck*10+(paw ? 10*wind:0)
        part(i,Joint(x-p.x-(paw ? 8*hit:0),floor),size,roll+(paw ? 0.29*wind-0.13*hit:0),u,0.032,flip)
    }
    func fourLegs() {
        let sizes:(Double,Double,Double,Double,Double)
        // Head, trunk, leg, stance and neck, in percent of the actor's height.
        switch id {
        case 0:sizes=(63,61,37,18,66)
        case 2:sizes=(65,58,36,17,66)
        case 3:sizes=(61,61,37,21,65)
        case 4:sizes=(63,57,39,20,63)
        case 7:sizes=(56,46,35,23,56)
        case 9:sizes=(61,60,42,22,66)
        case 11:sizes=(64,62,32,20,66)
        case 14:sizes=(68,57,36,19,66)
        case 16:sizes=(65,57,41,20,65)
        case 18:sizes=(64,53,45,22,66)
        case 25:sizes=(70,54,46,25,65)
        default:sizes=(64,55,38,19,66)
        }
        let (h,b,l,stance,neck)=sizes
        let base=Joint(11+reach*0.37,l*0.54+b*0.48)
        foot(3,stance+1,0,l*0.95,10,0.43,1)
        foot(2,-stance-5,0.5,l*0.95,10,0.4,1)
        part(1,base,b,tilt*0.44)
        foot(3,stance+12,0.54,l,10)
        foot(2,-stance+8,0.04,l,10)
        let hx=Double(id==25 ? -26:id==7 ? -24:-19)
        part(0,Joint(hx+reach,neck-1.1*sway+2*wind-3*hit),h,tilt*0.74)
    }
    // AXIOM faces left in local coordinates. Both arms mirror with the torso.
    func axiom() {
        let brace=max(beamHold,wind)
        let walk=eased(gait.weight)
        let cycle=gait.phase*2*Double.pi
        let stride=cos(cycle)*walk
        // Highest over the planted leg, lower between steps. Breathing moves
        // the chest independently so it never bends the knees at rest.
        let drop=0.36*walk+2.15*stride*stride
        let lean=0.017*sway+0.045*hit-0.044*brace+0.46*rest.nod
        let pelvis=Joint(0.54*sway-1.0*hit+recoil+0.72*brace,-drop-6*collapse-1.1*brace)
        let drift=pelvis+Joint(-0.65*walk-0.5*hit+recoil+0.68*brace,0.23*drop)+rest.chest
        let chest=Joint(0,59)+drift
        func arm(_ near:Bool) {
            let side=near ? 1.0 : -1.0
            let shoulder=chest+Joint(side*15.65-0.9,10.2).rotated(lean)
            let swing=0.21*cos(cycle-0.16)*walk+rest.swing
            let pitch=lean+side*(0.085+swing+0.25*brace)+0.16*air-(near ? 0.48:0.13)*hit
            let elbow=shoulder+Joint(0,-AxiomLimb.upperLength).rotated(pitch)
            let bend = -0.34+0.78*pitch-0.21*brace-0.32*hit-0.28*air
            (near ? AxiomLimb.outerFist:.innerFist).draw(rig,elbow,bend)
            AxiomLimb.upperArm.draw(rig,shoulder,pitch,reverse:near)
        }
        func leg(_ side:Double) {
            let step=gait.foot(side<0 ? 0.5:0,span,contact,4.4)*walk
            let sole=Joint(side*11.2-step.x,step.y+10*tuck)
            let hip=Joint(side*10,46)+pelvis
            // Roll through toe-off and bring the heel forward before landing.
            // Keep the entire sole level while it is in contact.
            let roll=0.13*tuck-0.007*step.x*step.y
            let ankle=sole+Joint(-0.35,8.2).rotated(roll)
            let chain=Chain(hip,ankle,17.5,20.45,-1)
            rig.part(prefix+"4",hip,25,chain.upperTurn,0.50,0.86,1,false,1.26)
            // The shin sprite includes the top of the boot. Keep it behind the planted sole.
            rig.part(prefix+"5",chain.joint,28.2,chain.lowerTurn,0.65,0.86,1,false,1.21)
            rig.part(prefix+"6",sole,12.2,roll,0.60,0.018)
        }
        arm(false)
        leg(-1);leg(1)
        rig.part(prefix+"1",chest,41,lean,0.48,0.5,1,false,1.09)
        part(0,Joint(-4.7,85)+drift*0.66,29,lean-0.02*brace+0.032*hit)
        arm(true)
    }
    func koban() {
        // One pair of walking feet under a seamless belly. The raised
        // forepaws pivot at the chest, clear of the eyes and the bell.
        let chest=Joint(reach*0.5,32+0.65*abs(sway))
        foot(3,-11.8,0.5,20,6,0.44)
        foot(3,11.8,0,20,6,0.44)
        part(1,chest,41,tilt)
        part(0,Joint(-3+reach,70.5-2*hit),57,tilt*0.72)
        let beckon=rig.game.p.reduced ? 0:sin(time*3.8)
        for side in [-1.0,1] {
            let shoulder=chest+Joint(14.5*side-0.5,0.7).rotated(tilt)+rest.chest
            let sweep=side*(0.13*sway+0.09*beckon+rest.swing)
            let angle=tilt+sweep+(side>0 ? -0.39:0.04)+0.49*hit-0.12*wind
            part(2,shoulder,side>0 ? 24:22.5,angle,0.67,0.23)
        }
    }
    func biped() {
        if id==Species.axiom {axiom();return}
        if id==MonsterArt.koban.rawValue {koban();return}
        let large=id==27,short=id==15
        let spread=large ? 13.0:11,leg=large ? 34.0:short ? 22.0:28
        let center=Joint(reach*0.56,large ? 44:short ? 33:39)
        let hh=large ? 51.0:short ? 57.0:52.0
        let length=large ? 49.0:short ? 31.0:36.0
        func arm(_ near:Bool) {
            let side=near ? 1.0:-1
            let root=center+Joint(side*(large ? 18:14),large ? 12:8).rotated(tilt)
            let pitch = -0.14+side*0.38*sway+(near ? 0.62:-0.31)*wind-(near ? 1.02:0.38)*hit+air*0.62
            if id==13 || id==15 || id==21 || id==22 {
                // The far fist presents its palm. Both arms point forward in
                // the same local frame, then the whole rig turns as one.
                let pivot=root+Joint(side*2,0)+rest.chest
                let angle=tilt+0.24+pitch*0.82+side*(0.09+rest.swing)
                part(2,pivot,length*(near ? 1:0.96),angle,near ? 0.72:0.71,0.80,inner:!near)
            } else {
                part(2,root+rest.chest,length*(near ? 1:0.89),pitch+side*rest.swing,0.64,0.82)
            }
        }
        arm(false)
        foot(3,-spread,0.5,leg,10,0.45)
        foot(3,spread,0,leg,10,0.45)
        part(1,center,large ? 46:short ? 39:38,tilt)
        arm(true)
        part(0,Joint((large ? -6:-3)+reach,99-hh/2-2*hit),hh,tilt*0.72)
    }
    func crab() {
        for i in 0..<6 {
            let side=i<3 ? -1.0:1
            let k=Double(i%3)
            foot(3,side*(24+k*10),Double(i%2)/2,34+4*k,8,side>0 ? 0.90:0.10,0,side>0)
        }
        part(1,Joint(3,45),51,tilt)
        part(0,Joint(-10+reach,70),54,tilt)
        for side in [-1.0,1] {
            let turn=side*(-0.25+0.44*wind-0.82*hit+0.13*sway)
            part(2,Joint(side*24,44+7*wind)+rest.chest,37,turn+side*rest.swing,0.78,0.73,side>0)
        }
    }
    func octopus() {
        for i in 0..<6 {
            let off=Double(i%2)/2
            foot(i%2==0 ? 2:3,Double(i*11-28),off,28,8,0.42,0,i>2)
        }
        part(1,Joint(2,40),53,tilt)
        part(0,Joint(-4+reach,68),61,tilt)
        for sign in [-1.0,1] {
            part(2,Joint(sign*19,45)+rest.chest,30,sign*(0.33+0.26*sway+0.49*wind-1.13*hit+rest.swing),0.77,0.79,sign>0)
        }
    }
    func winged() {
        let fish=id==8
        let flap=WingBeat(time,fish:fish)
        let center=Joint(2,41)
        part(2,center+rest.chest+Joint(-5,11),43,flap.far,0.12,0.15,true)
        part(3,Joint(-9,16),24,-0.19+tilt)
        if !fish {part(3,Joint(10,16),24,0.16+tilt)}
        part(1,center,49,tilt)
        part(2,center+rest.chest+Joint(11,10),50,flap.near-0.24*wind,0.12,0.15)
        part(0,Joint(-14+reach,69),56,tilt)
    }
    func paint() {
        switch Anatomy.all[id] {
        case .quadruped:fourLegs()
        case .biped:biped()
        case .crab:crab()
        case .octopus:octopus()
        case .winged:winged()
        case .serpent:
            let bend=0.11*sin(time*3)+tilt
            part(3,Joint(30,16),44,-bend,0.3,0.16)
            part(2,Joint(3,20),41)
            part(1,Joint(-6,25),51,bend,0.5,0.12)
            part(0,Joint(-15,74)+Joint(0,50).rotated(bend)-Joint(0,50),50,bend*0.56)
        case .hover:
            part(2,Joint(-27,40)+rest.chest,25,-sin(time*3)*0.33-0.65*hit)
            part(1,Joint(4,39),60,tilt)
            part(0,Joint(-9+reach,70),54,tilt)
            part(3,Joint(23,41)+rest.chest,27,0.21*sin(time*3)-0.93*hit)
        case .garuda:
            let flap=(0.23+air*0.14)*sin(time*4)+0.23*wind-0.35*hit+0.16*air*sin(time*18)
            for side in [-1.0,1] {
                part(2,Joint(16*side,53)+rest.chest,66,flap*side,0.09,0.22,side<0)
                let angle=0.14*side+0.18*sin(time*3.3)*side+air*0.72+wind*0.32-hit*0.69
                part(3,Joint(side*10,30),35,angle,0.61,0.86)
            }
            part(1,Joint(1,42),49,tilt*0.40)
            part(0,Joint(-7+reach,75),51,tilt)
        case .dragon:
            let flap=0.24*sin(time*4.3)+0.31*wind-0.32*hit+0.29*air*sin(time*17)
            part(2,Joint(-7,56)+rest.chest,54,0.40+flap,0.10,0.21)
            for i in 0...1 {part(3,Joint(Double(i*45-22),20+air*8),33,-0.18+tilt+air*0.77-0.41*wind)}
            part(1,Joint(5,43),54,tilt*0.48)
            part(3,Joint(-14-6*hit,20+air*6),37,0.17+tilt+air*0.65-0.65*hit)
            part(2,Joint(8,51)+rest.chest,64,flap-0.17,0.09,0.18)
            part(0,Joint(-34+reach,72+4*wind-4*hit),57,tilt-0.18*wind+0.12*hit)
        }
    }
}

extension Game {
    func creature(_ f:Foe,_ x:Double,_ y:Double,_ height:Double) {
        CreaturePose(f,RigPainter(self,x,y,height,-f.face),b.age).paint()
    }
}

extension Game {
    func defeatedCreature(_ d:DefeatMotion,_ px:Double,_ py:Double) {
        let f=d.foe,t=((b.age-d.began)/d.duration).clamped(0,1)
        guard t<1 else {return}
        let size=f.info.size,hue=f.info.color,boss=f.boss
        let fall=p.reduced ? 0:t
        let lift=min(1,fall/0.49)
        let arc=4*lift*(1-lift)
        let drift=1-(1-lift)*(1-lift)
        let landing=eased(fall,0.22,0.53)
        let drop=min(max(0,f.y-f.base),size*1.25)
        let dx=size*(boss ? 0.11:0.38)*drift*d.direction
        let endY=py-drop*landing
        let feet=endY+size*((boss ? 0.055:0.20)*arc-0.105*landing)
        let x=px+dx,center=feet+size*0.48
        let alpha=1-eased(t,p.reduced ? 0.05:boss ? 0.45:0.36,p.reduced ? 0.66:0.82)
        let roll:Double
        switch Anatomy.all[f.species] {
        case .quadruped:roll=boss ? 0.17:0.48
        case .biped:roll=boss ? 0.25:0.65
        case .winged,.hover:roll=1.08
        case .crab,.octopus:roll=0.86
        case .serpent:roll=0.62
        case .garuda:roll=0.34
        case .dragon:roll=0.26
        }
        if !p.reduced && boss {
            light("sigil",hue,x,center,size*(1.12+0.56*t),0.48*sin(.pi*t),-t*1.52)
        }
        if alpha>0.001 {
            light("haze",0x130f2e,x,endY,size*1.16,0.58*alpha,0,0.22,false,false)
            var rig=RigPainter(self,x,feet,size,-f.face,alpha)
            rig.bank=d.direction*f.face*(0.31*arc+roll*landing)
            // Ease residual wing and tail movement to a stop.
            let poseTime=d.began+d.duration*(fall-fall*fall*0.5)
            CreaturePose(f,rig,poseTime,defeat:fall).paint()
        }
        guard !p.reduced else {return}
        let bloom=sin(.pi*eased(t,0.27,0.94))
        light("haze",hue,x,center,size*1.75,bloom*0.62)
        let ripple=eased(t,0.44,0.87)
        if ripple>0 {
            light("ring",hue,x,endY+3,size*(0.72+ripple*1.25),0.74*(1-ripple),0,0.20)
        }
        if boss {bossFarewell(f.species,t,x,endY,size,hue)}
        // Deterministic glints use no gameplay random numbers or per-mote nodes
        // outside the shared sprite pool. Stagger their release by species.
        let count=boss ? 18:5
        for i in 0..<count {
            let k=Double(i),angle=k*2.39996+Double(f.species)
            let q=eased(t,0.29+0.15*abs(sin(angle)),0.86+0.14*abs(cos(angle)))
            if q<=0 || q>=1 {continue}
            let dx=sin(angle)*(0.16+q*(boss ? 0.69:0.53))
            let rise=(0.38+0.22*cos(angle))+q*(0.64+0.42*abs(sin(angle*2)))
            let r=size*(boss ? 0.114:0.16)*(0.7+0.4*abs(cos(angle)))
            light("star",i%3==0 ? 0xfff7d1:hue,x+dx*size,endY+size*rise,r,sin(.pi*q),q*2+angle)
        }
    }

    private func bossFarewell(_ id:Int,_ t:Double,_ x:Double,_ floor:Double,_ h:Double,_ c:Int) {
        let q=eased(t,0.31,0.98),a=sin(.pi*q),mid=floor+h*0.43
        guard a>0 else {return}
        switch id {
        case 25: // Phaya Sawet kneels, sending concentric gold and jade ripples.
            for i in 0...2 {
                let u=eased(t,0.36+0.08*Double(i),0.84+0.06*Double(i))
                light("ring",i==1 ? c:0xffdc81,x,floor+9+u*h*0.32,h*(0.8+u*1.57),0.81*sin(.pi*u),0,0.24)
            }
            light("haze",0xffedb3,x,mid,h*0.71,a*0.83,0,2.6)
        case 26: // Garuda X sheds its plasma feathers in mirrored arcs.
            for side in [-1.0,1] {
                for i in 0..<5 {
                    let k=Double(i),u=q*(0.78+k*0.065)
                    let px=x+side*h*(0.19+u*(0.86-k*0.08))
                    let py=mid+h*(k*0.09+0.30*sin(.pi*u)-0.31*u)
                    light("blade",i%2==0 ? c:0xc8ffff,px,py,h*(0.38-u*0.12),0.84*a,side*(0.29+u*2.8+k*0.17),0.4,side<0)
                }
            }
        case 27: // Oni Kagan collapses into embers which rise and fall.
            for i in -3...3 {
                let k=Double(i),height=h*(1.06-abs(k)*0.17)
                let px=x+k*h*(0.06+0.22*q)
                let py=floor+height*(0.10+3.7*q*(1-q))
                light("haze",c,px,py,h*0.31,a,0,1.64)
                light("sun",0xffb451,px,py,h*0.18,a,q*4+k)
            }
        default: // Rift Ryujin folds a rotating eclipse into a single point.
            let radius=h*(0.89-0.83*q)
            light("haze",0x110f3f,x,mid,radius*1.87,a,0,1,false,false)
            for i in 0..<3 {
                let angle=q*3.6+Double(i)*Double.pi/3
                light("ring",i==0 ? 0xe4deff:c,x,mid,2*radius,0.89*a,angle,0.39)
            }
            light("sun",0xe1e7ff,x,mid,h*0.59,sin(.pi*eased(t,0.66,0.96)),t)
        }
    }
}
