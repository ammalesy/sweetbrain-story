import Foundation

// Sampled by Battle once per attack. All angles are measured counterclockwise
// from forward, in a right-facing rig. Reflection belongs to RigPainter.
enum AttackStyle {
    case slash,thrust,nearCut,farCut,shoot
    static let contact=0.45
    static let rest = -22.0 * Double.pi / 180
    var otherHand:Self {self == .nearCut ? .farCut:.nearCut}
    var isCut:Bool {self == .slash || self == .nearCut || self == .farCut}
    func forJob(_ job:Int)->Self {
        switch job {
        case 2:return .shoot
        case 3:return self == .farCut ? .farCut:.nearCut
        default:return self == .thrust ? .thrust:.slash
        }
    }
}

struct HeroMotion {
    var gait=Gait()
    var airborne=0.0, dash=0.0
    var attack:Double?
    // Both alternating dagger cuts share one stance.
    var doubleCutProgress:Double?
    var previousStep:AttackStep?
    var heavy=false
    var style=AttackStyle.slash,aim=0.0
    var idleTime=0.0,hurt=0.0
    var blinkEyes=false
    var emotion:Int?
    mutating func strike(_ id:Int,_ progress:Double,_ hand:AttackStyle,_ aim:Double,_ finisher:Bool) {
        let double=id==9
        let t=double ? progress*2:progress
        let second=double && t>=1
        attack=second ? t-1:t
        doubleCutProgress=double ? progress:nil
        heavy=id==0 || double || finisher
        style=second ? hand.otherHand:hand
        self.aim=aim
    }
    static func running(_ phase:Double)->Self {
        Self(gait:Gait(phase:phase,weight:1))
    }
}

// Hermite keys allow the edge to pass through the vertical and horizontal
// without stopping at either pose. Rates are radians per normalized attack.
struct Cut {
    static let bottom=0.565
    let angle,arc,light:Double
    init(_ t:Double,_ guardAngle:Double,_ knife:Bool) {
        func curve(_ a:Double,_ b:Double,_ x:Double,_ y:Double,_ v:Double,_ w:Double)->Double {
            let u=((t-a)/(b-a)).clamped(0,1)
            return x+(y-x)*eased(u)+(b-a)*u*(1-u)*((1-u)*v-u*w)
        }
        let raised=knife ? 2.48:2.87, low=knife ? -0.38 : -0.19
        let contact=AttackStyle.contact
        switch t {
        case ..<0.20:angle=curve(0,0.20,guardAngle,raised,0,0)
        case ..<0.33:angle=curve(0.20,0.33,raised,1.62,0,-16)
        case ..<contact:angle=curve(0.33,contact,1.62,0,-16,-5)
        case ..<Self.bottom:angle=curve(contact,Self.bottom,0,low,-5,0)
        default:angle=curve(0.72,1,low,guardAngle,0,0)
        }
        light=eased(t,0.26,0.35)*(1-eased(t,Self.bottom,0.74))
        arc=min(2.295,max(0,raised-angle))*(1-eased(t,0.55,0.74))
    }
}

// A bow's tips are measured in source pixels from the lower left. Reflect
// the limbs so their convex side faces forward.
struct Bow {
    let asset:Int,lower:Joint,upper:Joint
    static let carryAngle = -Double.pi/2
    static let types=[
        Bow(asset:5,lower:Joint(53,19),upper:Joint(145,143)),
        Bow(asset:6,lower:Joint(53,18),upper:Joint(146,143)),
        Bow(asset:7,lower:Joint(54,19),upper:Joint(142,144)),
        Bow(asset:8,lower:Joint(55,18),upper:Joint(146,143)),
        Bow(asset:9,lower:Joint(56,18),upper:Joint(149,143))
    ]
    // The five boss bows share a vertical mount. Their ornaments extend
    // beyond the string anchors, making the full bow about one hero tall.
    static let royal=Bow(asset:9,lower:Joint(110,39),upper:Joint(110,281),brace:25,pull:11)
    static func design(_ tier:Int,_ royal:Bool)->Bow {royal ? self.royal:types[tier/2]}
    static let height=57.0, depth=18.0, arrow=49.0, arrowRest=5.4
    var brace=Bow.depth,pull=17.0
    var halfSpan:Double {(upper-lower).length*0.5*Self.height/164}
    var axis:Double {Double.pi/2-(upper-lower).angle}
    var grip:Joint {(lower+upper)*0.5+Joint(-brace*164/Self.height,0).rotated(-axis)}
}

