import Foundation
import CoreGraphics

enum ResidentPart:Hashable {case head,body,rear,front,farRear,farFront}

// Coordinates on the original art are percentages measured from the upper left.
// A shoe can cross the line between the knees. Its two edges at the sole are
// independent of the joint, so moving one leg never takes part of the other.
struct ResidentLeg {
    let part:ResidentPart
    let left,right,top,heel,toe:Double
    let inner,outer:Joint?
    init(_ part:ResidentPart,_ left:Double,_ right:Double,_ top:Double,_ heel:Double?=nil,_ toe:Double?=nil,
         inner:Joint?=nil,outer:Joint?=nil) {
        self.part=part;self.left=left;self.right=right;self.top=top
        self.heel=heel ?? left;self.toe=toe ?? right
        self.inner=inner;self.outer=outer
    }
    var socket:Double {(left+right)*0.005}
    var rear:Bool {part == .rear || part == .farRear}
    var far:Bool {part == .farRear || part == .farFront}

    // The rounded cap fits underneath the hem. The torso keeps the original
    // bottom edge of the garment, including asymmetric robes and armour.
    func path(_ size:CGSize,cap:Bool)->CGPath {
        let w=size.width/100,h=size.height/100
        let y=(100-top)*h+(cap ? 0:-min(2.4,(100-top)*0.29)*h)
        let p=CGMutablePath()
        // The far paw is partly occluded in the source. Round its exposed
        // corner above the near sole so it cannot carry a sliver of that foot.
        if cap && part == .farFront && inner != nil {
            p.move(to:CGPoint(x:(heel+3)*w,y:0))
            p.addQuadCurve(to:CGPoint(x:heel*w,y:5*h),control:CGPoint(x:(heel+3)*w,y:4*h))
        } else {p.move(to:CGPoint(x:heel*w,y:0))}
        if let a=inner {p.addLine(to:CGPoint(x:a.x*w,y:(100-a.y)*h))}
        p.addLine(to:CGPoint(x:left*w,y:y))
        p.addQuadCurve(to:CGPoint(x:right*w,y:y),control:CGPoint(x:socket*size.width,y:y+h*(cap ? 7:2.5)))
        if let a=outer {p.addLine(to:CGPoint(x:a.x*w,y:(100-a.y)*h))}
        if cap && part == .front && outer != nil {
            p.addQuadCurve(to:CGPoint(x:(toe-1)*w,y:0),control:CGPoint(x:(toe+1)*w,y:h))
        } else {p.addLine(to:CGPoint(x:toe*w,y:0))}
        p.closeSubpath()
        return p
    }
    func frame(_ size:CGSize)->CGRect {
        let x=min(left,heel,inner?.x ?? left)*size.width/100
        let end=max(toe,right,outer?.x ?? right)*size.width/100
        return CGRect(x:x,y:0,width:end-x,height:(104-top)*size.height/100).integral
    }
}

