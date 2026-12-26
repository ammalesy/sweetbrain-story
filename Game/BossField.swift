import Foundation

// Only one encounter per boss map and per character. A time on the wall
// clock keeps the cooldown running even when no battle is being simulated.
enum BossRecord:Codable {
    static let cooldown:TimeInterval=10*60
    case alive(BossSnapshot)
    case defeated(until:TimeInterval,previousHome:Double)

    func valid(on map:Int)->Bool {
        guard (1...50).contains(map),let species=Stage(map).boss else {return false}
        let width=Stage(map).width
        switch self {
        case .defeated(let until,let home):return until.isFinite && (0...width).contains(home)
        case .alive(let state):
            let full=Foe.maxHealth(species:species,level:map*2)
            return state.hp>0 && state.hp<=Double(full) && (0...width).contains(state.x)
                && (0...width).contains(state.home) && (0..<Int.max).contains(state.seq)
                && (state.flight.map{(0...width).contains($0.destination)} ?? true)
        }
    }
}

// Do not restart an escape, wind-up, leap or recovery by crossing a portal.
// Stats and art still come from the field's current species definition.
struct BossSnapshot:Codable {
    let hp,home,x,y,face,patrolTime,timer,cast,charge,target,aimY:Double
    let moveAge,takeoff,origin,duration,fleeWait:Double
    let seq:Int,pattern:Pattern,active:Bool,revealed:Bool
    let flight:BossFlight?,recoveryClock:Double?

    init(_ f:Foe) {
        hp=f.hp;home=f.home;x=f.x;y=f.y;face=f.face;patrolTime=f.patrolTime
        timer=f.timer;cast=f.cast;charge=f.charge;target=f.target;aimY=f.aimY
        moveAge=f.moveAge;takeoff=f.takeoff;origin=f.origin;duration=f.duration
        seq=f.seq;pattern=f.pattern;active=f.active;revealed=f.revealed
        flight=f.flight;fleeWait=f.fleeWait;recoveryClock=f.recoveryClock
    }
    func restore(_ f:Foe) {
        f.hp=hp;f.home=home;f.x=x;f.y=y;f.face=face;f.patrolTime=patrolTime
        f.timer=timer;f.cast=cast;f.charge=charge;f.target=target;f.aimY=aimY
        f.moveAge=moveAge;f.takeoff=takeoff;f.origin=origin;f.duration=duration
        f.seq=seq;f.pattern=pattern;f.active=active;f.revealed=revealed
        f.flight=flight;f.fleeWait=fleeWait;f.recoveryClock=recoveryClock
    }
}

struct SecretVisit:Codable {
    let map:Int,regularKills:Int,bossSlain:Bool
}

extension Battle {
    // This gate exists for proximity checks only. It is never a world
    // sprite, a minimap marker or a shortcut in the atlas.
    var secretEntrance:Gate? {
        guard p.hasSecretPass,camp==nil,!inSecret,stage.boss != nil else {return nil}
        let fraction=[0.32,0.72,0.43,0.81][stage.zone]
        return Gate(to:stage.id,foot:Joint(stage.width*fraction,0),passage:.entrance)
    }
    func rememberBoss(_ f:Foe) {
        guard !inSecret,stage.boss==f.species,f.spawnID==stage.count,f.hp>0,
              case .alive=p.bossFields?[stage.id] else {return}
        p.bossFields?[stage.id] = .alive(BossSnapshot(f))
    }
    func defeatBoss(_ f:Foe) {
        guard !inSecret,stage.boss==f.species,f.spawnID==stage.count,
              case .alive=p.bossFields?[stage.id] else {return}
        p.bossFields?[stage.id] = .defeated(until:now()+BossRecord.cooldown,previousHome:f.home)
    }
    var bossDeadline:TimeInterval? {
        guard !inSecret,stage.boss != nil,case .defeated(let until,_)=p.bossFields?[stage.id] else {return nil}
        return until
    }
    func enterBossField() {
        guard let species=stage.boss,!inSecret,camp==nil,!enemies.contains(where:{$0.boss}) else {return}
        let oldHome:Double?
        switch p.bossFields?[stage.id] {
        case .alive(let saved):
            let f=Foe(species,stage.id*2,saved.home,0,stage.width)
            saved.restore(f);f.spawnID=stage.count;enemies.append(f)
            return
        case .defeated(let until,let home):
            bossSlain=true
            guard now()>=until else {return}
            oldHome=home
        case nil:oldHome=nil
        }

        // Use an independent draw so a different spawn never rerolls loot.
        var blocked=gates.filter{$0.foot.y==0}.map{$0.foot.x}
        if let entry=secretEntrance {blocked.append(entry.foot.x)}
        if let previous=oldHome {blocked.append(previous)}
        if traveler.foot.y==0 {blocked.append(traveler.foot.x)}
        let spots=stride(from:420.0,through:stage.width-420,by:45).filter { px in
            blocked.allSatisfy{abs($0-px)>310}
        }
        let f=Foe(species,stage.id*2,spots.randomElement() ?? stage.width/2,0,stage.width)
        f.spawnID=stage.count;f.timer=2.3
        enemies.append(f)
        if p.bossFields==nil {p.bossFields=[:]}
        p.bossFields?[stage.id] = .alive(BossSnapshot(f))
    }
}