// Grip fractions from the bottom left, with the native image's shaft angle
// removed before applying the animation. Staff reach ends at its focus.
struct WeaponMount {
    let height,gripX,gripY,axis,reach,widthFactor:Double
    static let sword=Self(height:103,gripX:0.50,gripY:0.194,axis:.pi/2,reach:103*(1-0.194),widthFactor:0.60)
    // Cached dagger coordinates, measured up from the pommel. Preserve the
    // world scale of the handle when adding space above the guard.
    enum BossDagger {
        static let width=140.0,height=423.0,grip=107.0,bladeBase=213.0,scale=1.10*1.20
        static let extendedWidth=2*ceil(width*scale/2)
        static let extendedHeight=ceil(bladeBase+(height-bladeBase)*scale)
    }
    // Boss sheets are upright. Register the blade point and orb in source
    // pixels so that the hand, attack trail and emitted spell agree.
    static func bossMount(_ job:Int)->Self {
        if job==0 {
            return mount(104.4,400,836,200,679,200,3)
        }
        if job==3 {
            let h=BossDagger.extendedHeight,w=BossDagger.extendedWidth
            let tip=BossDagger.bladeBase+(BossDagger.height-3-BossDagger.bladeBase)*BossDagger.scale
            return mount(62*h/BossDagger.height,w,h,w/2,h-BossDagger.grip,w/2,h-tip)
        }
        // One wrist anchor on the wrapped shaft, 25 source pixels toward the butt.
        return mount(112*0.90,400,836,200,577,200,134)
    }
    private static let bow=Self(height:Bow.height,gripX:0,gripY:0,axis:0,reach:Bow.arrow-Bow.depth,widthFactor:1)
    // Measure from the middle of the handle to each focus or point in the
    // sprite's own pixel grid. The five silhouettes have different aspect ratios.
    private static func mount(_ height:Double,_ w:Double,_ h:Double,_ x:Double,_ y:Double,_ tx:Double,_ ty:Double)->Self {
        let vector=Joint(tx-x,y-ty)
        return Self(height:height,gripX:x/w,gripY:1-y/h,axis:vector.angle,reach:vector.length*height/h,widthFactor:1)
    }
    struct Staff {
        let source,grip,focus,extensionVector,size:Joint
        let axis:Double
        let mount:WeaponMount
        static let extra=68.0
        // The texture is lengthened along the shaft. Register the same point on
        // that shaft for idle, both attacks and recovery. Only the rig moves.
        init(_ w:Double,_ h:Double,_ x:Double,_ y:Double,_ tx:Double,_ ty:Double,shaftOffset:Double) {
            source=Joint(w,h);grip=Joint(x,h-y);focus=Joint(tx,h-ty)
            axis=(focus-grip).angle
            extensionVector=Joint(Self.extra,0).rotated(axis)
            size=Joint(ceil(w+extensionVector.x),ceil(h+extensionVector.y))
            let hand=grip+Joint(shaftOffset,0).rotated(axis)
            let scale=61/h
            mount=WeaponMount(height:size.y*scale,gripX:hand.x/size.x,gripY:hand.y/size.y,
                              axis:axis,reach:(focus+extensionVector-hand).length*scale,widthFactor:1)
        }
        var center:Joint {grip+extensionVector*0.5}
        // Source pixels along the extended shaft, eight closer to the butt.
        static let designs=[
            Staff(164,163,43,121,123,42,shaftOffset:43),
            Staff(150,164,39,121,116,40,shaftOffset:44),
            Staff(155,164,38,124,116,38,shaftOffset:37.5),
            Staff(155,164,41,120,103,55,shaftOffset:53),
            Staff(157,164,40,123,119,38,shaftOffset:47)
        ]
        static func design(_ name:String)->Self? {
            guard name.hasPrefix("arms"),let i=Int(name.dropFirst(4)),designs.indices.contains(i) else {return nil}
            return designs[i]
        }
    }
    private static let knives=[
        mount(39,159,164,33,131,157,2),mount(39,159,164,32,132,157,2),
        mount(39,160,164,31,130,158,2),mount(39,156,164,32,130,154,2),
        mount(39,164,163,32,131,162,2)
    ]
    static func resolve(_ job:Int,_ tier:Int)->Self {
        switch job {
        case 1:return Staff.designs[tier/2].mount
        case 2:return bow
        case 3:return knives[tier/2]
        default:return sword
        }
    }
    func draw(_ r:RigPainter,_ job:Int,_ item:Gear,_ palm:Joint,_ angle:Double,_ reduced:Bool) {
        let asset=job==0 ? "sword\(item.set)":"arms\((job-1)*5+item.set/2)"
        r.layer(item.texture(asset),palm,height,angle-axis,gripX,gripY,1,false,widthFactor,
                glow:item.weaponGlow,glints:reduced ? nil:job==0 && !item.royal ? .sword:.edge(axis,paired:job==3))
    }
}

// Offhand sits toward the pommel. The sword, contact points and both
// elbows are solved in the same local space before the character is mirrored.
enum SwordGrip {
    static let separation=8.6
    // Down from horizontal, measured to the end of the blade or staff.
    // Let wide guards and side ornaments overlap the ground line a little.
    static func restAngle(_ job:Int,_ tier:Int,_ royal:Bool)->Double {
        let down:Double
        if job==0 {down=royal ? 13.0:15.5}
        else if royal {down=7.5}
        // The crescent has a low pendant beneath the grip.
        else {down=tier/2==1 ? 9.75:11.0}
        return -down * .pi/180
    }
    static func support(_ t:Double)->Double {
        eased(t,0,0.10)*(1-eased(t,0.775,0.92))
    }
    static func swing(_ t:Double,_ carry:Joint)->Joint {
        // Bring the hilt in front of the waist to meet the free hand, lift
        // over the brow, then drive through the target into a low finish.
        let lift=eased(t,0,0.20)
        let reach=carry.length+(30.8-carry.length)*lift
        let bearing=carry.angle+(2.10-carry.angle)*lift
            - 2.15*eased(t,0.20,AttackStyle.contact)
            - 0.64*eased(t,AttackStyle.contact,Cut.bottom)
        return Joint(reach,0).rotated(bearing).toward(carry,eased(t,0.72,1))
    }
}