extension TownSprite {
    // Follow the hems of the original costumes and leave hanging coat panels
    // on the torso. Far legs draw first, then the near pair. One hind leg on
    // the griffin is hidden behind its folded wing.
    private static func pair(_ l:Double,_ m:Double,_ r:Double,_ back:Double,_ front:Double)->[ResidentLeg] {
        [.init(.rear,l,m,back),.init(.front,m,r,front)]
    }
    private static let limbs:[[[ResidentLeg]]] = [
        [
            [.init(.rear,43,61,79,33,62,inner:Joint(42,85)),.init(.front,61,81,79,62,90)],
            pair(17,49,86,84,84),
            [.init(.farRear,26,38,81,27,38,inner:Joint(25,89)),.init(.farFront,53,73,75,57,73,inner:Joint(54,90)),
             .init(.rear,8,26,74,8,27,outer:Joint(25,89)),.init(.front,37,53,73,38,58,outer:Joint(54,90))],
            pair(32,58,89,76,76),pair(37,64,91,86,86),
            [.init(.farRear,26,40,76,26,40,inner:Joint(24,87)),.init(.farFront,53,70,74,57,70,inner:Joint(53,90)),
             .init(.rear,11,26,72,11,26,outer:Joint(24,87)),.init(.front,38,53,72,40,58,outer:Joint(53,90))],
            pair(25,57,95,86,86),pair(33,60,89,76,76)
        ],
        [
            pair(29,57,89,83,83),pair(23,56,91,81,81),
            [.init(.farRear,30,47,78),.init(.farFront,64,84,76,68,85,inner:Joint(65,89)),
             .init(.rear,8,30,76),.init(.front,47,64,74,47,68,outer:Joint(65,89))],
            pair(31,59,88,81,81),pair(21,58,94,84,84),
            [.init(.farRear,27,42,75,27,42),.init(.farFront,61,77,74,62,77),
             .init(.rear,11,27,75),.init(.front,47,61,73,47,62)],
            pair(22,56,97,78,78),pair(43,69,96,85,85)
        ],
        [
            pair(44,64,84,93,93),
            [.init(.farRear,33,46,86,33,48),.init(.farFront,62,81,84,64,81,inner:Joint(60,91)),
             .init(.rear,15,33,83),.init(.front,46,62,80,48,64,outer:Joint(60,91))],
            pair(28,50,74,88,88),pair(45,65,83,94,93),pair(46,63,79,96,96),
            [.init(.farRear,30,47,80,27,50),.init(.farFront,67,84,79,69,84,inner:Joint(65,91)),
             .init(.rear,9,30,77,9,27),.init(.front,47,67,79,50,69,outer:Joint(65,91))],
            pair(37,60,88,88,88),pair(34,56,83,90,90)
        ],
        [
            pair(40,58,76,87,87),pair(23,53,89,83,83),
            [.init(.farRear,37,48,86,38,50),.init(.farFront,65,85,84),
             .init(.rear,21,37,85,21,38),.init(.front,48,65,85,50,65)],
            pair(30,54,81,90,90),pair(38,55,77,77,77),
            [.init(.farRear,47,59,87,51,60),.init(.farFront,69,83,82,73,83),
             .init(.rear,34,47,88,36,51),.init(.front,57,69,84,60,73)],
            pair(39,61,86,87,86),pair(42,61,83,87,84)
        ],
        [
            pair(57,72,86,95,95),
            [.init(.farFront,71,97,83,82,97),.init(.rear,30,54,89),.init(.front,54,71,83,58,82)],
            pair(40,60,85,91,87),pair(32,53,80,91,91),pair(34,56,78,94,94),
            pair(34,59,86,89,88),pair(41,62,92,85,85),pair(40,60,88,88,86)
        ]
    ]
    var legs:[ResidentLeg] {
        if engineer {return Self.pair(15,51,88,79,79)}
        if zone==1 && role==9 {return Self.pair(26,62,99,81,81)}
        if zone==1 && role==10 {return Self.pair(31,57,84,80,80)}
        if role==9 {return Self.pair(17,53,96,78,78)}
        if role==10 {return Self.pair(25,53,86,73,73)}
        return Self.limbs[zone][role]
    }
    private static let collars=[
        [(63,46),(54,42),(46,46),(56,42),(66,41),(51,39),(55,40),(59,41)],
        [(58,44),(60,42),(51,49),(56,45),(54,39),(58,47),(54,37),(64,42)],
        [(61,45),(50,54),(51,46),(58,46),(55,46),(49,46),(58,46),(58,44)],
        [(55,47),(57,45),(64,60),(55,45),(54,49),(64,57),(57,46),(54,46)],
        [(63,42),(62,49),(60,43),(56,44),(54,45),(64,49),(58,43),(58,44)]
    ]
    var collar:Joint {
        if engineer {return Joint(0.51,0.39)}
        if zone==1 && role==9 {return Joint(0.66,0.40)}
        if zone==1 && role==10 {return Joint(0.63,0.42)}
        if role==9 {return Joint(0.58,0.38)}
        if role==10 {return Joint(0.54,0.41)}
        let (x,y)=Self.collars[zone][role]
        return Joint(Double(x)/100,Double(y)/100)
    }
    // Trace the underside of the face and hair. Stay clear of baskets,
    // raised collars, fans, tails and the griffin's outstretched wing.
    private var neckline:[(Int,Int)] {
        if engineer {return [(0,36),(28,35),(48,38),(63,41),(77,40),(88,36),(100,36)]}
        switch (zone,role) {
        case (0,9):return [(0,37),(39,36),(54,38),(72,40),(100,40)]
        case (0,10):return [(0,42),(32,46),(50,41),(68,42),(100,41)]
        case (0,0):return [(0,44),(40,43),(55,45),(65,46),(79,46),(100,45)]
        case (0,1):return [(0,40),(34,40),(51,42),(70,43),(100,44)]
        case (0,2):return [(0,0),(15,0),(15,39),(23,43),(32,53),(44,58),(48,57),(49,50),(57,54),(68,56),(78,58),(100,59)]
        case (0,3):return [(0,44),(35,43),(48,41),(62,42),(73,42),(85,40),(100,39)]
        case (0,4):return [(0,59),(30,59),(31,44),(52,40),(66,41),(86,42),(100,42)]
        case (0,5):return [(0,0),(22,0),(22,31),(29,32),(25,38),(41,43),(49,39),(56,46),(67,49),(100,49)]
        case (0,6):return [(0,38),(38,37),(53,39),(73,41),(100,41)]
        case (0,7):return [(0,47),(24,46),(43,41),(60,40),(80,41),(100,42)]
        case (1,0):return [(0,44),(35,44),(47,42),(64,46),(100,46)]
        case (1,1):return [(0,40),(43,40),(62,43),(78,44),(100,44)]
        case (1,2):return [(0,0),(10,0),(10,38),(27,49),(44,58),(53,50),(68,53),(100,55)]
        case (1,3):return [(0,44),(38,45),(53,43),(69,46),(100,46)]
        case (1,4):return [(0,37),(40,37),(52,38),(64,38),(77,41),(100,41)]
        case (1,5):return [(0,0),(36,0),(38,37),(55,45),(69,49),(100,48)]
        case (1,6):return [(0,33),(38,33),(56,36),(73,38),(86,36),(100,34)]
        case (1,7):return [(0,0),(37,0),(37,36),(60,40),(74,42),(100,42)]
        case (1,9):return [(0,35),(46,35),(63,39),(81,41),(100,41)]
        case (1,10):return [(0,38),(37,38),(61,42),(76,43),(100,43)]
        case (2,0):return [(0,82),(25,81),(30,73),(36,60),(41,49),(49,47),(55,43),(73,46),(100,49)]
        case (2,1):return [(0,0),(36,0),(36,46),(47,55),(69,61),(100,61)]
        case (2,4):return [(0,51),(45,50),(54,46),(71,47),(100,47)]
        case (2,5):return [(0,0),(37,0),(37,38),(50,48),(78,55),(100,48)]
        case (3,0):return [(0,54),(39,49),(56,47),(72,49),(100,52)]
        case (3,1):return [(0,41),(38,43),(52,45),(73,48),(100,46)]
        case (3,2):return [(0,0),(32,0),(32,54),(53,63),(100,65)]
        case (3,3):return [(0,57),(24,45),(42,43),(60,47),(78,43),(80,20),(100,0)]
        case (3,4):return [(0,56),(39,55),(52,50),(72,52),(100,55)]
        case (3,5):return [(0,0),(45,0),(45,53),(65,60),(100,61)]
        case (3,7):return [(0,61),(34,49),(51,45),(71,48),(100,54)]
        case (4,0):return [(0,46),(47,45),(60,43),(74,43),(100,43)]
        case (4,1):return [(0,0),(29,0),(29,27),(45,33),(47,49),(77,57),(100,57)]
        case (4,3):return [(0,42),(33,46),(50,43),(62,46),(100,45)]
        case (4,4):return [(0,55),(29,47),(42,43),(69,53),(81,51),(100,39)]
        case (4,5):return [(0,43),(49,46),(78,53),(100,44)]
        default:
            let (x,y)=Self.collars[zone][role]
            return [(0,y-1),(x-16,y-2),(x,y),(x+16,y+2),(100,y+2)]
        }
    }

