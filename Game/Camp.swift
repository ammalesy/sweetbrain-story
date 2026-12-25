import Foundation

// The profile keeps the unlocked combat destination as its stage. This optional
// detour survives a relaunch without adding fake IDs to the 50-map campaign.
struct CampVisit:Codable,Equatable {
    let origin:Int
    var viaGate=false
}

struct TownSprite:Hashable {
    let zone:Int,role:Int
    // Rig height excludes the hair and headpiece. Compare full silhouettes.
    static let height=HeroPose.height+14
    static let stride=40.0
    var asset:String {"resident\(zone)_\(role)"}
    var nameKey:String {"camp.local.\(zone).\(role)"}
    var animal:Bool {role==5 || role==((zone==2 || zone==4) ? 1:2)}
    var winged:Bool {zone==4 && animal}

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
        let dx=(next-foot.x).clamped(-42*dt,42*dt)
        foot=foot+Joint(dx,0)
        if abs(dx)>0.001 {direction=dx>0 ? 1:-1}
        else if abs(foot.x-player.x)>8 {direction=player.x>foot.x ? 1:-1}
        gait.advance(abs(dx),TownSprite.stride,dt)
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
        var exits=[Gate(to:stage.id,foot:Joint(Self.width-365,0))]
        if visit.origin != stage.id {exits.append(Gate(to:visit.origin,foot:Joint(110,0)))}
        gates=exits
        // Each upper terrace overlaps a lower one. The street stays walkable
        // end-to-end even for a new hero who hasn't tried the midair jump yet.
        let layouts:[[(Int,Int,Int)]]=[
            [(286,1,284),(694,1,320),(957,2,344),(1220,1,304),(1500,2,378),(1770,3,320),(1984,2,324),(2170,1,308),(1610,1,236)],
            [(300,1,305),(708,1,346),(479,2,322),(960,2,312),(1220,3,360),(1296,1,352),(1550,2,310),(1818,1,329),(2100,2,320),(2260,1,214)],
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
        let anchors=[Joint(570,0),perch(0),perch(1),Joint(1395,0),Joint(summit.x,summit.y),Joint(1960,0),Joint(2510,0)]
        let radii=[0.0,42,32,36,36,62,25]
        people=anchors.indices.map{Resident(z,$0,anchors[$0],radii[$0])}
    }
    func nearby(_ x:Double,_ y:Double)->Int? {
        people.indices.first{abs(people[$0].foot.x-x)<146 && abs(people[$0].foot.y-y)<68}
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
    func travel(to target:Int,viaGate:Bool=false,visitCamp:Bool=false) {
        guard (1...p.highest).contains(target) else {return}
        let origin=stage.id
        if visitCamp || Stage(target).zone != stage.zone {
            load(target,visit:CampVisit(origin:origin,viaGate:viaGate))
        } else {
            load(target)
            if viaGate {arrive(from:origin)}
        }
    }
    func leaveCamp(to target:Int) {
        guard screen == .field,let city=camp,city.gates.contains(where:{$0.to==target}),target<=p.highest else {return}
        let other=target==stage.id ? city.visit.origin:stage.id
        load(target)
        if city.visit.viaGate {arrive(from:other)}
    }
    func arrive(from origin:Int) {
        if let entry=gates.first(where:{$0.to==origin}) {
            x=entry.foot.x;y=entry.foot.y
            face=x<stage.width/2 ? 1:-1
            cam=(x-viewWidth/2).clamped(0,max(0,stage.width-viewWidth))
            camY=max(0,y-70)
        }
    }
}
