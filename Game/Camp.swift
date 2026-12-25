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

// The market has a single row of street-level buildings. Coordinates for
// the walkable edges and lantern hooks are measured on the original PNGs
// from their top left, so scaling a building also scales its collision.
enum ThaiMarket {
    enum Facade:Int {
        case stall,house,pavilion
        var size:Joint {
            switch self {
            case .stall:return Joint(516,419)
            case .house:return Joint(849,695)
            case .pavilion:return Joint(561,565)
            }
        }
        var hook:Joint {
            switch self {
            case .stall:return Joint(108,81)
            case .house:return Joint(115,148)
            case .pavilion:return Joint(160,179)
            }
        }
    }
    struct Building {
        let kind:Facade,x,height:Double
        let mirrored:Bool
        init(_ kind:Facade,_ x:Double,_ height:Double,_ mirrored:Bool=false) {
            self.kind=kind;self.x=x;self.height=height;self.mirrored=mirrored
        }
        var scale:Double {height/kind.size.y}
        var width:Double {kind.size.x*scale}
        var asset:String {"camp0House\(kind.rawValue)"}
        func hook(_ side:Double)->Joint {
            Joint(x+side*(kind.size.x/2-kind.hook.x)*scale,height-kind.hook.y*scale)
        }
        var surfaces:[Ledge] {
            func edge(_ inset:Double,_ row:Double)->Ledge {
                Ledge(x:x,y:height-row*scale,w:width-2*inset*scale)
            }
            switch kind {
            case .stall: return [edge(76,225),edge(118,82)] // canvas awning, ridge
            // The lower eave is interrupted by the open central doorway.
            // The gold trim one tier above it runs across the whole facade.
            case .house: return [edge(62,452),edge(76,261),edge(255,84)]
            case .pavilion: return [edge(31,318),edge(174,184)] // two tiled roofs
            }
        }
    }

    static let pier=Building(.house,281,434)
    static let hall=Building(.house,2180,494,true)
    static let street=[
        pier,Building(.stall,746,332),Building(.pavilion,1190,364),
        Building(.stall,1630,312,true),hall,Building(.pavilion,2747,388,true)
    ]
    static func residents()->[Resident] {
        // Both balconies are wide enough for a visitor to stand next to
        // the resident. The animals stay on the street.
        func balcony(_ house:Building)->Joint {
            let floor=house.surfaces[0]
            return Joint(floor.x,floor.y)
        }
        let spots:[(Joint,Double)]=[(Joint(682,0),56),(balcony(pier),48),(Joint(1160,0),28),
            (Joint(1644,0),52),(balcony(hall),32),(Joint(2244,0),28),(Joint(1980,0),54)]
        return spots.enumerated().map { Resident(0,$0.offset,$0.element.0,$0.element.1) }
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
        if z==0 {
            ledges=ThaiMarket.street.flatMap(\.surfaces)
            rooftops=[]
            people=ThaiMarket.residents()
            return
        }
        // Each upper terrace overlaps a lower one. The street stays walkable
        // end-to-end even for a new hero who hasn't tried the midair jump yet.
        let layouts:[[(Int,Int,Int)]]=[
            [(300,1,305),(686,1,308),(479,2,322),(960,2,312),(1220,3,360),(1296,1,352),(1550,2,310),(1818,1,329),(2100,2,320),(2260,1,214)],
            [(287,1,280),(690,1,340),(955,2,354),(1210,1,305),(1480,2,350),(1240,3,320),(1745,1,316),(2010,2,348),(2188,1,285)],
            [(292,1,277),(714,1,350),(471,2,316),(978,2,324),(1240,1,328),(1590,1,316),(1810,2,316),(2080,3,356),(2225,2,318),(2130,1,309)],
            [(277,1,298),(680,1,368),(944,2,335),(1190,3,310),(1235,1,331),(1495,2,336),(1732,3,321),(1878,1,357),(2113,2,296),(2245,1,213)]
        ]
        // Leave a full NPC height below a balcony, within one normal jump.
        let step=[180.0,174,178,182][z-1]
        let streetScale=Self.width/2460
        let terraces=layouts[z-1].map{Ledge(x:Double($0.0)*streetScale,y:Double($0.1)*step,w:Double($0.2)*streetScale)}
        ledges=terraces
        rooftops=[[3,6,8],[2,4,7],[3,6,8],[2,5,8]][z-1]
        func perch(_ index:Int)->Joint {Joint(terraces[index].x,terraces[index].y)}
        let summit=terraces.max{$0.y<$1.y}!
        // Keep larger animals in open stretches of street between balconies.
        // Performers have the rooftop stage. Pets can use any of the four levels.
        let stageTop=Joint(summit.x,summit.y)
        let market=Joint(536,0),pier=Joint(845,0),shop=Joint(1660,0),guardPost=Joint(2420,0)
        let anchors:[Joint]
        switch z {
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