    func layer(_ part:ResidentPart,from im:CGImage)->CGImage {
        let size=CGSize(width:im.width,height:im.height)
        let bounds=CGRect(origin:.zero,size:size)
        if let leg=legs.first(where:{$0.part==part}) {
            let crop=leg.frame(size)
            return canvas(crop.width,crop.height,1) {ctx,_ in
                ctx.translateBy(x:-crop.minX,y:0)
                ctx.addPath(leg.path(size,cap:true));ctx.clip()
                ctx.draw(im,in:bounds)
            }
        }
        // Build the masks once on cache miss. Underlap the neck locally,
        // without copying the chin or trunk outline onto the chest.
        return canvas(size.width,size.height,1) {ctx,_ in
            let edge=part == .head ? size.height:0
            ctx.move(to:CGPoint(x:0,y:edge))
            for (x,y) in neckline {
                let u=Double(x)/100
                let edgeWeight=eased(abs(u-collar.x),0.09,0.25)
                let underlap=animal ? 0.032*(1-edgeWeight):0.026+0.012*edgeWeight
                let overlap=part == .body && y>0 ? underlap:0
                ctx.addLine(to:CGPoint(x:u*size.width,y:(1-Double(y)/100+overlap)*size.height))
            }
            ctx.addLine(to:CGPoint(x:size.width,y:edge));ctx.closePath();ctx.clip()
            ctx.draw(im,in:bounds)
            if part == .body {
                ctx.setBlendMode(.clear)
                // Adjacent leg masks share an edge. Clear that edge once,
                // without leaving fractional alpha on the stationary torso.
                ctx.setShouldAntialias(false)
                for leg in legs {ctx.addPath(leg.path(size,cap:false));ctx.fillPath()}
            }
        }
    }
}

