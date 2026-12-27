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
    // Rig height excludes the hair and headpiece. Compare full silhouettes.
    static let humanHeight=HeroPose.height+14
    static let engineerRole=8 // Role 7 belongs to field travellers.
    var engineer:Bool {role==Self.engineerRole}
    var asset:String {engineer ? "engineer":"resident\(zone)_\(role)"}
    var nameKey:String {engineer ? "advance.name":"camp.local.\(zone).\(role)"}
    var animal:Bool {role==5 || role==((zone==2 || zone==4) ? 1:2)}
    var large:Bool {animal && (zone==0 || (zone==1 && role==2))}
    var small:Bool {animal && !large}
    var performer:Bool {role==4}
    var winged:Bool {zone==4 && animal}
    var height:Double {Self.humanHeight*(small ? 0.5:1)}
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
        let facade:Facade,x,height:Double
        let mirrored:Bool
        let surfaces:[Ledge]
        var scale:Double {height/facade.size.y}
        var width:Double {facade.size.x*scale}

        init(_ facade:Facade,_ x:Double,_ height:Double,_ mirrored:Bool=false) {
            self.facade=facade;self.x=x;self.height=height;self.mirrored=mirrored
            let scale=height/facade.size.y
            // Mirroring also moves off-centre balconies and station roofs.
            surfaces=facade.edges.map {edge in
                let offset=(edge.left+edge.right-facade.size.x)*scale/2
                return Ledge(x:x+(mirrored ? -offset:offset),y:height-edge.row*scale,
                             w:(edge.right-edge.left)*scale)
            }
        }
        func hook(_ side:Double)->Joint {
            Joint(x+side*(facade.size.x/2-facade.hook.x)*scale,height-facade.hook.y*scale)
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
            let stall=facade(0,516,419,Joint(108,81),[(76,440,225),(118,398,82)])
            let house=facade(1,849,695,Joint(115,148),[(62,787,452),(76,773,261),(255,594,84)])
            let pavilion=facade(2,561,565,Joint(160,179),[(31,530,318),(174,387,184)])
            let pier=Building(house,281,434),hall=Building(house,2180,494,true)
            houses=[pier,Building(stall,746,332),Building(pavilion,1190,364),
                    Building(stall,1630,312,true),hall,Building(pavilion,2747,388,true)]
            posts=[52,535,971,1423,1858,2533,3010]
            goods=[453,868,1350,1512,1940,2579,3055]
            spots=[(Joint(682,0),56),(pier.perch(0),48),(Joint(1160,0),28),
                   (Joint(1644,0),52),(hall.perch(0),32),(Joint(2244,0),28),(Joint(1980,0),54)]
        case 1:
            // Siam station has its glass lift on one side of the main gable.
            let tuk=facade(0,473,468,Joint(82,153),[(73,417,319),(103,364,148)])
            let station=facade(1,988,687,Joint(109,238),[(303,819,441),(130,890,276),(478,659,161)])
            let lotus=facade(2,487,645,Joint(101,264),[(94,401,450),(100,399,303)])
            let arrivals=Building(station,354,490),departures=Building(station,2220,494,true)
            let shrine=Building(lotus,1290,424)
            houses=[arrivals,Building(tuk,902,334),shrine,Building(tuk,1676,345,true),
                    departures,Building(lotus,2790,432,true)]
            posts=[76,712,1111,1489,1859,2591,3025]
            goods=[143,799,1161,1530,1930,2513,3090]
            spots=[(Joint(675,0),51),(arrivals.perch(0),43),(Joint(1260,0),28),
                   (Joint(1650,0),51),(departures.perch(1),32),(shrine.perch(1),38),(Joint(2430,0),49)]
        case 2:
            // A low counter leads up to each tiled shop roof. Use the small
            // shrine inside the torii as the step to its upper crossbeam.
            let shop=facade(0,535,408,Joint(82,84),[(145,421,313),(59,494,133)])
            let inn=facade(1,869,705,Joint(109,160),[(113,802,415),(92,811,195),(198,713,62)])
            let torii=facade(2,578,421,Joint(107,65),[(199,400,225),(107,495,49)])
            let tea=Building(shop,1380,334),stage=Building(inn,1938,433,true)
            houses=[Building(torii,322,330),Building(inn,860,426),tea,stage,
                    Building(shop,2445,328,true),Building(torii,2917,313,true)]
            posts=[61,571,1142,1638,2213,2676,3110]
            goods=[172,656,1070,1561,1792,2298,2610]
            spots=[(Joint(640,0),52),(tea.perch(1),57),(Joint(955,0),52),
                   (Joint(1520,0),54),(stage.perch(1),32),(Joint(1240,0),48),(Joint(2410,0),51)]
        case 3:
            let arcade=facade(0,538,399,Joint(70,137),[(112,418,205),(190,357,67)])
            // The two side roofs stop at the clock, leaving the dial clear.
            let clock=facade(1,875,679,Joint(112,226),[
                (46,829,441),(313,562,307),(82,274,222),(601,784,222),(298,579,92)
            ])
            let train=facade(2,558,501,Joint(77,223),[(178,492,386),(68,515,220),(344,467,88)])
            let east=Building(train,262,378),dawn=Building(clock,820,480)
            let dusk=Building(clock,1951,490,true)
            houses=[east,dawn,Building(arcade,1390,318),dusk,
                    Building(arcade,2506,308,true),Building(train,2932,365,true)]
            posts=[47,490,1156,1623,2283,2722,3112]
            goods=[119,591,1085,1551,2207,2640,3051]
            spots=[(Joint(603,0),49),(Joint(934,0),52),(dawn.perch(3),34),
                   (Joint(1410,0),52),(dusk.perch(4),24),(east.perch(1),42),(Joint(2430,0),53)]
        default:
            // The central opening in the crystal arch is empty. Only the
            // narrow pedestal below it and the winged crown support feet.
            let observatory=facade(0,449,423,Joint(55,194),[(66,378,344),(35,409,193),(157,292,73)])
            let palace=facade(1,854,709,Joint(158,269),[(182,672,452),(239,615,259),(349,505,143)])
            let arch=facade(2,456,468,Joint(64,177),[(183,271,365),(55,397,176)])
            let deck=Building(observatory,765,382),west=Building(palace,1327,486)
            let east=Building(palace,2412,489,true)
            houses=[Building(arch,322,368),deck,west,Building(arch,1871,375,true),
                    east,Building(observatory,2930,379,true)]
            posts=[73,546,998,1650,2080,2720,3115]
            goods=[132,474,936,1518,1732,2177,2642]
            spots=[(Joint(652,0),53),(east.perch(2),19),(Joint(1130,0),50),
                   (Joint(1737,0),49),(west.perch(1),32),(deck.perch(1),49),(Joint(2450,0),52)]
        }
    }
}

