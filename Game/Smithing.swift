import Foundation

struct Affix:Codable,Equatable {
    let stat:Int,value:Int
    static let attack=4,defense=5
    static let names=Profile.perks+["ATK","DEF"]
    static let combatRange=50...100
    static let ordinaryCount=60
    static let total=ordinaryCount+2*combatRange.count
    var combat:Bool {stat==Self.attack || stat==Self.defense}
    var key:Int {
        combat ? Self.ordinaryCount+(stat-Self.attack)*Self.combatRange.count+value-Self.combatRange.lowerBound:stat*15+value-1
    }
    static let scorePerPoint=3
    var score:Int {value*Self.scorePerPoint}
    var valid:Bool {combat ? Self.combatRange.contains(value):(0..<4).contains(stat) && (1...15).contains(value)}
    var maxed:Bool {value==(combat ? Self.combatRange.upperBound:15)}
    var caption:String {"\(Self.names[stat]) +\(value)"+(maxed ? " ★":"")}
    init(_ stat:Int,_ value:Int) {self.stat=stat;self.value=value}
    init(key:Int) {
        if key<Self.ordinaryCount {self.init(key/15,key%15+1);return}
        let n=key-Self.ordinaryCount
        self.init(Self.attack+n/Self.combatRange.count,Self.combatRange.lowerBound+n%Self.combatRange.count)
    }
    // Conditional weights apply only after the independent option drop succeeds.
    static func band(boss:Bool,roll:Int)->ClosedRange<Int> {
        if roll < (boss ? 95:97) {return 1...4}
        if roll < (boss ? 98:99) {return 5...9}
        return 10...15
    }
}

enum ForgeTool:Int,CaseIterable {
    case chisel=8,tin
    static let price=1_500_000
    var nameKey:String {self == .chisel ? "tool.chisel":"tool.tin"}
    var tint:Int {self == .chisel ? 0xffca74:0xaeeaff}
    func fits(_ gear:Gear)->Bool {
        switch self {
        case .chisel:return gear.slot==0 && gear.socketCount>0
        case .tin:return gear.starred && gear.plus>=10 && gear.upgrade?.star10 != nil
        }
    }
}

struct StonePouch:Codable,Equatable {
    static let limit=999_999_999
    var stones=0,counts=Array(repeating:0,count:Affix.ordinaryCount)
    // Keep the legacy 4 × 15 grid intact for older saves and admin edits.
    private var combatCounts:[Int]?
    private var chisels:Int?,tin:Int?
    init(stones:Int=0) {self.stones=stones}
    subscript(tool:ForgeTool)->Int {
        get {tool == .chisel ? (chisels ?? 0):(tin ?? 0)}
        set {if tool == .chisel {chisels=newValue} else {tin=newValue}}
    }
    static let combatCount=Affix.total-Affix.ordinaryCount
    var valid:Bool {
        let range=0...Self.limit
        return counts.count==Affix.ordinaryCount && range.contains(stones) && counts.allSatisfy(range.contains)
            && (combatCounts.map{$0.count==Self.combatCount && $0.allSatisfy(range.contains)} ?? true)
            && ForgeTool.allCases.allSatisfy{range.contains(self[$0])}
    }
    func count(_ key:Int)->Int {
        if counts.indices.contains(key) {return counts[key]}
        guard (Affix.ordinaryCount..<Affix.total).contains(key),let combatCounts else {return 0}
        return combatCounts[key-Affix.ordinaryCount]
    }
    private mutating func setCount(_ key:Int,_ amount:Int) {
        if key<Affix.ordinaryCount {counts[key]=amount;return}
        if combatCounts==nil {combatCounts=Array(repeating:0,count:Self.combatCount)}
        combatCounts![key-Affix.ordinaryCount]=amount
    }
    mutating func consume(_ stone:Affix)->Bool {
        guard stone.valid,count(stone.key)>0 else {return false}
        setCount(stone.key,count(stone.key)-1)
        return true
    }
    var available:[Int] {
        let end=combatCounts==nil ? Affix.ordinaryCount:Affix.total
        return (0..<end).filter{count($0)>0}.sorted{a,b in
            let left=Affix(key:a),right=Affix(key:b)
            return left.stat==right.stat ? a>b:a<b
        }
    }
    // Work on a copy so repeated picks and failed rolls cannot lose any stones.
    func afterSelecting(_ keys:[Int])->StonePouch? {
        guard let first=keys.first else {return self}
        guard keys.count<=3 else {return nil}
        var next=self
        for key in keys {
            guard counts.indices.contains(key),key/15==first/15,next.counts[key]>0 else {return nil}
            next.counts[key]-=1
        }
        return next
    }
    func readyToCombine(_ keys:[Int])->StonePouch? {
        guard keys.count==3,let stock=afterSelecting(keys) else {return nil}
        let first=keys[0]/15*15
        guard stock.counts[(first+4)...(first+14)].allSatisfy({$0<Self.limit}) else {return nil}
        return stock
    }
    mutating func combine(_ keys:[Int],roll:()->Int = {Int.random(in:5...15)})->Affix? {
        guard var stock=readyToCombine(keys) else {return nil}
        let value=roll()
        guard (5...15).contains(value) else {return nil}
        let result=Affix(keys[0]/15,value)
        stock.counts[result.key]+=1
        self=stock
        return result
    }
    mutating func add(_ amount:Int,option:Affix?=nil) {
        guard amount>0 else {return}
        if let o=option {
            guard o.valid else {return}
            let n=count(o.key)
            setCount(o.key,n+min(amount,Self.limit-n))
        } else {stones+=min(amount,Self.limit-stones)}
    }
}