// Extra motion at the rooftop stage is independent of the walking cycle.
// Each pose has a stationary support foot or a short flight with a landing.
private struct StagePose {
    var lean=0.0,nod=0.0,lift=0.0,kick=0.0
    init(_ sprite:TownSprite,_ time:Double) {
        if sprite.winged {lift=5+3*sin(time*2.7);return}
        guard sprite.performer else {return}
        let beat=time*2.45
        switch sprite.zone {
        case 0: // Graceful alternating balance and head tilt.
            lean=0.095*sin(beat);nod = -0.082*sin(beat+0.36);kick=sin(beat)
        case 1: // A short, springy heel click.
            let t=(time/1.58).truncatingRemainder(dividingBy:1)
            let flight=min(1,t/0.31)
            lift=4*22*flight*(1-flight);kick=lift/22
            lean=0.07*cos(beat);nod = -0.08*sin(2*beat)
        case 2: // Fan dance with a deep, slow bow.
            let bow=pow(max(0,sin(beat*0.7)),2)
            lean = -0.135*bow;nod = -0.085*bow+0.028*cos(beat)
        case 3: // Mechanical double take and toe tap.
            lean=0.09*tanh(3*sin(beat));nod=0.074*sin(beat*2);kick=sin(beat*2)
        default: // A floating astronomer.
            lift=13+8*sin(beat*0.8);lean=0.07*cos(beat*0.8);nod=0.058*sin(beat)
        }
    }
}

extension Game {
    func residentArt(_ sprite:TownSprite,_ x:Double,_ y:Double,_ direction:Double,_ age:Double,_ gait:Gait=Gait(),speaking:Bool=false) {
        let height=sprite.height,flip=direction<0
        if p.reduced {art(sprite.asset,x,y+height/2,height,1,0,flip);return}
        let im=paint.fetch(.art(sprite.asset)),scale=height/Double(im.height)
        let width=Double(im.width)*scale
        let pose=StagePose(sprite,age),beat=age*(sprite.large ? 1.6:sprite.small ? 3.3:2.1)
        let pace=gait.phase*2 * Double.pi,weight=gait.weight
        let size=CGSize(width:im.width,height:im.height)
        let ground=y+pose.lift
        let sway=0.012*sin(beat)+0.018*sin(pace)*weight+pose.lean
        let tilt=0.024*sin(beat-0.6)+pose.nod+(speaking ? 0.036*sin(beat*3):0)
        let bob=height*(0.002*sin(beat)+0.004*cos(2*pace)*weight-0.003)
        // Work in facing-right, foot-relative space. Transfer the weight at
        // the pelvis, then rotate the neck in the torso's local coordinate frame.
        let hip=Joint(0,height*(sprite.animal ? 0.25:0.17))
        func body(_ p:Joint)->Joint {hip+(p-hip).rotated(sway)+Joint(0,bob)}
        let spine=body(Joint(0,height/2))
        let neck=body(Joint((sprite.collar.x-0.5)*width,(1-sprite.collar.y)*height))
        let head=neck+(spine-neck).rotated(tilt)
        func place(_ part:ResidentPart,_ center:Joint,_ w:Double,_ h:Double,_ angle:Double) {
            send(.resident(sprite,part),x+direction*center.x,ground+center.y,w,h,1,direction*angle,flip)
        }

        for leg in sprite.legs {
            let frame=leg.frame(size)
            let socket=Joint((leg.socket-0.5)*width,(1-leg.top/100)*height)
            let joint=body(socket)
            // Diagonal legs move together, staggered slightly on the far side.
            let phase=(leg.rear ? 0.5:0)+(leg.far ? 0.57:0)
            let step=gait.foot(phase,sprite.stride,0.5,min(height*0.036,socket.y*0.31))*weight
            let kick=max(0,leg.rear ? -pose.kick:pose.kick)*(1-weight)
            let lever=max(height*0.19,socket.y+height*0.045)
            let pitch=atan2(step.x,lever)*(sprite.animal ? 0.76:0.58)+kick*(leg.rear ? -0.15:0.15)
            let lift=step.y+kick*min(5,socket.y*0.49)
            // Pin the top of each segment to the moving hip. Flex on the
            // swing and let the rounded end slide up behind the hem.
            let pivot=Joint(joint.x,socket.y+lift)
            let center=Joint((frame.midX-size.width/2)*scale,frame.midY*scale)
            let travel=min(height*(sprite.animal ? 0.006:0.013),(lever-socket.y)*abs(sin(pitch)))
            let at=pivot+(center-socket).rotated(pitch)+Joint(pitch<0 ? -travel:travel,0)
            place(leg.part,at,frame.width*scale,frame.height*scale,pitch)
        }
        place(.body,spine,width,height,sway)
        place(.head,head,width,height,sway+tilt)
    }