// A visit alternates street crossings with climbs up the actual facade ledges.
struct EngineerMotion {
    struct Leap {
        let from,to:Joint
        let ascent,duration:Double
        var age=0.0
        init(_ start:Joint,_ end:Joint) {
            from=start;to=end
            let peak=max(start.y,end.y)+44
            ascent=sqrt(2*(peak-start.y)/1700)
            duration=ascent+sqrt(2*(peak-end.y)/1700)
        }
        var t:Double {((age-0.16)/duration).clamped(0,1)}
        var position:Joint {
            let seconds=duration*t
            let linear=from.toward(to,t)
            return Joint(linear.x,linear.y+850*seconds*(duration-seconds))
        }
    }
    var jump:Leap?
    var path=[Joint]()
    var wait=4.3
    var east=true
    var chat=Int.random(in:0..<4),nextChat=2.5,chatUntil=0.0
    var airborne:Bool {guard let j=jump else {return false};return j.t>0 && j.t<1}
    var pose:(bend:Double,tuck:Double,lean:Double) {
        guard let j=jump else {return (0,0,0)}
        let land=j.age-0.16-j.duration
        let bend=sin(Double.pi*(j.age/0.16).clamped(0,1))+0.88*sin(Double.pi*(land/0.2).clamped(0,1))
        let tuck=sin(.pi*j.t)
        return (bend,tuck,0.085*bend+0.13*tuck*(1.0-1.4*j.t))
    }
    mutating func plan(_ street:CampStreet,_ here:Joint) {
        let dir=east ? 1.0:-1.0
        let buildings=east ? street.houses:Array(street.houses.reversed())
        var last=here.x
        for house in buildings where (house.x-last)*dir>265 {
            guard let bottom=house.surfaces.first,let top=house.surfaces.last else {continue}
            let start=bottom.x-dir*min(175,bottom.w/2+40)
            if (start-last)*dir<38 {continue}
            path.append(Joint(start,0))
            for ledge in house.surfaces {
                let offset=ledge.y==top.y ? -22.0:-min(40,ledge.w*0.22)
                path.append(Joint(ledge.x+dir*offset,ledge.y))
            }
            path.append(Joint(top.x+dir*min(46,top.w*0.28),top.y))
            last=(bottom.x+dir*(bottom.w/2+42)).clamped(86,CityCamp.width-86)
            path.append(Joint(last,0))
        }
        path.append(Joint(east ? CityCamp.width-115:115,0))
        east.toggle()
    }
    mutating func move(_ r:inout Resident,_ dt:Double,_ age:Double,_ hero:Joint,_ street:CampStreet,_ talking:Bool,_ guiding:Bool) {
        if age>=nextChat && !talking {
            chat=(chat+Int.random(in:1...3))%4
            chatUntil=age+4.2;nextChat=age+Double.random(in:8...12)
        }
        if var leap=jump {
            leap.age+=dt
            r.foot=leap.position
            r.gait.advance(0,r.sprite.stride,dt)
            if leap.age>=leap.duration+0.36 {
                r.foot=leap.to;jump=nil;wait=leap.to.y>0 ? 1.25:0.45
            }else{jump=leap}
            return
        }
        let near=abs(hero.x-r.foot.x)<125 && abs(hero.y-r.foot.y)<54
        if talking || guiding || wait>0 || near {
            if near && abs(hero.x-r.foot.x)>8 {r.direction=hero.x>r.foot.x ? 1:-1}
            wait=max(0,wait-dt)
            r.gait.advance(0,r.sprite.stride,dt)
            return
        }
        if path.isEmpty {plan(street,r.foot)}
        let goal=path[0],dx=goal.x-r.foot.x
        if abs(dx)>0.01 {r.direction=dx>0 ? 1:-1}
        if goal.y != r.foot.y {
            jump=Leap(r.foot,path.removeFirst())
        } else {
            let step=dx.clamped(-91*dt,91*dt)
            r.foot=r.foot+Joint(step,0)
            r.gait.advance(abs(step),r.sprite.stride,dt)
            if abs(dx-step)<0.01 {r.foot=path.removeFirst();wait=0.32}
        }
    }
}

