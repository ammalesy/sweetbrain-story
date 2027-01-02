import Foundation

// A camp belongs to the first field of its zone, from either direction.
// The saved origin identifies which of the two doors to stand at on resume.
struct CampVisit:Codable,Equatable {
    let origin:Int
    let viaGate:Bool

    func firstMap(saved:Int)->Int? {
        // Previous versions also saved atlas detours and, when walking
        // backwards, the lower field number. Only restore physical visits.
        let first=max(origin,saved)
        guard viaGate,abs(saved-origin)<=1,(first-1)%10==0 else {return nil}
        return first
    }
}

struct TownSprite:Hashable {
    let zone:Int,role:Int
    // The mountain guide retains the original costume cut and rig.
    var mountainGuide=false
    var cityHuman:Bool {(zone==2 || zone==3) && !animal && !mountainGuide}
    static let humanHeight=HeroPose.height
    static let headFraction=49.0/humanHeight
    // The animal rigs and their footholds were authored at these sizes.
    static let animalHeight=122.0
    static let engineerRole=8 // Role 7 belongs to field travellers.
    var engineer:Bool {role==Self.engineerRole}
    static let tourists=[TownSprite(zone:0,role:9),TownSprite(zone:0,role:10)]
    static let canalTourists=[TownSprite(zone:1,role:9),TownSprite(zone:1,role:10)]
    var asset:String {
        if zone==1 && (9...10).contains(role) {return "neonTourist\(role-9)"}
        if zone==0 && (9...10).contains(role) {return "riverTourist\(role-9)"}
        if engineer {return zone==2 ? "jpEngineer":"engineer"}
        return "resident\(zone)_\(role)"
    }
    var nameKey:String {engineer ? "advance.name":"camp.local.\(zone).\(role)"}
    var animal:Bool {role==5 || role==((zone==2 || zone==4) ? 1:2)}
    var large:Bool {animal && (zone==0 || (zone==1 && role==2))}
    var small:Bool {animal && !large}
    var performer:Bool {role==4}
    var winged:Bool {zone==4 && animal}
    var height:Double {animal ? Self.animalHeight*(small ? 0.5:1):Self.humanHeight}
    var stride:Double {height*(large ? 0.29:small ? 0.32:0.21)}
}

struct Resident {
    let sprite:TownSprite
    let home:Joint
    let radius,phase:Double
    var foot:Joint
    var gait=Gait()
    var direction = 1.0

    init(_ zone:Int,_ role:Int,_ anchor:Joint,_ radius:Double) {
        sprite=TownSprite(zone:zone,role:role)
        home=anchor;self.radius=radius
        phase=Double(role*5+zone)*1.31
        foot=anchor;direction=anchor.x>430 ? -1:1
    }
    mutating func tick(_ dt:Double,_ age:Double,_ player:Joint,_ reduced:Bool) {
        let near=abs(foot.x-player.x)<146 && abs(foot.y-player.y)<68
        let next=near || reduced ? foot.x:home.x+radius*(sin(age*0.71+phase)*1.26).clamped(-1,1)
        let speed=sprite.large ? 31.0:sprite.small ? 27.0:39.0
        let dx=(next-foot.x).clamped(-speed*dt,speed*dt)
        foot=foot+Joint(dx,0)
        if abs(dx)>0.001 {direction=dx>0 ? 1:-1}
        else if near && abs(foot.x-player.x)>8 {direction=player.x>foot.x ? 1:-1}
        gait.advance(abs(dx),sprite.stride,dt)
    }
}

// Facade coordinates are pixels measured from the top left of each PNG.
// A roof edge runs from left to right (exclusive) on a row of solid trim.
struct CampStreet {
    struct Facade {
        let asset:String,size:Joint,hook:Joint
        let edges:[(left:Double,right:Double,row:Double)]
    }
    struct Building {
        let facade:Facade,x,height,bottom:Double
        let mirrored:Bool
        let surfaces:[Ledge]
        var scale:Double {height/facade.size.y}
        let width:Double

