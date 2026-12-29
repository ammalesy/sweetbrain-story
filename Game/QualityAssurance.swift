import Foundation
import CoreGraphics

// Lives outside the indexed quest chains. A saved giver or Engineer address
// must continue to refer to the same resident when a camp gains a daily NPC.
struct QualityAssurance {
    static let name="Quality Assurance"
    static let radius=36.0,reach=146.0
    let home:Double
    private(set) var x:Double
    private(set) var direction = -1.0
    private(set) var gait=Gait()
    private(set) var blinking=false
    private var east=false,rest=2.8,speed=0.0
    private var nextBlink=2.2,openEyes=0.0,blinkIndex=0
    private static let blinkIntervals=[3.7,2.9,4.6,3.2,5.1]

    init(zone:Int) {
        home=[2460.0,2135,2155,2100,2110][zone]
        x=home
        nextBlink+=Double(zone)*0.34
    }

    func isNear(_ player:Joint)->Bool {abs(x-player.x)<Self.reach && abs(player.y)<68}
    var plate:CGRect {WorldPlate.npc(Joint(x,0),162)}

    mutating func tick(_ dt:Double,_ age:Double,_ player:Joint,_ reduced:Bool) {
        let near=isNear(player)
        if near && abs(x-player.x)>8 {direction=player.x>x ? 1:-1}
        if reduced {speed=0;gait=Gait();blinking=false;return}
        if age>=nextBlink {
            openEyes=age+0.125
            nextBlink=age+Self.blinkIntervals[blinkIndex]
            blinkIndex=(blinkIndex+1)%Self.blinkIntervals.count
        }
        blinking=age<openEyes
        if near || rest>0 {
            if !near {rest=max(0,rest-dt)}
            speed=0
            gait.advance(0,Self.radius,dt)
            return
        }
        // The center-to-end trip is one full stride, so both feet settle at
        // neutral before the next turn. Pause the route while the player visits.
        direction=east ? 1:-1
        let destination=home+direction*Self.radius
        let distance=abs(destination-x)
        speed=min(36,speed+155*dt,sqrt(2*155*distance))
        let travel=min(distance,speed*dt)
        gait.advance(travel,Self.radius,dt)
        if travel==distance {
            x=destination;east.toggle();rest=east ? 3.5:4.4;speed=0
        } else {x+=direction*travel}
    }
}

// Top-left coordinates on the 1254 px transparent sheet. Both faces share
// the same registration, so a blink never shifts the glasses or hairstyle.
enum QAPart:CaseIterable {
    case head,blink,coat,nearLeg,farLeg
    var bounds:CGRect {
        switch self {
        case .head:return CGRect(x:38,y:34,width:570,height:532)
        case .blink:return CGRect(x:638,y:34,width:570,height:532)
        case .coat:return CGRect(x:45,y:608,width:561,height:611)
        case .nearLeg:return CGRect(x:950,y:678,width:261,height:536)
        case .farLeg:return CGRect(x:649,y:678,width:244,height:536)
        }
    }
}

extension CityCamp {
    // Keep the NPC name readable when the Engineer walks through her route.
    var qaPlate:CGRect {
        let plate=qa.plate
        if people.indices.contains(Self.engineerIndex) {
            let engineer=people[Self.engineerIndex]
            if plate.intersects(engineer.sprite.nameplate(at:engineer.foot).insetBy(dx:-3,dy:0)) {
                return plate.offsetBy(dx:0,dy:-28*WorldPlate.scale)
            }
        }
        return plate
    }
}

extension Game {
    func qualityAssurance(_ npc:QualityAssurance,_ scroll:Double,_ base:Double) {
        let x=npc.x-scroll,height=TownSprite.humanHeight
        guard x > -90,x<w+90,base > -height-58,base<h+28 else {return}
        if b.screen == .field,b.nearQA,!b.cardDrops.requiresClose {
            button(.daily(.meetQA),x,base+height*0.59,100,height+72)
        }
        light("haze",0x21142f,x,base+height/3,height,0.49,0,1,false,false)
        light("haze",0x190e30,x,base,80,0.8,0,0.19,false,false)
        if b.nearQA {light("ring",0xbc68ff,x,base+1,86,0.96,0,0.18)}

        let dir=npc.direction,scale=height/108
        let t=p.reduced ? 0:b.age,walk=npc.gait.weight
        let phase=npc.gait.phase*2 * Double.pi
        let breath=sin(t*1.89),shift=sin(t*1.1)*(1-walk)
        let lean=0.015*shift+walk*(0.012*sin(phase)-0.034)
        let rise=0.54*breath+walk*(0.85*cos(2*phase)-0.35)
        let hips=Joint(0.73*shift,26+rise)
        func place(_ part:QAPart,_ offset:Joint,_ size:Double,_ rotation:Double) {
            let frame=part.bounds
            send(.qa(part),x+dir*scale*offset.x,base+scale*offset.y,
                 size*scale*frame.width/frame.height,size*scale,1,dir*rotation,dir<0)
        }
        // Solve from the planted ankle toward the hip. The upper end of each
        // leg stays tucked behind the coat through both the swing and contact.
        for far in [true,false] {
            let step=npc.gait.foot(far ? 0.75:0.25,QualityAssurance.radius,0.5,4.2)*walk
            let socket=hips+Joint(far ? 5:-5,0)
            let ankle=Joint(far ? 6:-7,4.2)+step
            let angle=atan2(ankle.x-socket.x,socket.y-ankle.y)
            let settle=abs(sin(angle))*4.3
            let center=ankle+Joint(far ? -0.4:1,11.3).rotated(angle)+Joint(0,settle)
            place(far ? .farLeg:.nearLeg,center,31,angle)
        }
        let neck=hips+Joint(0.7,36.5).rotated(lean)
        let nod=0.028*sin(t*1.57)+0.026*shift+0.026*walk*sin(phase-0.5)
        place(.coat,hips+Joint(0,16.7).rotated(lean),44.5,lean)
        place(npc.blinking ? .blink:.head,neck+Joint(-1,20.4).rotated(lean+nod),51,lean+nod)
    }
}
