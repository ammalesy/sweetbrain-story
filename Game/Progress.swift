import Foundation

extension Comparable {
    func clamped(_ a:Self,_ b:Self) -> Self { min(b,max(a,self)) }
}
// Use the same components in combat, the forge, comparisons and item details.
struct GearStat {
    let name:String
    let base:Double
    let bonus:Int
    var total:Double {base+Double(bonus)}
    var caption:String {name+" "+statText(base)+(bonus>0 ? " + \(bonus)":"")}
}
struct GearScore {
    let base:Int,enhancement:Int,options:Int
    var total:Int {base+enhancement+options}
}
struct Gear: Codable, Equatable, Identifiable {
    var id = UUID()
    var slot:Int
    // Keep the original level of pre-48 items for their exact stats, set, art and resale value.
    // New loot only stores the tier. Equipping, filtering and repairs always use that tier.
    private let sourceLevel:Int
    var level:Int {Self.equipmentLevel(sourceLevel)}
    static func bossLevel(_ species:Int)->Int {(species-Species.bosses.lowerBound+1)*20}
    static func equipmentLevel(_ level:Int)->Int {max(1,level.clamped(1,100)/10*10)}
    var rarity:Int
    var protected:Bool?
    var isProtected:Bool {protected==true}
    var star:Bool?
    var bossID:Int?
    var upgrade:Upgrade?
    private var baseRoll:BaseRoll?
    private var rolledAP:Int?
    static let royalAP=2...10
    private enum CodingKeys:String,CodingKey {
        case id,slot,sourceLevel="level",rarity,star,bossID,upgrade,baseRoll,rolledAP,protected
    }
    init(slot:Int,level:Int,rarity:Int,star:Bool?=nil,bossID:Int?=nil,upgrade:Upgrade?=nil) {
        self.slot=slot;sourceLevel=level;self.rarity=rarity
        self.star=star;self.bossID=bossID;self.upgrade=upgrade
    }
    var starred:Bool {star==true}
    // Keep the tier used for textures separate from the six-piece set identity.
    var setKey:Int {bossID==Species.axiom ? Self.sets.count:set}
    var setName:String {bossID==Species.axiom ? Species.all[Species.axiom].name:Self.sets[set]}
    var royal:Bool {bossID != nil}
    var hasRoyalAP:Bool {slot==0 && royal && starred}
    var allAP:Int {
        guard hasRoyalAP else {return 0}
        if let rolledAP {return rolledAP}
        // Pre-50 items have a permanent random ID. Use it for the same bonus
        // in previews, primary saves and backups, even before the first save.
        let bytes=id.uuid
        return Self.royalAP.lowerBound+(Int(bytes.14)*256+Int(bytes.15))%Self.royalAP.count
    }
    // Slot frames identify origin and star status, independently of legacy rarity and locks.
    var frameColor:Int {
        if royal {return starred ? 0xff4b60:0xffcd52}
        return starred ? 0xbc7aff:0x9eb4d0
    }
    static let slots=["อาวุธ","หมวก","เสื้อเกราะ","ถุงมือ","รองเท้า","แหวน"]
    static let sets=["Berry","Honey","Luna","Thorn","Brass","Ember","Frost","Crystal","Dusk","Astral"]
    static let tiers=["Common","Fine","Rare","Epic","Legend"]
    static let colors=[0xdde9ff,0x76f4ae,0x69c6ff,0xea98ff,0xffc45d]
    var tier:String { (royal ? "BOSS ":"")+(starred ? "★":Self.tiers[rarity]) }
    var color:Int { starred ? 0xffdb72:bossID.map{Wardrobe.colors[$0-25]} ?? Self.colors[rarity] }
    var set:Int { (sourceLevel-1)/10 }
    private var legacyBudget:Double { (5+Double(sourceLevel)*1.55)*[1,1.18,1.38,1.68,2.04][rarity]*(royal ? 1.50:1) }
    private func component(_ name:String,_ raw:Double,primary:Bool=false)->GearStat {
        let initial=raw.rounded()*(starred ? 1.25:1)
        // Preserve the exact 25% rare bonus at +0. Never lose a fractional stat
        // when an item enters the integer enhancement system.
        guard plus>0 else {return GearStat(name:name,base:initial,bonus:0)}
        let base=Int(initial.rounded(.up))
        let growth=(base*3*plus+50)/100
        return GearStat(name:name,base:Double(base),bonus:growth+(primary ? plus:0))
    }
    private var attackStat:GearStat {
        let primary=slot==0 || slot==3 || slot==5
        if let roll=baseRoll {return component("ATK",primary ? Double(roll.main):0,primary:primary)}
        let raw:Double
        if slot==0 {
            raw=(15+Double(sourceLevel)*0.85)*[1,1.18,1.38,1.68,2.04][rarity]*(royal ? 1.50:1)
        } else {raw=legacyBudget*[0,0,0,0.34,0,0.25][slot]}
        return component("ATK",raw,primary:primary)
    }
    private var defenseStat:GearStat {
        let primary=slot==1 || slot==2 || slot==4
        let raw=baseRoll.map{primary ? Double($0.main):0} ?? (legacyBudget*[0,0.31,0.59,0,0.19,0][slot])
        return component("DEF",raw,primary:primary)
    }
    private var healthStat:GearStat {
        component("HP",baseRoll.map{Double($0.hp)} ?? (legacyBudget*[0,1.5,2.4,0,0.7,0.9][slot]))
    }
    private var critStat:GearStat {
        component("CRIT%",slot==3 || slot==5 ? Double(baseRoll?.utility ?? (1+rarity+sourceLevel/30)):0)
    }
    private var speedStat:GearStat {
        component("SPD",slot==4 ? Double(baseRoll?.utility ?? (rarity*6+8)):0)
    }
    var atk:Double {attackStat.total}
    var def:Double {defenseStat.total}
    var hp:Double {healthStat.total}
    var crit:Double {critStat.total}
    var speed:Double {speedStat.total}
    var statRows:[GearStat] {[attackStat,defenseStat,healthStat,critStat,speedStat].filter{$0.total>0}}
    var detailRows:[GearStat] {
        hasRoyalAP ? statRows+[GearStat(name:"ALL AP",base:Double(allAP),bonus:0)]:statRows
    }
    var scoreParts:GearScore {
        let a=attackStat,d=defenseStat,h=healthStat,c=critStat,s=speedStat
        let base=a.base*6 + d.base*4 + h.base + c.base*9 + s.base
        let extra=a.bonus*6 + d.bonus*4 + h.bonus + c.bonus*9 + s.bonus
        let apScore=Profile.perks.count*allAP*Affix.scorePerPoint
        return GearScore(base:Int(base.rounded()),enhancement:extra,options:options.reduce(apScore){$0+$1.score})
    }
    var score:Int {scoreParts.total}
    var sale:Int { (rarity+1)*(sourceLevel+9)*(starred ? 10:1)*(royal ? 5:1) }
    var bonuses:String {statRows.map(\.caption).joined(separator:"   •   ")+(hasRoyalAP ? "   •   ALL AP +\(allAP)":"")}
}