// The weapon and the hips share the original wind-up and impact timing.
// During a double cut the hands swap while the feet keep their stance.
struct AttackStep {
    let wind,drive,recover,weight:Double
    let hips,backFoot,leadFoot:Joint
    let trailingSocket:Joint
    let heelRoll:Double
    static let toe=Joint(11.5,-4.6)
    static func ankleOffset(_ roll:Double)->Joint {
        roll==0 ? .zero:toe-toe.rotated(roll)
    }
    var ready:Double {wind-recover}
    var pull:Double {wind-drive}
    var push:Double {drive-recover}

    init(_ action:AttackStyle,_ motion:HeroMotion) {
        let t=motion.attack ?? 0
        let bow=action == .shoot,cut=action.isCut
        let wind=eased(t,0,bow ? 0.16:0.20)
        self.wind=wind
        drive=cut ? eased(t,0.27,Cut.bottom):eased(t,0.23,AttackStyle.contact)
        recover=eased(t,cut ? 0.72:0.61,1)

        // Drawing and releasing an arrow only moves the upper body.
        // Keep the underlying idle, stride or jump in charge of both legs.
        if bow {
            weight=0
            hips = .zero
            backFoot = .zero
            leadFoot = .zero
            trailingSocket = .zero
            heelRoll=0
            return
        }

        // Keep the stance through a change of hands. The lower body
        // samples a single strike even when the weapon swings twice.
        let hold=motion.doubleCutProgress.map { $0>=Cut.bottom/2 && $0<(1+Cut.bottom)/2 } ?? false
        let plant=hold ? 1:wind,reach=hold ? 1:drive
        let phase=hold ? Cut.bottom:t
        // More braking at the end than a cubic smoothstep. Near straight
        // knees a tiny late change in hip height makes a large angular change.
        func settle(_ start:Double,_ end:Double)->Double {
            let u=((phase-start)/(end-start)).clamped(0,1)
            return u*u*(6+u*(3*u-8))
        }
        let rise=settle(cut ? 0.71:0.61,1)
        let load=plant-rise,pull=plant-reach,push=reach-rise
        let prior=motion.attack == nil ? nil:motion.previousStep
        weight=load+(prior?.weight ?? 0)*(1-plant)
        let transfer = -pull*3+push*8
        let drop=pull*(action == .thrust ? 6:1.2)+push*(cut ? 8.5:7)
        hips=Joint(transfer,-drop)+(prior?.hips ?? .zero)*(1-plant)

        // Offsets from the idle soles (-13, +6). Bring the short step
        // home first. Transfer weight before lifting the leading boot.
        func foot(_ start:Joint?,_ distance:Double,_ progress:Double,_ lift:Double)->Joint {
            let offset=(start ?? .zero).toward(Joint(distance,0),plant)
            return offset*(1-progress)+Joint(0,4*lift*progress*(1-progress))
        }
        let landing=cut ? 0.74:0.68
        let collect=eased(phase,cut ? Cut.bottom:AttackStyle.contact,landing)
        backFoot=foot(prior?.backFoot,-4,collect,0.35)
        // Roll onto the toe as the body drives forward. Release the heel
        // as the rear boot returns, before the other foot lifts.
        heelRoll = -0.13*(reach-collect)+(prior?.heelRoll ?? 0)*(1-plant)
        // Rotate the rear hip up under the tunic as weight shifts onto
        // the front leg. Otherwise the returning ankle folds the knee
        // a second time while the torso is still low.
        // Both attacks share the same leg depth at extension. Limit
        // the chamber crouch independently of the weapon animation.
        let tuck=drop-pull*(cut ? 0.2:0.6)-5.3*push+2.1*(collect-rise)
        trailingSocket=Joint(load,tuck)+(prior?.trailingSocket ?? .zero)*(1-plant)
        leadFoot=foot(prior?.leadFoot,13+9*reach,settle(landing,1),1.8)
    }
}

struct HeroPose {
    let root,torso,head,back:Joint
    let heelRoll:Double
    let frontLeg,rearLeg,frontArm,rearArm:Chain
    let lean,headTurn,weaponAngle,guardAngle,backTurn:Double
    let style:AttackStyle,slash:Cut?,eyesClosed:Bool
    let supportWeight:Double
    var braced:Bool {supportWeight>0.5}
    let nock:Joint,arrowAlpha,thrustLight:Double
    static let height=Gait.heroHeight
    let mount:WeaponMount
    var rearActive:Bool {style == .farCut}
    var palm:Joint {rearActive ? rearArm.end:frontArm.end}
    var weaponTip:Joint {
        if style == .shoot {return nock+Joint(Bow.arrow,0).rotated(weaponAngle)}
        return palm+Joint(mount.reach,0).rotated(weaponAngle)
    }
    func angle(near:Bool)->Double {near != rearActive ? weaponAngle:guardAngle}

    // The T-shirt exposes shorter arms than the armored silhouettes. Scale
    // the painted limbs with the bones while preserving their thickness.
    enum Shirt {
        static let upper=12.6, lower=14.6
        static let reach=upper+lower-0.2
        static let forearmHeight=24.4*lower/17
        static let forearmWidth=1.5*17/lower
    }

