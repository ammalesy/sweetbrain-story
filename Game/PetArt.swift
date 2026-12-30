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
        switch self {case .husky,.siamese:return 94;case .hawk:return 86;case .dragon:return 89}
    }
    var altitude:Double {
        switch self {case .dragon:return HeroPose.height+10;case .hawk:return 77;default:return 0}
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
            case .back:return Slice(72,310,267,466,[91,414,120,372,143,348,169,317,205,311,237,323,260,352,263,388,245,421,205,447,157,461,116,461,88,451,80,431])
            case .hock:return Slice(39,393,170,524,[43,420,93,418,118,399,149,407,165,437,154,475,112,519,58,522,44,501])
            case .paw:return Slice(40,474,147,555,[42,524,65,486,84,482,111,492,121,505,145,514,145,554,40,554])
            case .farFront:return Slice(400,357,582,546,[404,375,492,357,583,441,583,547,470,548,446,475,413,459])
            case .front:return Slice(312,342,444,557,[353,342,435,351,417,412,399,450,445,505,445,558,316,558,316,409])
            case .eyes:return Slice(491,178,563,230)
            default:return Slice(103,58,621,467,[103,364,151,313,242,227,288,52,621,52,621,467,489,409,444,430,398,425,338,401,299,430,235,396,171,402,101,404])
            }
        case .siamese:
            switch a {
            case .tail:return Slice(205,61,637,552,[205,61,636,61,636,353,532,391,441,514,409,552,205,548])
            case .farBack:return Slice(509,660,741,947,[521,735,608,680,706,665,733,705,740,946,517,946])
            case .back:return Slice(287,475,675,784,[297,726,366,606,425,535,493,490,564,481,633,503,666,561,658,677,603,727,530,762,444,780,373,782,316,767])
            case .hock:return Slice(232,668,478,904,[233,700,372,690,405,668,448,680,470,714,453,763,381,831,351,890,274,895,242,865])
            case .paw:return Slice(230,821,420,955,[235,896,263,846,299,827,333,834,364,864,417,891,417,955,230,955])
            case .farFront:return Slice(967,612,1305,960,[974,665,1105,614,1305,825,1305,960,1066,960,1050,834,974,739])
            case .front:return Slice(808,544,1019,965,[815,577,891,544,980,563,1004,673,965,746,971,845,1014,905,1015,961,811,961,811,725])
            case .eyes:return Slice(1166,308,1307,407)
            default:return Slice(354,72,1380,756,[373,624,402,543,489,441,542,353,778,327,882,197,1056,194,1115,72,1380,72,1380,708,1119,659,1076,699,981,739,883,703,820,733,713,711,625,680,542,675,466,673,369,672])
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
            if !s.path.isEmpty {
                c.move(to:CGPoint(x:s.path[0],y:s.path[1]))
                for i in stride(from:2,to:s.path.count,by:2) {c.addLine(to:CGPoint(x:s.path[i],y:s.path[i+1]))}
                c.closePath();c.clip()
            }
            c.scaleBy(x:1,y:-1)
            if let piece=atlas.cropping(to:r) {
                c.draw(piece,in:CGRect(x:r.minX,y:-r.maxY,width:r.width,height:r.height))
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

struct PetTrail {
    var kind:PetKind?,point=Joint.zero,face=1.0,gait=Gait()
    mutating func advance(_ b:Battle,_ dt:Double) {
        guard let k=b.p.activePet else {kind=nil;return}
        let goal=Joint(b.x-b.face*k.trailingDistance,b.y)
        if kind != k || (point-goal).length>450 {point=goal;face=b.face;gait=Gait()}
        kind=k
        let response:Double = k == .dragon ? 22:k.airborne ? 8:15
        let next=point.toward(goal,1-exp(-dt*response))
        let distance=next.x-point.x
        face=abs(distance)>0.12 ? (distance>0 ? 1:-1):b.face
        gait.advance(abs(distance)>0.08 ? abs(distance):0,max(72,abs(distance)/max(0.001,dt*3.2)),dt)
        if k == .dragon {
            // Ride the jump with the player. Avoid trailing far behind at high SPD.
            let dx=(next.x-b.x).clamped(-k.trailingDistance-12,k.trailingDistance+12)
            point=Joint(b.x+dx,b.y)
            face=b.face
        } else {point=next}
    }
}

extension Game {
    func petBeside(_ k:PetKind,_ x:Double,_ y:Double,_ face:Double,_ t:Double,gait:Gait,opacity:Double=1) {
        drawPet(k,x-face*k.trailingDistance,y+k.altitude,k.fieldHeight,face,t,gait:gait,opacity:opacity)
    }
    func petFollower(_ scroll:Double,_ base:Double) {
        guard let k=p.activePet else {return}
        let same=petTrail.kind==k && (petTrail.point-Joint(b.x,b.y)).length<480
        let foot=same ? petTrail.point:Joint(b.x-b.face*k.trailingDistance,b.y)
        // Keep the local dragon in frame by the gates. Other players' pets
        // must still leave the viewport with their owners.
        let x=k == .dragon ? (foot.x-scroll).clamped(95,w-95):foot.x-scroll
        let y=(k == .dragon ? b.y:foot.y)+base
        if b.grounded {light("haze",0x120c29,x,base+b.y,66,k.airborne ? 0.25:0.58,0,0.21,false,false)}
        // Float over the crown when reversing or when a gate limits horizontal room.
        let clearance=k == .dragon ? 18*(1-eased(abs(x-(b.x-scroll)),45,86)):0
        drawPet(k,x,y+k.altitude+clearance,k.fieldHeight,same ? petTrail.face:b.face,b.clock,
                gait:same ? petTrail.gait:Gait(),opacity:b.heroOpacity)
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
                 gait:Gait=Gait(),opacity:Double=1) {
        let moving = !p.reduced
        let t=moving ? time:0,scale=height/k.artHeight,reg=k.registration
        let stride=gait.phase*2*Double.pi,run=moving ? gait.weight:0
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
            let trunk=origin.hinge(reg.x,dog ? 393:661,0.011*breath+0.016*run*sin(stride),
                                  Joint(0,(bounce+3.5*breath)*unit))
            let wag=dog ? (0.135+0.047*sin(t*1.9))*sin(t*9.7):0.10*sin(t*3.6)
            part(.tail,trunk.hinge(dog ? 161:459,dog ? 315:486,wag+0.04*run*cos(stride)))
            func leg(_ a:PetPart,_ pivot:Joint,_ heel:Joint,_ offset:Double,_ slope:Double) {
                let step=gait.foot(offset,358,0.40,35)
                let turn=(step.x/200+slope)*run
                let foot=heel-pivot
                let rise=(foot-foot.rotated(turn)).y+(run*step.y+abs(sin(turn))*22)*unit
                part(a,origin.hinge(pivot.x,-pivot.y,turn,Joint(0,rise)))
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
            let goal=paw+Joint(0.49*(hip.x-paw.x)+step.x*unit,step.y*unit)*run
            let upper=hock-hip,lower=paw-hock
            let chain=Chain(start,goal,upper.length,lower.length,-1)
            let thigh=chain.upperTurn-(upper.angle + .pi/2)
            let ankle=chain.lowerTurn-(lower.angle + .pi/2)
            let toeTurn=(-0.24*step.y/32)*run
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
            let chest=origin.hinge(1060,949,0.047*sin(wave),Joint(6*sin(t*1.6),30*sin(wave-0.4)))
            let hips=chest.hinge(923,931,0.064*sin(wave-1.25))
            part(.tail,hips.hinge(752,1064,0.16*sin(wave-2.1)+0.045*sin(t*7)))
            part(.back,hips)
            part(.plume,chest.hinge(1001,761,0.057*sin(6.2*t)))
            body(chest)
        }
    }
}