    func campTown(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let z=city.zone
        let prefix="camp\(z)",time=p.reduced ? 0:b.age
        sky(city.skyline,scroll/max(1,CityCamp.width-w))
        streetFronts(city,scroll,base,time)
        guard base > -115 else {return}
        for x in city.street.posts {
            let px=x-scroll
            art(prefix+"Post",px,base+75,155)
            light("haze",city.tint,px,base+(z==0 ? 146:113),110,0.51+0.14*sin(time*2+x))
        }
        for x in city.street.goods {
            art(prefix+"Goods",x-scroll,base+30,68,1,0,x>1300)
        }
        let tile=CityCamp.width/4,trim=[0.15,0.12,0.16,0.12,0.12][z]
        if base>0 {fill(mid,base/2-15,w,base,0x1c1834)}
        for i in 0..<4 {
            send(.art(city.skyline.path),(Double(i)+0.5)*tile-scroll,base-90+trim*180,tile+47,180)
        }
        if z==0 {concreteTags(scroll,base)}
    }

    private func streetFronts(_ city:CityCamp,_ scroll:Double,_ base:Double,_ time:Double) {
        let z=city.zone,tint=city.tint,neon=(z==1 || z==3)
        let houses=city.street.houses
        // The skyline scrolls behind the street. Buildings and their
        // walkable surfaces share the same world coordinates.
        cover(neon ? 0x0b133e:0x472d4d,neon ? 0.20:0.12)
        for house in houses {
            let x=house.x-scroll
            guard x+house.width/2>0,x-house.width/2<w,base+house.height>0 else {continue}
            light("haze",0x301436,x,base+4,house.width,0.8,0,0.14,false,false)
            send(.art(house.facade.asset),x,base+house.height/2,house.width,house.height,1,0,house.mirrored)
            let pulse=0.21+0.08*sin(time*1.7+house.x)
            light("haze",tint,x,base+house.height*0.27,house.height*0.55,pulse)
        }
        // Leave the river visible between the modern glass buildings.
        guard z != 0 && z != 1 else {return}
        let wire=neon ? 0x80c3f8:z==4 ? 0xc19b52:0x573742
        // Pin each cord to two roof finials. Interpolate their different
        // heights and let the lanterns swing around their suspension points.
        for (a,b) in zip(houses,houses.dropFirst()) {
            let left=a.hook(1),right=b.hook(-1)
            guard left.x-scroll<w,right.x-scroll>0 else {continue}
            let span=right.x-left.x,sag=min(36,span*0.095)
            func cord(_ t:Double)->Joint {
                left.toward(right,t)+Joint(-scroll,base-4*t*(1-t)*sag)
            }
            let segments=span>265 ? 10:6
            var last=cord(0)
            for i in 1...segments {
                let next=cord(Double(i)/Double(segments)),d=next-last
                send(.panel(4,4,0,wire,wire,-1),(last.x+next.x)/2,(last.y+next.y)/2,
                     hypot(d.x,d.y)+1,2.2,0.92,atan2(d.y,d.x))
                if i%2==1 {
                    let phase=left.x+Double(i)*0.83
                    let angle=p.reduced ? 0:0.105*sin(time*1.7+phase)
                    let center=next+Joint(0,-18).rotated(angle)
                    art("camp\(z)Lamp",center.x,center.y,38,1,angle)
                    light("haze",tint,center.x,center.y,61,0.43+0.1*sin(time*2+phase))
                }
                last=next
            }
        }
    }

