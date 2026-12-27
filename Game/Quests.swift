import Foundation

// Travellers share a portrait across ten maps. Their actual map is part of
// the address so a parcel or bounty cannot be handed to the wrong traveller.
struct QuestNPC:Hashable {
    let zone:Int,role:Int
    let map:Int?
    var engineer:Bool {map==nil && role==CityCamp.engineerIndex}
    var sprite:TownSprite {TownSprite(zone:zone,role:engineer ? TownSprite.engineerRole:role)}
    init(_ zone:Int,_ role:Int) {self.zone=zone;self.role=role;map=nil}
    init(field:Int) {zone=Stage(field).zone;role=7;map=field}
}

enum QuestBox:Hashable {
    case card,gear(Int)
    var item:WalkPrize {self == .card ? .box:.gearBox}
}

// A class trial is separate from each camp's thirty local jobs. A veteran
// can enter this sequence partway through without fabricating earlier quests.
struct ClassTrial {
    let tier:Int,zone:Int,map:Int,count:Int,fee:Int
    var id:Int {600+tier}
    var level:Int {Skill.gates[tier]}
    var quest:Quest {
        Quest(id:id,giver:QuestNPC(zone,CityCamp.engineerIndex),
              objective:.hunt(species:Stage(map).boss!,count:count),prize:.advance(self))
    }
    static let all=[
        ClassTrial(tier:1,zone:0,map:20,count:5,fee:2_000),
        ClassTrial(tier:2,zone:2,map:30,count:10,fee:20_000),
        ClassTrial(tier:3,zone:2,map:40,count:30,fee:1_000_000)
    ]
}

struct Quest {
    enum Objective {
        case delivery(QuestNPC)
        case hunt(species:Int,count:Int)
    }
    enum Prize {
        case potion(Int,Int),gold(Int),box(QuestBox),advance(ClassTrial)
    }
    let id:Int,giver:QuestNPC,objective:Objective,prize:Prize
    var trial:ClassTrial? {
        if case .advance(let trial)=prize {return trial}
        return nil
    }
    var recipient:QuestNPC {
        if case .delivery(let npc)=objective {return npc}
        return giver
    }
    var target:Int? {
        if case .hunt(let species,_)=objective {return species}
        return nil
    }
    var required:Int {
        if case .hunt(_,let count)=objective {return count}
        return 0
    }
    // Use the zone's level curve, never the player's level at hand-in.
    // Later chains have a higher floor even if they revisit an early field.
    var baseEXP:Int {
        if trial != nil {return 0}
        let start=giver.zone*20
        let chainLevel=start+min(sequence*4,19)
        let reference:Int,percent:Int
        switch objective {
        case .delivery(let destination):
            reference=max(chainLevel,(destination.map ?? 0)*2)
            percent=destination.map==nil ? 10:16
        case .hunt(let species,let count):
            if let map=giver.map {
                reference=map*2
                percent=60
            } else {
                reference=max(chainLevel,start+(species%5)*4+2)
                percent=20+count/4
            }
        }
        let level=min(reference,Experience.base.count-1)
        return (Experience.base[level]*percent+50)/100
    }

    var box:QuestBox? {
        if case .box(let value)=prize {return value}
        return nil
    }

