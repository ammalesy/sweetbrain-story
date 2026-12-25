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
    var asset:String {"resident\(zone)_\(role)"}
    var nameKey:String {"camp.local.\(zone).\(role)"}
    var animal:Bool {role==5 || role==((zone==2 || zone==4) ? 1:2)}
    var large:Bool {animal && (zone==0 || (zone==1 && role==2))}
    var small:Bool {animal && !large}
    var performer:Bool {role==4}
    var winged:Bool {zone==4 && animal}
    var height:Double {Self.humanHeight*(large ? 2:small ? 1.0/3:1)}
    var stride:Double {large ? 56:small ? 14:28}

    // Split along the hem or lower leg. The seam between feet changes
    // with the pose, particularly on the quadrupeds and long coats.
    private static let ankles=[[8,12,14,8,6,14,12,7],[7,14,15,6,9,12,12,12],
                  [6,11,10,5,4,13,9,11],[10,12,13,9,11,10,11,11],[4,7,9,7,6,5,8,10]]
    private static let seams=[[61,64,37,53,55,39,56,58],[56,60,39,58,57,48,50,60],
                  [64,39,56,60,61,42,57,53],[57,55,42,62,52,48,56,52],[65,52,62,53,61,48,61,60]]
    var ankle:Double {Double(Self.ankles[zone][role])/100}
    var split:Double {Double(Self.seams[zone][role])/100}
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

final class CityCamp {
    static let width=3150.0
    static let top=580.0
    let zone:Int
    let visit:CampVisit
    let ledges:[Ledge]
    let rooftops:[Int]
    let gates:[Gate]
    let skyline:Stage
    let tint:Int
    var people:[Resident]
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
        // Each upper terrace overlaps a lower one. The street stays walkable
        // end-to-end even for a new hero who hasn't tried the midair jump yet.
        let layouts:[[(Int,Int,Int)]]=[
            [(286,1,284),(660,1,288),(957,2,344),(1260,1,274),(1500,2,378),(1770,3,320),(1984,2,324),(2170,1,308),(1610,1,236)],
            [(300,1,305),(686,1,308),(479,2,322),(960,2,312),(1220,3,360),(1296,1,352),(1550,2,310),(1818,1,329),(2100,2,320),(2260,1,214)],
            [(287,1,280),(690,1,340),(955,2,354),(1210,1,305),(1480,2,350),(1240,3,320),(1745,1,316),(2010,2,348),(2188,1,285)],
            [(292,1,277),(714,1,350),(471,2,316),(978,2,324),(1240,1,328),(1590,1,316),(1810,2,316),(2080,3,356),(2225,2,318),(2130,1,309)],
            [(277,1,298),(680,1,368),(944,2,335),(1190,3,310),(1235,1,331),(1495,2,336),(1732,3,321),(1878,1,357),(2113,2,296),(2245,1,213)]
        ]
        // Leave a full NPC height below a balcony, within one normal jump.
        let step=[176.0,180,174,178,182][z]
        let streetScale=Self.width/2460
        let terraces=layouts[z].map{Ledge(x:Double($0.0)*streetScale,y:Double($0.1)*step,w:Double($0.2)*streetScale)}
        ledges=terraces
        rooftops=[[2,4,6],[3,6,8],[2,4,7],[3,6,8],[2,5,8]][z]
        func perch(_ index:Int)->Joint {Joint(terraces[index].x,terraces[index].y)}
        let summit=terraces.max{$0.y<$1.y}!
        // Reserve open street between balconies for the two-height animals.
        // Performers have the rooftop stage. Pets can use any of the four levels.
        let stageTop=Joint(summit.x,summit.y)
        let market=Joint(536,0),pier=Joint(845,0),shop=Joint(1660,0),guardPost=Joint(z==0 ? 2040:2420,0)
        let anchors:[Joint]
        switch z {
        case 0:anchors=[market,pier,Joint(1234,0),shop,stageTop,Joint(2397,0),guardPost]
        case 1:anchors=[market,pier,Joint(1255,0),shop,stageTop,perch(2),guardPost]
        case 2:anchors=[market,perch(0),pier,shop,stageTop,Joint(1230,0),guardPost]
        case 3:anchors=[market,pier,perch(1),shop,stageTop,perch(6),guardPost]
        default:anchors=[market,perch(3),pier,shop,perch(6),perch(8),guardPost]
        }
        people=anchors.indices.map{role in
            let sprite=TownSprite(zone:z,role:role)
            let radius=sprite.large ? 28.0:sprite.performer ? 32.0:sprite.small ? 72.0:62.0
            return Resident(z,role,anchors[role],radius)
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
    func tick(_ dt:Double,_ age:Double,_ hero:Joint,_ reduced:Bool) {
        for i in people.indices {people[i].tick(dt,age,hero,reduced)}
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
