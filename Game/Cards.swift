import Foundation

// A species always occupies one slot, even if it appears at several levels.
enum CardStat:String {
    // Magic defense already includes physical defense. One armor roll raises both.
    case hp="HP", attack="ATK", armor="DEF/MDEF", mana="MP", critical="CRIT", speed="SPD"
    static let stats:[CardStat] = [
        .hp,.speed,.armor,.mana,.attack,             // Thailand
        .mana,.critical,.hp,.speed,.attack,         // Thailand 2126
        .armor,.speed,.mana,.attack,.critical,      // Japan
        .hp,.mana,.armor,.attack,.speed,            // Japan 2126
        .critical,.hp,.attack,.speed,.armor         // Sky Citadel
    ]
    private var base:Int {
        switch self {
        case .hp:return 1000
        case .attack,.armor:return 50
        case .mana:return 10
        case .critical:return 3
        case .speed:return 5
        }
    }
    // Each type starts at its first obtainable level, not necessarily Lv. 1.
    private static let firstLevel:[CardStat:Int] = {
        var first=[CardStat:Int]()
        for id in stats.indices {
            let card=MonsterCard(id:id)
            guard let stat=card.stat else {continue}
            first[stat]=min(first[stat] ?? 100,MonsterCard.builtInSources[id][0].level)
        }
        return first
    }()
    func value(_ level:Int,_ rank:Int)->Double {
        let growth=max(0,level-(Self.firstLevel[self] ?? 1))
        let points=base*rank*(100+growth)
        // Fixed-point rounding keeps displayed bonuses identical to combat.
        return self == .critical ? Double((points+5)/10)/10 : Double((points+50)/100)
    }
}

struct MonsterCard {
    static let takomaru=12,daruma=15
    let id:Int
    var boss:Bool {id>=25}
    var info:Species {Species.all[id]}
    var name:String {info.name}
    var region:Int {boss ? 5:id/5}
    var stat:CardStat? {boss || id==Self.takomaru || id==Self.daruma ? nil:CardStat.stats[id]}
    static var sources:[[(map:Int,level:Int)]] {MonsterIndex.current?.sites ?? builtInSources}
    static let builtInSources:[[(map:Int,level:Int)]] = Species.builtIn.indices.map{ n in
        (1...50).compactMap { m -> (Int,Int)? in
            let stage=Stage(m)
            if stage.boss==n {return (m,stage.levels[1])}
            guard let i=stage.pair.firstIndex(of:n) else {return nil}
            return (m,stage.levels[i])
        }
    }
    var maps:String {Self.sources[id].map{String($0.map)}.joined(separator:", ")}
    var minimum:Int {Self.sources[id].first!.level}
    var dropKind:LootKind {boss ? .bossCard:.monsterCard}
    func cost(_ star:Int)->Int {boss || star>5 ? 1:star}
    static let extraHP=100,extraAll=15
    func bonusValue(_ count:Int)->String {
        boss ? "ALL AP +\((count*Self.extraAll).formatted())":"Max HP +\((count*Self.extraHP).formatted())"
    }
    static let healPercent=10,healCooldown=15.0
    static func healDuration(_ star:Int)->Int {star>0 ? 4+min(5,star):0}
    static let healTrigger="HP ≤50%  •  คูลดาวน์ \(Int(healCooldown)) วิ"
    static func crit(_ star:Int)->Double {Double(star)*10}
    static func reduction(_ star:Int)->Double {star>0 ? 0.5+Double(star)*0.5:0}
    static func axiomAP(_ star:Int)->Int {max(0,star-1)*20}
    static let veilCooldown=180.0
    static func veil(_ star:Int)->Double {star>0 ? 15+Double(star)*5:0}
    func ability(_ star:Int,_ level:Int)->String {
        let k=max(1,star)
        if let stat=stat {
            let value=stat.value(max(1,level),k)
            return stat.rawValue+" +"+String(format:"%g",value)+(stat == .critical ? "%":"")
        }
        switch id {
        case Self.daruma:return "Seeker Lv. \(k)"
        case Self.takomaru:return "Teleport Lv. \(k)"
        case 25:return "ฟื้น HP \(Self.healPercent)%/วิ นาน \(Self.healDuration(k)) วิ"
        case 26:return "ดาเมจคริติคอล +\(k*10)%"
        case Species.axiom:return "Move Speed +100%"+(k>1 ? " • ALL AP +\(Self.axiomAP(k))":"")
        case 27:return String(format:"คูลดาวน์ทุกสกิล −%g วิ",Self.reduction(k))
        default:return "ซ่อนตัว \(Int(Self.veil(k))) วิ  •  ทุก \(Int(Self.veilCooldown/60)) นาที"
        }
    }
}

