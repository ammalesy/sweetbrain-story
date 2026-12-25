import Foundation
import CoreGraphics

enum ResidentPart:Hashable {case head,body,rear,front}

extension TownSprite {
    // Artist coordinates are percentages from the image's upper left.
    // Pivot at the collar, not the centre of a hat, trunk or tail.
    private static let collars=[
        [(60,45),(58,46),(48,50),(60,43),(57,51),(52,42),(56,49),(60,45)],
        [(56,46),(58,45),(51,49),(57,45),(55,49),(61,50),(56,50),(57,46)],
        [(60,47),(50,56),(53,47),(58,46),(54,46),(50,48),(57,48),(60,46)],
        [(56,46),(57,46),(62,60),(56,46),(54,51),(64,56),(58,47),(54,47)],
        [(62,45),(62,53),(60,46),(56,47),(57,51),(65,50),(56,49),(58,45)]
    ]
    var collar:Joint {
        let (x,y)=Self.collars[zone][role]
        return Joint(Double(x)/100,Double(y)/100)
    }
    // Follow ears, chins and scarves. Keep the tail and wings with the body.
    private var neckline:[(Int,Int)] {
        switch (zone,role) {
        case (0,2):return [(0,0),(16,0),(16,38),(37,53),(45,58),(49,50),(58,55),(100,59)]
        case (0,5):return [(0,0),(25,0),(25,38),(43,43),(49,39),(57,46),(100,49)]
        case (1,2):return [(0,0),(10,0),(10,36),(19,50),(39,62),(49,52),(63,58),(100,59)]
        case (1,5):return [(0,0),(37,0),(37,46),(55,50),(69,55),(100,55)]
        case (2,1):return [(0,0),(36,0),(36,46),(47,55),(69,61),(100,61)]
        case (2,5):return [(0,0),(37,0),(37,38),(50,48),(78,55),(100,48)]
        case (3,2):return [(0,0),(32,0),(32,54),(53,63),(100,65)]
        case (3,5):return [(0,0),(45,0),(45,53),(65,60),(100,61)]
        case (4,1):return [(0,0),(29,0),(29,27),(45,33),(47,49),(77,57),(100,57)]
        case (4,5):return [(0,43),(49,46),(78,53),(100,44)]
        case (0,4):return [(0,55),(40,54),(54,50),(74,52),(100,52)]
        case (2,4):return [(0,51),(45,50),(54,46),(71,47),(100,47)]
        case (3,4):return [(0,56),(39,55),(52,50),(72,52),(100,55)]
        default:
            let (x,y)=Self.collars[zone][role]
            return [(0,y-3),(x-14,y-3),(x,y),(x+16,y+1),(100,y)]
        }
    }

