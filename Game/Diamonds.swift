import Foundation

struct DiamondPack:Equatable {
    let dollars:Int
    let isStarter:Bool
    init(dollars:Int,isStarter:Bool=false) {self.dollars=dollars;self.isStarter=isStarter}
    static let starter=Self(dollars:1,isStarter:true)
    static let all=[1,2,3,5,10,15,20,30,50,100].map{Self(dollars:$0)}
    static let products=all+[starter]
    var base:Int {35*dollars}
    var bonus:Int {dollars==1 ? 0:(base+9)/10}
    var amount:Int {base+bonus}
    var cents:Int {dollars*100-1}
    var usd:String {"$\(dollars-1).99"}
    var productID:String {isStarter ? "com.nuizoro.sweetbrainstory.firsttopup":"com.nuizoro.sweetbrainstory.diamonds.\(cents)"}
    func payout(first:Bool,quantity:Int=1)->Int {
        // One unit gets double the base instead of the normal bonus.
        amount*quantity+(first && !isStarter ? base*2-amount:0)
    }
}

enum StarterOffer {
    static let levels=[10,20]
    static let count=levels.count*Gear.slots.count
    static let preview=equipment()
    static func equipment()->[Gear] {
        // Take the upper endpoint of every independent roll before applying +5.
        levels.flatMap { level in
            Gear.slots.indices.map { slot in
                var gear=Gear.loot(level:level,slot:slot,starred:true,bossID:nil){$0-1}
                gear.upgrade=Upgrade(rank:5)
                return gear
            }
        }
    }
}

// Account time is still backed by warp_until so existing days and renewals survive the upgrade.
enum EngineerPass {
    static func price(_ base:Int,active:Bool)->Int {active ? max(1,base*7/10):base}
    static func watches(_ active:Bool)->Int {active ? 3:1}
    static func attempts(_ active:Bool)->Int {active ? 8:3}
}

enum DiamondItem:Int,CaseIterable {
    case cards,equipment,ore,strength,intellect,luck,dexterity,pass,warp,chisel,tin,attack,defense,petBox,gold
    static let goldPerDiamond=10_000
    var tool:ForgeTool? {
        switch self {case .chisel:return .chisel;case .tin:return .tin;default:return nil}
    }
    var rolls:ClosedRange<Int> {self == .attack || self == .defense ? Affix.combatRange:5...15}
    var price:Int {
        switch self {
        case .gold:return 1
        case .cards:return 300
        case .equipment:return 200
        case .petBox:return 999
        case .chisel,.tin:return 1_500
        case .attack,.defense:return 1_500
        case .ore:return 10
        case .pass:return 399
        case .warp:return 349
        case .strength,.intellect,.luck,.dexterity:return 99
        }
    }
    var stat:Int? {
        switch self {
        case .attack:return Affix.attack
        case .defense:return Affix.defense
        case .strength:return 0
        case .intellect:return 2
        case .luck:return 3
        case .dexterity:return 1
        default:return nil
        }
    }
}

// Keep shop boxes separate from the cumulative Apple Health grants.
// Consuming a box uses the same inventory and roll as an event box.
struct DiamondWallet:Codable,Equatable {
    var purchased=0,spent=0,cardBoxes=0,gearBoxes=0
    var transactions=Set<UInt64>()
    // Only purchases made under this promotion count. Keep StoreKit IDs
    // as decimal strings in the index so the API never rounds them.
    var firstPurchases:[String:String]?
    var duo:Int? // Cumulative, server-issued credits for this character.
    var valid:Bool {
        if let firstPurchases {
            guard Set(firstPurchases.values).count==firstPurchases.count,
                  firstPurchases.allSatisfy({ key,id in
                      DiamondPack.products.contains{$0.productID==key} &&
                          UInt64(id).map{String($0)==id && transactions.contains($0)}==true
                  }) else {return false}
        }
        return [purchased,spent,cardBoxes,gearBoxes,duo ?? 0].allSatisfy{(0...WalkLedger.upperBound).contains($0)}
    }
    func boxes(_ item:WalkPrize)->Int {
        item == .box ? cardBoxes:item == .gearBox ? gearBoxes:0
    }
}

extension WalkBag {
    var wallet:DiamondWallet {
        get {shop ?? DiamondWallet()}
        set {shop=newValue}
    }
    func received(_ item:WalkPrize)->Int {delivered[item.rawValue]+wallet.boxes(item)}
    var earnedDiamonds:Int {delivered[WalkPrize.diamond.rawValue]*WalkPrize.diamond.amount+wallet.purchased+(wallet.duo ?? 0)}
    mutating func debit(_ cost:Int) {
        var due=cost
        #if DEBUG
        if let free=trialDiamonds {
            let amount=min(free,due)
            trialDiamonds=free-amount;due-=amount
        }
        #endif
        wallet.spent+=due
    }
}