// The cooldown and whole-second pulses share one field clock. Snapshot
// the duration at activation so a star upgrade cannot add a late pulse.
struct CardHealing:Codable,Equatable {
    var duration:Int
    private(set) var elapsed=0.0
    var wait:Double {max(0,MonsterCard.healCooldown-elapsed)}
    var remaining:Double {max(0,Double(duration)-elapsed)}
    var valid:Bool {(0..<MonsterCard.healCooldown).contains(elapsed) && (duration==0 || (5...9).contains(duration))}
    private var delivered:Int {min(duration,Int(elapsed+1e-9))}
    mutating func advance(_ dt:Double)->Int {
        let previous=delivered
        elapsed=min(MonsterCard.healCooldown,elapsed+dt)
        return delivered-previous
    }
}

struct CardBook:Codable,Equatable {
    static let limit=10
    // Room for four full legacy stacks and three redundant five-star cards.
    static let copyLimit=4*999_999+3*15
    private(set) var ranks=Array(repeating:0,count:Species.all.count)
    private(set) var copies=Array(repeating:0,count:Species.all.count)
    private(set) var levels=Array(repeating:0,count:Species.all.count)
    private(set) var active=[Int]()
    // Absent in older saves. Only materialize on the first manual upgrade.
    // Keeping spent copies per species avoids granting a reward twice on load.
    private var bonusSteps:[UInt32]?
    func extra(_ id:Int)->Int {
        guard let steps=bonusSteps,steps.indices.contains(id) else {return 0}
        return Int(steps[id])
    }
    var extraHP:Int {
        guard let steps=bonusSteps else {return 0}
        return steps.prefix(25).reduce(0){$0+Int($1)}*MonsterCard.extraHP
    }
    var extraAll:Int {
        guard let steps=bonusSteps else {return 0}
        return steps.dropFirst(25).reduce(0){$0+Int($1)}*MonsterCard.extraAll
    }
    var veilTime=0.0,veilWait=0.0
    var healing:CardHealing?
    var teleportWait:Double?,seekerWait:Double?
    init(party:[PartyCard]) {
        for card in party {active.append(card.id);ranks[card.id]=card.rank;levels[card.id]=card.level}
    }
    init() {}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        ranks=try c.decode([Int].self,forKey:.ranks)
        copies=try c.decode([Int].self,forKey:.copies)
        levels=try c.decode([Int].self,forKey:.levels)
        active=try c.decode([Int].self,forKey:.active)
        bonusSteps=try c.decodeIfPresent([UInt32].self,forKey:.bonusSteps)
        veilTime=try c.decode(Double.self,forKey:.veilTime)
        veilWait=try c.decode(Double.self,forKey:.veilWait)
        healing=try c.decodeIfPresent(CardHealing.self,forKey:.healing)
        // Old saves may already be past the new cooldown. Their last pulse
        // finished by second nine, so discard only the expired timer.
        if let heal=healing,(MonsterCard.healCooldown..<30.0).contains(heal.elapsed),
           heal.duration==0 || (5...9).contains(heal.duration) {
            healing=nil
        }
        teleportWait=try c.decodeIfPresent(Double.self,forKey:.teleportWait)
        seekerWait=try c.decodeIfPresent(Double.self,forKey:.seekerWait)
        // Only migrate an intact pre-90 album. Do not repair mixed-size saves.
        let old=Species.axiom
        if ranks.count==old,levels.count==old,copies.count==old,(bonusSteps?.count ?? old)==old {
            ranks.append(0);levels.append(0);copies.append(0);bonusSteps?.append(0)
        }
    }
    var collected:Int {ranks.filter{$0>0}.count}
    // Only independent, pre-sharing saves enter this merge. The caller puts
    // the last hero first so their active cards have priority if all slots fill.
    static func combineLegacy(_ books:[Self])->Self {
        guard var result=books.first else {return Self()}
        for other in books.dropFirst() {
            for id in other.ranks.indices where other.ranks[id]>0 {
                // Keep the higher rank. Return every card invested in the
                // redundant rank, including the first copy, for manual use.
                let redundant=min(result.ranks[id],other.ranks[id])
                let card=MonsterCard(id:id)
                let refund=(0..<redundant).reduce(0){$0+card.cost($1+1)}
                result.copies[id]=min(copyLimit,result.copies[id]+other.copies[id]+refund)
                result.ranks[id]=max(result.ranks[id],other.ranks[id])
                result.levels[id]=max(result.levels[id],other.levels[id])
                if other.extra(id)>0 {
                    if result.bonusSteps==nil {result.bonusSteps=Array(repeating:0,count:result.ranks.count)}
                    let steps=result.extra(id)+other.extra(id)
                    result.bonusSteps?[id]=UInt32(clamping:steps)
                }
            }
            for id in other.active where result.active.count<limit && !result.active.contains(id) {
                result.active.append(id)
            }
            if other.veilWait>result.veilWait {
                result.veilWait=other.veilWait
                result.veilTime=other.veilTime
            }
            if (other.healing?.wait ?? 0)>(result.healing?.wait ?? 0) {result.healing=other.healing}
            if (other.seekerWait ?? 0)>(result.seekerWait ?? 0) {result.seekerWait=other.seekerWait}
            if (other.teleportWait ?? 0)>(result.teleportWait ?? 0) {result.teleportWait=other.teleportWait}
        }
        if !result.active.contains(28) {result.veilTime=0}
        if !result.active.contains(25) {result.healing?.duration=0}
        return result
    }
    var valid:Bool {
        guard (0...30).contains(seekerWait ?? 0),(0...7).contains(teleportWait ?? 0),ranks.count==Species.all.count,
              levels.count==ranks.count,copies.count==ranks.count,(bonusSteps?.count ?? ranks.count)==ranks.count,
              active.count<=Self.limit,Set(active).count==active.count,
              active.allSatisfy({ranks.indices.contains($0) && ranks[$0]>0}),
              (0...MonsterCard.veilCooldown).contains(veilWait),(0...40).contains(veilTime),veilTime<=veilWait,
              veilTime==0 || active.contains(28) else {return false}
        if let heal=healing {
            guard heal.valid,heal.duration<=MonsterCard.healDuration(rank(25)) else {return false}
        }
        return ranks.indices.allSatisfy { id in
            (ranks[id]==5 || extra(id)==0) && (0...5).contains(ranks[id]) && (0...Self.copyLimit).contains(copies[id]) &&
            (ranks[id]>0 ? (1...100).contains(levels[id]):levels[id]==0 && copies[id]==0)
        }
    }
    mutating func collect(_ id:Int,_ level:Int) {
        guard ranks.indices.contains(id),(1...100).contains(level) else {return}
        levels[id]=max(levels[id],level)
        if ranks[id]==0 {ranks[id]=1}
        else {copies[id]=min(Self.copyLimit,copies[id]+1)}
    }
    @discardableResult mutating func upgrade(_ id:Int)->Bool {
        guard ranks.indices.contains(id),(1...5).contains(ranks[id]) else {return false}
        let price=MonsterCard(id:id).cost(ranks[id]+1)
        guard copies[id]>=price else {return false}
        if ranks[id]==5 {
            if bonusSteps==nil {bonusSteps=Array(repeating:0,count:ranks.count)}
            guard let count=bonusSteps?[id],count<UInt32.max else {return false}
            bonusSteps?[id]=count+1
        } else {
            ranks[id]+=1
        }
        copies[id]-=price
        return true
    }
    @discardableResult mutating func toggle(_ id:Int)->Bool {
        guard ranks.indices.contains(id),ranks[id]>0 else {return false}
        if let index=active.firstIndex(of:id) {
            active.remove(at:index)
            // Removing a card ends its effect but keeps the original cooldown.
            if id==25 {healing?.duration=0}
            if id==28 {veilTime=0}
        } else {
            guard active.count<Self.limit else {return false}
            active.append(id)
        }
        return true
    }
    func rank(_ id:Int)->Int {active.contains(id) ? ranks[id]:0}
    func total(_ stat:CardStat)->Double {
        active.reduce(0.0){n,id in
            guard MonsterCard(id:id).stat==stat else {return n}
            return n+stat.value(levels[id],ranks[id])
        }
    }
}