    static let hemOverlap=4
    func layer(_ part:ResidentPart,from im:CGImage)->CGImage {
        let w=im.width,h=im.height,leg=Int(Double(h)*ankle),cut=Int(Double(w)*split)
        switch part {
        case .rear:return im.cropping(to:CGRect(x:0,y:h-leg,width:cut,height:leg))!
        case .front:return im.cropping(to:CGRect(x:cut,y:h-leg,width:w-cut,height:leg))!
        case .body,.head:
            // Split only once per zone in the texture cache. A small underlap
            // beneath the collar keeps the joint closed when the head turns.
            let width=Double(w),height=Double(h),upper=Double(h-leg+Self.hemOverlap)
            return canvas(width,upper,1) {ctx,_ in
                let edge=part == .head ? upper:0
                ctx.move(to:CGPoint(x:0,y:edge))
                for (x,y) in neckline {
                    let overlap=part == .body && y>0 ? 0.026*height:0
                    ctx.addLine(to:CGPoint(x:Double(x)*width/100,y:upper-Double(y)*height/100+overlap))
                }
                ctx.addLine(to:CGPoint(x:width,y:edge))
                ctx.closePath();ctx.clip()
                ctx.draw(im,in:CGRect(x:0,y:upper-height,width:width,height:height))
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
            lean=0.105*sin(beat);nod = -0.14*sin(beat+0.36);kick=sin(beat)
        case 1: // A short, springy heel click.
            let t=(time/1.58).truncatingRemainder(dividingBy:1)
            let flight=min(1,t/0.31)
            lift=4*22*flight*(1-flight);kick=lift/22
            lean=0.07*cos(beat);nod = -0.08*sin(2*beat)
        case 2: // Fan dance with a deep, slow bow.
            let bow=pow(max(0,sin(beat*0.7)),2)
            lean = -0.18*bow;nod = -0.14*bow+0.045*cos(beat)
        case 3: // Mechanical double take and toe tap.
            lean=0.09*tanh(3*sin(beat));nod=0.12*sin(beat*2);kick=sin(beat*2)
        default: // A floating astronomer.
            lift=13+8*sin(beat*0.8);lean=0.07*cos(beat*0.8);nod=0.08*sin(beat)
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
        let ankle=Double(Int(Double(im.height)*sprite.ankle))*scale
        let split=Double(Int(Double(im.width)*sprite.split))*scale
        let ground=y+pose.lift
        func leg(_ piece:ResidentPart,_ left:Double,_ length:Double,_ offset:Double) {
            let step=gait.foot(offset,sprite.stride,0.5,ankle*0.29)*weight
            let kick=max(0,piece == .front ? pose.kick:-pose.kick)*(1-weight)
            let center=left+length/2-width/2
            let shift=step.x*0.62+kick*(piece == .front ? 3:-3)
            let turn=direction*(step.y/ankle*0.18+kick*0.19)
            send(.resident(sprite,piece),x+direction*(center+shift),ground+ankle/2+step.y+kick*ankle*0.54,length,ankle,1,turn,flip)
        }
        leg(.rear,0,split,0.5)
        leg(.front,split,width-split,0)
        let trunk=height-ankle+Double(TownSprite.hemOverlap)*scale
        let sway=direction*(0.014*sin(beat)+0.021*sin(pace)*weight+pose.lean)
        let tilt=direction*(0.032*sin(beat+0.9)+pose.nod+(speaking ? 0.057*sin(beat*3):0))
        let bob=height*(0.003*sin(beat)+0.004*cos(2*pace)*weight-0.004)
        let hip=Joint(x,ground+ankle+bob)
        let center=hip+Joint(0,height-ankle-trunk/2).rotated(sway)
        let pivot=hip+Joint(direction*(sprite.collar.x-0.5)*width,height*(1-sprite.collar.y)-ankle).rotated(sway)
        let head=pivot+(center-pivot).rotated(tilt)
        send(.resident(sprite,.body),center.x,center.y,width,trunk,1,sway,flip)
        send(.resident(sprite,.head),head.x,head.y,width,trunk,1,sway+tilt,flip)
    }

    func campTown(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let z=city.zone,theme=city.skyline.theme
        let prefix="camp\(z)",time=p.reduced ? 0:b.age
        let tint=city.tint,neon=(z==1 || z==3)
        sky(city.skyline,scroll/max(1,CityCamp.width-w))
        // Distant roofs move more slowly than the walkable shop fronts.
        let distance=scroll*0.72
        for (i,pos) in [24.0,504,1128,1650,2072,2620].enumerated() {
            let x=pos-distance,height=Double([218,276,203,312,245,325][i])
            if x < -230 || x>w+230 {continue}
            art(prefix+"House\((i+z)%3)",x,145-b.camY*0.65+height*0.5+26,height,0.72,0,i%2==0)
        }
        fill(mid,300,w,h,neon ? 0x0b133e:0x473354,neon ? 0.20:0.14)

        func building(_ kind:Int,_ x:Double,_ y:Double,_ height:Double,_ flipped:Bool=false) {
            let px=x-scroll,feet=base+y-4
            guard px >= -height,px<=w+height,feet+height>0,feet<h else {return}
            art(prefix+"House\(kind)",px,feet+height*0.5,height,1,0,flipped)
            let pulse=0.21+0.08*sin(time*1.7+x)
            light("haze",tint,px,feet+height*0.27,height*0.55,pulse)
            if kind==1 {
                let y=feet+height*[0.87,0.70,0.81,0.65,0.88][z]
                light("star",tint,px,y,32,pulse*2,time*0.63)
            }
        }
        let low=city.ledges[0].y
        let shop=TownSprite.humanHeight*2.48,hall=TownSprite.humanHeight*3.95
        building(0,city.ledges[0].x,0,shop)
        building(1,city.ledges[1].x,0,hall)
        building(2,1420,0,shop*1.13)
        building(0,1810,0,shop,true)
        building(1,2325,0,hall,true)
        building(2,2785,0,shop*1.03,true)
        // Rooftop shops, towers and a lookout on each town's upper route.
        let upper=city.rooftops
        for (index,slot) in upper.enumerated() {
            let platform=city.ledges[slot]
            let style=[[0,2,0],[2,0,2],[0,0,2],[0,2,0],[2,0,2]][z][index]
            building(style,platform.x,platform.y,min(shop,platform.w*(style==0 ? 0.70:0.82)),index==1)
        }

        // Garlands are anchored to the roofs. Only the hanging lanterns sway.
        let wire=neon ? 0x80c3f8:0x573742
        for (left,right,y) in [(10.0,775.0,low*2.35),(1050,2192,low*2.95),(2480,3160,low*2.42)] {
            if left-scroll>w || right-scroll<0 {continue}
            let step=(right-left)/10
            func line(_ t:Double)->Double {base+y-4*t*(1-t)*56}
            for n in 1...10 {
                let t=Double(n)/10,x=left+Double(n)*step-scroll
                let high=line(t),prev=line(t-0.1)
                send(.panel(4,4,0,wire,wire,-1),x-step/2,(high+prev)/2,hypot(step,high-prev)+1,2.7,0.89,atan2(high-prev,step))
                if n%2==1 {
                    let d=Double(n)*6.77+left,spin=p.reduced ? 0:0.115*sin(time*1.66+d)
                    let px=x+sin(spin)*26
                    art(prefix+"Lamp",px,high-25,53,1,spin)
                    light("haze",tint,px,high-28,77,0.39+0.15*sin(time*2.3+d))
                }
            }
        }
        for (i,l) in city.ledges.enumerated() {
            let x=l.x-scroll,y=base+l.y
            guard abs(x-mid)<mid+l.w/2+50,y > -70,y<h+71 else {continue}
            if i<2 || (upper.contains(i) && z != 4) {
                // Thin supports keep the street open. Other shelves float free.
                for side in [-1.0,1] {
                    let column=x+side*l.w*0.39,span=low-14
                    fill(column,y-span/2-9,13,span,neon ? 0x132344:0x472c34)
                    fill(column-2,y-span/2-9,4,span,neon ? tint:0xb98453,0.78)
                    fill(column,y-span-3,21,11,0x362c4b)
                    fill(column,y-span,19,3,tint,0.92)
                }
            }
            let depth=min(low-TownSprite.humanHeight,l.w*0.126)
            send(.art(prefix+"Bridge"),x,y-depth*0.5+5,l.w+7,depth)
            let outer=i%2==0 ? -1.0:1.0
            if i<2 || i%3==0 {
                art(prefix+"Goods",x+outer*l.w*0.32,y+24,52,1,0,i%2==1)
            } else {
                let post=x+outer*l.w*0.34
                art(prefix+"Post",post,y+41,84)
                light("haze",tint,post,y+61,74,0.32+0.13*cos(time*2+l.x*0.02))
            }
            if neon || z==4 {
                let pulse=0.36+0.22*sin(time*2+Double(i))
                light("haze",tint,x,y-28,l.w*0.86,pulse,0,0.12)
            }
        }
        if base > -115 {
            for x in [177.0,686,1109,1625,2095,2606,2982] {
                let px=x-scroll
                art(prefix+"Post",px,base+75,155)
                light("haze",tint,px,base+113,110,0.51+0.14*sin(time*2+x))
            }
            for x in [261.0,1007,1506,1720,2243,3067] {
                art(prefix+"Goods",x-scroll,base+30,68,1,0,x>1300)
            }
            let tile=CityCamp.width/4,trim=[0.15,0.12,0.16,0.12,0.12][z]
            if base>0 {fill(mid,base/2-15,w,base,0x1c1834)}
            for i in 0..<4 {
                send(.art("path\(theme)"),(Double(i)+0.5)*tile-scroll,base-90+trim*180,tile+47,180)
            }
        }
    }

    func campPeople(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let near=city.nearby(b.x,b.y),t=p.reduced ? 0:b.age
        for (i,npc) in city.people.enumerated() {
            let x=npc.foot.x-scroll,foot=npc.foot.y+base
            let height=npc.sprite.height,margin=max(78,height*0.68)
            guard x > -margin,x<w+margin,foot > -height-42,foot<623 else {continue}
            let phase=t+npc.phase
            let shadow=max(44,height*0.84)
            light("haze",0x21142f,x,foot+height/3,height,0.49,0,1,false,false)
            light("haze",0x190e30,x,foot,shadow,0.8,0,0.19,false,false)
            if near==i {light("ring",city.tint,x,foot+1,max(61,shadow*0.93),0.9,0,0.17)}
            residentArt(npc.sprite,x,foot+1,npc.direction,phase,npc.gait,speaking:city.speaking==i)
            if abs(b.x-npc.foot.x)>101 || abs(b.y-npc.foot.y)>60 {
                let nameY=foot-14
                box(x,nameY,92,23,10,0x262f49,0x131832,city.tint,0.94)
                label("NPC  "+tr(npc.sprite.nameKey),x,nameY,14,city.tint,false,83)
            }
            if near==i && city.speaking==nil {
                let y=foot+height+20+(npc.sprite.performer ? 23:0)+3*sin(phase*2.1)
                light("haze",0x12082e,x,y,45,1,0,1,false,false)
                symbol("ellipsis.bubble.fill",x,y,27,city.tint)
            }
        }
    }

    // Draw above the avatars but below menus. Keep the bubble inside the safe area
    // even when the camera reaches an edge or the speaker is on the highest roof.
    func campDialogue(_ city:CityCamp) {
        guard let i=city.speaking else {return}
        let npc=city.people[i],x=npc.foot.x-b.cam,y=npc.foot.y+145-b.camY
        let bx=x.clamped(inset+173,right-177)
        let clearance=max(npc.sprite.height,TownSprite.humanHeight)+(npc.sprite.performer ? 20:0)
        let by=(y+clearance+52).clamped(245,464)
        let key=city.line==0 ? "camp.chat.\(city.zone).\(i)":"camp.tip.\(i)"
        let border=0x583747
        send(.panel(16,16,2,0xffe8c9,0xffe8c9,border),x.clamped(bx-140,bx+140),by-29,16,16,1,.pi/4)
        box(bx,by,332,63,19,0xfffbec,0xffe8c9,border)
        label(tr(npc.sprite.nameKey),bx,by+13,15,0x95422e)
        label(tr(key),bx,by-10,17,0x332343,false,308)
    }
}
