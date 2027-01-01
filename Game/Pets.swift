import Foundation

enum PetKind:Int,Codable,CaseIterable {
    // Keep slot 2 stable for owned pets, stars and adventures from build 191.
    case husky=0,siamese=1,hawk=2,dragon=3,wagyu=4
    var key:String {"pet.\(rawValue)"}
    var rare:Bool {self == .dragon || self == .wagyu}
    private var tickets:Int {rare ? 3:18}
    static let ticketCount=allCases.reduce(0){$0+$1.tickets}
    static func hatch(_ ticket:Int)->Self {
        precondition((0..<ticketCount).contains(ticket))
        var remaining=ticket
        for kind in allCases {
            if remaining<kind.tickets {return kind}
            remaining-=kind.tickets
        }
        preconditionFailure("Unassigned pet ticket")
    }
    var oddsLabel:String {"\(tickets*100/Self.ticketCount)%"}
    // Adventure cards use 1/3 of the field rate. 30,000 / 1.2 keeps the
    // Wagyu bonus exact even when the rate is just one basis point.
    var adventureCardDenominator:Int {self == .wagyu ? 25_000:30_000}
}

struct PetCollection:Codable,Equatable {
    var boxes=0,refunds=0,counts=[0,0,0,0]
    // Keep overflow from adventures dispatched before potion drops were retired.
    var sparePotions:[Int]?
    var active:PetKind?
    var trips=[PetTrip]()
    static let maxStars=6
    static let duplicateRefund=500
    var dragonMovePercent:Int {10+stars(.dragon)}
    // Four-slot saves stay byte-compatible until their first Wagyu.
    subscript(_ kind:PetKind)->Int {
        get {counts.indices.contains(kind.rawValue) ? counts[kind.rawValue]:0}
        set {
            while counts.count<=kind.rawValue {counts.append(0)}
            counts[kind.rawValue]=newValue
        }
    }
    func owns(_ kind:PetKind)->Bool {self[kind]>0}
    func stars(_ kind:PetKind)->Int {max(0,self[kind]-1)}
    func allAP(_ kind:PetKind)->Int {kind == .wagyu ? 5:5+stars(kind)}
    var wagyuPower:Int {100+30*stars(.wagyu)}
    func trip(_ kind:PetKind)->PetTrip? {trips.first{$0.kind==kind}}
    var valid:Bool {
        if let spare=sparePotions,spare.count != 6 || !spare.allSatisfy({(0...WalkLedger.upperBound).contains($0)}) {return false}
        guard (4...PetKind.allCases.count).contains(counts.count),(0...WalkLedger.upperBound/1000).contains(refunds),(0...WalkLedger.upperBound).contains(boxes),
              counts.allSatisfy({(0...7).contains($0)}),trips.count<=counts.count,
              Set(trips.map(\.map)).count==trips.count,Set(trips.map(\.kind)).count==trips.count,
              Set(trips.map(\.id)).count==trips.count,trips.allSatisfy({$0.valid && owns($0.kind)}) else {return false}
        return active.map(owns) ?? true
    }
    mutating func toggle(_ kind:PetKind) {
        guard owns(kind) else {return}
        active=active==kind ? nil:kind
    }
}

extension Profile {
    mutating func useBottle(_ id:Int) {
        supplies.counts[id]-=1
        guard id<6,var spare=pets?.sparePotions,spare[id]>0 else {return}
        let refill=min(spare[id],Supplies.limit-supplies.counts[id])
        supplies.counts[id]+=refill
        spare[id]-=refill
        pets?.sparePotions=spare.contains(where:{$0>0}) ? spare:nil
    }
    var petAP:Int {activePet.map{kennel.allAP($0)} ?? 0}
    var petPower:Double {activePet == .wagyu ? Double(kennel.wagyuPower):0}
    var petMoveMultiplier:Double {activePet == .dragon ? 1+Double(kennel.dragonMovePercent)/100:1}
    mutating func hatchPet(_ ticket:Int)->PetKind? {
        guard kennel.boxes>0,(0..<PetKind.ticketCount).contains(ticket) else {return nil}
        let kind=PetKind.hatch(ticket)
        if kennel.stars(kind)==PetCollection.maxStars {
            guard walkBag.wallet.purchased<=WalkLedger.upperBound-PetCollection.duplicateRefund else {return nil}
            var funds=walkBag
            funds.wallet.purchased+=PetCollection.duplicateRefund
            kennel.refunds+=1
            eventItems=funds
        } else {kennel[kind]+=1}
        kennel.boxes-=1
        return kind
    }
}