extension Gear {
    // Weapon ATK per ten levels sets the scale of the other ATK, DEF and HP bands.
    private enum Scale:Int,Codable {case monster=18,boss48=27,boss=54}
    // Store only the independent integer draws, before stars and forge bonuses.
    // Main is ATK or DEF. Utility is CRIT on gloves/rings and SPD on boots.
    private struct BaseRoll:Codable,Equatable {
        let main:Int,hp:Int,utility:Int
        let scale:Scale?
    }
    private struct Bands {
        let main:ClosedRange<Int>,hp:ClosedRange<Int>,utility:ClosedRange<Int>
        let scale:Scale
        init(slot:Int,level:Int,scale:Scale) {
            self.scale=scale
            let tier=level/10
            func band(_ step:Int,_ first:Int)->ClosedRange<Int> {
                let unit=Scale.monster.rawValue
                func scaled(_ value:Int)->Int {(value*scale.rawValue+unit/2)/unit}
                return scaled(tier==0 ? first:tier*step)...scaled((tier+1)*step)
            }
            let crit=1+tier/3
            switch slot {
            case 0:main=band(Scale.monster.rawValue,12);hp=0...0;utility=0...0
            case 1:main=band(5,2);hp=band(24,10);utility=0...0
            case 2:main=band(10,4);hp=band(40,16);utility=0...0
            case 3:main=band(6,2);hp=0...0;utility=crit...(crit+1)
            case 4:main=band(3,1);hp=band(12,5);utility=(5+tier)...(6+tier)
            case 5:main=band(4,1);hp=band(15,6);utility=crit...(crit+1)
            default:preconditionFailure("Invalid equipment slot")
            }
        }
        func roll(_ draw:(Int)->Int)->BaseRoll {
            func pick(_ range:ClosedRange<Int>)->Int {
                range.lowerBound + (range.count==1 ? 0:draw(range.count))
            }
            return BaseRoll(main:pick(main),hp:pick(hp),utility:pick(utility),scale:scale)
        }
        // Build 48 did not store its scale. Map each original roll to the same
        // relative position in the new range, including both rounded endpoints.
        func migrate(_ roll:BaseRoll,from old:Bands)->BaseRoll {
            func convert(_ value:Int,_ before:ClosedRange<Int>,_ after:ClosedRange<Int>)->Int {
                let width=before.upperBound-before.lowerBound
                guard width>0 else {return after.lowerBound}
                let offset=(value-before.lowerBound)*(after.upperBound-after.lowerBound)
                return after.lowerBound+(offset+width/2)/width
            }
            return BaseRoll(main:convert(roll.main,old.main,main),hp:convert(roll.hp,old.hp,hp),
                            utility:roll.utility,scale:scale)
        }
        func contains(_ value:BaseRoll)->Bool {
            main.contains(value.main) && hp.contains(value.hp) && utility.contains(value.utility)
        }
    }
    static func loot(level:Int,slot:Int,starred:Bool,bossID:Int?,draw:(Int)->Int)->Gear {
        let tier=equipmentLevel(level)
        var item=Gear(slot:slot,level:tier,rarity:0,star:starred,bossID:bossID)
        item.baseRoll=Bands(slot:slot,level:tier,scale:item.royal ? .boss:.monster).roll(draw)
        if item.hasRoyalAP {item.rolledAP=royalAP.lowerBound+draw(royalAP.count)}
        return item
    }
    // One mutually exclusive draw per kill, including bosses.
    static func drop(level:Int,bossID:Int?,roll:Int,slot:Int,pass:Bool=false,draw:(Int)->Int = {Int.random(in:0..<$0)})->Gear? {
        let scale=pass ? 13:1
        let rare=(bossID==nil ? LootKind.star:LootKind.bossStar).base*scale
        let normal=(bossID==nil ? LootKind.gear:LootKind.bossGear).base*scale
        guard (0..<(rare+normal)).contains(roll) else{return nil}
        return loot(level:level,slot:slot,starred:roll<rare,bossID:bossID,draw:draw)
    }
}
extension Gear {
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        id=try c.decode(UUID.self,forKey:.id)
        slot=try c.decode(Int.self,forKey:.slot)
        sourceLevel=try c.decode(Int.self,forKey:.sourceLevel)
        rarity=try c.decode(Int.self,forKey:.rarity)
        star=try c.decodeIfPresent(Bool.self,forKey:.star)
        protected=try c.decodeIfPresent(Bool.self,forKey:.protected)
        bossID=try c.decodeIfPresent(Int.self,forKey:.bossID)
        upgrade=try c.decodeIfPresent(Upgrade.self,forKey:.upgrade)
        baseRoll=try c.decodeIfPresent(BaseRoll.self,forKey:.baseRoll)
        rolledAP=try c.decodeIfPresent(Int.self,forKey:.rolledAP)
        if let rolledAP, !hasRoyalAP || !Self.royalAP.contains(rolledAP) {
            throw DecodingError.dataCorruptedError(forKey:.rolledAP,in:c,debugDescription:"Invalid boss weapon AP")
        }
        guard (1...100).contains(sourceLevel),Self.slots.indices.contains(slot) else {
            throw DecodingError.dataCorruptedError(forKey:.sourceLevel,in:c,debugDescription:"Invalid gear level or slot")
        }
        if let roll=baseRoll {
            let saved=roll.scale ?? (royal ? .boss48:.monster)
            let bands=Bands(slot:slot,level:level,scale:saved)
            guard sourceLevel==level,rarity==0,royal == (saved != .monster),bands.contains(roll) else {
                throw DecodingError.dataCorruptedError(forKey:.baseRoll,in:c,debugDescription:"Invalid gear roll")
            }
            if saved == .boss48 {
                baseRoll=Bands(slot:slot,level:level,scale:.boss).migrate(roll,from:bands)
            }
        }
        // Build 16 only awarded weapons. Derive missing rolls from the item's
        // persistent random UUID so loading a preview, backup or trial can't reroll it.
        if starred,var u=upgrade,u.rank>=10,(u.star10==nil || (u.rank>=20 && u.star20==nil)) {
            let bytes=id.uuid
            let rolls=[Int(bytes.0),Int(bytes.1)*256+Int(bytes.2),Int(bytes.3),Int(bytes.4)*256+Int(bytes.5)]
            u.awardStars {index,bound in rolls[index]%bound}
            upgrade=u
        }
    }
}
struct Wardrobe: Codable, Equatable {
    // IDs in boss order. Each triplet contains head, back and costume.
    static let slots=["หมวก","หลัง","ชุด"]
    static let names=["มงกุฎคชสาร","ปีกงาช้างมรกต","ชุดพญาเศวต","รัดเกลาครุฑ","ปีกครุฑพลาสมา","เกราะครุฑจักรกล",
                      "คาบูโตะเขาโอนิ","ปีกเพลิงฟูจิ","เกราะโอนิภูผา","เขามังกรคราส","ปีกมังกรมิติ","เกราะริวจิน",
                      "มงกุฎแกนสุริยะ","ปีกกลจักรโอเมกา","เกราะพิพากษา AXIOM"]
    static let colors=[0x52ebb1,0x47edff,0xff7547,0xef71ff,0xff3047]
    var owned=Set<Int>()
    var wearing:[Int?]=[nil,nil,nil]
    // Zero-based cosmetic override. Old saves default to the current class.
    var classOutfit:Int?=nil
    func outfitTier(_ unlocked:Int)->Int {
        guard let choice=classOutfit,(0...3).contains(choice),choice<=unlocked else {return unlocked}
        return choice
    }
    var valid:Bool {
        owned.allSatisfy{Self.names.indices.contains($0)} && wearing.count==3 &&
        wearing.enumerated().allSatisfy{slot,id in
            guard let id=id else {return true}
            return owned.contains(id) && id%3==slot
        }
    }
    mutating func toggle(_ id:Int) {
        guard owned.contains(id) else {return}
        wearing[id%3] = wearing[id%3]==id ? nil:id
    }
}

