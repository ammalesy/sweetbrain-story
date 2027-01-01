import Foundation

// Species IDs are shared with the card album. Different levels and maps
// advance the same entry. ATK bonuses are derived from counts.
struct Bestiary: Codable, Equatable {
    enum Prize: Int, CaseIterable {
        case first, second, card
        var regularTarget:Int {
            switch self {
            case .first:return 1_000
            case .second:return 50_000
            case .card:return 150_000
            }
        }
        var bossTarget:Int {
            switch self {
            case .first:return 100
            case .second:return 200
            case .card:return 10_000
            }
        }
        func target(_ id:Int)->Int {
            Species.bosses.contains(id) ? bossTarget:regularTarget
        }
        var bonus:Int {
            switch self {
            case .first:return 1
            case .second:return 2
            case .card:return 0
            }
        }
    }
    private(set) var counts=Array(repeating:0,count:Species.all.count)
    // Prior saves stored counts only. A count at or above the old target
    // already paid a guaranteed card, independently of any random drops.
    private var cardTarget:Int?=Prize.card.regularTarget
    private var bossCardTarget:Int?=Prize.card.bossTarget
    // Earlier guarantees need a separate marker. The card inventory
    // also includes random drops, so it cannot tell us which were earned.
    private var earlyCards:[Int]?
    init(party:[Int]) {counts=party}
    init() {}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        counts=try c.decode([Int].self,forKey:.counts)
        if counts.count==Species.axiom {counts.append(0)}
        cardTarget=try c.decodeIfPresent(Int.self,forKey:.cardTarget)
        bossCardTarget=try c.decodeIfPresent(Int.self,forKey:.bossCardTarget)
        earlyCards=try c.decodeIfPresent([Int].self,forKey:.earlyCards)
        // Retain guarantees earned under earlier, lower thresholds.
        let paid=counts.indices.filter { id in
            counts[id]>=savedCardTarget(id) && counts[id]<Prize.card.target(id)
        }
        if !paid.isEmpty {earlyCards=Set((earlyCards ?? [])+paid).sorted()}
    }
    private func savedCardTarget(_ id:Int)->Int {
        if Species.bosses.contains(id) {return bossCardTarget ?? cardTarget ?? 110_000}
        return cardTarget ?? 100_000
    }
    private mutating func markBossCard(_ id:Int) {
        // Older clients preserve earlyCards even when they omit bossCardTarget.
        if Species.bosses.contains(id),earlyCards?.contains(id) != true {
            earlyCards=((earlyCards ?? [])+[id]).sorted()
        }
    }
    mutating func updateCardTarget()->[Int] {
        guard cardTarget != Prize.card.regularTarget || bossCardTarget != Prize.card.bossTarget else {return []}
        var newlyEligible=[Int]()
        for id in counts.indices where counts[id]>=Prize.card.target(id) {
            if counts[id]<savedCardTarget(id),earlyCards?.contains(id) != true {
                newlyEligible.append(id)
            }
            markBossCard(id)
        }
        cardTarget=Prize.card.regularTarget
        bossCardTarget=Prize.card.bossTarget
        return newlyEligible
    }
    var valid:Bool {
        counts.count==Species.all.count && counts.allSatisfy{(0...Int.max/Species.all.count).contains($0)}
    }
    func hasEarned(_ prize:Prize,_ id:Int)->Bool {
        counts[id]>=prize.target(id) || (prize == .card && earlyCards?.contains(id)==true)
    }
    var total:Int {counts.reduce(0,+)}
    func attack(_ id:Int)->Int {
        let n=counts[id]
        return (n>=Prize.first.target(id) ? Prize.first.bonus:0)
             + (n>=Prize.second.target(id) ? Prize.second.bonus:0)
    }
    var attackPercent:Int {counts.indices.reduce(0){$0+attack($1)}}

    @discardableResult mutating func record(_ id:Int)->Prize? {
        record(id,kills:1).first
    }
    // A pet can cross several milestones in one claim. Only award transitions
    // from unearned to earned, including the legacy guaranteed-card marker.
    mutating func record(_ id:Int,kills:Int)->[Prize] {
        guard counts.indices.contains(id),kills>0 else {return []}
        let before=counts[id]
        counts[id]+=min(kills,Int.max/Species.all.count-before)
        let prizes=Prize.allCases.filter {
            before<$0.target(id) && hasEarned($0,id) && ($0 != .card || earlyCards?.contains(id) != true)
        }
        if prizes.contains(.card) {markBossCard(id)}
        return prizes
    }
}

extension Profile {
    // Called only on character entry. Game.play saves the marker and the
    // credited cards together, before displaying any of the notices.
    mutating func migrateBestiary()->CardDrops {
        var notices=CardDrops()
        for id in bestiary?.updateCardTarget() ?? [] {
            let card=MonsterCard(id:id)
            // Old counts contain no record of the level at the milestone.
            let level=MonsterCard.sources[id].last(where:{$0.map<=highest})?.level ?? card.minimum
            let fresh=book.ranks[id]==0
            book.collect(id,level)
            notices.enqueue(id,fresh,milestone:true)
        }
        return notices
    }
}

extension Foe {
    var goldReward:Int {LiveRules.current.scaled(habitat?.gold ?? ((6+level*2)*(boss ? 12:1)),species,"gold",LiveRules.current.gold)}
    func unownedFashion(_ wardrobe:Wardrobe)->[Int] {
        guard boss,(species-25)*3<Wardrobe.names.count else {return []}
        let start=(species-25)*3
        return (start..<start+3).filter{!wardrobe.owned.contains($0)}
    }
}

extension Battle {
    func creditHunt(_ f:Foe) {
        if p.bestiary == nil {p.bestiary=Bestiary()}
        guard let prize=p.bestiary?.record(f.species) else {return}
        if prize == .card {
            grantCard(f,milestone:true)
        } else {
            play(.up)
            fx(.seal,x,y+43,0xffda81,167,0.72)
            fx(.number,x,y+148,0xffde88,26,1.8,0,39,0,
               "\(f.info.name)   ATK +\(prize.bonus)%")
            toast("\(f.info.name)   •   \(prize.target(f.species).formatted())   •   ATK +\(prize.bonus)%")
        }
    }
}