    // The first five jobs and the field bounty keep their build 65 IDs.
    // New IDs start at 100 and leave space between chapters for additions.
    static let all:[Quest]=(0..<5).flatMap { z -> [Quest] in
        let base=z*10,species=z*5,level=(z+1)*20
        let local=(z==2 || z==4) ? 2:1
        var list=[
            Quest(id:base,giver:QuestNPC(z,0),objective:.delivery(QuestNPC(z,3)),
                  prize:.potion(2,100+25*z)),
            Quest(id:base+1,giver:QuestNPC(z,local),objective:.hunt(species:species+1,count:15+5*z),
                  prize:.potion(5,100+25*z)),
            Quest(id:base+2,giver:QuestNPC(z,3),objective:.delivery(QuestNPC(field:base+3)),
                  prize:.box(.card)),
            Quest(id:base+3,giver:QuestNPC(z,4),objective:.hunt(species:species+2,count:30+5*z),
                  prize:.gold(5000*(z+1))),
            Quest(id:base+4,giver:QuestNPC(z,6),objective:.hunt(species:species+4,count:50+10*z),
                  prize:.box(.gear(level)))
        ]
        let pet=QuestNPC(z,local==1 ? 2:1),companion=QuestNPC(z,5)
        let hosts=list.map(\.giver)+[pet,companion]
        let hp=Prize.potion(2,100+25*z),mp=Prize.potion(5,100+25*z)
        let money=Prize.gold(5000*(z+1)),gear=Prize.box(.gear(level)),card=Prize.box(.card)
        func job(_ slot:Int,_ host:Int,_ objective:Objective,_ prize:Prize) {
            list.append(Quest(id:100*(z+1)+slot,giver:hosts[host],objective:objective,prize:prize))
        }
        func hunt(_ type:Int,_ amount:Int)->Objective {
            .hunt(species:species+type,count:amount+z*5)
        }
        // Slots 0–6 are the seven independent opening jobs. Each row
        // advances only its own giver, including the two town animals.
        job(5,5,.delivery(hosts[0]),mp)
        job(6,6,hunt(0,12),hp)

        job(7,0,hunt(0,20),money)
        job(8,1,.delivery(hosts[3]),card)
        job(9,2,hunt(1,25),hp)
        job(10,3,.delivery(hosts[1]),mp)
        job(11,4,hunt(2,35),money)
        job(12,5,hunt(1,22),hp)
        job(13,6,.delivery(hosts[4]),mp)

        job(14,0,.delivery(QuestNPC(field:base+5)),card)
        job(15,1,hunt(3,38),money)
        job(16,2,.delivery(pet),mp)
        job(17,3,hunt(4,45),gear)
        job(18,4,.delivery(hosts[2]),hp)
        job(19,5,.delivery(companion),money)
        job(20,6,hunt(2,32),card)

        job(21,0,hunt(3,50),gear)
        job(22,1,.delivery(QuestNPC(field:base+7)),gear)
        job(23,2,hunt(4,60),card)
        job(24,3,.delivery(QuestNPC(field:base+8)),card)
        job(25,4,hunt(3,55),money)
        job(26,5,hunt(2,42),gear)
        job(27,6,.delivery(pet),gear)
        job(28,0,.delivery(hosts[4]),money)
        job(29,4,hunt(0,75),gear)
        if let boss=Stage(base+10).boss {
            list.append(Quest(id:base+5,giver:QuestNPC(field:base+10),objective:.hunt(species:boss,count:1),
                              prize:.box(.card)))
        }
        return list
    }
    static let byID=Dictionary(uniqueKeysWithValues:(all+ClassTrial.all.map(\.quest)).map{($0.id,$0)})
    static let byZone=Dictionary(grouping:all,by:{$0.giver.zone})
    static let chains=Dictionary(grouping:all,by:{$0.giver})
    static let returns=Dictionary(grouping:all,by:{$0.recipient})
    var sequence:Int { (Self.chains[giver]?.firstIndex{$0.id==id} ?? 0)+1 }
}

struct QuestLog:Codable,Equatable {
    private(set) var active=[Int]()
    private(set) var finished=[Int]()
    private(set) var kills=[Int:Int]()
    // A box stays tied to the quest that awarded it, independently of the
    // shared step ledger, the hero's current level and the current map.
    private(set) var unopened=[Int]()
    // Pre-68 saves have no ledger. Their completed camp quests still count.
    var campStones:[Int:CampStoneStock]?
    var valid:Bool {
        let ids=active+finished
        guard Set(ids).count==ids.count,ids.allSatisfy({Quest.byID[$0] != nil}),
              Set(unopened).count==unopened.count,
              unopened.allSatisfy({finished.contains($0) && Quest.byID[$0]?.box != nil}) else {return false}
        let completed=Set(finished)
        for (zone,stock) in campStones ?? [:] {
            guard (0..<5).contains(zone),stock.valid,
                  stock.waves<=campCount(zone)/CampStoneStock.interval else {return false}
        }
        for chain in Quest.chains.values {
            for (previous,next) in zip(chain,chain.dropFirst()) where completed.contains(next.id) || active.contains(next.id) {
                guard completed.contains(previous.id) else {return false}
            }
        }
        return kills.allSatisfy { id,n in
            active.contains(id) && n>0 && n <= (Quest.byID[id]?.required ?? 0)
        }
    }
    var latest:Quest? {active.last.flatMap{Quest.byID[$0]}}
    func progress(_ q:Quest)->Int {finished.contains(q.id) ? q.required:kills[q.id,default:0]}
    func ready(_ q:Quest)->Bool {active.contains(q.id) && progress(q)>=q.required}
    func available(_ q:Quest)->Bool {
        if q.trial != nil {return !active.contains(q.id) && !finished.contains(q.id)}
        return !active.contains(q.id) && Quest.chains[q.giver]?.first(where:{!finished.contains($0.id)})?.id==q.id
    }
    func interaction(_ npc:QuestNPC,preferred:Int?=nil)->Quest? {
        if let preferred,let q=Quest.byID[preferred],q.recipient==npc,ready(q) {return q}
        if let handIn=Quest.returns[npc]?.first(where:ready) {return handIn}
        guard let next=Quest.chains[npc]?.first(where:{!finished.contains($0.id)}),
              !active.contains(next.id) else {return nil}
        return next
    }
    fileprivate mutating func accept(_ q:Quest) {active.append(q.id)}
    mutating func record(_ species:Int,on stage:Stage) {
        for id in active {
            guard let q=Quest.byID[id],q.target==species,
                  q.trial.map({$0.map==stage.id}) ?? (q.giver.zone==stage.zone),
                  stage.boss==species || stage.pair.contains(species),kills[id,default:0]<q.required else {continue}
            kills[id,default:0]+=1
        }
    }
    fileprivate mutating func finish(_ q:Quest) {
        active.removeAll{$0==q.id}
        kills[q.id]=nil;finished.append(q.id)
        if q.box != nil {unopened.append(q.id)}
    }
    func count(_ box:QuestBox)->Int {unopened.filter{Quest.byID[$0]?.box==box}.count}
    #if DEBUG
    mutating func trimTrials(after tier:Int,level:Int) {
        for trial in ClassTrial.all {
            let id=trial.id
            if trial.tier>tier {finished.removeAll{$0==id}}
            if level<trial.level || tier+1 != trial.tier {
                active.removeAll{$0==id};kills[id]=nil
            }
        }
    }
    #endif
    mutating func consume(_ index:Int) {unopened.remove(at:index)}
}

