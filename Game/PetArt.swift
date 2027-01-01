import Foundation
import CoreGraphics

// The atlas and all pivots use top-left pixels. Paint caches the pieces once.
// Motion below uses rotations about the shoulders, haunches and wing joints.
enum PetPart:Hashable {
    case snout,jaw,head
    case body,eyes,tail,front,back,hock,paw,farFront,farBack,plume
    case angus,angusTail,angusEyes(Int)
    case wing,wrist,tips,farWing,farWrist,farTips
}

extension PetKind {
    var airborne:Bool {self == .dragon || self == .hawk}
    // Only followers scale up. The album and shop art use fixed icon sizes.
    var groundScale:Double {
        switch self {case .husky:return 1.5;case .wagyu:return 1.4;case .siamese:return 1.2;default:return 1}
    }
    var trailingDistance:Double {
        // Offset the extra nose length, keeping the visible gap to the hero.
        switch self {case .husky,.wagyu:return 95;case .siamese:return 84;default:return 89}
    }
    func followDistance(_ wing:Int?)->Double {
        guard !airborne,let wing else {return trailingDistance}
        // Match the prior nose/ear clearance at each wing's new contact height.
        if self == .wagyu {return PetKind.siamese.followDistance(wing)+11}
        switch wing {
        case 1:return self == .husky ? 155:133
        case 4:return self == .husky ? 153:140
        case 7:return self == .husky ? 159:139
        case 10:return self == .husky ? 164:145
        default:return self == .husky ? 162:142
        }
    }
    var altitude:Double {
        airborne ? HeroPose.height-10:0
    }
    var fieldHeight:Double {
        switch self {
        case .dragon:return 73*2
        case .hawk:return 64*1.2
        case .husky:return 55*groundScale
        case .siamese,.wagyu:return 50*groundScale
        }
    }
    // Atlas origin at ground contact, or bottom of the flight envelope.
    var registration:Joint {
        switch self {
        case .husky:return Joint(314,551)
        case .siamese:return Joint(789,950)
        case .wagyu:return Joint(760,982)
        case .hawk:return Joint(300,1212)
        case .dragon:return Joint(935,1178)
        }
    }
    var artHeight:Double {
        switch self {case .husky:return 482;case .siamese:return 874;case .wagyu:return 964;case .hawk:return 570;case .dragon:return 527}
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
        case .wagyu:
            // Complete separate cutouts. The belly never contains a standing leg.
            switch a {
            case .angus:return Slice(184,64,1408,616)
            case .angusTail:return Slice(346,702,1082,982)
            case .angusEyes:return Slice(985,266,1282,390)
            case .body:return Slice(12,2,957,558)
            case .head,.eyes:return Slice(975,18,1536,572)
            case .tail:return Slice(90,561,536,1024)
            case .front,.farFront:return Slice(637,568,891,1007)
            case .back,.farBack:return Slice(1031,570,1371,1007)
            default:preconditionFailure("Unexpected Wagyu part")
            }
        case .hawk:
            switch a {
            // Use the complete feather fan on both sides. The far wing in the
            // flat atlas ends at the crest and has no shoulder below it.
            case .wing,.farWing:
                return Slice(136,846,401,1048,[136,949,181,929,207,918,218,921,226,909,211,902,210,898,239,897,229,890,228,886,254,883,
                    268,875,285,876,299,877,312,882,326,890,338,900,349,909,355,913,
                    393,948,400,969,394,983,383,987,370,985,352,1009,331,1024,310,1025,311,1009,294,1021,
                    279,1023,282,1012,268,1012,245,1044,170,1046])
            case .wrist,.farWrist:
                return Slice(79,715,350,1018,[79,884,115,862,144,861,153,851,135,845,133,838,169,836,155,825,153,819,
                    194,821,175,810,172,803,205,800,172,792,153,778,188,780,209,785,192,775,177,759,
                    204,764,218,768,229,756,237,748,248,743,264,741,277,743,294,750,350,780,
                    331,869,332,880,339,899,348,914,325,936,290,961,277,958,263,987,241,981,208,1007,175,1017,115,999,79,955])
            case .tips,.farTips:
                return Slice(18,637,318,980,[18,637,295,637,302,741,296,751,286,764,278,781,264,791,247,819,215,853,200,894,154,950,110,978,18,978])
            case .tail:return Slice(46,1033,308,1222,[46,1033,234,1048,284,1043,305,1108,264,1125,307,1223,46,1223])
            case .eyes:return Slice(469,942,529,989)
            default:return Slice(212,879,573,1175,[212,1112,251,1042,311,1018,356,979,354,939,365,928,
                396,925,389,916,405,915,398,908,414,910,404,888,442,901,441,889,484,901,
                507,909,548,912,573,942,573,1175,280,1175,280,1130,225,1123])
            }
        case .dragon:
            switch a {
            case .tail:return Slice(624,817,802,1090,[624,813,791,813,786,963,751,1018,782,1048,763,1088,624,1088])
            case .back:return Slice(702,835,974,1188,[704,969,798,883,895,835,939,873,955,916,942,975,972,1040,958,1188,702,1188,712,1034])
            case .plume:return Slice(831,683,1060,900,[830,684,988,689,1057,750,1009,804,946,832,923,844,891,840,832,838])
            case .eyes:return Slice(1114,757,1169,802)
            case .jaw:return Slice(1111,801,1250,864,[1115,842,1137,822,1168,808,1184,809,1200,814,1220,819,1234,818,1250,819,1250,864,1204,864,1194,844,1177,842,1150,850,1126,850])
            case .snout:return Slice(892,643,1248,1143,[903,898,922,855,955,852,947,812,976,766,1011,739,922,645,1249,643,1249,821,1234,820,1220,821,1200,816,1184,811,1168,810,1139,824,1118,843,1126,848,1150,848,1177,840,1194,842,1204,864,1249,864,1249,1144,953,1144,944,1035,900,972])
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
            if case .angusEyes(let step)=a {
                angusEyes(c,Double(step)/Double(WagyuRig.lidSteps));return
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
            if a == .farFront && (k == .husky || k == .siamese) {
                let dog=k == .husky
                c.scaleBy(x:1,y:-1)
                let from=dog ? CGPoint(x:444,y:408):CGPoint(x:1042,y:686)
                let to=dog ? CGPoint(x:462,y:432):CGPoint(x:1076,y:733)
                c.setBlendMode(.sourceAtop)
                c.drawLinearGradient(gradient(rgb(dog ? 0x736488:0x865040),rgb(dog ? 0xb9aecb:0xc78864,0)),
                    start:from,end:to,options:.drawsBeforeStartLocation)
            }
            c.restoreGState()
            if k == .wagyu {
                // Shadow only the limbs behind the body. Root feathering is
                // applied to each moving piece, never painted on the trunk.
                switch a {
                case .farFront,.farBack:
                    c.setBlendMode(.sourceAtop)
                    c.setFillColor(rgb(0x282339,0.24));c.fill(r)
                case .front,.back:
                    c.setBlendMode(.destinationIn)
                    c.drawLinearGradient(gradient(rgb(0xffffff,0),rgb(0xffffff)),
                        start:CGPoint(x:0,y:r.minY+14),
                        end:CGPoint(x:0,y:r.minY+133),
                        options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                default:break
                }
            }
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
    // Open along the two curved lashes in the sleeping pose. The lids reveal
    // stationary pupils, so they don't shrink as Angus dozes off.
    private static func angusEyes(_ c:CGContext,_ open:Double) {
        func eye(_ x:Double,_ y:Double,_ width:Double,_ tilt:Double,_ gaze:Double) {
            c.saveGState()
            defer {c.restoreGState()}
            c.translateBy(x:x,y:y);c.rotate(by:tilt);c.scaleBy(x:width,y:1)
            let lid=CGMutablePath()
            lid.move(to:.zero)
            lid.addCurve(to:CGPoint(x:106,y:18),control1:CGPoint(x:32-19*open,y:-1-38*open),
                         control2:CGPoint(x:73+24*open,y:-26-41*open))
            let rim=CGMutablePath()
            rim.addPath(lid)
            rim.addCurve(to:.zero,control1:CGPoint(x:73+10*open,y:-26+75*open),
                         control2:CGPoint(x:32-17*open,y:-1+48*open))
            rim.closeSubpath()
            c.saveGState()
            c.addPath(rim);c.clip()
            c.setFillColor(rgb(0x281523));c.fill(CGRect(x:0,y:-70,width:110,height:135))
            c.addEllipse(in:rect(gaze,-6,89,93));c.clip()
            c.drawLinearGradient(gradient(rgb(0x66280c),rgb(0xffdf61)),
                                 start:CGPoint(x:0,y:-17),end:CGPoint(x:0,y:24),
                                 options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            c.setFillColor(rgb(0x180f1b));c.fillEllipse(in:rect(gaze,-6,45,63))
            c.setFillColor(rgb(0xfffbee));c.fillEllipse(in:rect(gaze+(width>0 ? -16:16),-16,19,17))
            c.fillEllipse(in:rect(gaze+(width>0 ? 15:-15),9,7,7))
            c.restoreGState()
            c.setLineCap(.round);c.setStrokeColor(rgb(0x2f1721))
            c.setLineWidth(5);c.addPath(rim);c.strokePath()
            c.setLineWidth(10);c.addPath(lid);c.strokePath()
        }
        eye(1010,332,1,0,60)
        eye(1265,326,-0.70,-0.05,50)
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
        case .wagyu:
            close(1268,234,106,43,0.15,0xd2c6cd)
            close(1394,227,62,45,-0.34,0xd5c6c4)
        case .hawk:close(501,967,43,29,0.45,0x262446)
        case .dragon:close(1143,783,42,24,0.31,0x463347)
        }
    }
}

struct PetLeap {
    var air=0.0,vertical=0.0,compress=0.0
}

// Reverse fades at their current opacity if a turn is cancelled or the
// destination loses support. Change sides only on a fully transparent frame.
struct PetWarp {
    private var fading=false,age=1.0
    private static let out=0.095,fadeIn=0.16
    var opacity:Double {fading ? 1-eased(age,0,Self.out):eased(age,0,Self.fadeIn)}
    var light:Double {fading ? 1-opacity:1-eased(age,0,0.33)}

    mutating func advance(_ dt:Double,requested:Bool)->Bool {
        if fading != requested {
            let progress=(age/(fading ? Self.out:Self.fadeIn)).clamped(0,1)
            fading=requested
            age=(1-progress)*(fading ? Self.out:Self.fadeIn)
        }
        age+=dt
        guard fading && age>=Self.out else {return false}
        age=0;fading=false
        return true
    }
}

struct PetTrail {
    private(set) var reaction=PetReaction(),warp=PetWarp(),breath=PetBreath()
    private(set) var point=Joint.zero,face=1.0,gait=Gait()
    private(set) var kind:PetKind?
    private var waiting=false,stageAge=0.0

    mutating func breathe()->Cue? {
        guard let kind else {return nil}
        return breath.start(kind)
    }

    mutating func advance(_ b:Battle,_ dt:Double,sound:((Cue)->Void)?=nil) {
        guard dt>0 else {return}
        if b.age<stageAge {kind=nil}
        stageAge=b.age
        advance(b.p.activePet,dt,x:b.x,y:b.y,direction:b.face,down:b.grounded,
                wings:b.p.looks.wearing[1],ledges:b.ledges,width:b.worldWidth,sound:sound)
    }
    private mutating func place(_ k:PetKind,_ goal:Joint,_ direction:Double) {
        kind=k;point=goal;face=direction;gait=Gait();waiting=false
    }
    private mutating func walk(_ px:Double,_ y:Double,_ scale:Double,_ dt:Double) {
        let step=abs(px-point.x)*scale
        point=Joint(px,y)
        gait.advance(step>0.08 ? step:0,max(72,step/max(0.001,dt*3.2)),dt)
    }

    mutating func advance(_ pet:PetKind?,_ dt:Double,x:Double,y:Double,direction:Double,
                          down:Bool,wings:Int?,ledges:[Ledge],width:Double,scale:Double=1,sound:((Cue)->Void)?=nil) {
        guard dt>0 else {return}
        let cue=breath.advance(pet,dt)
        if let cue {sound?(cue)}
        let busy=breath.pose.map{PetBreath.duration-$0.age} ?? 0
        reaction.advance(pet,dt,delay:busy)
        if kind != pet {kind=nil;warp=PetWarp();waiting=false}
        guard let k=pet else {return}
        let gap=k.followDistance(wings)/scale
        let target=x-direction*gap
        if k.airborne {
            let goal=Joint(target,y)
            guard kind != nil,(point-goal).length*scale<=450 else {
                warp=PetWarp();place(k,goal,direction);return
            }
            let turn=direction != face
            if warp.advance(dt,requested:turn) {
                place(k,goal,direction)
            } else if turn {
                // Follow vertical movement on the departing side, never fly through the rider.
                point=Joint(x-face*gap,y)
            } else {
                let next=point.toward(goal,1-exp(-dt*22))
                let lag=12/scale
                walk(next.x.clamped(target-lag,target+lag),y,scale,dt)
            }
            return
        }
        let margin=(k == .wagyu ? 32.0:k == .husky ? 27.0:26.0)*k.groundScale/scale
        // Remote camp coordinates are rounded to whole world units. Snap back
        // to the actual surface, never to a lower floor beneath a missing tile.
        func landing()->Joint? {
            guard down,target>=margin,target<=width-margin else {return nil}
            if abs(y)<=0.5 {return Joint(target,0)}
            guard let ledge=ledges.first(where:{
                abs($0.y-y)<=0.5 && abs(target-$0.x)+margin<=$0.w/2
            }) else {return nil}
            return Joint(target,ledge.y)
        }
        guard let goal=landing() else {
            // No collision response: the hero can walk through the waiting pet.
            waiting=true
            _=warp.advance(dt,requested:false)
            gait.advance(0,72,dt)
            return
        }
        guard kind != nil else {place(k,goal,direction);return}
        let distance=abs(goal.x-point.x)*scale
        let sameFloor=goal.y==point.y && (goal.y==0 || ledges.contains {
            $0.y==goal.y && max(abs($0.x-point.x),abs($0.x-goal.x))+margin<=$0.w/2+0.001
        })
        let relocate=direction != face || !sameFloor || distance>90 || (waiting && distance>12)
        if warp.advance(dt,requested:relocate) {place(k,goal,direction);return}
        if relocate {gait.advance(0,72,dt);return}
        waiting=false
        let next=point.toward(goal,1-exp(-dt*24))
        walk((x-next.x)*face<gap ? target:next.x,goal.y,scale,dt)
    }
}

// A local, per-follower clock. Rendering, chat and presence updates never roll an emote.
struct PetReaction {
    private static let interval=30.0
    private var kind:PetKind?
    private var last:CampSticker?
    private(set) var age=0.0
    private var delay=0.0
    var displayAge:Double {age-delay}
    var icon:CampSticker? {displayAge>=0 && displayAge+1e-9<CampSticker.duration ? last:nil}

    mutating func advance(_ pet:PetKind?,_ dt:Double,delay:Double=0) {
        if pet != kind {self=PetReaction();kind=pet}
        guard pet != nil,dt>0 else {return}
        age+=dt
        guard age+1e-9>=Self.interval else {return}
        age=max(0,age-Self.interval).truncatingRemainder(dividingBy:Self.interval)
        self.delay=delay
        last=CampSticker.allCases.filter{$0 != last}.randomElement()
    }
}

extension Game {
    // Leave extra clearance when a screen edge constrains the hover position.
    func flightHeight(_ k:PetKind,_ airborne:Double,_ behind:Double,_ wings:Int?)->Double {
        guard k.airborne else {return k.altitude}
        let crossing=37*(1-eased(behind,46,87))
        guard let wings else {return k.altitude+crossing}
        // Fixed clearance for the full swing of each wing set. The hawk's
        // tail dips lower than the dragon's curled silhouette on a downstroke.
        let reserve:Double
        switch wings {
        case 4:reserve=13
        case 10:reserve=k == .hawk ? 18:15
        case 13:reserve=k == .hawk ? 19:10
        default:reserve=5
        }
        let tailClearance:Double=k == .hawk ? 9:0
        let jumpClearance=11*airborne
        return k.altitude+reserve+tailClearance+jumpClearance+crossing
    }
    private func petSticker(_ reaction:PetReaction,_ k:PetKind,_ x:Double,_ y:Double,_ opacity:Double) {
        guard let icon=reaction.icon,opacity>0 else {return}
        let top=y+k.fieldHeight*(k == .wagyu ? WagyuRig.riddenHeight:1)
        // Keep the badge clear of the raptor's upstroke and the dragon's horns.
        let clearance:Double = k == .hawk ? 38:(k == .dragon ? 33:29)
        stickerBurst(icon,x,top+clearance,44,reaction.displayAge,opacity)
    }

    func petWarpLight(_ k:PetKind,_ x:Double,_ y:Double,_ time:Double,_ glow:Double,scale:Double=1) {
        guard !p.reduced,glow>0 else {return}
        let size=scale*(k == .dragon ? 1.42:k.groundScale)
        let radius=(72+24*(1-glow))*size
        light("ring",0x89efff,x,y+3*size,radius,0.61*glow,0,0.24)
        light("haze",0x6dcdff,x,y+24*size,105*size,0.32*glow)
        guard !k.airborne else {return}
        for j in 0...5 {
            let a=Double(j)*2.4
            light("star",0xd6fcff,x+cos(a)*31*size,y+(30+sin(a)*16+(1-glow)*21)*size,14*size,glow,a+time)
        }
    }
    func petFollower(_ path:PetTrail,_ scroll:Double,_ base:Double,_ time:Double,
                     motion:HeroMotion,wings:Int?,opacity:Double=1,scale:Double=1,local:Bool=false,tappable:Bool=false) {
        guard let k=path.kind else {return}
        let alpha=opacity*path.warp.opacity
        var x=path.point.x*scale-scroll,y=path.point.y+base
        if k.airborne {
            if local {
                x=x.clamped(95,w-95);y=b.y+base
                if b.grounded {light("haze",0x120c29,x,y,66,0.25*alpha,0,0.21,false,false)}
            }
            let behind=local ? (b.x-scroll-x)*path.face:k.trailingDistance
            y+=flightHeight(k,motion.airborne,behind,wings)
        } else {
            light("haze",0x120c29,x,y,66*k.groundScale,0.58*alpha,0,0.21,false,false)
        }
        petWarpLight(k,x,y,time,path.warp.light*opacity)
        guard alpha>0 else {return}
        drawPet(k,x,y,k.fieldHeight,path.face,time,gait:path.gait,opacity:alpha,breath:path.breath.pose)
        if (local && b.screen == .field || tappable) && alpha>0.15 {
            if k == .dragon {dragonTarget(x,y,k.fieldHeight)}
            if k == .wagyu {wagyuTarget(x,y,k.fieldHeight)}
        }
        petSticker(path.reaction,k,x,y,alpha)
    }
    func wagyuTarget(_ x:Double,_ y:Double,_ height:Double) {
        let total=height*WagyuRig.riddenHeight
        button(.petBreath(.wagyu),x,y+total/2,height*1.4,total)
    }
    func dragonTarget(_ x:Double,_ y:Double,_ height:Double) {
        button(.petBreath(.dragon),x,y+height*0.5,height*1.16,height)
    }
    func petFollower(_ scroll:Double,_ base:Double) {
        guard let k=p.activePet else {return}
        if petTrail.kind==k && (!k.airborne || (petTrail.point-Joint(b.x,b.y)).length<480) {
            petFollower(petTrail,scroll,base,b.clock,motion:b.heroMotion,wings:p.looks.wearing[1],
                        opacity:b.heroOpacity,local:true)
        } else if k.airborne {
            // First frame after loading a map, before the next simulation tick.
            var fresh=PetTrail()
            fresh.advance(b,1.0/120)
            petFollower(fresh,scroll,base,b.clock,motion:b.heroMotion,wings:p.looks.wearing[1],
                        opacity:b.heroOpacity,local:true)
        }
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
                 gait:Gait=Gait(),leap:PetLeap=PetLeap(),opacity:Double=1,breath:BreathPose?=nil) {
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
        case .wagyu:
            WagyuRig(game:self,x:x,y:y,scale:scale,face:face,opacity:opacity)
                .draw(time:t,gait:gait,run:run,blink:closed,breath:breath)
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
            let phase=t*8
            let lift=13*sin(phase+2.85)+7*sin(2.55*t)
            let trunk=origin.hinge(374,991,0.018*sin(phase-0.3),Joint(0,lift))
            // Work in one outward-facing wing space. Reflect only after
            // posing, so both wrists lead their feathers on the recovery.
            let beat=WingBeat(t)
            let fold=pow(max(0,cos(phase)),2)
            // Reach on the downstroke. On the return, lift the elbow first,
            // then open the wrist while the long flight feathers trail it.
            let forearm=0.85-0.80*sin(phase-0.05)-0.36*fold
            let fan=0.88-0.83*sin(phase-0.35)+0.31*fold
            func wing(far:Bool) {
                let side:Double=far ? -1:1
                let length:Double=far ? 0.76:1
                let root=Joint(367,-972)
                let socket=trunk.position(far ? Joint(374,-970):root)
                let upper=0.56-(far ? -beat.far:beat.near)*1.73-0.28*fold
                let arm=origin.hinge(root.x,-root.y,upper)
                let wrist=arm.hinge(297,900,forearm-upper)
                let primaries=wrist.hinge(253,793,fan-forearm)
                func layer(_ a:PetPart,_ bone:PetBone) {
                    let r=PetArt.frame(k,a)
                    let d=(bone.position(Joint(r.midX,-r.midY))-root)*length
                    let pos=socket+Joint(side*d.x,d.y).rotated(trunk.turn)-Joint(reg.x,-reg.y)
                    send(.pet(k,a),x+pos.x*scale*face,y+pos.y*scale,r.width*scale*length,r.height*scale*length,
                         opacity,(trunk.turn+side*bone.turn)*face,side*face<0)
                }
                layer(far ? .farTips:.tips,primaries)
                layer(far ? .farWrist:.wrist,wrist)
                layer(far ? .farWing:.wing,arm)
            }
            wing(far:true)
            part(.tail,trunk.hinge(258,1091,-0.048*sin(phase-0.55)))
            body(trunk)
            wing(far:false)
        case .dragon:
            let wave=t*3.1
            let windup=breath?.windup ?? 0,kick=breath?.recoil ?? 0
            let lean=moving ? 0.115*windup-0.066*kick:0
            let offset=Joint(6*sin(t*1.6),16*sin(wave-0.4))
            let chest=origin.hinge(1060,949,0.047*sin(wave)+lean,offset)
            let fx=breath.map {PetBreathEffect(game:self,pose:$0,face:face,
                                              scale:height/k.fieldHeight,opacity:opacity,reduced:p.reduced)}
            fx?.gatherFire(Joint(x,y))
            let hips=chest.hinge(923,931,0.064*sin(wave-1.25))
            part(.tail,hips.hinge(752,1064,0.16*sin(wave-2.1)+0.045*sin(t*7)))
            part(.back,hips)
            part(.plume,chest.hinge(1001,761,0.057*sin(6.2*t)))
            guard let cast=breath,let fx else {body(chest);return}
            // Anchor the flame at the gap between both moving lips, then mirror
            // the entire effect in the same space as the airborne follower.
            let jaw=chest.hinge(1137,822,-0.57*cast.open)
            let lip=Joint(1235,-819)
            let mouth=chest.position(lip).toward(jaw.position(lip),0.48)-Joint(reg.x,-reg.y)
            if cast.open>0 {
                let throat=chest.hinge(1137,822,-0.27*cast.open)
                let inside=throat.position(Joint(1181,-816))-Joint(reg.x,-reg.y)
                send(.breath(.throat),x+inside.x*scale*face,y+inside.y*scale,
                     107*scale,66*scale*cast.open,opacity,throat.turn*face,face<0)
                part(.jaw,jaw)
                part(.snout,chest)
                if closed {part(.eyes,chest)}
            } else {body(chest)}
            fx.releaseFire(Joint(x+mouth.x*scale*face,y+mouth.y*scale),chest.turn)
        }
    }
}
