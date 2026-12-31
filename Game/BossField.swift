import Foundation

struct BossTime:Codable,Equatable {
    let until:TimeInterval
    let id:UUID?
}

// A continuous clock animates the countdown between HTTPS replies, including
// sleep. Only a server observation can authorize the next spawn.
final class BossClock {
    private let elapsed:()->Double
    private var sample:Double?, anchor=0.0, nextRequest=0.0
    private var times=[String:BossTime]()
    private(set) var revision = -1
    var request:(()->Void)?
    let signedIn:Bool
    init(signedIn:Bool,elapsed:(()->Double)?=nil) {
        self.signedIn=signedIn
        let start=ContinuousClock.now
        self.elapsed=elapsed ?? {
            let v=start.duration(to:ContinuousClock.now).components
            return Double(v.seconds)+Double(v.attoseconds)/1e18
        }
    }
    static func key(_ job:Int,_ map:Int,secret:Bool=false)->String {
        (secret ? "secret:":"")+"\(job):\(map)"
    }
    var estimate:Double? {sample.map{$0+max(0,elapsed()-anchor)}}
    func accept(_ seconds:Double,revision:Int=0,times:[String:BossTime]=[:]) {
        guard seconds.isFinite,seconds>0,revision>=self.revision,
              revision>self.revision || seconds >= (sample ?? 0) else {return}
        sample=seconds;anchor=elapsed();self.revision=revision;self.times=times
        nextRequest=anchor+1
    }
    func refresh(force:Bool=false) {
        guard let request,force || elapsed()>=nextRequest else {return}
        nextRequest=elapsed()+5
        request()
    }
    func deadline(_ job:Int,_ map:Int,_ id:UUID?,_ local:Double,secret:Bool=false)->Double? {
        if !signedIn {return local>0 ? local:nil}
        guard let value=times[Self.key(job,map,secret:secret)],value.id==id else {return nil}
        return value.until
    }
    func petDeadline(_ job:Int,_ map:Int,_ id:UUID)->Double? {
        guard let value=times["pet:\(job):\(map)"],value.id==id else {return nil}
        return value.until
    }
    func confirmed(_ until:Double)->Bool {
        if let sample,sample>=until {return true}
        if (estimate ?? until)>=until || elapsed()-anchor>=60 {refresh()}
        return false
    }
}

enum BossRecord:Codable {
    static var cooldown:TimeInterval {Double(LiveRules.current.bossSeconds)}
    case alive(BossSnapshot)
    case defeated(until:TimeInterval,previousHome:Double,id:UUID? = nil)

    func valid(on map:Int)->Bool {
        guard (1...50).contains(map),Stage(map).boss != nil else {return false}
        let width=Stage(map).width
        switch self {
        case .defeated(let until,let home,_):return until.isFinite && (0...width).contains(home)
        case .alive(let state):
            let base=Double(Experience.health(map*2,boss:true))
            let full=state.savedMaximum ?? base
            return full>=1 && full<=base*10 && state.hp>0 && state.hp<=full && (0...width).contains(state.x)
                && (0...width).contains(state.home) && (0..<Int.max).contains(state.seq)
                && (state.flight.map{(0...width).contains($0.destination)} ?? true)
        }
    }
}

// Do not restart an escape, wind-up, leap or recovery by crossing a portal.
// Stats and art still come from the field's current species definition.
struct BossSnapshot:Codable {
    let savedMaximum:Double?
    let hp,home,x,y,face,patrolTime,timer,cast,charge,target,aimY:Double
    let moveAge,takeoff,origin,duration,fleeWait:Double
    let seq:Int,pattern:Pattern,active:Bool,revealed:Bool
    let flight:BossFlight?,recoveryClock:Double?

    init(_ f:Foe) {
        // Older clients validate savedMaximum against the original boss. Store the same HP
        // fraction within that range even when an admin sets a much larger health pool.
        let ceiling=Double(Experience.health(f.gearLevel,boss:true))*10
        savedMaximum=min(f.full,ceiling)
        hp=f.full>ceiling ? f.hp/f.full*ceiling:f.hp
        home=f.home;x=f.x;y=f.y;face=f.face;patrolTime=f.patrolTime
        timer=f.timer;cast=f.cast;charge=f.charge;target=f.target;aimY=f.aimY
        moveAge=f.moveAge;takeoff=f.takeoff;origin=f.origin;duration=f.duration
        seq=f.seq;pattern=f.pattern;active=f.active;revealed=f.revealed
        flight=f.flight;fleeWait=f.fleeWait;recoveryClock=f.recoveryClock
    }
    func restore(_ f:Foe) {
        let original=savedMaximum ?? Double(Experience.health(f.gearLevel,boss:true))
        f.hp=original==f.full ? hp:min(f.full,hp/original*f.full)
        f.home=home;f.x=x;f.y=y;f.face=face;f.patrolTime=patrolTime
        f.timer=timer;f.cast=cast;f.charge=charge;f.target=target;f.aimY=aimY
        f.moveAge=moveAge;f.takeoff=takeoff;f.origin=origin;f.duration=duration
        f.seq=seq;f.pattern=pattern;f.active=active;f.revealed=revealed
        f.flight=flight;f.fleeWait=fleeWait;f.recoveryClock=recoveryClock
    }
}

