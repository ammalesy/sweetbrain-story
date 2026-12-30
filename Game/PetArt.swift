import Foundation
import CoreGraphics

// The atlas and all pivots use top-left pixels. Paint caches the pieces once.
// Motion below uses rotations about the shoulders, haunches and wing joints.
enum PetPart:Hashable {
    case body,eyes,tail,front,back,hock,paw,farFront,farBack,wing,farWing,tips,plume
}

extension PetKind {
    var airborne:Bool {self == .dragon || self == .hawk}
    var trailingDistance:Double {
        airborne ? 89:78
    }
    func followDistance(_ wing:Int?)->Double {
        guard !airborne,let wing else {return trailingDistance}
        // Measured from each wing's lower silhouette to the nose and ears.
        switch wing {
        case 1,4:return self == .husky ? 127:122
        case 7:return self == .husky ? 131:123
        case 10:return self == .husky ? 136:126
        default:return self == .husky ? 136:132
        }
    }
    var altitude:Double {
        airborne ? HeroPose.height-10:0
    }
    var fieldHeight:Double {
        switch self {case .dragon:return 73*2;case .hawk:return 64;case .husky:return 55;case .siamese:return 50}
    }
    // Atlas origin at ground contact, or bottom of the flight envelope.
    var registration:Joint {
        switch self {
        case .husky:return Joint(314,551)
        case .siamese:return Joint(789,950)
        case .hawk:return Joint(300,1212)
        case .dragon:return Joint(935,1178)
        }
    }
    var artHeight:Double {
        switch self {case .husky:return 482;case .siamese:return 874;case .hawk:return 570;case .dragon:return 527}
    }
}