// Only the two regular spawn slots are eligible. Take a snapshot on dispatch
// so gear changes, a new catalog or restarting cannot reroll a finished hunt.
struct PetHunt {
    let foe:Foe
    let seconds:Double
    private(set) var kills:Int
    init(_ hero:Profile,_ stage:Stage,_ slot:Int) {
        let enemy=Foe(stage.pair[slot],stage.levels[slot],0,0,0,map:stage.id)
        foe=enemy
        let accuracy=hero.hitRate(enemy.reference,level:enemy.level)
        guard accuracy>0 else {seconds = .infinity;kills=0;return}
        let skill=hero.skill(0)
        func hit(_ crit:Bool)->Double {
            hero.outgoing(enemy.reference,level:enemy.level,skill:skill.multiplier,
                          critical:crit,power:1,roll:0.5,armorRoll:0.5)
        }
        let normal=hit(false),mean=normal+(hit(true)-normal)*hero.crit/100
        let attempts=ceil(enemy.full/mean)/accuracy
        let cadence=max(hero.hero.delay,skill.swingTime*0.73)
        // One trip between spawns plus target acquisition per enemy.
        let travel=stage.width/Double(stage.count)/max(1,hero.walkSpeed)
        seconds=attempts*cadence+travel+0.6
        let spawns=(stage.count+1-slot)/2
        kills=Int(PetTrip.duration*Double(spawns)/Double(stage.count)/seconds)
    }
    static func plan(_ hero:Profile,_ stage:Stage)->[PetHunt] {
        var model=hero
        model.attackTime=nil;model.cardBook?.veilTime=0
        return (0...1).map{PetHunt(model,stage,$0)}
    }
    // Whole monsters only. A hunt of fewer than ten cannot miss one
    // without exceeding 10%. The preview never consumes randomness.
    static func missRange(_ total:Int)->ClosedRange<Int> {
        let upper=total/10
        return min(upper,(total+99)/100)...upper
    }
    static func resolve(_ plan:[PetHunt],draw:(Int)->Int)->(hunts:[PetHunt],missed:Int) {
        let total=plan.reduce(0){$0+$1.kills}
        let range=missRange(total)
        let missed=range.lowerBound+(range.count>1 ? draw(range.count):0)
        var rows=plan
        // Sample missed targets without replacement across the two spawn
        // slots. Each planned target has the same chance to be missed.
        for i in 0..<missed {
            let slot=draw(total-i)<rows[0].kills ? 0:1
            rows[slot].kills-=1
        }
        return (rows,missed)
    }
}

struct PetLoot:Codable,Equatable {
    var gold=0,ore=0
    // Existing trip snapshots are immutable. New trips keep the six zeros for save compatibility.
    var potions=Array(repeating:0,count:6)
    var options=[Int:Int](),cards=[Int:Int]()
    var levels=[Int:Int]()
    var optionCount:Int {options.values.reduce(0,+)}
    var valid:Bool {
        let bounded:(Int)->Bool={(0...30_000).contains($0)}
        return (0...90_000_000_000_000).contains(gold) && bounded(ore)
            && potions.count==6 && potions.allSatisfy(bounded)
            && options.allSatisfy{(0..<Affix.ordinaryCount).contains($0.key) && bounded($0.value)}
            && cards.keys==levels.keys && cards.allSatisfy{(0..<25).contains($0.key) && bounded($0.value)}
            && levels.values.allSatisfy{(1...100).contains($0)}
    }
    static func hunt(_ plan:[PetHunt],kind:PetKind,pass:Bool,draw:(Int)->Int)->PetLoot {
        var loot=PetLoot()
        for row in plan where !row.foe.boss && row.kills>0 {
            loot.gold+=row.foe.goldReward*row.kills
            loot.rollDrops(row,cardDenominator:kind.adventureCardDenominator,draw:draw)
        }
        // Round only once, after combining both species and the Pass multiplier.
        loot.gold=loot.gold*(pass ? 3:1)/10
        return loot
    }
    private mutating func rollDrops(_ plan:PetHunt,cardDenominator:Int,draw:(Int)->Int) {
        let enemy=plan.foe
        for _ in 0..<plan.kills {
            if draw(cardDenominator)<LootKind.monsterCard.base {
                cards[enemy.species,default:0]+=1
                levels[enemy.species]=enemy.level
            }
            if draw(30_000)<LootKind.stoneOne.base {ore+=1}
            if draw(10_000)<LootKind.optionStone.base {
                let band=Affix.band(boss:false,roll:draw(100))
                let affix=Affix(draw(4),band.lowerBound+draw(band.count))
                options[affix.key,default:0]+=1
            }
        }
    }
    func deliver(_ hero:inout Profile)->Bool {
        guard valid,hero.coins<=Int.max-gold,hero.stones.stones<=StonePouch.limit-ore else {return false}
        var pouch=hero.stones,stock=hero.supplies,book=hero.book
        pouch.stones+=ore
        for (key,n) in options {
            guard pouch.count(key)<=StonePouch.limit-n else {return false}
            pouch.add(n,option:Affix(key:key))
        }
        var spare=hero.kennel.sparePotions ?? Array(repeating:0,count:6)
        for i in potions.indices {
            let delivered=min(potions[i],Supplies.limit-stock.counts[i])
            stock.counts[i]+=delivered
            spare[i]+=potions[i]-delivered
        }
        for (id,count) in cards {
            guard let level=levels[id],book.copies[id]+count<=(CardBook.copyLimit+(book.ranks[id]==0 ? 1:0)) else {return false}
            for _ in 0..<count {book.collect(id,level)}
        }
        if spare.contains(where:{$0>0}) {hero.kennel.sparePotions=spare}
        hero.coins+=gold;hero.stones=pouch;hero.supplies=stock
        if !cards.isEmpty {hero.book=book}
        return true
    }
}
struct PetTrip:Codable,Equatable {
    struct Hunt:Codable,Equatable {
        let species:Int,level:Int,kills:Int
    }
    static let duration=18_000.0
    let id:UUID,kind:PetKind,map:Int,started:Double,kills:Int,loot:PetLoot
    // Trips dispatched before build 201 only stored the combined kill count.
    let hunts:[Hunt]?
    let missed:Int?
    var valid:Bool {
        guard (1...50).contains(map),started.isFinite,started>0,(1...30_000).contains(kills),
              loot.valid,Set(loot.cards.keys).isSubset(of:Stage(map).pair),
              loot.cards.values.reduce(0,+)<=kills else {return false}
        guard let hunts else {return missed==nil}
        guard let missed,(0...3_000).contains(missed),kills+missed<=30_000,
              PetHunt.missRange(kills+missed).contains(missed) else {return false}
        return hunts.map(\.species)==Stage(map).pair && hunts.allSatisfy {
            (1...100).contains($0.level) && (0...kills).contains($0.kills) &&
            $0.kills >= (loot.cards[$0.species] ?? 0) && (loot.levels[$0.species] ?? $0.level)==$0.level
        } && hunts.reduce(0){$0+$1.kills}==kills
    }
    func huntsForClaim(_ hero:Profile)->[Hunt] {
        if let hunts {return hunts}
        // Preserve the legacy total. Approximate the split once using the
        // same hunting formula, with dropped cards as per-species minima.
        let plan=PetHunt.plan(hero,Stage(map))
        let total=plan[0].kills+plan[1].kills
        let estimate=total>0 ? (kills*plan[0].kills+total/2)/total:kills/2
        let first=max(loot.cards[plan[0].foe.species] ?? 0,
                      min(estimate,kills-(loot.cards[plan[1].foe.species] ?? 0)))
        return plan.enumerated().map { i,row in
            let id=row.foe.species
            return Hunt(species:id,level:loot.levels[id] ?? row.foe.level,kills:i==0 ? first:kills-first)
        }
    }
    func deadline(_ clock:BossClock,job:Int,practice:Bool)->Double? {
        if !clock.signedIn || practice {return started+Self.duration}
        return clock.petDeadline(job,map,id)
    }
    func ready(_ clock:BossClock,job:Int,practice:Bool)->Bool {
        guard let end=deadline(clock,job:job,practice:practice),
              let now=clock.estimate,now>=end else {return false}
        return clock.confirmed(end)
    }
}