    func campPeople(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let near=city.nearby(b.x,b.y),t=p.reduced ? 0:b.age
        for (i,npc) in city.people.enumerated() {
            let x=npc.foot.x-scroll,foot=npc.foot.y+base
            let height=npc.sprite.height,margin=max(78,height*0.68)
            guard x > -margin,x<w+margin,foot > -height-42,foot<h+23 else {continue}
            let phase=t+npc.phase
            let shadow=max(44,height*0.84)
            light("haze",0x21142f,x,foot+height/3,height,0.49,0,1,false,false)
            light("haze",0x190e30,x,foot,shadow,0.8,0,0.19,false,false)
            if near==i {light("ring",city.tint,x,foot+1,max(61,shadow*0.93),0.9,0,0.17)}
            residentArt(npc.sprite,x,foot+1,npc.direction,phase,npc.gait,speaking:city.speaking==i)
        }
    }

    func campMarkers(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let near=city.nearby(b.x,b.y)
        for (i,npc) in city.people.enumerated() {
            let x=npc.foot.x-scroll,foot=npc.foot.y+base
            let head=foot+npc.sprite.height+(npc.sprite.performer ? 21:0)
            guard x > -63,x<w+63,head > -84,foot<h+28 else {continue}
            if let q=p.contact(QuestNPC(city.zone,i),preferred:b.focusedHandIn),city.speaking != i {
                questMarker(q,x,head+30)
            } else if near==i && city.speaking==nil {
                let y=head+21+(p.reduced ? 0:3*sin(b.age*2.1))
                light("haze",0x12082e,x,y,45,1,0,1,false,false)
                symbol("ellipsis.bubble.fill",x,y,27,city.tint)
            }
        }
    }

    func engineerDialogue(in zone:Int)->String {
        guard let trial=p.nextTrial else {return tr("advance.retired")}
        if p.level<trial.level {
            return tr("advance.next",trial.tier+1,trial.level,advanceCamp(trial.zone))
        }
        if trial.zone != zone {return tr("advance.visit",advanceCamp(trial.zone))}
        let q=trial.quest
        return tr("advance.progress",Species.all[q.target!].name,trial.map,p.journal.progress(q),trial.count)
    }