extension Profile {
    var hasSecretPass:Bool {
        #if DEBUG
        if testSecretPass==true {return true}
        #endif
        return secretPass==true
    }
    func diamondLimit(_ item:DiamondItem)->Int {
        let bag=walkBag
        var spendable=WalkLedger.upperBound-bag.wallet.spent
        #if DEBUG
        spendable+=bag.trialDiamonds ?? 0
        #endif
        let funded=min(spendable,bag.diamonds)/item.price
        if let tool=item.tool {return min(funded,StonePouch.limit-stones[tool])}
        switch item {
        case .gold:
            guard (0...WalkLedger.upperBound).contains(coins) else {return 0}
            return min(funded,(WalkLedger.upperBound-coins)/DiamondItem.goldPerDiamond)
        case .petBox:return min(funded,WalkLedger.upperBound-kennel.boxes)
        case .cards:return min(funded,WalkLedger.upperBound-bag.wallet.cardBoxes)
        case .equipment:return min(funded,WalkLedger.upperBound-bag.wallet.gearBoxes)
        case .ore:return min(funded,StonePouch.limit-stones.stones)
        case .warp:return funded
        case .pass:return hasSecretPass ? 0:min(funded,1)
        default:
            guard let stat=item.stat else {return 0}
            // Bound the number of independent rolls on the game thread.
            let stock=stones
            let space=item.rolls.reduce(0){$0+StonePouch.limit-stock.count(Affix(stat,$1).key)}
            return min(funded,space,9_999)
        }
    }

    // Debit and delivery are validated and written in the same profile.
    @discardableResult mutating func buyWithDiamonds(_ item:DiamondItem,quantity:Int=1,
                                                     roll:(()->Int)?=nil)->Bool {
        guard quantity>0,quantity<=diamondLimit(item) else {return false}
        var next=self,bag=walkBag
        switch item {
        case .gold:next.coins+=quantity*DiamondItem.goldPerDiamond
        case .petBox:next.kennel.boxes+=quantity
        case .cards:bag.wallet.cardBoxes+=quantity
        case .equipment:bag.wallet.gearBoxes+=quantity
        case .ore:next.stones.add(quantity)
        case .chisel,.tin:
            guard let tool=item.tool else {return false}
            next.stones[tool]+=quantity
        case .pass:next.secretPass=true
        case .warp:return false // Only the account purchase path can deliver time.
        default:
            guard let index=item.stat else {return false}
            var pouch=stones
            for _ in 0..<quantity {
                let option=Affix(index,roll?() ?? Int.random(in:item.rolls))
                guard item.rolls.contains(option.value),pouch.count(option.key)<StonePouch.limit else {return false}
                pouch.add(1,option:option)
            }
            next.stones=pouch
        }
        bag.debit(item.price*quantity)
        next.eventItems=bag
        guard next.valid else {return false}
        self=next
        return true
    }

    #if DEBUG
    // Early previews used mid-range rolls. Only update the tagged trial pieces,
    // preserving their IDs, sockets, lock state and subsequent enhancements.
    mutating func refreshStarterTrial() {
        guard let ids=eventItems?.trialGear,!ids.isEmpty else {return}
        func update(_ items:inout [Gear]) {
            for i in items.indices where ids.contains(items[i].id) {
                let old=items[i]
                guard old.starred,!old.royal,
                      var gear=StarterOffer.preview.first(where:{$0.level==old.level && $0.slot==old.slot}) else {continue}
                gear.id=old.id;gear.upgrade=old.upgrade;gear.protected=old.protected
                items[i]=gear
            }
        }
        update(&bag);update(&worn)
    }
    #endif

    var starterSpace:Bool {bag.count<=Self.bagLimit-StarterOffer.count}
    func claimedProducts(practice:Bool)->Set<String> {
        var ids=Set((walkBag.wallet.firstPurchases ?? [:]).keys)
        #if DEBUG
        // An earlier simulated order must never consume a StoreKit entitlement.
        for pack in DiamondPack.products where DiamondStore.simulates(pack,practice:practice) {
            if walkBag.trialPacks?.contains(pack.productID)==true {ids.insert(pack.productID)}
        }
        #endif
        return ids
    }