        init(_ facade:Facade,_ x:Double,_ height:Double,_ mirrored:Bool=false,bottom:Double=0,span:Double?=nil) {
            self.facade=facade;self.x=x;self.height=height;self.mirrored=mirrored
            self.bottom=bottom
            let scale=height/facade.size.y
            // Only the retaining walls and supported decks vary in length.
            width=span ?? facade.size.x*scale
            let scaleX=span.map{$0/facade.size.x} ?? scale
            // Mirroring also moves off-centre balconies and station roofs.
            surfaces=facade.edges.map {edge in
                let offset=(edge.left+edge.right-facade.size.x)*scaleX/2
                return Ledge(x:x+(mirrored ? -offset:offset),y:bottom+height-edge.row*scale,
                             w:(edge.right-edge.left)*scaleX)
            }
        }
        func hook(_ side:Double)->Joint {
            Joint(x+side*(width/2-facade.hook.x*scale),bottom+height-facade.hook.y*scale)
        }
        func perch(_ level:Int)->Joint {
            let floor=surfaces[level]
            return Joint(floor.x,floor.y)
        }
    }

    let houses:[Building]
    let posts,goods:[Double]
    let spots:[(home:Joint,radius:Double)]

    init(_ zone:Int) {
        func facade(_ kind:Int,_ w:Double,_ h:Double,_ hook:Joint,_ edges:[(Double,Double,Double)])->Facade {
            Facade(asset:"camp\(zone)House\(kind)",size:Joint(w,h),hook:hook,edges:edges)
        }
        switch zone {
        case 0:
            let store=facade(0,614,500,Joint(54,24),[(39,550,207),(42,556,22)])
            let center=facade(1,625,564,Joint(58,63),[(40,560,347),(40,560,207),(41,561,67)])
            let kiosk=facade(2,618,536,Joint(63,24),[(37,556,175),(43,552,20)])
            // Match the height of the riverside houses, keeping the two
            // real balcony lips reachable separately and the alleys clear.
            let pier=Building(center,268,438),hall=Building(center,2240,444)
            houses=[pier,Building(store,786,306),Building(kiosk,1254,336),
                    Building(store,1710,300,true),hall,Building(kiosk,2801,330)]
            posts=[552,1017,1487,1945,2547,3094]
            goods=[]
            spots=[(Joint(682,0),56),(pier.perch(0),48),(Joint(1160,0),28),
                   (Joint(1644,0),52),(hall.perch(0),32),(Joint(2244,0),28),(Joint(1980,0),54)]
        case 1:
            // Residential lane, drone shops and a shared rail terminal.
            typealias S=Siam2126
            let flats=Building(S.condo,798,495,true),arcade=Building(S.arcade,1315,344)
            let station=Building(S.station,2310,498)
            houses=[Building(S.home,272,344),flats,arcade,Building(S.craft,1810,342,true),
                    station,Building(S.metro,2842,350,true)]
            posts=[532,1046,1560,2066,2558,3108]
            goods=[]
            spots=[(Joint(695,0),48),(flats.perch(0),46),(Joint(1220,0),32),
                   (Joint(1720,0),47),(station.perch(1),33),(arcade.perch(0),39),(Joint(2340,0),48)]
        case 2,3:
            // Office block, apartment lane, yakiniku and the subway entrance.
            typealias J=JapanStreet
            let high=3*J.storey,low=2*J.storey
            func block(_ facade:Facade,_ x:Double,_ height:Double,_ mirror:Bool=false)->Building {
                Building(J.facade(facade,future:zone==3),x,height,mirror)
            }
            let office=block(J.office,184,high),tower=block(J.west,500,high)
            let flats=block(J.flats,874,high),east=block(J.east,1175,high)
            let home=block(J.oak,1585,low),neighbor=block(J.oak,2057,low,true)
            houses=[office,tower,flats,east,home,neighbor,block(J.grill,2495,181),block(J.metro,2900,181)]
            posts=[]
            goods=[]
            spots=[(Joint(640,0),52),(flats.perch(1),57),(Joint(955,0),52),
                   (Joint(1520,0),54),(tower.perch(2),32),(Joint(1240,0),48),(Joint(2410,0),51)]
        default:
            let middle=CityCamp.width/2
            let west=Building(SkyCitadel.hall(0),middle-1332,426)
            let east=Building(SkyCitadel.hall(2),middle+850,446)
            houses=[west,Building(SkyCitadel.palace,middle,646),east,
                    Building(SkyCitadel.hall(0),middle+1332,426,true)]
            posts=[];goods=[]
            spots=[(Joint(550,0),53),(east.perch(1),19),(Joint(1130,0),50),
                   (Joint(1737,0),49),(west.perch(1),32),(west.perch(0),49),(Joint(2450,0),52)]
        }
    }
}