// Nearby drops share a marker, but keep every distinct rolled item.
struct GearPile:Codable {
    let x,y:Double
    var items:[Gear]
}

struct Profile: Codable {
    static let bagLimit=150
    // A missing key decodes as nil in version 1 saves.
    private var wardrobe:Wardrobe?
    var looks:Wardrobe {
        get {wardrobe ?? Wardrobe()}
        set {wardrobe=newValue}
    }
    // Keep training.xp on the scale understood by older builds and the admin.
    // Save the exact in-game amount too, so small gains survive round trips.
    private var training:Mastery?
    private struct BarProgress:Codable {
        let level:Int
        let xp:Int
        // Build 199 recorded an exact Job balance without the denominator.
        let bar:Int?
    }
    private var jobProgress:BarProgress?
    var mastery:Mastery {
        get {
            guard var m=training else {return Mastery()}
            guard version>=3,(1..<120).contains(m.level) else {return m}
            let old=Experience.savedJob[m.level]
            guard (0..<old).contains(m.xp) else {m.xp = -1;return m}
            if old==m.need {return m}
            let bar=jobProgress?.bar ?? Experience.build199Job[m.level]
            if let exact=jobProgress,exact.level==m.level,
               (bar==m.need || bar==Experience.build199Job[m.level]),
               (0..<bar).contains(exact.xp),exact.xp*old/bar==m.xp {
                m.xp=exact.xp*m.need/bar
            } else {
                // An old save or an admin edit takes precedence over stale progress.
                m.xp=m.xp*m.need/old
            }
            return m
        }
        set {
            var stored=newValue
            jobProgress=nil
            if version>=3,(1..<120).contains(stored.level),stored.need != Experience.savedJob[stored.level] {
                if (0..<stored.need).contains(stored.xp) {
                    jobProgress=BarProgress(level:stored.level,xp:stored.xp,bar:stored.need)
                    stored.xp=stored.xp*Experience.savedJob[stored.level]/stored.need
                } else {
                    stored.xp = -1
                }
            }
            training=stored
        }
    }
    // Missing in older saves. Each hero keeps a separate configuration.
    private var savedAuto:AutoOptions?
    var autoOptions:AutoOptions {
        get {savedAuto ?? AutoOptions()}
        set {savedAuto=newValue}
    }
    var style:Appearance?
    var appearance:Appearance {
        get {style?.forJob(job) ?? .starter(job)}
        set {style=newValue.forJob(job)}
    }
    // Missing only in saves from the level-only system. Freeze the old class
    // on load, before a new level can change what the hero is entitled to.
    var unlockedClass:Int?
    var version=4
    var vitality:VitalGrowth?
    var job:Int
    var partyPaid:Int?
    // Combat-only overlays for a borrowed copy. Never store in a save.
    var partyHP:Int?
    var partyAP:Int?
    var worldGold:Int?,worldGems:Int?,worldBoxes:Int?
    // The admin validates xp against the original catalog. Keep that wire
    // value proportional and save the unrounded balance alongside it.
    private var xp=0
    private var baseProgress:BarProgress?
    var baseXP:Int {
        get {
            guard version==4,(1..<100).contains(level) else {return xp}
            let old=Experience.savedBase[level]
            guard (0..<old).contains(xp) else {return -1}
            if let exact=baseProgress,exact.level==level,exact.bar==need,
               (0..<need).contains(exact.xp),exact.xp*old/need==xp {
                return exact.xp
            }
            return xp*need/old
        }
        set {
            baseProgress=nil
            guard version==4,(1..<100).contains(level) else {xp=newValue;return}
            guard (0..<need).contains(newValue) else {xp = -1;return}
            let old=Experience.savedBase[level]
            xp=newValue*old/need
            if newValue>0 && need != old {baseProgress=BarProgress(level:level,xp:newValue,bar:need)}
        }
    }
    var expDebt:Int?
    var balanceXP:Int {baseXP-(expDebt ?? 0)}
    @discardableResult mutating func loseExperience()->Int {
        guard level<100 else {return 0}
        let loss=max(1,(need+99)/100)
        let balance=balanceXP-loss
        baseXP=max(0,balance)
        expDebt=balance<0 ? -balance:nil
        return loss
    }
    var level=1, coins=0, stage=1, highest=1
    var finished=false