    #if DEBUG
    mutating func simulatePack(_ pack:DiamondPack,first:Bool)->Bool {
        guard DiamondPack.products.contains(pack),!pack.isStarter || (first && starterSpace) else {return false}
        var wallet=walkBag
        let amount=(wallet.trialDiamonds ?? 0)+pack.payout(first:first)
        guard amount<=WalkLedger.upperBound else {return false}
        if pack.isStarter {
            let gear=StarterOffer.equipment()
            wallet.trialGear=Set(gear.map(\.id))
            bag.insert(contentsOf:gear,at:0)
        }
        wallet.trialPacks=(wallet.trialPacks ?? []).union([pack.productID])
        wallet.trialDiamonds=amount;eventItems=wallet
        return true
    }
    #endif
}

extension Saves {
    // The original buyer's save is also a recovery source if the app was
    // interrupted between the profile write and publishing the device flag.
    var sharedSecretPass:Bool {
        if defaults.bool(forKey:"shop.secret.v1") {return true}
        for job in 0...3 {
            if let data=defaults.data(forKey:"slot.\(job)"),
               let p=try? JSONDecoder().decode(Profile.self,from:data),p.job==job,p.secretPass==true,p.valid {
                defaults.set(true,forKey:"shop.secret.v1")
                return true
            }
        }
        return false
    }

    func paymentToken(_ job:Int)->UUID {
        let key="shop.recipient.\(job)"
        if let text=defaults.string(forKey:key),let token=UUID(uuidString:text) {return token}
        let token=UUID()
        defaults.set(token.uuidString,forKey:key)
        saved?();prioritySave?()
        return token
    }
    func recipient(_ token:UUID)->Int? {
        if let local=defaults.object(forKey:"shop.local.\(token.uuidString)") as? Int,(0...3).contains(local) {return local}
        return (0...3).first{defaults.string(forKey:"shop.recipient.\($0)")==token.uuidString}
    }
}

extension Game {
    // Called only with verified StoreKit deliveries. Approval may arrive
    // after a relaunch or after the player has switched characters.
    func creditPack(_ productID:String,transaction:UInt64,token:UUID,quantity:Int)->Bool {
        guard let pack=DiamondPack.products.first(where:{$0.productID==productID}),
              (1...10).contains(quantity),let job=saves.recipient(token),!saves.isPractice(job),
              let saved=saves.load(job) else {return false}
        let active=p.job==job && b.screen != .select
        var hero=active ? p:saved
        var bag=hero.walkBag
        if saved.walkBag.wallet.transactions.contains(transaction) {return true}
        let first=saves.firstPurchase(pack,job:job,includeTrials:false)
        guard !pack.isStarter || (first && quantity==1 && hero.starterSpace),
              bag.wallet.transactions.insert(transaction).inserted else {return false}
        if first {
            var receipts=bag.wallet.firstPurchases ?? [:]
            receipts[productID]=String(transaction)
            bag.wallet.firstPurchases=receipts
        }
        if pack.isStarter {
            let equipment=StarterOffer.equipment()
            if active && b.screen == .bag {hero.bag.append(contentsOf:equipment)}
            else {hero.bag.insert(contentsOf:equipment,at:0)}
        }
        let gems=pack.payout(first:first,quantity:quantity)
        bag.wallet.purchased+=gems;hero.eventItems=bag
        guard hero.valid else {return false}
        saves.write(hero,selectHero:false)
        guard saves.load(job)?.walkBag.wallet.transactions.contains(transaction)==true else {return false}
        if active {b.p=hero;shopNotice=""}
        receivedDiamonds(gems,job:job,starter:pack.isStarter)
        if profiles.indices.contains(job) {profiles[job]=hero}
        return true
    }
}

extension Saves {
    static let warpPeriod:TimeInterval=30*86400
    // Signed-in time always comes from the API and its continuous clock.
    // Guest progress is local to this installation, like the guest wallet.
    var warpNow:TimeInterval? {
        bossClock.estimate ?? (accountID==nil ? Date().timeIntervalSince1970:nil)
    }
    func warpEnd(_ job:Int)->TimeInterval {
        let live=accountID==nil ? defaults.double(forKey:"shop.warp.guest"):(accountWarpUntil ?? 0)
        #if DEBUG
        let trial=defaults.double(forKey:isPractice(job) ? "admin.warp":"shop.warp.debug")
        return max(live,trial)
        #else
        return live
        #endif
    }
    func warpRemaining(_ job:Int)->TimeInterval {
        guard let now=warpNow else {return 0}
        return max(0,warpEnd(job)-now)
    }

    // Test currency can extend only a local test pass. It never changes
    // the signed-in account's deadline or consumes part of a real balance.
    func localWarpKey(_ hero:Profile)->String? {
        #if DEBUG
        if isPractice(hero.job) {return "admin.warp"}
        if (hero.walkBag.trialDiamonds ?? 0)>0 {return "shop.warp.debug"}
        #endif
        return accountID==nil ? "shop.warp.guest":nil
    }
}