    // Draw above the avatars but below menus. Keep the bubble inside the safe area
    // even when the camera reaches an edge or the speaker is on the highest roof.
    func campDialogue(_ city:CityCamp,avoiding prompts:[CGRect]=[]) {
        var placed=prompts
        if let npc=residentDialogue(city,avoiding:prompts) {placed.append(npc)}
        let base=145-b.camY
        townBubble(town.speech,p.displayName,b.x-b.cam,base+b.y,town.remaining,&placed)
        for visitor in town.guests {
            townBubble(visitor.speech,visitor.hero.name,visitor.x-b.cam,base+visitor.y,visitor.remaining,&placed)
        }
    }
    private func residentDialogue(_ city:CityCamp,avoiding prompts:[CGRect])->CGRect? {
        let idle=city.speaking==nil
        guard let i=city.speaking ?? (b.age<city.engineer.chatUntil && city.people.indices.contains(CityCamp.engineerIndex) ? CityCamp.engineerIndex:nil) else {return nil}
        let npc=city.people[i],x=npc.foot.x-b.cam,y=npc.foot.y+145-b.camY
        let clearance=max(npc.sprite.height,TownSprite.humanHeight)+(npc.sprite.performer ? 20:0)
        let by=(y+clearance+(idle ? 91:52)).clamped(245,464+hudRise)
        if idle && (x<0 || x>w || y+clearance>h-55 || y+clearance<60) {return nil}
        let text=idle ? tr("engineer.chat.\(city.engineer.chat)"):npc.sprite.engineer ? engineerDialogue(in:city.zone):
            tr(city.line==0 ? "camp.chat.\(city.zone).\(i)":"camp.tip.\(i)")
        let name=tr(npc.sprite.nameKey),lines=town.lines(text)
        let width=speechWidth(lines,name),height=63+Double(max(0,lines.count-1))*23
        let bx=x.clamped(inset+width/2+7,right-width/2-11)
        let proposed=rect(bx,min(by+(height-63)/2,497+hudRise-height/2),width,height)
        let frame=(campSidebar+prompts).contains(where:proposed.intersects) ? chatFrame(x,by,height,prompts,width:width):proposed
        speechPanel(name,lines,x,frame)
        return frame
    }
    // Measure the same cached text textures we actually draw at half scale.
    // Keep enough space for rounded corners and the pointer even for "!".
    func speechWidth(_ lines:[String],_ name:String?=nil)->Double {
        var width=name.map{Double(paint.fetch(.label($0,15,0x95422e,false)).width)/2} ?? 0
        for text in lines {
            width=max(width,Double(paint.fetch(.label(text,17,0x332343,false)).width)/2)
        }
        return min(332,max(80,ceil(width)+24))
    }
    private func speechPanel(_ name:String,_ lines:[String],_ anchor:Double,_ frame:CGRect) {
        let border=0x583747,bx=frame.midX
        let tail=anchor.clamped(frame.minX+26,frame.maxX-26)
        send(.panel(16,16,2,0xffe8c9,0xffe8c9,border),tail,frame.minY+2.5,16,16,1,.pi/4)
        box(bx,frame.midY,frame.width,frame.height,19,0xfffbec,0xffe8c9,border)
        label(name,bx,frame.maxY-18.5,15,0x95422e,false,frame.width-24)
        for (i,line) in lines.enumerated() {
            label(line,bx,frame.maxY-41.5-Double(i)*23,17,0x332343,false,frame.width-24)
        }
    }
    private var campSidebar:[CGRect] {
        var frames=[sidebarFrame(.duo),sidebarFrame(.quests)]
        if (p.watch?.remaining ?? 0)>0 {frames.append(sidebarFrame(.watch))}
        return frames
    }
    // Reserve the potion row, Party and quest shortcuts before placing the bubbles.
    // Only the labels move when speakers cross or stand at the same portal.
    func chatFrame(_ x:Double,_ y:Double,_ height:Double,_ placed:[CGRect],width:Double=332)->CGRect {
        let half=width/2,left=inset+half+7,limit=right-half-11
        let bx=x.clamped(left,limit)
        let by=min(438+hudRise-height/2,max(245,y+(height-63)/2))
        let baseline=by-height/2
        let potions=CGRect(x:right-325,y:0,width:325,height:min(bottom+68,103)+226)
        let obstacles=([potions]+campSidebar+placed).sorted{$0.minY<$1.minY}
        var centers=[bx]
        for r in obstacles {
            if r.maxY<baseline-10 {continue}
            if r.minX-half-6>=left {centers.append(r.minX-half-6)}
            if r.maxX+half+6<=limit {centers.append(r.maxX+half+6)}
        }
        var best=rect(bx,by,width,height),cost=Double.infinity
        for cx in centers {
            var candidate=rect(cx,by,width,height)
            for r in obstacles where candidate.intersects(r.insetBy(dx:-5,dy:-9)) {
                candidate.origin.y=r.maxY+10
            }
            guard candidate.maxY<=438+hudRise else {continue}
            let distance=abs(cx-bx)+candidate.minY-baseline
            if distance<cost {cost=distance;best=candidate}
            if cost==0 {break}
        }
        return best
    }
    private func townBubble(_ speech:TownSpeech?,_ name:String,_ x:Double,_ feet:Double,
                            _ remaining:Double,_ placed:inout [CGRect]) {
        guard let speech,x>0,x<w,feet+HeroPose.height>0,feet<h else {return}
        let y=feet+HeroPose.height+56
        if let text=speech.text {
            let lines=town.lines(text)
            guard !lines.isEmpty else {return}
            let height=63+Double(lines.count-1)*23
            let frame=chatFrame(x,y,height,placed,width:speechWidth(lines,name))
            placed.append(frame)
            speechPanel(name,lines,x,frame)
        } else if speech.motion==nil,let id=speech.emoji,let icon=CampSticker(rawValue:id),remaining>0 {
            // Both sides use the same four-second lease from the camp. Face
            // motions are handled by headLayers and never get an overhead badge.
            let age=max(0,CampSticker.duration-remaining)
            let center=min(425+hudRise,y-5)
            stickerBurst(icon,x,center,72,age)
            placed.append(rect(x,center,70,70))
        }
    }
}