    // The old high-water mark can include a gate that the player never used.
    // Keep a per-hero list so visiting a town or previewing a map cannot unlock it.
    private var mapVisits:[Int]?
    var visitedFields:[Int] {
        if let visits=mapVisits {return visits}
        // Old saves had to clear each earlier field to reach the frontier.
        // The last field needs evidence of an actual visit.
        var result=Array(1..<highest)
        let town=campVisit.flatMap{$0.firstMap(saved:stage)}
        let atFrontier=town==nil ? stage==highest:(highest>1 && campVisit?.origin==highest)
        if atFrontier || finished || bossFields?[highest] != nil ||
            fieldLoot?[highest] != nil || (highest==1 && (bestiary?.total ?? 0)>0) {
            result.append(highest)
        }
        return result
    }
    func hasVisited(_ number:Int)->Bool {visitedFields.contains(number)}
    // Camps and fields have separate destinations, even though they share a stage ID.
    private var campVisits:[Int]?
    private var legacyCamps:[Int] {
        // Recover actual routes from pre-133 saves. A high-water mark or an
        // isolated field visit alone does not establish a camp crossing.
        var zones=Set<Int>()
        if let first=campVisit?.firstMap(saved:stage) {zones.insert((first-1)/10)}
        if let fields=mapVisits {
            if fields.contains(1) {zones.insert(0)} // Heroes start in the first camp.
            for zone in 1..<Stage.chapters.count where fields.contains(zone*10) && fields.contains(zone*10+1) {
                zones.insert(zone)
            }
        }
        if let log=quests {
            for id in log.active+log.finished {
                if let npc=Quest.byID[id]?.giver,npc.map==nil {zones.insert(npc.zone)}
            }
        }
        return zones.sorted()
    }
    func hasVisitedCamp(_ zone:Int)->Bool {
        Stage.chapters.indices.contains(zone) && (campVisits ?? legacyCamps).contains(zone)
    }
    mutating func enterMap(_ number:Int,town:Bool) {
        // Infer legacy visits from the old location before replacing it.
        if campVisits==nil {campVisits=legacyCamps}
        if mapVisits==nil {mapVisits=visitedFields}
        stage=number
        highest=max(highest,number)
        if town {
            let zone=(number-1)/10
            if !hasVisitedCamp(zone) {campVisits?.append(zone)}
        } else if !hasVisited(number) {mapVisits?.append(number)}
    }
    private var validVisits:Bool {
        if let maps=secretMaps,!maps.allSatisfy({(1...50).contains($0) && Stage($0).boss != nil}) {return false}
        if let camps=campVisits {
            guard camps.count<=Stage.chapters.count,camps.allSatisfy({Stage.chapters.indices.contains($0)}),
                  Set(camps).count==camps.count else {return false}
        }
        guard let visits=mapVisits else {return true}
        return visits.count<=50 && visits.allSatisfy{(1...highest).contains($0)} &&
            Set(visits).count==visits.count
    }
    // Legacy HP bottles restored 50%. Preserve that value as large bottles.
    #if DEBUG
    var debugRates:[Int]?
    var trialForge:[ForgeRate]?
    var deferredEquipment:[Gear]?
    #endif
    var nickname:String?
    var pvp:PvPRecord?
    var titleID:String?
    var lessons:LessonRecord?
    var campVisit:CampVisit?
    var pets:PetCollection?
    var kennel:PetCollection {
        get {pets ?? PetCollection()}
        set {pets=newValue}
    }
    var activePet:PetKind? {pets?.active}
    var bossFields:[Int:BossRecord]?
    var secretBossFields:[Int:BossRecord]?
    // Only an actual visit, or saved loot from that same hidden floor, reveals the gate.
    private(set) var secretMaps:Set<Int>?
    mutating func discoverSecret(_ map:Int) {
        if secretMaps==nil {secretMaps=[]}
        secretMaps?.insert(map)
    }
    func knowsSecret(_ map:Int)->Bool {
        secretMaps?.contains(map)==true || fieldLoot?[-map]?.isEmpty==false
    }
    var secretVisit:SecretVisit?
    var secretPass:Bool?
    #if DEBUG
    var testSecretPass:Bool?
    #endif
    var quests:QuestLog?
    var checkIn:CheckIn?
    var giftEXP:Int?,giftJob:Int?
    var daily:DailyLog?
    var dailyBoxes:Int?
    var dailyBottles:Int?
    var eventItems:WalkBag?
    var cardBook:CardBook?
    // Absent in independent hero saves. Stamped copies are snapshots, never loot.
    var albumRevision:UInt64?
    var bestiary:Bestiary?
    var potions:Int?
    // Remaining active field seconds, independent of wall time or the boss clock.
    var watch:EngineerWatch?
    var attackTime:Double?,armorTime:Double?
    func elixirTime(_ id:Int)->Double {(id==Supply.attack ? attackTime:armorTime) ?? 0}
    private var stock:Supplies?
    var supplies:Supplies {
        get {
            if let value=stock {return value}
            return Supplies(counts:[0,0,(potions ?? 0).clamped(0,Supplies.limit),0,0,0],shortcuts:[2,3])
        }
        set {stock=newValue;potions=nil}
    }
    var stockStones:StonePouch?
    var attributes=[0,0,0,0]
    var worn:[Gear]=[]
    var bag:[Gear]=[]
    private var fieldLoot:[Int:[GearPile]]?
    // Positive IDs are the original fields. Negative IDs isolate their secret floors.
    private var lootMap:Int {secretVisit==nil ? stage : -stage}
    var piles:[GearPile] {
        get {fieldLoot?[lootMap] ?? []}
        set {
            let key=lootMap
            if newValue.isEmpty {fieldLoot?[key]=nil;return}
            if fieldLoot==nil {fieldLoot=[:]}
            fieldLoot?[key]=newValue
        }
    }
    var muted=false // Legacy saves used one switch for both channels.
    var soundLevels:SoundLevels?
    var reduced=false
    init(job:Int) {
        self.job=job;stock=Supplies();unlockedClass=0
        worn=[Gear(slot:0,level:1,rarity:0)]
    }
    var hero:Job { Job.all[job] }
    var need:Int {level==100 ? 0:Experience.base[level]}
    var maxSet:Int { Dictionary(grouping:worn,by:\.setKey).values.map(\.count).max() ?? 0 }
    var crit:Double {
        let chance=Double(job==3 ? 19:9)+worn.reduce(0.0){$0+$1.crit}
        let extra=job==2 ? passive(5):job==3 ? passive(4):0
        return veiled ? 100:min(75,bonus(.critical)+chance+(maxSet>=6 ? 10:0)+extra*100)
    }
    var walkSpeed:Double {speed*Gait.walkScale}
    var speed:Double {(hero.speed+bonus(.speed)+worn.reduce(0.0){$0+$1.speed})*(bossRank(Species.axiom)>0 ? 2:1)*petMoveMultiplier}
    @discardableResult mutating func gain(_ amount:Int) -> Bool {
        if unlockedClass==nil {unlockedClass=classIndex}
        let old=level
        let balance=balanceXP+amount
        expDebt=balance<0 ? -balance:nil
        var remaining=max(0,balance)
        while level<100 && remaining>=need {
            var next=growth
            next.advance(job:job,intellect:int){Int.random(in:$0)}
            remaining-=need;level+=1;vitality=next
        }
        baseXP=level==100 ? 0:remaining
        #if DEBUG
        if level>old && deferredEquipment != nil {restoreEquipment()}
        #endif
        return level>old
    }
    @discardableResult mutating func equip(_ idx:Int) -> Bool {
        guard bag.indices.contains(idx),bag[idx].level<=level else { return false }
        let piece=bag.remove(at:idx)
        if let k=worn.firstIndex(where:{$0.slot==piece.slot}) {bag.insert(worn.remove(at:k),at:idx)}
        worn.append(piece)
        return true
    }
    mutating func best() {
        for slot in 0..<6 {
            let old=worn.first{$0.slot==slot}?.score ?? -1
            if let i=bag.indices.filter({bag[$0].slot==slot && bag[$0].level<=level}).max(by:{ bag[$0].score<bag[$1].score }), bag[i].score>old {equip(i)}
        }
    }
    // Incoming field loot must never shift a visible bag cell or forge selection.
    @discardableResult mutating func keep(_ g:Gear,append:Bool=false) -> Bool {
        guard bag.count<Self.bagLimit else {return false}
        if append {bag.append(g)} else {bag.insert(g,at:0)}
        return true
    }
    private var validEquipment:Bool {
        var ids=Set<UUID>()
        func check(_ g:Gear)->Bool {
            ids.insert(g.id).inserted && g.validUpgrade && (1...100).contains(g.level) &&
            Gear.colors.indices.contains(g.rarity) && Gear.slots.indices.contains(g.slot) &&
            Species.bosses.contains(g.bossID ?? 25)
        }
        guard bag.count<=Self.bagLimit,bag.allSatisfy(check),worn.allSatisfy(check),
              Set(worn.map(\.slot)).count==worn.count,worn.allSatisfy({$0.level<=level}) else {return false}
        for (map,piles) in fieldLoot ?? [:] {
            guard (1...50).contains(map) || ((-50 ... -10).contains(map) && Stage(-map).boss != nil) else {return false}
            let stage=Stage(abs(map))
            let width=max(stage.width,3*stage.originalWidth)
            for pile in piles {
                if map<0 && pile.y != 0 {return false}
                guard (0...width).contains(pile.x),(0...Stage.ceiling).contains(pile.y),
                      !pile.items.isEmpty,pile.items.allSatisfy(check) else {return false}
            }
        }
        return true
    }
    mutating func sell(_ idx:Int) {
        if bag.indices.contains(idx),!bag[idx].isProtected {coins+=bag.remove(at:idx).sale}
    }
    var valid:Bool {
        (pets?.valid ?? true) && (watch?.valid ?? true) && (pvp?.valid ?? true) && (albumRevision ?? 0)<UInt64.max && (1...4).contains(version) && (vitality?.valid ?? true) && autoOptions.valid && (bestiary?.valid ?? true) && (cardBook?.valid ?? true) && (eventItems?.valid ?? true) && (0...Supply.duration).contains(attackTime ?? 0) && (0...Supply.duration).contains(armorTime ?? 0) && supplies.valid && looks.valid && (0...Skill.tierLimit(level)).contains(classIndex) && mastery.valid(trainingLevel,legacy:version<3) && Skill.cardSkills.allSatisfy({!mastery.slots.contains($0) || skillRank($0)>0}) && (style?.valid ?? true) && (0...9_007_199_254_740_991).contains(expDebt ?? 0) && partyHP==nil && partyAP==nil && (partyPaid ?? 0)>=0 && xp>=0 && (0...3).contains(job) && (1...100).contains(level) &&
        (1...50).contains(highest) && (1...highest).contains(stage) && validVisits &&
        (campVisit.map{(1...highest).contains($0.origin)} ?? true) &&
        (secretVisit.map{campVisit==nil && $0.map==stage && Stage(stage).boss != nil && (0...SecretVisit.savedKillLimit).contains($0.regularKills)} ?? true) &&
        (secretBossFields?.allSatisfy{$0.value.valid(on:$0.key)} ?? true) &&
        (bossFields?.allSatisfy{$0.value.valid(on:$0.key)} ?? true) &&
        (version<4 || xp<max(1,level==100 ? 0:Experience.savedBase[level])) && attributes.count==4 &&
        attributes.allSatisfy{(0...495).contains($0)} && attributes.reduce(0,+)<=(level-1)*(version<4 ? 2:5) &&
        (0...WalkLedger.upperBound).contains(worldGold ?? 0) && (0...WalkLedger.upperBound).contains(worldGems ?? 0) &&
        (0...WalkLedger.upperBound).contains(worldBoxes ?? 0) && (worldBoxes ?? 0)<=walkBag.wallet.gearBoxes &&
        (checkIn?.valid ?? true) && (0...WalkLedger.upperBound).contains(giftEXP ?? 0) &&
        (0...WalkLedger.upperBound).contains(giftJob ?? 0) &&
        (daily?.valid ?? true) && (0...WalkLedger.upperBound).contains(dailyBoxes ?? 0) &&
        (0...WalkLedger.upperBound).contains(dailyBottles ?? 0) &&
        validEquipment && (stockStones?.valid ?? true) && (quests?.valid ?? true) && validAdvancement
    }
}