    func shirtArm(near:Bool)->Chain {
        let wrist=(near ? frontArm:rearArm).end
        // The far shoulder comes in as the other hand wraps the hilt.
        let socket=near ? Joint(-7.8,4.3):Joint(6.8,4.1).toward(Joint(-1.9,4.1),supportWeight)
        let rest=torso+socket.rotated(lean)
        let delta=wrist-rest
        // Roll the shoulder toward a fully extended wrist (especially the
        // bow grip) rather than stretching the arm away from the sleeve.
        let distance=delta.length
        let shoulder=rest+delta*max(0,1-Shirt.reach/max(distance,0.001))
        return Chain(shoulder,wrist,Shirt.upper,Shirt.lower,-1)
    }

    init(job:Int,motion m:HeroMotion,tier:Int=0,royal:Bool=false,starter:Bool=false,bladeArmor:Bool=false) {
        let g=m.gait,air=m.airborne,run=g.weight*(1-air)
        let step=g.phase*2*Double.pi
        let t=m.attack ?? 0
        let action=m.style.forJob(job)
        style=action
        // Blend the step away with the standing pose when moving or airborne.
        let atRest=(1-air)*(1-run)*(1-m.dash)*(1-m.hurt)
        let cut=action.isCut,stab=action == .thrust,bow=action == .shoot
        let lunge=AttackStep(action,m)
        let ready=lunge.ready,pull=lunge.pull,push=lunge.push
        let stance=atRest*(1-lunge.weight)
        let idle=bow ? stance*(1-ready):stance
        let breath=idle*sin(m.idleTime*2.20)
        let sway=idle*sin(m.idleTime*1.10)
        // Drive the arms from the original animation. Rotate only the resting
        // weapon around the palm once the supporting hand is off the hilt.
        let longGrip=job==0 || job==1
        let carry=bow ? 0:AttackStyle.rest+0.022*breath+run*(0.095+0.005*sin(step-0.5))+air*0.13
        let rest=longGrip ? SwordGrip.restAngle(job,tier,royal)-0.008*breath+0.032*run+0.055*air:carry
        let far=action == .farCut
        mount=royal && !bow ? WeaponMount.bossMount(job):WeaponMount.resolve(job,tier)
        let shift=run*0.18+m.dash*0.21+air*0.10
        // The plated sword tunics have a straighter neckline than the base shirt.
        // Fade the correction with the idle pose so no attack or stride snaps.
        let plateRest=bladeArmor && job==0 ? idle:0
        let upright=0.095*idle-0.061*plateRest+0.004*sway
        let bodyLean = upright-0.078*m.hurt-shift*(1-0.65*ready)+(bow ? 0.055*ready:pull*0.115-push*(cut ? 0.51:0.38))
        lean=bodyLean
        let bounce=1.1*cos(2*step+0.50)
        // A longer flight at sprint speed needs a little more knee clearance.
        let crouch=min(1,(g.cycle-Gait.heroStride)*2)
        let hips=Joint(0,35+0.87*breath-1.7*m.hurt-run*(2.35+crouch+bounce))+lunge.hips
        root=hips
        let waist=hips+Joint(-1.35*plateRest,0)
        torso=waist+Joint(0,12).rotated(bodyLean)
        head=waist+Joint(1,44).rotated(bodyLean*0.73)
        headTurn=bodyLean*0.34+0.015*breath+0.085*m.hurt+(bow ? m.aim*ready*0.32:pull*0.065)
        back=waist+Joint(-7,20).rotated(bodyLean)
        backTurn=bodyLean*0.31-0.032*breath-run*0.37-air*0.25-m.dash*0.32+run*sin(step*2-0.5)*0.065
        let roll=lunge.heelRoll*atRest
        heelRoll=roll
        func leg(_ sign:Double)->Chain {
            let foot=g.heroFoot(sign>0 ? 0:0.5)
            // frontLeg/rearLeg refer to drawing order. The near leg (-1)
            // is the trailing leg, independent of the direction of the sprite.
            let planted=sign<0 ? Joint(-13,4.6)+lunge.backFoot:Joint(6,4.6)+lunge.leadFoot
            // In side view both steps follow the near (right) foot's track.
            // Blend the hip as well so the trailing ankle stays within reach.
            let stride=Joint(foot.x-4,4.6+foot.y)
            // Keep the leg sockets independent of breathing. Both knees stay
            // just shy of full extension without sliding a foot to reach it.
            let support=(sign<0 ? 2.18:3.15)*stance-0.87*breath
            let socket=Joint(sign*5,0).toward(Joint(-5,0),run)+Joint(0,support)
            let leap=sign>0 ? Joint(12,19):Joint(-19,11)
            var target=planted.toward(stride,g.weight).toward(leap,air)
            var origin=hips+socket
            if sign<0 {
                origin=origin+lunge.trailingSocket*atRest
                target=target+AttackStep.ankleOffset(roll)
            }
            return Chain(origin,target,16.9,16.7,1)
        }
        frontLeg=leg(-1);rearLeg=leg(1)
        // Turn the near shoulder forward to present the bow. Leave room
        // between the string and the far shoulder for the drawing elbow.
        let frontOffset=bow ? Joint(-9.6,19.9).toward(Joint(2,20),ready):Joint(-4.6,19.6)
        let front=waist+frontOffset.rotated(bodyLean)
        let rearOffset=bow ? Joint(9,20.5).toward(Joint(2,13),ready):Joint(6,19)
        let rear=waist+rearOffset.rotated(bodyLean)
        let pump=cos(step+0.24)*run
        // Soften the carry with the elbow. The wrist absorbs most of the
        // vertical step while the free hand can still counterbalance it.
        let steady=Joint(0,0.70*bounce*run)
        // Relax the elbow at rest by bringing the grip slightly forward.
        // Blend from the same wrist target at both ends of an attack.
        let carried=Joint(-9.6,-29.6).toward(Joint(-8+1.2*pump,-26.5)+steady,run)
            .toward(Joint(-11,-21),air)+Joint(2.7,0.8)*atRest
        let balance=Joint(11-4*pump,-22+3*abs(pump))
        let grip=Joint(10-1.1*pump,-26)+steady
        let blade=Cut(t,carry,job==3)
        slash=cut && m.attack != nil ? blade:nil
        eyesClosed=m.hurt>0 || m.blinkEyes || (cut && t>=Cut.bottom && t<0.72)
        thrustLight=stab ? eased(t,0.26,0.44)*(1-eased(t,0.51,0.69)):0
        arrowAlpha=bow && t<AttackStyle.contact ? eased(t,0.07,0.19):0
        guardAngle=carry+(far ? -0.15:0.25)*ready
        let supportWeight=longGrip && cut ? SwordGrip.support(t):0
        self.supportWeight=supportWeight
        if bow {
            let frame=Bow.design(tier,royal)
            let aim=m.aim.clamped(-0.45,0.54)
            // The wrist is the centre grip at every angle. Lift first,
            // then roll the horizontal bow upright for the draw.
            let a=Bow.carryAngle+(aim-Bow.carryAngle)*eased(ready,0.43,1)
            weaponAngle=a
            // Lift in an arc from the original low wrist without folding
            // the elbow into the torso on the way to the shooting stance.
            let low=Joint(3-1.1*pump,-30+3*run+4*air)+steady+Joint(1.25,0.9)*atRest
            // The boss grip clears the ground even at a downhill aim. Limit
            // the wrist drop, leaving the shaft aligned with the actual shot.
            let high=royal ? Joint(31,55-front.y+aim*(aim<0 ? 11:30)):
                Joint(29.6,0).rotated(aim)-Joint(0,Bow.arrowRest*(1-eased(-aim,0,0.24)))
            let extensionLength=min(high.length,31.4)
            let reach=low.length+(extensionLength-low.length)*ready-22*ready*(1-ready)
            let lift=low.angle+(high.angle-low.angle)*ready+0.17*sin(.pi*ready)
            let carrier=Chain(front,front+Joint(reach,0).rotated(lift),14.6,17,-1)
            frontArm=carrier
            let line=carrier.end+Joint(-frame.brace,Bow.arrowRest*ready).rotated(a)
            let draw=eased(t,0.16,0.395)
            let tension=draw*(1-eased(t,0.405,AttackStyle.contact))
            nock=line-Joint(frame.pull*tension,0).rotated(a)
            let free=Joint(11+4*pump,-29.4+4*run+5*air)+Joint(0.6,1.4)*atRest
            // Reach towards the fully raised string, then return along an
            // arc. Chasing a moving nock during the lift flips the elbow.
            let raised=Joint(extensionLength,0).rotated(high.angle)
            let target=Joint(0,7).rotated(bodyLean)+raised
                + Joint(-frame.brace-frame.pull*draw,Bow.arrowRest).rotated(aim)
                - Joint(2.6,1.3)*eased(t,0.425,0.50)
            let follow=eased(t,0,0.16)*(1-eased(t,0.51,0.80))
            let direction=target.angle < -Double.pi/2 ? target.angle+2*Double.pi:target.angle
            let angle=free.angle+(direction-free.angle)*follow
            let radius=free.length+(target.length-free.length)*follow
            rearArm=Chain(rear,rear+Joint(radius,0).rotated(angle),14.6,17,-1)
        } else if stab {
            nock = .zero
            weaponAngle=rest*(1-ready)
            // Chamber at the belt. Pass below the shoulder on the way out
            // so the elbow stays down instead of flipping behind the head.
            let chamber=starter ? Joint(-3,-18).rotated(bodyLean):Joint(-10,-10)
            let extend=Joint(31.2,-1)
            var hand=carried.toward(chamber,ready)+((extend-chamber)*push)
            if starter {hand=hand+Joint(0,-16*pull*push)}
            frontArm=Chain(front,front+hand,14.6,17,-1)
            // Counterbalance the one-handed lunge, keeping the free
            // wrist below the shaft and behind the torso at extension.
            let counter=Joint(7,-28).toward(Joint(-28,-10),lunge.drive)
            let free=balance.toward(counter,lunge.wind).toward(Joint(7,-28),eased(t,0.59,0.83))
                .toward(balance,eased(t,0.83,1))
            rearArm=Chain(rear,rear+free,14.6,17,-1)
        } else if longGrip {
            nock = .zero
            weaponAngle=blade.angle+(rest-carry)*(1-supportWeight)
            let lead=Chain(front,front+SwordGrip.swing(t,carried),14.6,17,-1)
            frontArm=lead
            let pommel=lead.end-Joint(SwordGrip.separation,0).rotated(blade.angle)
            let arc=4*supportWeight*(1-supportWeight)
            // Arc around the lead fist when catching or letting go.
            let sweep=t<0.5 ? Joint(-10,10):Joint(0,14)
            let wrist=(rear+balance).toward(pommel,supportWeight)+sweep*arc
            rearArm=Chain(rear,wrist,14.6,17,-1)
        } else {
            nock = .zero
            weaponAngle=blade.angle
            // Both daggers swing in front. Only the approach from each idle
            // wrist and the shoulder socket differ between alternating cuts.
            let rest=far ? grip:carried
            let lift=0.66,forward = -0.10
            let active=rest.angle+(lift-rest.angle)*lunge.wind
                + (forward-lift)*eased(t,0.20,AttackStyle.contact)
                + (-0.69-forward)*eased(t,AttackStyle.contact,Cut.bottom)
                + (rest.angle+0.69)*lunge.recover
            let length=rest.length+(31.3-rest.length)*ready
            let hand=Joint(length,0).rotated(active)
            let support=grip.toward(Joint(13,-15),pull).toward(Joint(-22,-12),push)
            let nearGuard=carried.toward(Joint(-22,-19),ready)
            frontArm=Chain(front,front+(far ? nearGuard:hand),14.6,17,-1)
            rearArm=Chain(rear,rear+(far ? hand:support),14.6,17,-1)
        }
    }
}