extension Profile {
    var book:CardBook {
        get {cardBook ?? CardBook()}
        set {
            cardBook=newValue
            for id in Skill.cardSkills where skillRank(id)==0 {
                if let index=mastery.slots.firstIndex(of:id) {mastery.slots[index] = -1}
            }
        }
    }
    func bonus(_ stat:CardStat)->Double {cardBook?.total(stat) ?? 0}
    var permanentCardHP:Int {partyHP ?? cardBook?.extraHP ?? 0}
    var permanentCardAP:Int {partyAP ?? cardBook?.extraAll ?? 0}
    func bossRank(_ id:Int)->Int {cardBook?.rank(id) ?? 0}
    var critFactor:Double {1.74+MonsterCard.crit(bossRank(26))/100}
    var veiled:Bool {(cardBook?.veilTime ?? 0)>0}
}

extension Battle {
    func awardCard(_ f:Foe,_ roll:Int) {
        let card=MonsterCard(id:f.species)
        guard roll>=0 && roll<odds(card.dropKind) else {return}
        grantCard(f,milestone:false)
    }
    func grantCard(_ f:Foe,milestone:Bool) {
        let card=MonsterCard(id:f.species)
        let fresh=p.book.ranks[f.species]==0
        p.book.collect(f.species,f.level)
        if cardDrops.current==nil {play(.event(.card))}
        cardDrops.enqueue(card.id,fresh,milestone:milestone)
        fx(.drop,f.x,f.mid+42,card.info.color,64,0.95,(x-f.x)/0.95,(y+55-f.mid)/0.95,0,"card\(card.id)")
    }
    // Check on damage as well as field ticks, before an AUTO potion can
    // hide the threshold crossing. An existing timer cannot be restarted.
    func beginHealingIfNeeded() {
        guard p.cardBook?.healing==nil,hp>0 else {return}
        let rank=p.bossRank(25)
        guard rank>0,hp<=p.maxHP*0.5 else {return}
        p.cardBook?.healing=CardHealing(duration:MonsterCard.healDuration(rank))
        fx(.seal,x,y+43,0x7affca,176,0.62)
        if !p.reduced {sparks(x,y+48,0xb6ffdf,10)}
    }
    private func advanceHealing(_ dt:Double) {
        if p.cardBook?.healing==nil {beginHealingIfNeeded()}
        guard var heal=p.cardBook?.healing else {return}
        let pulses=heal.advance(dt)
        if pulses>0 && hp>0 {
            let cap=p.maxHP
            let amount=min(cap-hp,cap*Double(MonsterCard.healPercent*pulses)/100)
            if amount>0 {
                hp=min(cap,hp+amount)
                fx(.number,x,y+114,0x6cffa8,21,0.86,0,48,0,"+\(Int(ceil(amount))) HP")
            }
        }
        if heal.wait<=1e-9 {
            p.cardBook?.healing=nil
            beginHealingIfNeeded()
        } else {p.cardBook?.healing=heal}
    }
    func cardTimers(_ dt:Double) {
        guard p.cardBook != nil else {return}
        if let remaining=p.cardBook?.seekerWait {
            p.cardBook?.seekerWait=remaining-dt>1e-9 ? remaining-dt:nil
        }
        if let remaining=p.cardBook?.teleportWait {
            p.cardBook?.teleportWait=remaining-dt>1e-9 ? remaining-dt:nil
        }
        guard camp==nil else {return}
        advanceHealing(dt)
        let veil=p.bossRank(28)
        if (p.cardBook?.veilWait ?? 0)>0 {
            p.cardBook!.veilWait=max(0,p.cardBook!.veilWait-dt)
            p.cardBook!.veilTime=max(0,p.cardBook!.veilTime-dt)
            if p.cardBook!.veilTime<1e-8 {p.cardBook!.veilTime=0}
        }
        if veil>0 && p.cardBook!.veilWait<1e-8 && hp>0 {
            p.cardBook!.veilTime=MonsterCard.veil(veil)
            p.cardBook!.veilWait=MonsterCard.veilCooldown
            fx(.seal,x,y+45,0x6bfaff,212,0.63)
            sparks(x,y+54,0x95ecff,15)
        }
    }
}