struct Upgrade:Codable,Equatable {
    var rank=0,locked=false
    // Keep the first socket's original save key for build 16.
    var socket:Affix?,socket2:Affix?,star10:Affix?,star20:Affix?

    // New sockets are encoded separately so older clients still decode the character.
    var combatSocket:Affix?,combatSocket2:Affix?
    var first:Affix? {socket ?? combatSocket}
    var second:Affix? {socket2 ?? combatSocket2}
    mutating func setSockets(_ first:Affix?,_ second:Affix?) {
        // Keep the normal socket in slot one for readers that only know the four AP stones.
        if first?.combat==true,let second,!second.combat {
            setSockets(second,first);return
        }
        socket=first?.combat==true ? nil:first
        socket2=second?.combat==true ? nil:second
        combatSocket=first?.combat==true ? first:nil
        combatSocket2=second?.combat==true ? second:nil
    }
    // Each threshold has its own roll, separate from both sockets.
    mutating func awardStars(_ draw:(_ index:Int,_ bound:Int)->Int) {
        if rank>=10 && star10==nil {star10=Affix(draw(0,4),1+draw(1,5))}
        if rank>=20 && star20==nil {star20=Affix(draw(2,4),6+draw(3,10))}
    }
}

extension Gear {
    var plus:Int {upgrade?.rank ?? 0}
    var locked:Bool {upgrade?.locked ?? false}
    var invested:Bool {plus>0 || socketCount>0 || locked}
    var socketCount:Int {upgrade?.second != nil ? 2:upgrade?.first != nil ? 1:0}
    var canInfuse:Bool {socketCount<2}
    var options:[Affix] {
        guard let u=upgrade else {return []}
        return [u.first,u.second,u.star10,u.star20].compactMap{$0}
    }
    var validUpgrade:Bool {
        guard let u=upgrade else {return true}
        guard (0...20).contains(u.rank),(!u.locked || (0...19).contains(u.rank)),
              u.socket?.combat != true,u.socket2?.combat != true,
              u.combatSocket.map({$0.combat && u.socket==nil}) ?? true,
              u.combatSocket2.map({$0.combat && u.socket2==nil}) ?? true,
              u.first?.valid != false,u.second?.valid != false,
              u.second==nil || u.first != nil else {return false}
        guard (u.star10 != nil)==(starred && plus>=10),(u.star20 != nil)==(starred && plus>=20) else {return false}
        if let a=u.star10, !a.valid || a.value>5 {return false}
        if let a=u.star20, !a.valid || a.combat || a.value<6 {return false}
        return true
    }
    var band:Int {min(3,plus/5)}
    private static let stoneCosts=[1,2,5,10]
    var cost:Int {Self.stoneCosts[band]}
    // Sum completed steps before rounding. Lost attempts and repairs are never counted.
    var spentOnSuccess:Int {(0..<plus).reduce(0){$0+Self.stoneCosts[$1/5]}}
    var dismantleStones:Int {spentOnSuccess/2}
    var infusedStones:[Affix] {[upgrade?.first,upgrade?.second].compactMap{$0}}
    func stoneBonus(_ stat:Int)->Int {
        guard let u=upgrade else {return 0}
        func bonus(_ stone:Affix?)->Int {
            guard let stone,stone.stat==stat else {return 0}
            return stone.value
        }
        return bonus(u.first)+bonus(u.second)
    }
    var repairCost:Int {band<=1 ? 2:5}
    func matches(_ other:Gear)->Bool {other.id != id && other.slot==slot && other.level==level}
    var nextPreview:Gear {
        var item=self,u=upgrade ?? Upgrade()
        u.rank=min(20,plus+1);item.upgrade=u
        return item
    }
}