extension Game {
    // Use the same hairstyle, custom face and headwear as the field sprite.
    // Fit the union of the hair and headpiece without drawing a body or weapon.
    func hudHead(_ model:Profile,_ x:Double,_ y:Double,size:Double=76,emotion:Int?=nil) {
        let look=model.appearance,image=paint.fetch(.head(look)),mount=look.mount(image)
        let width=mount.h*Double(image.width)/Double(image.height)
        var left = -width*mount.u,right=left+width
        var bottom = -mount.h*mount.v,top=bottom+mount.h
        if let hat=headgear(model) {
            let im=paint.fetch(.art(hat.name))
            let half=hat.height*Double(im.width)/Double(im.height)*0.5
            left=min(left,hat.center.x-half);right=max(right,hat.center.x+half)
            top=max(top,hat.center.y+hat.height/2);bottom=min(bottom,hat.center.y-hat.height/2)
        }
        let scale=min(74/(right-left),76/(top-bottom))*size/76
        let rig=RigPainter(self,x-(left+right)*scale/2,y-(bottom+top)*scale/2,100*scale,1)
        headLayers(model,rig,.zero,0,HeroMotion(emotion:emotion),false)
    }
    // The open arch of each boss crown rests across the temples. Measure its
    // centre and height in head-local units, ignoring ears, ribbons and tails.
    // Order follows Appearance.styles, with the same mount for photos and dyes.
    private static let axiomCrown:[(x:Double,y:Double,height:Double)]=[
        (2,11,35), (2,6,29), (3,7,29), (-1,7,30),
        (1,11,32), (2,11,31), (1,10,32), (1,10,32), (2,9,30), (1,10,31),
        (1,11,33), (2,10,31), (1,9,32), (2,11,32),
        (2,7,30), (1,9,31), (2,8,30), (1,8,30), (1,8,31), (1,9,31),
        (2,8,30), (1,8,30), (2,8,30), (1,7,30)
    ]
    private func headgear(_ model:Profile)->(name:String,center:Joint,height:Double)? {
        guard let hat=model.looks.wearing[0] else {return nil}
        let fit=Self.axiomCrown[model.appearance.hair]
        // Keep the tips seated at the same temples. Taller crests grow upward.
        let height=fit.height*[1.24,1.23,1.33,1.29,1][hat/3]
        return ("look\(hat)",Joint(fit.x,fit.y+(height-fit.height)/2),height)
    }
    private func headLayers(_ model:Profile,_ r:RigPainter,_ anchor:Joint,_ turn:Double,_ motion:HeroMotion,_ blink:Bool) {
        var look=model.appearance
        // A pasted portrait has no eyelid/mouth rig. Use the matching drawn face
        // for this expression only, without changing the saved portrait.
        if let emotion=motion.emotion,(0...2).contains(emotion) {look.photo=nil}
        let head=Ink.head(look),mount=look.mount(paint.fetch(head))
        r.layer(head,anchor,mount.h,turn,mount.u,mount.v)
        if look.photo==nil {
            let expression:FaceExpression
            switch motion.emotion {
            case 0:expression = .laugh
            case 1:expression = .cry
            case 2:expression = .angry
            default:expression=motion.hurt>0 ? .pain:motion.airborne>0.28 ? .jump:.rest
            }
            if blink || motion.emotion==0 || motion.emotion==1 {
                r.layer(.lids(look.hair),anchor,mount.h,turn,mount.u,mount.v)
            }
            if expression != .rest || look.hair<4 {
                r.layer(.mouth(look.hair,expression),anchor,mount.h,turn,mount.u,mount.v)
            }
        }
        if let hat=headgear(model) {
            r.part(hat.name,anchor+hat.center.rotated(turn),hat.height,turn)
        }
    }