// Rates are integer basis points. Normal play uses mutually exclusive
// equipment tiers and potion sizes. Card rolls are always independent.
enum LootKind:Int,CaseIterable {
    case gear,star,bossGear,bossStar,monsterCard,bossCard
    case smallHP,mediumHP,largeHP,smallMP,mediumMP,largeMP,fashion
    case stoneOne,stoneTen,optionStone,bossOption
    var base:Int {LiveRules.current.drops[rawValue]}
    var factoryRate:Int {
        switch self {
        case .gear,.bossGear:return 200
        case .star,.bossStar:return 25
        case .monsterCard,.bossCard:return 1
        case .smallHP,.smallMP:return 800
        case .mediumHP,.mediumMP:return 300
        case .largeHP,.largeMP:return 100
        case .fashion:return 200
        case .stoneOne:return 100
        case .stoneTen,.bossOption:return 500
        case .optionStone:return 25
        }
    }
    static func label(_ rate:Int)->String {String(format:"%g%%",Double(rate)/100)}
}

extension Battle {
    func odds(_ kind:LootKind)->Int {
        #if DEBUG
        if let rates=p.debugRates,rates.indices.contains(kind.rawValue) {
            return rates[kind.rawValue].clamped(0,10000)
        }
        #endif
        return kind.base
    }
    // One extra decimal place keeps small star rates exact (0.25% becomes 0.325%).
    private func displayedRate(_ kind:LootKind)->Double {
        let base=Double(odds(kind))/100
        switch kind {
        case .gear,.star,.bossGear,.bossStar:return warpAllowed() ? min(100,base*1.3):base
        default:return base
        }
    }
    func dropLabel(_ kind:LootKind)->String {String(format:"%g%%",displayedRate(kind))}
    func gearSlotChance(_ kind:LootKind)->String {
        String(format:"%.4g%%",displayedRate(kind)/Double(Gear.slots.count))
    }
    func gearLoot(_ f:Foe)->[Gear] {
        let boss=f.boss ? f.species:nil
        let pass=warpAllowed(),range=pass ? 100000:10000
        #if DEBUG
        let plain:LootKind=f.boss ? .bossGear:.gear,rare:LootKind=f.boss ? .bossStar:.star
        if odds(plain) != plain.base || odds(rare) != rare.base {
            return [plain,rare].compactMap { kind in
                guard random(range)<odds(kind)*(pass ? 13:1) else {return nil}
                return Gear.loot(level:f.gearLevel,slot:random(6),starred:kind==rare,bossID:boss,draw:random)
            }
        }
        #endif
        guard let gear=Gear.drop(level:f.gearLevel,bossID:boss,roll:random(range),slot:random(6),pass:pass,draw:random) else {return []}
        return [gear]
    }
    func potionLoot()->[Int] {
        #if DEBUG
        let kinds=Supply.kinds
        if kinds.contains(where:{odds($0) != $0.base}) {
            return kinds.indices.filter{random(10000)<odds(kinds[$0])}
        }
        #endif
        if let id=Supply.drop(random(10000)) {return [id]}
        return []
    }
}