struct DismantleReceipt:Equatable {
    let item:Gear
    let returned:[Affix]
    var gold:Int {item.sale}
    var stones:Int {item.dismantleStones}
    static let returnChance=50
}

enum SmithOutcome:Int {case success,unchanged,locked,repaired,infused,removed,rerolled}
struct ForgeRate:Codable,Equatable {
    var success:Int,lock:Int
    var miss:Int {100-success-lock}
    var valid:Bool {(0...100).contains(success) && (0...100).contains(lock) && miss>=0}
    static let normal=[ForgeRate(success:100,lock:0),ForgeRate(success:60,lock:5),
                       ForgeRate(success:50,lock:5),ForgeRate(success:20,lock:30)]
    func outcome(_ roll:Int)->SmithOutcome {
        if roll<success {return .success}
        return roll<success+lock ? .locked:.unchanged
    }
}
enum SmithRequest:Equatable {
    case strike,infuse(Affix),repair(Set<UUID>),chisel(Int),tin
}
struct SmithResult {
    let before:Gear,after:Gear,outcome:SmithOutcome
    var awarded:Affix? {
        guard outcome == .success else {return nil}
        return after.plus==10 ? after.upgrade?.star10:after.plus==20 ? after.upgrade?.star20:nil
    }
}
extension Profile {
    var stones:StonePouch {
        get {stockStones ?? StonePouch()}
        set {stockStones=newValue}
    }
    var rates:[ForgeRate] {
        #if DEBUG
        if let custom=trialForge,custom.count==4,custom.allSatisfy(\.valid) {return custom}
        #endif
        return ForgeRate.normal
    }
    func item(_ id:UUID)->Gear? {worn.first{$0.id==id} ?? bag.first{$0.id==id}}
    func canDismantle(_ item:Gear)->Bool {
        guard !item.isProtected,item.validUpgrade,item.plus>0,bag.contains(item),!worn.contains(where:{$0.id==item.id}),
              coins<=Int.max-item.sale else {return false}
        let pouch=stones
        guard pouch.valid,pouch.stones<=StonePouch.limit-item.dismantleStones else {return false}
        // Reserve space for both possible returns, even if both sockets are identical.
        let groups=Dictionary(grouping:item.infusedStones,by:{$0.key})
        return groups.allSatisfy{pouch.count($0.key)<=StonePouch.limit-$0.value.count}
    }
    mutating func dismantle(_ snapshot:Gear,random:(Int)->Int = {Int.random(in:0..<$0)})->DismantleReceipt? {
        guard canDismantle(snapshot),let index=bag.firstIndex(of:snapshot) else {return nil}
        let returned=snapshot.infusedStones.filter{_ in random(100)<DismantleReceipt.returnChance}
        let receipt=DismantleReceipt(item:snapshot,returned:returned)
        var stock=stones
        stock.add(receipt.stones)
        for option in returned {stock.add(1,option:option)}
        bag.remove(at:index)
        coins+=receipt.gold
        stones=stock
        return receipt
    }
    func donors(_ target:Gear)->[Gear] {bag.filter{!$0.isProtected && target.matches($0)}}
    // Find by permanent ID, recheck every resource, then commit exactly once.
    // The animation is presentation only. Nothing is debited on redraw or resume.
    mutating func smith(_ original:Gear,_ request:SmithRequest,
                        random:(Int)->Int = {Int.random(in:0..<$0)})->SmithResult? {
        guard item(original.id)==original,original.validUpgrade else {return nil}
        var result=original,u=original.upgrade ?? Upgrade(),stock=stones
        let state:SmithOutcome
        switch request {
        case .strike:
            guard !u.locked,u.rank<20,stock.stones>=original.cost else {return nil}
            state=rates[original.band].outcome(random(100))
            stock.stones-=original.cost
            if state == .locked {u.locked=true}
            if state == .success {
                u.rank+=1
                if original.starred {u.awardStars {_,bound in random(bound)}}
            }
        case .infuse(let o):
            guard original.canInfuse,stock.consume(o) else {return nil}
            if let first=u.first {u.setSockets(first,o)} else {u.setSockets(o,nil)}
            state = .infused
        case .chisel(let index):
            guard ForgeTool.chisel.fits(original),stock[.chisel]>0,
                  original.infusedStones.indices.contains(index) else {return nil}
            u.setSockets(index==0 ? u.second:u.first,nil)
            stock[.chisel]-=1;state = .removed
        case .tin:
            guard ForgeTool.tin.fits(original),stock[.tin]>0 else {return nil}
            u.star10=nil;u.star20=nil
            u.awardStars {_,bound in random(bound)}
            stock[.tin]-=1;state = .rerolled
        case .repair(let ids):
            guard u.locked,ids.count==original.repairCost,
                  Set(donors(original).map(\.id)).isSuperset(of:ids),
                  !worn.contains(where:{ids.contains($0.id)}) else {return nil}
            u.locked=false;state = .repaired
        }
        result.upgrade=u
        guard result.validUpgrade else {return nil}
        if let n=worn.firstIndex(where:{$0.id==original.id}) {worn[n]=result}
        else if let n=bag.firstIndex(where:{$0.id==original.id}) {bag[n]=result}
        else {return nil}
        if case .repair(let ids)=request {bag.removeAll{ids.contains($0.id)}}
        stones=stock
        return SmithResult(before:original,after:result,outcome:state)
    }
}
extension Battle {
    func stoneLoot(_ f:Foe) {
        let boss=f.boss
        if random(10000)<odds(boss ? .stoneTen:.stoneOne) {
            let count=boss ? 10:1
            p.stones.add(count)
            stoneFlight(f,0,0x71f5ff,"หินตีบวก ×\(count)",0)
        }
        if random(10000)<odds(boss ? .bossOption:.optionStone) {
            let band=Affix.band(boss:boss,roll:random(100))
            let o=Affix(random(4),band.lowerBound+random(band.count))
            p.stones.add(1,option:o)
            stoneFlight(f,o.stat+1,SmithArt.colors[o.stat+1],o.caption,45)
        }
    }
    private func stoneFlight(_ f:Foe,_ gem:Int,_ color:Int,_ label:String,_ offset:Double) {
        let px=f.x+offset,py=f.mid+45+offset
        fx(.drop,px,py,color,50,0.86,(x-px)/0.86,(y+44-py)/0.86,0,"stone\(gem)")
        fx(.number,px,py,color,19,1.25,0,60,0,label,delay:0.2)
    }
}