final class CityCamp {
    var engineer=EngineerMotion()
    static let engineerIndex=7
    static let width=3150.0
    static let top=580.0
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
        zone=z;skyline=Stage(z*10+1)
        tint=[0xffca63,0x5affff,0xffb8ca,0xff94ed,0x9aeaff][z]
        var exits=[Gate(to:stage.id,foot:Joint(Self.width-403,0))]
        if z>0 {exits.append(Gate(to:stage.id-1,foot:Joint(322,0)))}
        gates=exits
        let street=CampStreet(z)
        self.street=street
        ledges=street.houses.flatMap(\.surfaces)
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
            if npc.sprite.engineer && engineer.jump != nil {continue}
            if dx<distance {nearest=i;distance=dx}
        }
        return nearest
    }
    func speak(_ index:Int,_ age:Double) {
        line=speaking==index ? (line+1)%2:0
        speaking=index;until=age+6
    }
    func tick(_ dt:Double,_ age:Double,_ hero:Joint,_ reduced:Bool,guiding:Bool=false) {
        for i in people.indices {
            if people[i].sprite.engineer {
                if reduced {
                    if let jump=engineer.jump {
                        people[i].foot=jump.to;engineer.jump=nil
                    }
                    people[i].gait=Gait()
                } else {engineer.move(&people[i],dt,age,hero,street,speaking==i,guiding)}
            }else {people[i].tick(dt,age,hero,reduced)}
        }
        if age>=until || nearby(hero.x,hero.y) != speaking {speaking=nil}
    }
}

extension Battle {
    var worldWidth:Double {camp == nil ? stage.width:CityCamp.width}
    func arrive(from origin:Int) {
        if let entry=gates.first(where:{$0.to==origin}) {
            x=entry.foot.x;y=entry.foot.y
            face=x<worldWidth/2 ? 1:-1
            cam=FieldCamera.left(at:x,velocity:0,viewWidth:viewWidth,worldWidth:worldWidth)
            camY=(y-71).clamped(0,Stage.ceiling-150)
        }
    }
}