    func avatar(_ model:Profile,_ x:Double,_ feet:Double,_ h:Double,_ dir:Double=1,
                _ opacity:Double=1,_ motion:HeroMotion=HeroMotion(),showcase:Bool=false,previewClass:Int?=nil) {
        let job=model.job,slots=model.looks.wearing,outfit=Regalia(model,previewClass:previewClass)
        let cloth=outfit.costume,armor=outfit.armorSet
        let weapon=model.worn.first{$0.slot==0}
        let pose=HeroPose(job:job,motion:motion,tier:weapon?.set ?? 0,royal:weapon?.royal==true,
                          starter:outfit.starter,bladeArmor:job==0 && outfit.tier>0)
        var r=RigPainter(self,x,feet,h,dir,opacity)
        r.showcase=showcase
        let base="unit\(job)_"
        let clothes=cloth.map{"dress\($0)_"}
        let accent=model.hero.hue
        func leg(_ bone:Chain,_ roll:Double=0) {
            let family=clothes ?? base
            // A lifted heel alone is not a swinging foot.
            let flex=eased(bone.end.y-AttackStep.ankleOffset(roll).y,4.7,15.0)
            let sole=roll+bone.lowerTurn.clamped(-0.72,0.25)*flex
            let thigh=armor.map{$0+"Leg"} ?? (outfit.starter ? outfit.torso+"Leg":base+"4")
            r.part(thigh,bone.start,20.8,bone.upperTurn,0.5,0.91)
            if let armor {
                // The same ankle pivot drives the low boot and the knee plate.
                let ankle=bone.end+Joint(0,1.6).rotated(sole)
                let axis=bone.joint-ankle
                r.part(armor+"Shin",ankle,21.0,axis.angle-Double.pi/2,0.5,0.10,1,false,1.07)
                r.part(armor+"Foot",bone.end,10.6,sole,0.28,0.43,1,false,1.04)
            } else if outfit.starter {
                // Aim the rolled cuff at the heel without sliding the planted sole.
                let cuff=bone.end+Joint(0,2.4).rotated(sole)
                let turn=(cuff-bone.joint).angle+Double.pi/2
                r.part(outfit.torso+"Shin",cuff,21.8,turn,0.50,0.12,1,false,1.42)
                r.part(outfit.torso+"Foot",bone.end,9.3,sole,0.30,0.49,1,false,0.80)
            } else {
                let shin=outfit.limb(family+"shin")
                if cloth==nil || cloth==4 {
                    let ankle=bone.end+Joint(0,1.3).rotated(sole)
                    let axis=bone.joint-ankle
                    r.layer(.greave(shin),ankle,20.2,axis.angle-Double.pi/2,0.44,0.065,1,false,0.85)
                } else {
                    r.layer(shin,bone.end,21.8,bone.lowerTurn,0.46,0.12)
                }
                r.layer(outfit.limb(family+"foot"),bone.end,9.3,sole,0.35,0.49)
            }
        }
        let forearmHeight=outfit.starter ? HeroPose.Shirt.forearmHeight:24.4
        let forearmWidth=outfit.starter ? HeroPose.Shirt.forearmWidth:1
        func glove(_ bone:Chain,_ near:Bool) {
            let palm = !near && job != 3
            let anchor=palm ? 0.50:armor != nil ? 0.53:clothes==nil ? 0.55:0.60
            r.layer(outfit.glove(palm:palm),bone.end,forearmHeight,bone.lowerTurn,anchor,0.165,1,false,forearmWidth)
        }
        func weaponHaze(_ item:Gear,_ center:Joint,_ turn:Double,_ size:Double) {
            guard !model.reduced,item.weaponGlow==nil,item.starred || item.royal else {return}
            let spot=r.point(center)
            let glow=item.bossID.map{Wardrobe.colors[$0-25]} ?? 0x52dcff
            light("haze",glow,spot.x,spot.y,h*size,opacity*(item.royal ? 0.25:0.48),dir*turn,0.39)
        }
        let nearArm=outfit.starter ? pose.shirtArm(near:true):pose.frontArm
        let farArm=outfit.starter ? pose.shirtArm(near:false):pose.rearArm
        func arm(_ bone:Chain,_ near:Bool) {
            let sleeve=outfit.starter ? outfit.torso+"Sleeve":clothes.map{$0+"sleeve"} ?? base+"2"
            // The painted near shoulder stays on the breastplate even when the
            // bow rig brings the hand forward. Let only the inner sleeve stretch.
            let socket=near ? pose.torso+outfit.shoulder.rotated(pose.lean):bone.start
            let reach=bone.joint-socket
            func upperArm() {
                if outfit.starter {
                    r.layer(outfit.limb(sleeve),bone.start,21.5,bone.upperTurn,0.5,0.65)
                } else {
                    // Rock the pauldron towards the elbow without inverting its tips.
                    let local=reach.rotated(-pose.lean)
                    let tilt=atan2(local.x,max(3,-local.y))
                    let turn=pose.lean+tilt*(cloth==4 ? 0.58:1)
                    let height=armor != nil ? 20.0:cloth==nil ? 20+Double(outfit.tier):22
                    let cap=armor.map{Ink.art($0+"Sleeve")} ?? outfit.limb(sleeve)
                    let fraction=outfit.openCuff ? Regalia.capFraction:1
                    r.layer(outfit.openCuff ? .pauldron(cap):cap,socket,height*fraction,turn,
                            0.5,1-0.34/fraction,1,cloth==4)
                }
            }
            if !outfit.starter {
                let lining=Ink.armLining(outfit.glove(palm:false))
                let image=paint.fetch(lining)
                let length=reach.length+7
                let widthFactor=10*Double(image.height)/(length*Double(image.width))
                r.layer(lining,socket.toward(bone.joint,0.5),length,reach.angle+Double.pi/2,0.5,0.5,1,false,widthFactor)
            } else {
                let scale=HeroPose.Shirt.upper/14.6
                r.part("starterArm",bone.joint,15*scale,bone.upperTurn,0.5,0.18,1,false,1/scale)
                // Only the fingers wrap over the pommel. Leave the supporting
                // forearm with its elbow behind the shirt, even on a full swing.
                if !near && job != 3 {
                    r.part("starterForearm",bone.end,forearmHeight,bone.lowerTurn,0.5,0.165,1,false,forearmWidth)
                }
            }
            // Boss gauntlets overlap the pauldrons. Cloth cuffs cover the forearm.
            if cloth != nil {upperArm()}
            // The far dagger crosses the palm. The near hand wraps over its grip.
            let farDagger=job==3 && !near
            if farDagger {glove(bone,near)}
            if let g=weapon,job != 2 && (near || job==3) {
                let angle=pose.angle(near:near)
                let center=bone.end+Joint(pose.mount.reach*0.57,0).rotated(angle)
                weaponHaze(g,center,angle,pose.mount.reach/86)
                if job==0 && !g.royal && g.rarity>=2 && g.weaponGlow==nil && !model.reduced {
                    let tip=r.point(pose.weaponTip),palm=r.point(bone.end)
                    light("haze",g.color,(tip.x+palm.x)/2,(tip.y+palm.y)/2,h*0.88,0.37*opacity,dir*angle,0.34)
                }
                pose.mount.draw(r,job,g,bone.end,angle,model.reduced)
            }
            // Draw the bow hand over its grip and the sword support over the pommel.
            if !farDagger && (near || !pose.braced) {glove(bone,near)}
            if near && pose.braced {glove(farArm,false)}
            if cloth == nil {upperArm()}
        }
        if let back=slots[1] {
            wings(back,r,pose,motion,model.reduced)
        }
        arm(farArm,false)
        leg(pose.rearLeg);leg(pose.frontLeg,pose.heelRoll)
        if outfit.starter {
            // Anchor the neckline and preserve shoulder width as the hem drops.
            r.part(outfit.torso,pose.torso+Joint(0,18).rotated(pose.lean),
                   outfit.height,pose.lean,0.5,1,1,false,36/outfit.height)
        } else {
            r.part(outfit.torso,pose.torso,outfit.height,pose.lean)
        }
        if outfit.tier>=2 && !model.reduced {
            let gem=r.point(pose.torso+Joint(6,0).rotated(pose.lean))
            light("star",outfit.tier==3 ? outfit.metal:outfit.hue,gem.x,gem.y,h*(outfit.tier==3 ? 0.27:0.16),opacity*0.72,b.clock*0.7)
        }
        // The bow is in the near hand, in front of the face during the lift.
        headLayers(model,r,pose.head,pose.headTurn,motion,pose.eyesClosed)
        if job==2,let g=weapon {
            let bow=Bow.design(g.set,g.royal)
            for sign in [-1.0,1] {
                let end=pose.palm+Joint(-bow.brace,sign*bow.halfSpan).rotated(pose.weaponAngle)
                r.string(end,pose.nock)
            }
            weaponHaze(g,pose.palm,pose.weaponAngle + .pi/2,0.7)
            let k=g.texture("arms\(bow.asset)",bow.asset),im=paint.fetch(k)
            let a=pose.weaponAngle
            let height=Double(im.height)
            r.layer(k,pose.palm,Bow.height*height/164,a-bow.axis,bow.grip.x/Double(im.width),
                    bow.grip.y/height,1,true,glow:g.weaponGlow,
                    glints:model.reduced ? nil:.edge(.pi/2-bow.axis))
            if pose.arrowAlpha>0 {
                let tip=r.point(pose.weaponTip)
                let center=r.point((pose.nock+pose.weaponTip)*0.5)
                let length=Bow.arrow*r.scale
                send(.shaft,center.x,center.y,length,length*0.16,opacity*pose.arrowAlpha,dir*pose.weaponAngle,dir<0)
                light("star",accent,tip.x,tip.y,h*0.17,opacity*pose.arrowAlpha)
            }
        }
        arm(nearArm,true)
        let tip=r.point(pose.weaponTip),palm=r.point(pose.palm)
        guard weapon != nil else {return}
        let radius=(tip-palm).length
        if pose.thrustLight>0 {
            let power=opacity*pose.thrustLight*(model.reduced ? 0.50:1)
            let center=(tip+palm)*0.5
            light("haze",accent,center.x,center.y,radius*1.94,power*0.92,dir*pose.weaponAngle,0.12)
            light("star",0xfff4bf,tip.x,tip.y,h*0.42,power,dir*pose.weaponAngle,0.65)
            if !model.reduced {
                for sign in [-1.0,1] {
                    let p=r.point(pose.palm+Joint(18,sign*7).rotated(pose.weaponAngle))
                    light("star",accent,p.x,p.y,radius*1.4,power,dir*pose.weaponAngle,0.032)
                }
            }
        }
        guard let sweep=pose.slash,sweep.light>0.005 else {return}
        let band=Int(round(sweep.arc/0.255)).clamped(1,9)
        let power=opacity*sweep.light*(model.reduced ? 0.65:1)
        let extent=radius*(motion.heavy ? 1.52:1.19)
        let theta=dir*pose.weaponAngle
        light("cut\(band)",accent,palm.x,palm.y,extent*256/110,power,theta,1,dir<0,false)
        if !model.reduced {
            light("cut\(band)",accent,palm.x,palm.y,radius*256/110,power*0.48,theta,1,dir<0)
            light("star",0xffedce,tip.x,tip.y,h*0.27,power,theta)
        }
    }
}