// Patrol the street between the two ends of town, independent of roof ledges.
struct EngineerMotion {
    var wait=4.3
    var east=true
    var chat=Int.random(in:0..<4),nextChat=2.5,chatUntil=0.0
    mutating func move(_ r:inout Resident,_ dt:Double,_ age:Double,_ hero:Joint,_ talking:Bool,_ guiding:Bool) {
        if age>=nextChat && !talking {
            chat=(chat+Int.random(in:1...3))%4
            chatUntil=age+4.2;nextChat=age+Double.random(in:8...12)
        }
        let near=abs(hero.x-r.foot.x)<125 && abs(hero.y-r.foot.y)<54
        if talking || guiding || wait>0 || near {
            if near && abs(hero.x-r.foot.x)>8 {r.direction=hero.x>r.foot.x ? 1:-1}
            wait=max(0,wait-dt)
            r.gait.advance(0,r.sprite.stride,dt)
            return
        }
        let target=east ? CityCamp.width-115:115
        let dx=target-r.foot.x
        let step=dx.clamped(-91*dt,91*dt)
        r.direction=east ? 1:-1
        r.foot=Joint(r.foot.x+step,0)
        r.gait.advance(abs(step),r.sprite.stride,dt)
        if step==dx {east.toggle();wait=0.32}
    }
}

final class CityCamp {
    var qa:QualityAssurance
    var engineer=EngineerMotion()
    static let engineerIndex=7
    static let width=3150.0
    let top:Double
    let zone:Int
    let visit:CampVisit
    let ledges:[Ledge]
    let street:CampStreet
    let gates:[Gate]
    let skyline:Stage
    let tint:Int
    var people:[Resident]
    var stoneRain:CampStoneRain?
    var checkedQuestCount = -1
    var speaking:Int?
    var line=0
    var until=0.0

    init(_ stage:Stage,_ visit:CampVisit) {
        self.visit=visit
        let z=stage.zone
        qa=QualityAssurance(zone:z)
        zone=z;skyline=Stage(z*10+1)
        tint=[0xffca63,0x5affff,0xffb8ca,0xff94ed,0x9aeaff][z]
        var exits=[Gate(to:stage.id,foot:Joint(Self.width-403,0))]
        if z>0 {exits.append(Gate(to:stage.id-1,foot:Joint(322,0)))}
        gates=exits
        let street=CampStreet(z)
        self.street=street
        ledges=street.houses.flatMap(\.surfaces)
        top=max(580,ledges.map(\.y).max() ?? 0)
        people=street.spots.enumerated().map { Resident(z,$0.offset,$0.element.home,$0.element.radius) }
        // Keep the seven local quest chains at their original indices.
        if z==0 || z==2 {
            people.append(Resident(z,TownSprite.engineerRole,Joint(z==0 ? 424:1940,0),12))
        }
    }
    func nearby(_ x:Double,_ y:Double)->Int? {
        var nearest:Int?,distance=146.0
        for (i,npc) in people.enumerated() where abs(npc.foot.y-y)<68 {
            let dx=abs(npc.foot.x-x)
            if dx<distance {nearest=i;distance=dx}
        }
        return nearest
    }
    func speak(_ index:Int,_ age:Double) {
        line=speaking==index ? (line+1)%2:0
        speaking=index;until=age+6
    }
    func tick(_ dt:Double,_ age:Double,_ hero:Joint,_ reduced:Bool,guiding:Bool=false) {
        qa.tick(dt,age,hero,reduced)
        for i in people.indices {
            if people[i].sprite.engineer {
                if reduced {
                    people[i].gait=Gait()
                } else {engineer.move(&people[i],dt,age,hero,speaking==i,guiding)}
            }else {people[i].tick(dt,age,hero,reduced)}
        }
        if age>=until || nearby(hero.x,hero.y) != speaking {speaking=nil}
    }
}

extension Battle {
    var worldWidth:Double {raid != nil ? WorldFight.width : (camp == nil ? stage.width:CityCamp.width)}
    func arrive(from origin:Int) {
        if let entry=gates.first(where:{$0.to==origin}) {
            x=entry.foot.x;y=entry.foot.y
            face=x<worldWidth/2 ? 1:-1
            cam=FieldCamera.left(at:x,velocity:0,viewWidth:viewWidth,worldWidth:worldWidth)
            camY=(y-71).clamped(0,Stage.ceiling-150)
        }
    }
}