extension Profile {
    var journal:QuestLog {quests ?? QuestLog()}
    var nextTrial:ClassTrial? {
        guard ClassTrial.all.indices.contains(classIndex) else {return nil}
        return ClassTrial.all[classIndex]
    }
    var classQuest:Quest? {
        guard let trial=nextTrial,level>=trial.level else {return nil}
        return Quest.byID[trial.id]
    }
    var classOffer:Quest? {
        guard let q=classQuest,journal.available(q) else {return nil}
        return q
    }
    var validAdvancement:Bool {
        guard let quests else {return true}
        for trial in ClassTrial.all {
            let id=trial.id
            if quests.active.contains(id) && classQuest?.id != id {return false}
            if quests.finished.contains(id) && classIndex<trial.tier {return false}
        }
        return true
    }
    func contact(_ npc:QuestNPC,preferred:Int?=nil)->Quest? {
        if npc.engineer {
            guard let q=classQuest,q.giver==npc,journal.available(q) || journal.ready(q) else {return nil}
            return q
        }
        return journal.interaction(npc,preferred:preferred)
    }
    func canReceive(_ q:Quest)->Bool {
        switch q.prize {
        case .potion(let id,let amount):return supplies.counts[id]<=Supplies.limit-amount
        case .gold(let amount):return coins<=Int.max-amount
        case .advance(let trial):return classQuest?.id==q.id && coins>=trial.fee
        case .box:return true
        }
    }
    // A pending delivery itself represents the sealed parcel. It cannot
    // be sold or consumed and disappears with the turn-in, in the same save.
    mutating func transact(_ proposal:Quest,at npc:QuestNPC)->Bool {
        var log=journal
        guard let q=contact(npc,preferred:proposal.id),q.id==proposal.id else {return false}
        if log.available(q) {
            log.accept(q)
        } else {
            guard canReceive(q) else {return false}
            switch q.prize {
            case .potion(let id,let amount):supplies.counts[id]+=amount
            case .gold(let amount):coins+=amount
            case .advance(let trial):
                guard log.ready(q) else {return false}
                coins-=trial.fee
                unlockedClass=trial.tier
            case .box:break
            }
            if q.baseEXP>0 {gain(boostedEXP(q.baseEXP))}
            log.finish(q)
        }
        quests=log
        return true
    }

    mutating func openQuestBox(_ box:QuestBox,draw:(Int)->Int = {Int.random(in:0..<$0)})->WalkEffect? {
        guard let i=journal.unopened.firstIndex(where:{Quest.byID[$0]?.box==box}) else {return nil}
        let result:WalkEffect
        switch box {
        case .card:
            guard let card=drawCardPrize(draw) else {return nil}
            result = .card(card)
        case .gear(let level):
            guard bag.count<Self.bagLimit else {return nil}
            let gear=WalkPrize.gear(level:level,zoneLocked:true,draw:draw)
            bag.insert(gear,at:0)
            result = .gear(gear)
        }
        quests?.consume(i)
        return result
    }
}

extension Battle {
    var nearbyQuestNPC:QuestNPC? {
        guard !inSecret,hp>0,cleared<=0 else {return nil}
        if let city=camp {
            return city.nearby(x,y).map{QuestNPC(city.zone,$0)}
        }
        guard abs(x-traveler.foot.x)<146,abs(y-traveler.foot.y)<68 else {return nil}
        return QuestNPC(field:stage.id)
    }
}