struct PetClaim {
    struct Progress {
        let hunt:PetTrip.Hunt
        let prizes:[Bestiary.Prize]
    }
    let trip:PetTrip
    let progress:[Progress]
}

extension Profile {
    @discardableResult mutating func dispatchPet(_ kind:PetKind,map:Int,server:BossClock,pass:Bool,
                                                    draw:(Int)->Int={Int.random(in:0..<$0)})->Bool {
        guard (1...highest).contains(map),kennel.owns(kind),kennel.trip(kind)==nil,
              !kennel.trips.contains(where:{$0.map==map}),let now=server.estimate else {return false}
        let (plan,missed)=PetHunt.resolve(PetHunt.plan(self,Stage(map)),draw:draw)
        let kills=plan.reduce(0){$0+$1.kills}
        guard kills>0 else {return false}
        let loot=PetLoot.hunt(plan,kind:kind,pass:pass,draw:draw)
        var next=kennel
        let hunts=plan.map{PetTrip.Hunt(species:$0.foe.species,level:$0.foe.level,kills:$0.kills)}
        next.trips.append(PetTrip(id:UUID(),kind:kind,map:map,started:now,kills:kills,loot:loot,hunts:hunts,missed:missed))
        guard next.valid else {return false}
        kennel=next
        return true
    }
    mutating func claimPet(_ id:UUID,server:BossClock,practice:Bool=false)->PetClaim? {
        guard let i=kennel.trips.firstIndex(where:{$0.id==id}) else {return nil}
        var next=self
        let trip=next.kennel.trips.remove(at:i)
        guard trip.valid,trip.ready(server,job:job,practice:practice),trip.loot.deliver(&next) else {return nil}
        var log=next.bestiary ?? Bestiary()
        var progress=[PetClaim.Progress]()
        for hunt in trip.huntsForClaim(self) where hunt.kills>0 {
            let prizes=log.record(hunt.species,kills:hunt.kills)
            if prizes.contains(.card) {
                guard next.book.copies[hunt.species]<CardBook.copyLimit else {return nil}
                next.book.collect(hunt.species,hunt.level)
            }
            progress.append(.init(hunt:hunt,prizes:prizes))
        }
        next.bestiary=log
        guard next.valid else {return nil}
        self=next
        return PetClaim(trip:trip,progress:progress)
    }
}