struct PetArt {
    private struct Slice {
        var rect:CGRect
        var path:[Double]
        init(_ l:Double,_ t:Double,_ r:Double,_ b:Double,_ outline:[Double]=[]) {
            rect=CGRect(x:l,y:t,width:r-l,height:b-t);path=outline
        }
    }
    private static func slice(_ k:PetKind,_ a:PetPart)->Slice {
        switch k {
        case .husky:
            switch a {
            case .tail:return Slice(1,96,258,357,[0,90,260,90,260,246,209,269,172,300,136,345,0,360])
            case .farBack:return Slice(183,381,309,539,[198,406,283,394,309,418,309,540,221,540,191,478])
            case .back:return Slice(70,310,267,466,[72,410,120,372,143,348,169,317,205,311,237,323,260,352,263,388,245,421,205,447,157,461,116,461,97,460,85,457,76,452,72,444])
            // The top of the lower leg fits under the haunch even at full tuck.
            // Keep the overlapping joint, but exclude the adjacent tufts of fur.
            case .hock:return Slice(39,418,147,524,[48,490,68,456,76,440,86,435,98,431,110,431,122,434,135,444,140,460,120,480,108,499,99,510,82,515,61,512,51,503])
            case .paw:return Slice(40,474,147,555,[42,524,56,503,65,494,76,490,86,489,98,493,105,500,110,506,128,508,145,514,145,554,40,554])
            case .farFront:return Slice(400,357,582,546,[414,430,418,417,425,406,439,398,449,395,460,395,465,399,477,410,497,421,519,429,583,441,583,547,470,548,446,475,413,459])
            case .front:return Slice(312,342,444,557,[321,402,333,381,350,363,371,352,393,351,410,356,418,366,420,381,416,395,410,410,402,429,399,450,445,505,445,558,316,558,316,409])
            case .eyes:return Slice(491,178,563,230)
            default:return Slice(103,58,621,467,[103,364,151,313,242,227,288,52,621,52,621,467,499,388,490,398,482,405,476,409,467,419,467,415,458,424,446,431,447,428,433,436,421,438,422,435,405,440,411,421,406,425,399,434,397,428,387,438,385,432,368,438,370,432,353,436,327,426,299,430,235,396,171,402,101,404])
            }
        case .siamese:
            switch a {
            case .tail:return Slice(205,61,637,552,[205,61,636,61,636,353,532,391,441,514,409,552,205,548])
            case .farBack:return Slice(509,660,741,947,[521,735,608,680,706,665,733,705,740,946,517,946])
            case .back:return Slice(286,475,675,784,[286,712,312,640,366,606,425,535,493,490,564,481,633,503,666,561,658,677,603,727,530,762,444,780,373,782,333,780,312,774,296,764,289,752,286,741])
            case .hock:return Slice(232,685,452,904,[239,858,252,812,282,768,301,732,319,719,342,714,372,715,397,720,420,738,430,751,426,776,390,822,364,864,341,878,311,882,278,880,257,874])
            case .paw:return Slice(230,821,420,955,[234,906,244,876,257,861,278,849,300,844,326,847,346,855,360,864,388,864,416,879,419,946,374,955,230,955])
            case .farFront:return Slice(967,612,1305,960,[981,726,987,699,1006,681,1028,666,1052,656,1074,651,1088,654,1102,664,1116,681,1136,700,1150,710,1305,825,1305,960,1066,960,1050,834,974,739])
            case .front:return Slice(808,544,1019,965,[816,640,823,609,847,580,880,565,930,568,962,583,986,610,992,641,992,675,976,706,965,746,971,845,1014,905,1015,961,811,961,811,725])
            case .eyes:return Slice(1166,308,1307,407)
            default:return Slice(354,72,1380,756,[373,624,402,543,489,441,542,353,778,327,882,197,1056,194,1115,72,1380,72,1380,708,1160,617,1143,635,1135,677,1120,664,1105,681,1099,681,1073,700,1052,709,1024,720,1004,727,979,735,973,733,966,745,962,736,955,744,948,738,934,742,919,733,894,730,878,723,864,726,820,733,713,711,625,680,542,675,466,673,369,672])
            }
        case .hawk:
            switch a {
            case .farWing:return Slice(337,651,604,949,[337,909,397,816,411,749,453,655,604,651,604,888,511,890,493,895,473,890,452,882,443,885,432,889,420,891,407,891,410,905,390,914,370,934])
            case .wing:return Slice(128,746,405,1058,[128,798,263,746,353,754,339,885,371,933,393,957,402,983,383,1015,293,1056,213,1038,163,1001])
            case .tips:return Slice(20,633,344,1011,[20,633,344,633,344,804,285,811,246,835,210,882,193,966,165,1008,20,972])
            case .tail:return Slice(46,1033,308,1222,[46,1033,284,1043,305,1108,264,1125,307,1223,46,1223])
            case .eyes:return Slice(469,942,529,989)
            default:return Slice(212,879,573,1175,[212,1112,271,1041,324,1028,362,977,356,927,413,914,401,885,450,902,443,885,514,910,548,912,573,942,573,1175,280,1175,280,1130,225,1123])
            }
        case .dragon:
            switch a {
            case .tail:return Slice(624,817,802,1090,[624,813,791,813,786,963,751,1018,782,1048,763,1088,624,1088])
            case .back:return Slice(702,835,974,1188,[704,969,798,883,895,835,939,873,955,916,942,975,972,1040,958,1188,702,1188,712,1034])
            case .plume:return Slice(831,683,1060,900,[830,684,988,689,1057,750,1009,804,946,832,923,844,891,840,832,838])
            case .eyes:return Slice(1114,757,1169,802)
            default:return Slice(892,643,1248,1143,[903,898,922,855,955,852,947,812,976,766,1011,739,922,645,1249,643,1249,1144,953,1144,944,1035,900,972])
            }
        }
    }
    static func frame(_ k:PetKind,_ a:PetPart)->CGRect {slice(k,a).rect}
    static func texture(_ k:PetKind,_ a:PetPart,_ atlas:CGImage)->CGImage {
        let s=slice(k,a),r=s.rect
        return canvas(r.width,r.height,1){ c,_ in
            c.translateBy(x:-r.minX,y:r.maxY)
            c.scaleBy(x:1,y:-1)
            if a == .eyes {
                eyelids(k,c);return
            }
            c.saveGState()
            if !s.path.isEmpty {
                c.move(to:CGPoint(x:s.path[0],y:s.path[1]))
                for i in stride(from:2,to:s.path.count,by:2) {c.addLine(to:CGPoint(x:s.path[i],y:s.path[i+1]))}
                c.closePath();c.clip()
            }
            c.scaleBy(x:1,y:-1)
            if let piece=atlas.cropping(to:r) {
                c.draw(piece,in:CGRect(x:r.minX,y:-r.maxY,width:r.width,height:r.height))
            }
            // The atlas paints chest fur across the upper part of the far leg.
            // Continue the shadow under it so rotating the leg never doubles the ruff.
            if a == .farFront && !k.airborne {
                let dog=k == .husky
                c.scaleBy(x:1,y:-1)
                let from=dog ? CGPoint(x:444,y:408):CGPoint(x:1042,y:686)
                let to=dog ? CGPoint(x:462,y:432):CGPoint(x:1076,y:733)
                c.setBlendMode(.sourceAtop)
                c.drawLinearGradient(gradient(rgb(dog ? 0x736488:0x865040),rgb(dog ? 0xb9aecb:0xc78864,0)),
                    start:from,end:to,options:.drawsBeforeStartLocation)
            }
            c.restoreGState()
            // The near shoulder rotates over the same coat on the chest.
            // Feather only the root in the cached texture, keeping the paw solid.
            if a == .front && (k == .husky || k == .siamese) {
                let start:Double = k == .husky ? 373:621
                let end:Double = k == .husky ? 406:702
                c.setBlendMode(.destinationIn)
                c.drawLinearGradient(gradient(rgb(0xffffff,0),rgb(0xffffff)),
                    start:CGPoint(x:0,y:start),end:CGPoint(x:0,y:end),
                    options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
        }
    }
    // Eyelids follow each animal's eye contour, even when the body banks.
    private static func eyelids(_ k:PetKind,_ c:CGContext) {
        func close(_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ tilt:Double,_ color:Int) {
            c.saveGState();c.translateBy(x:x,y:y);c.rotate(by:tilt)
            c.scaleBy(x:width/60,y:height/34)
            c.setFillColor(rgb(color))
            c.fillEllipse(in:rect(0,0,60,34))
            c.setStrokeColor(rgb(0x201528));c.setLineCap(.round);c.setLineWidth(5)
            c.move(to:CGPoint(x:-26,y:-2))
            c.addQuadCurve(to:CGPoint(x:25,y:1),control:CGPoint(x:1,y:15));c.strokePath()
            c.restoreGState()
        }
        switch k {
        case .husky:close(529,204,54,34,0.23,0xf4ede7)
        case .siamese:
            close(1245,360,101,63,0.45,0x492f31)
        case .hawk:close(501,967,43,29,0.45,0x262446)
        case .dragon:close(1143,783,42,24,0.31,0x463347)
        }
    }
}

struct PetLeap {
    var air=0.0,vertical=0.0,compress=0.0
    static func flight(_ air:Double,_ vy:Double)->PetLeap {
        PetLeap(air:air,vertical:(vy/PlatformMotion.impulse).clamped(-1,1))
    }
}

// Only jump inputs are delayed. After takeoff the paws have their own gravity
// and landing checks, even if the owner is standing on a higher platform.
struct WalkingPet {
    private(set) var point=Joint.zero,face=1.0,gait=Gait(),leap=PetLeap()
    private(set) var grounded=true
    private(set) var kind:PetKind?
    private var vy=0.0,previousVY=0.0,landing=1.0
    private var takeoff:Double?
    private var fading=false
    private(set) var warpAge=1.0
    var opacity:Double {fading ? 1-eased(warpAge,0,0.095):eased(warpAge,0,0.16)}
    var warpLight:Double {fading ? eased(warpAge,0,0.095):1-eased(warpAge,0,0.33)}

    mutating func advance(_ pet:PetKind?,_ dt:Double,x:Double,y:Double,velocity:Double,
                          direction:Double,down:Bool,wings:Int?,ledges:[Ledge],width:Double,scale:Double=1) {
        guard let k=pet,!k.airborne,dt>0 else {kind=nil;return}
        let margin=(k == .husky ? 27.0:26.0)/scale
        // On descent the pet's delayed jump can put its ears level with a wing tip.
        let extra=wings==nil || grounded ? 0:18*eased(point.y-y,2,30)
        let gap=(k.followDistance(wings)+extra)/scale
        let target=x-direction*gap
        // Reserve space under both paws on the same ledge. Check in world units;
        // the duel camera scales horizontal distances but leaves height alone.
        func floorAt(_ px:Double,below top:Double)->Double {
            var floor=0.0
            if top>0 && px>=margin && px<=width-margin {
                for l in ledges where l.y>floor && l.y<=top+0.01 && abs(px-l.x)+margin<=l.w/2 {
                    floor=l.y
                }
            }
            return floor
        }
        let floor=floorAt(target,below:y)
        if kind != k || abs(point.x-target)*scale>500 {
            self=WalkingPet()
            kind=k;face=direction;point=Joint(target,down ? floor:y)
            grounded=down;vy=velocity;previousVY=velocity
        }
        let delay=k == .husky ? 0.083:0.070
        if !down && velocity>0 && velocity>previousVY+100 && takeoff==nil {takeoff=delay}
        previousVY=velocity
        if let wait=takeoff {
            if wait<=dt {vy=PlatformMotion.impulse;grounded=false;takeoff=nil}
            else {takeoff=wait-dt}
        }

        // Never drag a visible animal through the hero when turning. Recheck
        // the latest facing and landing surface at the fully faded frame.
        warpAge+=dt
        let changeLevel=down && grounded && floor>point.y+0.5 && takeoff==nil
        if !fading && (face != direction || changeLevel) {fading=true;warpAge=0}
        var px=point.x,py=point.y
        if fading && warpAge>=0.095 {
            face=direction;px=target
            if grounded && down {py=floor;vy=0}
            fading=false;warpAge=0;gait=Gait()
        }
        let before=px
        if !fading {px+=(target-px)*(1-exp(-dt*24))}
        // While fading, stay on the old side even under a dash or a rapid reversal.
        if (x-px)*face<gap {px=x-face*gap}
        let dx=px-before
        let wasDown=grounded
        // A grounded pet can step off an edge. During a drop-through, skip
        // tiers the owner has already passed on the way down.
        let limit=(down || velocity<0) ? min(py,y):py
        let support=floorAt(px,below:limit)
        if !grounded || py>support+0.01 {
            PlatformMotion.verticalStep(dt,y:&py,vy:&vy)
            grounded=vy<=0 && py<=support
            if grounded {py=support;vy=0}
        }
        point=Joint(px,py)
        let distance=abs(dx)*scale
        gait.advance(grounded && distance>0.08 ? distance:0,max(72,distance/max(0.001,dt*3.2)),dt)
        landing=grounded && !wasDown ? 0:landing+dt
        leap.air=(leap.air+(grounded ? -dt/0.075:dt/0.065)).clamped(0,1)
        if !grounded {leap.vertical=(vy/PlatformMotion.impulse).clamped(-1,1)}
        let press=eased(landing,0,0.045)*(1-eased(landing,0.045,0.19))
        let lead=takeoff.map{eased(delay-$0,0,delay)} ?? 0
        leap.compress=grounded ? max(press,lead):max(0,leap.compress-dt/0.055)
    }
}

// A local, per-follower clock. Rendering, chat and presence updates never roll an emote.
struct PetReaction {
    private static let interval=30.0
    private var kind:PetKind?
    private var last:CampSticker?
    private(set) var age=0.0
    var icon:CampSticker? {age+1e-9<CampSticker.duration ? last:nil}

    mutating func advance(_ pet:PetKind?,_ dt:Double) {
        if pet != kind {self=PetReaction();kind=pet}
        guard pet != nil,dt>0 else {return}
        age+=dt
        guard age+1e-9>=Self.interval else {return}
        age=max(0,age-Self.interval).truncatingRemainder(dividingBy:Self.interval)
        last=CampSticker.allCases.filter{$0 != last}.randomElement()
    }
}

struct PetTrail {
    private(set) var reaction=PetReaction()
    var kind:PetKind?,point=Joint.zero,face=1.0,gait=Gait()
    private(set) var walker=WalkingPet()
    private var stageAge=0.0
    var leap:PetLeap {walker.leap}
    var grounded:Bool {walker.grounded}
    mutating func advance(_ b:Battle,_ dt:Double) {
        guard dt>0 else {return}
        reaction.advance(b.p.activePet,dt)
        guard let k=b.p.activePet else {kind=nil;return}
        let reset=kind != k || b.age<stageAge
        kind=k;stageAge=b.age
        if reset {walker=WalkingPet()}
        if !k.airborne {
            walker.advance(k,dt,x:b.x,y:b.y,velocity:b.vy,direction:b.face,down:b.grounded,
                           wings:b.p.looks.wearing[1],ledges:b.ledges,width:b.worldWidth)
            point=walker.point;face=walker.face;gait=walker.gait
            return
        }
        let goal=Joint(b.x-b.face*k.trailingDistance,b.y)
        if reset || (point-goal).length>450 {point=goal;gait=Gait()}
        let next=point.toward(goal,1-exp(-dt*22))
        let distance=next.x-point.x
        gait.advance(abs(distance)>0.08 ? abs(distance):0,max(72,abs(distance)/max(0.001,dt*3.2)),dt)
        // Ride the jump with the player. Avoid trailing far behind at high SPD.
        let dx=(next.x-b.x).clamped(-k.trailingDistance-12,k.trailingDistance+12)
        point=Joint(b.x+dx,b.y);face=b.face
    }
}

extension Game {
    // Lower the resting hover. Lift only for raised wing tips and the
    // moment a flying pet crosses the crown when turning or reaching a gate.
    private func flightHeight(_ k:PetKind,_ motion:HeroMotion,_ behind:Double,_ wings:Int?)->Double {
        guard k.airborne else {return k.altitude}
        let crossing=37*(1-eased(behind,46,87))
        let reserve:Double
        switch wings {
        case 10:reserve=11 // The upward-swept tips on the Rift Ryujin set.
        case 13,4:reserve=6
        case nil:reserve=0
        default:reserve=4
        }
        let fan=7*motion.airborne+11*sin((motion.attack ?? 0)*Double.pi)
        // Align the visible underside at the same hover height. The hawk's
        // tail dips below the dragon's curled silhouette on the downstroke.
        let tailClearance:Double = k == .hawk && wings != nil ? 9:0
        return k.altitude+max(crossing,reserve+(wings==nil ? 0:fan))+tailClearance
    }
    private func petSticker(_ reaction:PetReaction,_ k:PetKind,_ x:Double,_ y:Double,_ opacity:Double) {
        guard let icon=reaction.icon,opacity>0 else {return}
        let top=y+k.fieldHeight
        // Keep the badge clear of the raptor's upstroke and the dragon's horns.
        let clearance:Double = k == .hawk ? 38:(k == .dragon ? 33:29)
        stickerBurst(icon,x,top+clearance,44,reaction.age,opacity)
    }

    func petBeside(_ k:PetKind,_ x:Double,_ y:Double,_ face:Double,_ t:Double,
                   motion:HeroMotion,vy:Double,wings:Int?,reaction:PetReaction,opacity:Double=1,scale:Double=1) {
        let lift=flightHeight(k,motion,k.trailingDistance,wings)*scale
        let px=x-face*k.followDistance(wings)*scale
        drawPet(k,px,y+lift,k.fieldHeight*scale,face,t,gait:motion.gait,
                leap:.flight(motion.airborne,vy),opacity:opacity)
        petSticker(reaction,k,px,y+lift,opacity)
    }
    func walkingFollower(_ path:WalkingPet,_ scroll:Double,_ base:Double,_ time:Double,
                         _ reaction:PetReaction,opacity:Double=1,scale:Double=1) {
        guard let k=path.kind else {return}
        let x=path.point.x*scale-scroll,y=path.point.y+base
        let alpha=opacity*path.opacity
        if path.grounded {light("haze",0x120c29,x,y,66,0.58*alpha,0,0.21,false,false)}
        if !p.reduced && path.warpLight>0 {
            let glow=path.warpLight*opacity
            let radius=72+24*(1-glow)
            light("ring",0x89efff,x,y+3,radius,0.61*glow,0,0.24)
            light("haze",0x6dcdff,x,y+24,105,0.32*glow)
            for j in 0...5 {
                let a=Double(j)*2.4
                light("star",0xd6fcff,x+cos(a)*31,y+30+sin(a)*16+(1-glow)*21,14,glow,a+time)
            }
        }
        drawPet(k,x,y,k.fieldHeight,path.face,time,gait:path.gait,leap:path.leap,opacity:alpha)
        if alpha>0 {petSticker(reaction,k,x,y,alpha)}
    }
    func petFollower(_ scroll:Double,_ base:Double) {
        guard let k=p.activePet else {return}
        if !k.airborne {
            if petTrail.walker.kind==k {walkingFollower(petTrail.walker,scroll,base,b.clock,petTrail.reaction,opacity:b.heroOpacity)}
            return
        }
        let same=petTrail.kind==k && (petTrail.point-Joint(b.x,b.y)).length<480
        let wings=p.looks.wearing[1]
        let foot=same ? petTrail.point:Joint(b.x-b.face*k.trailingDistance,b.y)
        let x=(foot.x-scroll).clamped(95,w-95),y=b.y+base
        if b.grounded {light("haze",0x120c29,x,y,66,0.25,0,0.21,false,false)}
        let lift=flightHeight(k,b.heroMotion,(b.x-scroll-x)*b.face,wings)
        drawPet(k,x,y+lift,k.fieldHeight,same ? petTrail.face:b.face,b.clock,
                gait:same ? petTrail.gait:Gait(),leap:same ? petTrail.leap:PetLeap(),opacity:b.heroOpacity)
        if same {petSticker(petTrail.reaction,k,x,y+lift,b.heroOpacity)}
    }
}

// Local transforms carry the outer feathers and tail through the parent's turn.
private struct PetBone {
    var turn=0.0
    var shift=Joint.zero
    func position(_ p:Joint)->Joint {p.rotated(turn)+shift}
    func hinge(_ x:Double,_ y:Double,_ angle:Double,_ shiftBy:Joint = .zero)->PetBone {
        let pivot=Joint(x,-y),newTurn=turn+angle
        return PetBone(turn:newTurn,shift:position(pivot+shiftBy)-pivot.rotated(newTurn))
    }
}

extension Game {
    func drawPet(_ k:PetKind,_ x:Double,_ y:Double,_ height:Double,_ face:Double,_ time:Double,
                 gait:Gait=Gait(),leap:PetLeap=PetLeap(),opacity:Double=1) {
        let moving = !p.reduced
        let t=moving ? time:0,scale=height/k.artHeight,reg=k.registration
        let stride=gait.phase*2*Double.pi
        let air=moving ? leap.air:0,press=moving ? leap.compress:0
        let run=moving ? gait.weight*(1-air)*(1-press):0
        let blink=(t+0.76*Double(k.rawValue)).truncatingRemainder(dividingBy:3.64)
        let closed=moving && blink>2.60 && blink<2.75
        let origin=PetBone()
        func part(_ a:PetPart,_ bone:PetBone) {
            let r=PetArt.frame(k,a)
            let center=bone.position(Joint(r.midX,-r.midY))-Joint(reg.x,-reg.y)
            send(.pet(k,a),x+center.x*scale*face,y+center.y*scale,r.width*scale,r.height*scale,
                 opacity,bone.turn*face,face<0)
        }
        func body(_ bone:PetBone) {
            part(.body,bone)
            if closed {part(.eyes,bone)}
        }
        switch k {
        case .husky,.siamese:
            let dog=k == .husky
            let unit=k.artHeight/482
            let breath=sin(2.7*t+0.2),bounce=run*(1-cos(stride*2))*6
            let lift=eased(leap.vertical,-0.12,0.92)
            let fall=eased(-leap.vertical,0.08,0.98)
            let pitch=(dog ? 0.31:0.32)*lift-0.21*fall
            let tilt=0.011*breath+0.016*run*sin(stride)+air*pitch-0.052*press
            let trunk=origin.hinge(reg.x,dog ? 393:661,tilt,
                                  Joint(0,(bounce+3.5*breath-32*press+9*air)*unit))
            let wag=dog ? (0.135+0.047*sin(t*1.9))*sin(t*9.7):0.10*sin(t*3.6)
            let counter=air*(0.35*lift-0.29*fall-0.13)+0.13*press
            part(.tail,trunk.hinge(dog ? 161:459,dog ? 315:486,wag+0.04*run*cos(stride)+counter))
            func leg(_ a:PetPart,_ pivot:Joint,_ heel:Joint,_ offset:Double,_ slope:Double) {
                let step=gait.foot(offset,358,0.40,35)
                let turn=(step.x/200+slope)*run
                let foot=heel-pivot
                let rise=(foot-foot.rotated(turn)).y+(run*step.y+abs(sin(turn))*22)*unit
                // Swing from the moving shoulder in flight. The front paws
                // reach at lift-off, gather at the apex and reach down first.
                let angle:Double
                switch a {
                case .farBack:angle=0.31-0.86*lift-0.24*fall
                case .farFront:angle = -0.74+0.84*lift+0.65*fall
                default:angle = -0.46+0.94*lift+0.76*fall
                }
                let rotation=turn+(angle+tilt)*air
                var hinge=(pivot+Joint(0,rise)).toward(trunk.position(pivot),air)
                // Tuck the far shoulder behind the brisket as the foreleg folds.
                if a == .farFront && angle<0 {
                    hinge=hinge+Joint(-20,dog ? 10:20).rotated(tilt)*(-angle*air*unit)
                }
                if press>0 || (air>0 && fall>0) {
                    let floor = -reg.y
                    let dy=max(0,floor-(hinge+foot.rotated(rotation)).y)
                    hinge=hinge+Joint(0,dy)
                }
                part(a,PetBone(turn:rotation,shift:hinge-pivot.rotated(rotation)))
            }
            leg(.farBack,dog ? Joint(242,-410):Joint(613,-701),
                dog ? Joint(255,-531):Joint(650,-939),0.51,-0.04)
            leg(.farFront,dog ? Joint(450,-408):Joint(1049,-683),
                dog ? Joint(538,-535):Joint(1218,-944),0,-0.31)
            body(trunk)
            // Swing the haunch about the hip on the spine. The hock folds to
            // lift the paw, so the upper leg never translates through the back.
            let hip=dog ? Joint(185,-354):Joint(527,-578)
            let hock=dog ? Joint(106,-436):Joint(366,-726)
            let paw=dog ? Joint(81,-506):Joint(299,-867)
            let step=gait.foot(0,321,0.4,32)
            let start=trunk.position(hip)
            let planted=paw+Joint(0.49*(hip.x-paw.x)+step.x*unit,step.y*unit)*run
            let reach=Joint(80-116*lift-39*fall,32-8*lift-25*fall)
            let goal=planted.toward(trunk.position(paw+reach*unit),air)
            let upper=hock-hip,lower=paw-hock
            let chain=Chain(start,goal,upper.length,lower.length,-1)
            let thigh=chain.upperTurn-(upper.angle + .pi/2)
            let ankle=chain.lowerTurn-(lower.angle + .pi/2)
            let toeTurn=(-0.24*step.y/32)*run+air*(tilt-0.35-0.19*lift+0.23*fall)
            part(.hock,PetBone(turn:ankle,shift:chain.joint-hock.rotated(ankle)))
            part(.paw,PetBone(turn:toeTurn,shift:chain.end-paw.rotated(toeTurn)))
            part(.back,PetBone(turn:thigh,shift:start-hip.rotated(thigh)))
            leg(.front,dog ? Joint(381,-383):Joint(900,-658),
                dog ? Joint(386,-551):Joint(924,-950),0.51,-0.04)
        case .hawk:
            let beat=t*7.9,open=(1-cos(beat))*0.5
            let lift=24*sin(beat-0.6)+12*sin(2*t)+22*open
            let trunk=origin.hinge(374,991,0.042*sin(beat+0.5),Joint(0,lift))
            let wing=trunk.hinge(362,974,1.04*open)
            part(.farWing,trunk.hinge(389,922,1.68*open,Joint(2*open,-67*open)))
            part(.tail,trunk.hinge(258,1091,-0.063*sin(beat-0.8)))
            body(trunk)
            part(.tips,wing.hinge(227,885,0.065*open-0.052*sin(beat)))
            part(.wing,wing)
        case .dragon:
            let wave=t*3.1
            let chest=origin.hinge(1060,949,0.047*sin(wave),Joint(6*sin(t*1.6),16*sin(wave-0.4)))
            let hips=chest.hinge(923,931,0.064*sin(wave-1.25))
            part(.tail,hips.hinge(752,1064,0.16*sin(wave-2.1)+0.045*sin(t*7)))
            part(.back,hips)
            part(.plume,chest.hinge(1001,761,0.057*sin(6.2*t)))
            body(chest)
        }
    }
}
