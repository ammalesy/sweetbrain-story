import Foundation

// Travellers share a portrait across ten maps. Their actual map is part of
// the address so a parcel or bounty cannot be handed to the wrong traveller.
struct QuestNPC:Equatable {
    let zone:Int,role:Int
    let map:Int?
    var sprite:TownSprite {TownSprite(zone:zone,role:role)}
    init(_ zone:Int,_ role:Int) {self.zone=zone;self.role=role;map=nil}
    init(field:Int) {zone=Stage(field).zone;role=7;map=field}
}

enum QuestBox:Hashable {
    case card,gear(Int)
    var item:WalkPrize {self == .card ? .box:.gearBox}
}

struct Quest {
    enum Objective {
        case delivery(QuestNPC)
        case hunt(species:Int,count:Int)
    }
    enum Prize {
        case potion(Int,Int),gold(Int),box(QuestBox)
    }
    let id:Int,giver:QuestNPC,objective:Objective,prize:Prize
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
    var box:QuestBox? {
        if case .box(let value)=prize {return value}
        return nil
    }

    // IDs are save and localization keys. Keep the same decade for each
    // chapter even when a chapter has no boss. Only the giver can start a job.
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
        if let boss=Stage(base+10).boss {
            list.append(Quest(id:base+5,giver:QuestNPC(field:base+10),objective:.hunt(species:boss,count:1),
                              prize:.box(.card)))
        }
        return list
    }
    static let byID=Dictionary(uniqueKeysWithValues:all.map{($0.id,$0)})
    static let byZone=Dictionary(grouping:all,by:{$0.giver.zone})
}

struct QuestLog:Codable,Equatable {
    private(set) var active=[Int]()
    private(set) var finished=[Int]()
    private(set) var kills=[Int:Int]()
    // A box stays tied to the quest that awarded it, independently of the
    // shared step ledger, the hero's current level and the current map.
    private(set) var unopened=[Int]()
    var valid:Bool {
        let ids=active+finished
        guard Set(ids).count==ids.count,ids.allSatisfy({Quest.byID[$0] != nil}),
              Set(unopened).count==unopened.count,
              unopened.allSatisfy({finished.contains($0) && Quest.byID[$0]?.box != nil}) else {return false}
        return kills.allSatisfy { id,n in
            active.contains(id) && n>0 && n <= (Quest.byID[id]?.required ?? 0)
        }
    }
    var latest:Quest? {active.last.flatMap{Quest.byID[$0]}}
    func progress(_ q:Quest)->Int {finished.contains(q.id) ? q.required:kills[q.id,default:0]}
    func ready(_ q:Quest)->Bool {active.contains(q.id) && progress(q)>=q.required}
    func available(_ q:Quest)->Bool {!active.contains(q.id) && !finished.contains(q.id)}
    func interaction(_ npc:QuestNPC)->Quest? {
        guard let zone=Quest.byZone[npc.zone] else {return nil}
        // A parcel has priority if its recipient also has a new job.
        return zone.first{$0.recipient==npc && ready($0)} ??
               zone.first{$0.giver==npc && available($0)}
    }
    mutating func accept(_ q:Quest) {active.append(q.id)}
    mutating func record(_ species:Int,on stage:Stage) {
        for id in active {
            guard let q=Quest.byID[id],q.giver.zone==stage.zone,q.target==species,
                  stage.boss==species || stage.pair.contains(species),kills[id,default:0]<q.required else {continue}
            kills[id,default:0]+=1
        }
    }
    mutating func finish(_ q:Quest) {
        active.removeAll{$0==q.id}
        kills[q.id]=nil;finished.append(q.id)
        if q.box != nil {unopened.append(q.id)}
    }
    func count(_ box:QuestBox)->Int {unopened.filter{Quest.byID[$0]?.box==box}.count}
    mutating func consume(_ index:Int) {unopened.remove(at:index)}
}

extension Profile {
    var journal:QuestLog {quests ?? QuestLog()}
    func canReceive(_ q:Quest)->Bool {
        switch q.prize {
        case .potion(let id,let amount):return supplies.counts[id]<=Supplies.limit-amount
        case .gold(let amount):return coins<=Int.max-amount
        case .box:return true
        }
    }
    // A pending delivery itself represents the sealed parcel. It cannot
    // be sold or consumed and disappears with the turn-in, in the same save.
    mutating func transact(_ q:Quest,at npc:QuestNPC)->Bool {
        var log=journal
        guard log.interaction(npc)?.id==q.id else {return false}
        if log.available(q) {
            log.accept(q)
        } else {
            guard canReceive(q) else {return false}
            switch q.prize {
            case .potion(let id,let amount):supplies.counts[id]+=amount
            case .gold(let amount):coins+=amount
            case .box:break
            }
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
        guard hp>0,cleared<=0 else {return nil}
        if let city=camp {
            return city.nearby(x,y).map{QuestNPC(city.zone,$0)}
        }
        guard abs(x-traveler.foot.x)<146,abs(y-traveler.foot.y)<68 else {return nil}
        return QuestNPC(field:stage.id)
    }
}