struct SecretVisit:Codable {
    // Existing saves can contain up to 25 kills from the main field.
    static let savedKillLimit=25
    let map:Int,regularKills:Int,bossSlain:Bool
}

extension Battle {
    // Discovery changes only the world art. Keep the entrance out of navigation.
    var revealedSecret:Gate? {
        guard p.knowsSecret(stage.id) else {return nil}
        return secretEntrance
    }
    var secretEntrance:Gate? {
        guard raid==nil,p.hasSecretPass,camp==nil,!inSecret,stage.boss != nil else {return nil}
        let fraction=[0.32,0.72,0.43,0.81,0.67][stage.zone]
        return Gate(to:stage.id,foot:Joint(stage.width*fraction,0),passage:.entrance)
    }
    // A visit carries only the return objective. HP and deadlines belong to
    // the hero and persist even while the hero is in the other field.
    var fieldBoss:BossRecord? {
        get {inSecret ? p.secretBossFields?[stage.id]:p.bossFields?[stage.id]}
        set {
            if inSecret {
                if p.secretBossFields==nil {p.secretBossFields=[:]}
                p.secretBossFields?[stage.id]=newValue
            } else {
                if p.bossFields==nil {p.bossFields=[:]}
                p.bossFields?[stage.id]=newValue
            }
        }
    }
    func rememberBoss(_ f:Foe) {
        guard raid==nil,stage.boss==f.species,f.spawnID==stage.count,f.hp>0,
              case .alive=fieldBoss else {return}
        fieldBoss = .alive(BossSnapshot(f))
    }
    func defeatBoss(_ f:Foe) {
        guard raid==nil,stage.boss==f.species,f.spawnID==stage.count,
              case .alive=fieldBoss else {return}
        let death=now()
        fieldBoss = .defeated(until:death>0 ? death+BossRecord.cooldown:0,previousHome:f.home,id:UUID())
    }
    var bossDeadline:TimeInterval? {
        guard raid==nil,camp==nil,stage.boss != nil,case .defeated(let until,_,let id)=fieldBoss else {return nil}
        guard let server else {return until}
        return server.deadline(p.job,stage.id,id,until,secret:inSecret)
    }
    var waitingForBoss:Bool {
        guard camp==nil,raid==nil,stage.boss != nil,case .defeated=fieldBoss else {return false}
        return true
    }
    var readyToSpawn:Bool {
        guard let deadline=bossDeadline else {server?.refresh();return false}
        if let server {return server.confirmed(deadline)}
        return now()>=deadline
    }
    func enterBossField() {
        guard let species=stage.boss,raid==nil,camp==nil,!enemies.contains(where:{$0.boss}) else {return}
        let oldHome:Double?
        switch fieldBoss {
        case .alive(let saved):
            let f=Foe(species,stage.id*2,saved.home,0,stage.width,map:stage.id)
            saved.restore(f);f.spawnID=stage.count;enemies.append(f)
            return
        case .defeated(_,let home,_):
            bossSlain=true
            guard readyToSpawn else {return}
            oldHome=home
        case nil:oldHome=nil
        }

        // Use an independent draw so a different spawn never rerolls loot.
        var blocked=gates.filter{$0.foot.y==0}.map{$0.foot.x}
        if let entry=secretEntrance {blocked.append(entry.foot.x)}
        if let previous=oldHome {blocked.append(previous)}
        if !inSecret,traveler.foot.y==0 {blocked.append(traveler.foot.x)}
        let spots=stride(from:420.0,through:stage.width-420,by:45).filter { px in
            blocked.allSatisfy{abs($0-px)>310}
        }
        let f=Foe(species,stage.id*2,spots.randomElement() ?? stage.width/2,0,stage.width,map:stage.id)
        f.spawnID=stage.count;f.timer=2.3
        enemies.append(f)
        fieldBoss = .alive(BossSnapshot(f))
    }
}