final class Saves {
    let defaults:UserDefaults
    let accountID:String?
    lazy var bossClock=BossClock(signedIn:accountID != nil)
    var saved:(()->Void)?
    var prioritySave:(()->Void)?
    var accountWarpUntil:TimeInterval?
    var confirmDelivery:(() async ->Bool)?
    init(_ d:UserDefaults = .standard,accountID:String?=nil) {defaults=d;self.accountID=accountID}
    // Each login (and the guest save) has its own UserDefaults domain.
    // Resolve legacy names before changing lastHero. Never create absent slots.
    static let nameKey="heroes.sharedName.v1"
    static let guestActive="astra.guest.active"
    static let guestOwner="astra.guestNameOwner"
    private(set) var discardedGuest=false
    var shouldResumeGuest:Bool {
        guard accountID==nil,!discardedGuest else {return false}
        if defaults.object(forKey:Self.guestActive) != nil {return defaults.bool(forKey:Self.guestActive)}
        // Pre-185 guests had slots but no explicit session marker.
        return (0...3).contains{realHero($0) != nil}
    }
    @discardableResult func discardGuest(movedTo destination:Saves?=nil)->Bool {
        guard accountID==nil,!discardedGuest,walking().retireGuestGrants() else {return false}
        let keep=Set((0...3).compactMap{destination?.realHero($0)?.style?.photo})
        var keys=[Self.nameKey,SharedAlbum.key,Self.guestOwner,"lastHero","guest.confirmedName",
                  "shop.secret.v1","shop.secret.debug.v1","admin.warp","shop.warp.debug",
                  "shop.warp.guest","astra.party.reports.1"]
        for job in 0...3 {
            for prefix in ["slot.","backup.","admin.slot.","admin.backup."] {
                let key=prefix+String(job)
                if let data=defaults.data(forKey:key),let hero=try? JSONDecoder().decode(Profile.self,from:data),
                   let photo=hero.style?.photo,!keep.contains(photo) {
                    try? FileManager.default.removeItem(at:Appearance.file(photo))
                }
                keys.append(key)
            }
            for prefix in ["admin.enabled.","shop.receipt.","admin.shop.receipt.","shop.starter.","admin.shop.starter.","shop.recipient."] {
                keys.append(prefix+String(job))
            }
        }
        keys+=defaults.dictionaryRepresentation().keys.filter{$0.hasPrefix("shop.local.")}
        discardedGuest=true
        for key in keys {defaults.removeObject(forKey:key)}
        defaults.set(false,forKey:Self.guestActive)
        shared=nil;sharedName=nil;secretUnlocked=false
        return true
    }
    private(set) lazy var sharedName:String? = {
        let last=defaults.integer(forKey:"lastHero").clamped(0,3)
        if let name=Self.checkedName(defaults.string(forKey:Self.nameKey)) {return name}
        for job in [last]+(0...3).filter({$0 != last}) {
            if let name=Self.checkedName(readSlot(job,scope:"")?.nickname) {
                defaults.set(name,forKey:Self.nameKey)
                return name
            }
        }
        return nil
    }()
    static func checkedName(_ value:String?)->String? {
        guard let value else {return nil}
        return NameEntry.validate(value,limit:NameEntry.legacyLimit)
    }
    func nameHeroes(_ value:String) {
        guard !discardedGuest,let name=NameEntry.validate(value,limit:NameEntry.limit),name != sharedName else {return}
        defaults.set(name,forKey:Self.nameKey)
        sharedName=name
        saved?()
    }
    func realHero(_ job:Int)->Profile? {
        guard let hero=readSlot(job,scope:"") else {return nil}
        var result=hero
        result.nickname=sharedName
        if let shared {result.book=shared.book;result.albumRevision=shared.revision}
        return result
    }
    private struct SharedAlbum:Codable {
        static let key="cards.shared.v1"
        let revision:UInt64,job:Int,book:CardBook
    }
    private lazy var shared=restoreAlbum()
    private(set) lazy var secretUnlocked=sharedSecretPass
    private func restoreAlbum()->SharedAlbum? {
        // Read at most one valid profile per job, always from the real slots.
        // A backup is an alternative to its primary, not a fifth collection.
        let last=defaults.integer(forKey:"lastHero").clamped(0,3)
        let jobs=[last]+(0...3).filter{$0 != last}
        let profiles=jobs.compactMap{readSlot($0,scope:"")}
        var latest:SharedAlbum?
        if let data=defaults.data(forKey:SharedAlbum.key),
           let album=try? JSONDecoder().decode(SharedAlbum.self,from:data),
           album.book.valid,(0...3).contains(album.job),album.revision>0,album.revision<UInt64.max {
            latest=album
        }
        // The profile commits first, together with box use or kill progress.
        // It can recover a missing or interrupted shared-album write.
        for p in profiles {
            if let revision=p.albumRevision,revision>(latest?.revision ?? 0),let book=p.cardBook {
                latest=SharedAlbum(revision:revision,job:p.job,book:book)
            }
        }
        if let latest {return latest}
        let books=profiles.compactMap(\.cardBook)
        guard !books.isEmpty else {return nil}
        return SharedAlbum(revision:0,job:last,book:CardBook.combineLegacy(books))
    }
    private func readSlot(_ job:Int,scope:String)->Profile? {
        for prefix in [scope+"slot.",scope+"backup."] {
            if let data=defaults.data(forKey:prefix+String(job)),
               var p=try? JSONDecoder().decode(Profile.self,from:data),p.valid && p.job==job {
                if p.version<4 {
                    let from:Int
                    if p.level==100 {from=1}
                    else if p.version==1 {from=60+p.level*9}
                    else if p.version==2 {from=LegacyExperience.base[p.level]}
                    else {from=Experience.v3Base[p.level]}
                    let converted=min(p.baseXP,from-1)*p.need/from
                    let legacyJob=p.version<3 ? p.mastery:nil
                    p.version=4;p.baseXP=converted
                    if var m=legacyJob {
                        let from=m.level==120 ? 1:LegacyExperience.job[m.level]
                        m.xp=m.xp*m.need/from
                        p.mastery=m
                    }
                    p.attributes=[0,0,0,0]
                    p.vitality=VitalGrowth.historical[p.job][p.level]
                }
                if p.unlockedClass==nil {p.unlockedClass=p.classIndex}
                let migrated=p.supplies;p.supplies=migrated
                p.style=p.style?.forJob(p.job)
                #if DEBUG
                p.refreshStarterTrial()
                #endif
                return p
            }
        }
        return nil
    }
    private func withAlbum(_ profile:Profile)->Profile {
        var p=profile
        p.nickname=sharedName
        if secretUnlocked {p.secretPass=true}
        #if DEBUG
        if defaults.bool(forKey:"shop.secret.debug.v1") {p.testSecretPass=true}
        #endif
        guard !isPractice(profile.job),let shared else {return p}
        // The setter also unbinds skills when another hero removed their cards.
        p.book=shared.book
        p.albumRevision=shared.revision
        return p
    }
    func load(_ job:Int)->Profile? {
        readSlot(job,scope:namespace(job)).map(withAlbum)
    }
    func loadOrCreate(_ job:Int)->Profile {
        if let existing=load(job) {return existing}
        // Only an unplayed class starts in town. Even a level-one field save
        // must resume outside after its first exit through the gate.
        var hero=Profile(job:job)
        hero.campVisit=CampVisit(origin:1,viaGate:true)
        return withAlbum(hero)
    }
    // The four slots travel together in a cloud revision. Derive the account
    // limit once per save domain and isolate disposable admin copies.
    func checkIns(for job:Int)->CheckIn? {
        let scope=namespace(job)
        return CheckIn.shared((0...3).compactMap{readSlot($0,scope:scope)?.checkIn})
    }
    // Cached by save domain, never by the currently selected character.
    private var claimedPacks=[String:Set<String>]()
    func firstPurchase(_ pack:DiamondPack,job:Int,includeTrials:Bool=true)->Bool {
        let scope=namespace(job)
        if !includeTrials {
            return !(0...3).contains{readSlot($0,scope:scope)?.walkBag.wallet.firstPurchases?[pack.productID] != nil}
        }
        if claimedPacks[scope]==nil {
            claimedPacks[scope]=(0...3).reduce(into:Set<String>()) { ids,slot in
                if let hero=readSlot(slot,scope:scope) {ids.formUnion(hero.claimedProducts(practice:!scope.isEmpty))}
            }
        }
        return claimedPacks[scope]?.contains(pack.productID) != true
    }
    private var watchDays=[String:(day:Int,count:Int)]()
    func watchPurchases(for job:Int)->(day:Int,count:Int) {
        let scope=namespace(job)
        if let cached=watchDays[scope] {return cached}
        let records=(0...3).compactMap{readSlot($0,scope:scope)?.watch}
        let day=records.map(\.day).max() ?? -1
        let count=records.filter{$0.day==day}.reduce(0){$0+$1.boughtToday}
        watchDays[scope]=(day,count)
        return (day,count)
    }
    func lastWatchDay(for job:Int)->Int {watchPurchases(for:job).day}
    #if DEBUG
    func resetTrialWatchDay() {watchDays["admin."]=nil}
    #endif
    private func namespace(_ job:Int)->String {
        #if DEBUG
        if inTrial(job) {return "admin."}
        #endif
        return ""
    }
    func write(_ profile:Profile) {write(profile,selectHero:true)}
    func write(_ profile:Profile,selectHero:Bool) {
        guard !discardedGuest,profile.valid else {return}
        var p=profile
        let scope=namespace(p.job)
        if sharedName==nil,scope.isEmpty,let name=Self.checkedName(p.nickname) {
            sharedName=name;defaults.set(name,forKey:Self.nameKey)
        }
        p.nickname=sharedName
        var update:SharedAlbum?
        if scope.isEmpty {
            // A new hero or a stale menu snapshot must not reset another hero's book.
            if let current=shared, p.cardBook==nil ||
                (p.job != current.job && (p.albumRevision ?? current.revision)<current.revision) {
                p=withAlbum(p)
            }
            if let book=p.cardBook {
                let revision=shared?.revision ?? 0
                if revision==0 || shared?.book != book {
                    update=SharedAlbum(revision:revision+1,job:p.job,book:book)
                }
                p.albumRevision=update?.revision ?? revision
            }
        }
        guard let data=try? JSONEncoder().encode(p) else {return}
        let key=scope+"slot.\(p.job)"
        func newDefeat(_ current:[Int:BossRecord]?,_ prior:[Int:BossRecord]?)->Bool {
            current?.contains { map,record in
                guard case .defeated(_,_,let id)=record else {return false}
                if case .defeated(_,_,let before)=prior?[map] {return id != before}
                return true
            } == true
        }
        var priority=false
        if let old=defaults.data(forKey:key),let last=try? JSONDecoder().decode(Profile.self,from:old),last.valid {
            priority = p.pets != last.pets || p.expDebt != last.expDebt || p.partyPaid != last.partyPaid || p.watch?.count != last.watch?.count || p.watch?.stacks != last.watch?.stacks ||
                p.daily?.day != last.daily?.day || p.daily?.accepted != last.daily?.accepted || p.daily?.claimed != last.daily?.claimed || p.dailyBoxes != last.dailyBoxes ||
                p.checkIn != last.checkIn || p.giftEXP != last.giftEXP || p.giftJob != last.giftJob ||
                p.dailyBottles != last.dailyBottles || p.eventItems != last.eventItems || p.secretPass != last.secretPass || p.secretMaps != last.secretMaps ||
                newDefeat(p.bossFields,last.bossFields) || newDefeat(p.secretBossFields,last.secretBossFields)
            defaults.set(old,forKey:scope+"backup.\(p.job)")
        }
        defaults.set(data,forKey:key)
        claimedPacks[scope]?.formUnion(p.claimedProducts(practice:!scope.isEmpty))
        if p.watch != nil {watchDays[scope]=nil}
        #if DEBUG
        if p.testSecretPass==true {defaults.set(true,forKey:"shop.secret.debug.v1")}
        #endif
        if scope.isEmpty && p.secretPass==true && !secretUnlocked {
            defaults.set(true,forKey:"shop.secret.v1");secretUnlocked=true
        }
        if let update {
            shared=update
            if let bytes=try? JSONEncoder().encode(update) {defaults.set(bytes,forKey:SharedAlbum.key)}
        }
        if selectHero {defaults.set(p.job,forKey:"lastHero")}
        if scope.isEmpty {saved?();if priority {prioritySave?()}}
    }
}
