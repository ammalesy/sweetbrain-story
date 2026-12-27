import Foundation

// Stable ordering for the single device ledger and all four hero saves.
enum WalkPrize:Int,CaseIterable {
    case base,job,box,gold,diamond,gearBox
    var cost:Int {[1000,1000,5000,500,10000,5000][rawValue]}
    var icon:Int {[1,3,2,4,5,6][rawValue]}
    var storable:Bool {self != .gold && self != .diamond}
    var amount:Int {[10000,10000,1,10000,10,1][rawValue]}
    var nameKey:String {["walk.exp","walk.job","walk.box","walk.gold","walk.gem","walk.gearBox"][rawValue]}
    // Use the same boss levels as the bestiary, including when a Lv.100 hero opens the box.
    private static let gearBosses=Species.bosses.map { (id:$0,level:MonsterCard(id:$0).minimum) }
    static let gearBossLevels=gearBosses.map{String($0.level)}.joined(separator:" / ")
    static func gear(level:Int,zoneLocked:Bool=false,draw:(Int)->Int)->Gear {
        let roll=draw(100),slot=draw(Gear.slots.count)
        let pool=zoneLocked ? gearBosses.filter{$0.level==level}:gearBosses
        let boss=roll>=92 && !pool.isEmpty ? pool[draw(pool.count)]:nil
        return Gear.loot(level:boss?.level ?? level,slot:slot,starred:boss==nil || roll>=97,
                         bossID:boss?.id,draw:draw)
    }
    static let denominator=2_000
    static func card(_ roll:Int,_ pick:(Int)->Int)->Int {
        precondition((0..<denominator).contains(roll))
        return roll==0 ? 25+pick(Species.bosses.count):pick(25)
    }
}

// The balance is device-wide. Purchases and the debit are committed in
// one record. Every read replaces the same interval, never adding a delta.
struct WalkLedger:Codable,Equatable {
    static let dailyLimit=50_000
    struct Day:Codable,Equatable {
        let start:Date
        let steps:Int
    }
    // A random ledger ID distinguishes two devices without exporting HealthKit data.
    private(set) var source:UUID?=UUID()
    mutating func identify(){if source==nil {source=UUID()}}
    let start:Date
    var connected=false
    private(set) var earned=0,spent=0
    private(set) var latest:Day?
    private var legacyExcess:Int?=0
    private(set) var grants=Array(repeating:Array(repeating:0,count:WalkPrize.allCases.count),count:4)
    // One device step budget. Claims from one login must never replay in another.
    private var accountGrants:[String:[[Int]]]?
    func credits(_ job:Int,owner:String?)->[Int] {
        if let owner {return accountGrants?[owner]?[job] ?? Array(repeating:0,count:WalkPrize.allCases.count)}
        var row=grants[job]
        for matrix in accountGrants?.values ?? [:].values {
            for i in row.indices {row[i]-=matrix[job][i]}
        }
        return row
    }
    var balance:Int {earned-spent}
    static let upperBound=1_000_000_000_000
    var valid:Bool {
        guard start.timeIntervalSince1970.isFinite, (0...Self.upperBound).contains(earned),
              (0...earned).contains(spent),grants.count==4 else {return false}
        if let latest {
            guard latest.start.timeIntervalSince1970.isFinite,
                  (0...min(earned,Self.dailyLimit)).contains(latest.steps) else {return false}
        }
        if let legacyExcess,!(0...earned).contains(legacyExcess) {return false}
        var sum=0
        for row in grants {
            guard row.count==WalkPrize.allCases.count,row.allSatisfy({(0...Self.upperBound/500).contains($0)}) else {return false}
            for prize in WalkPrize.allCases {sum+=row[prize.rawValue]*prize.cost}
        }
        var remaining=grants
        for matrix in accountGrants?.values ?? [:].values {
            guard matrix.count==4 else {return false}
            for (job,row) in matrix.enumerated() {
                guard row.count==remaining[job].count else {return false}
                for i in row.indices {
                    guard row[i]>=0,row[i]<=remaining[job][i] else {return false}
                    remaining[job][i]-=row[i]
                }
            }
        }
        return sum==spent
    }
    init(_ opened:Date,calendar:Calendar = .current) {start=calendar.startOfDay(for:opened)}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        source=try c.decodeIfPresent(UUID.self,forKey:.source)
        start=try c.decode(Date.self,forKey:.start)
        connected=try c.decode(Bool.self,forKey:.connected)
        earned=try c.decode(Int.self,forKey:.earned)
        spent=try c.decode(Int.self,forKey:.spent)
        latest=try c.decodeIfPresent(Day.self,forKey:.latest)
        legacyExcess=try c.decodeIfPresent(Int.self,forKey:.legacyExcess)
        grants=try c.decode([[Int]].self,forKey:.grants)
        accountGrants=try c.decodeIfPresent([String:[[Int]]].self,forKey:.accountGrants)
        // Build 46 had five prize columns. Append a zero without reordering past grants.
        if grants.allSatisfy({$0.count==5}) {grants=grants.map{$0+[0]}}
    }
    // HealthKit returns chronological day totals, ending with today (even
    // when zero). Recompute the capped total so late Watch syncs still count.
    mutating func sync(_ days:[Int],through window:WalkPeriod)->Bool {
        let today=window.today
        guard window.start==start,today<=window.end,let last=days.last else {return false}
        var raw=0,capped=0,excess=0
        for steps in days {
            guard steps>=0,steps<=Self.upperBound-raw else {return false}
            // The first complete read after upgrading must preserve any
            // over-limit steps already awarded under the old rules.
            if legacyExcess==nil {
                let credited=min(steps,max(0,earned-raw))
                excess+=max(0,credited-Self.dailyLimit)
            }
            raw+=steps
            capped+=min(steps,Self.dailyLimit)
        }
        if legacyExcess==nil,raw>=earned {legacyExcess=excess}
        let total=capped+(legacyExcess ?? 0)
        guard total<=Self.upperBound else {return false}
        earned=max(earned,total)
        // Ignore a stale reply from before the latest midnight. Travelling
        // east can move local midnight earlier even as the clock advances.
        if let latest,window.end<latest.start {return true}
        let previous=latest.flatMap{$0.start==today ? $0.steps:nil} ?? 0
        latest=Day(start:today,steps:max(previous,min(last,Self.dailyLimit)))
        return true
    }
    mutating func buy(_ prize:WalkPrize,hero:Int,owner:String?=nil)->Bool {
        guard grants.indices.contains(hero),balance>=prize.cost else {return false}
        spent+=prize.cost
        grants[hero][prize.rawValue]+=1
        if let owner {
            var claims=accountGrants ?? [:]
            var matrix=claims[owner] ?? grants.map{$0.map{_ in 0}}
            matrix[hero][prize.rawValue]+=1
            claims[owner]=matrix
            accountGrants=claims
        }
        return true
    }
}

struct WalkBag:Codable,Equatable {
    var shop:DiamondWallet?
    var claims:[String:[Int]]?
    var delivered=Array(repeating:0,count:WalkPrize.allCases.count)
    var used=Array(repeating:0,count:WalkPrize.allCases.count)
    #if DEBUG
    // Trial grants are counted in single gems, independently of ten-gem exchanges.
    var trialDiamonds:Int?
    #endif
    init() {}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        claims=try c.decodeIfPresent([String:[Int]].self,forKey:.claims)
        shop=try c.decodeIfPresent(DiamondWallet.self,forKey:.shop)
        delivered=try c.decode([Int].self,forKey:.delivered)
        used=try c.decode([Int].self,forKey:.used)
        if delivered.count==5 && used.count==3 {
            delivered.append(0)
            used += [0,0,0] // Gold and diamonds are credited directly.
        }
        #if DEBUG
        trialDiamonds=try c.decodeIfPresent(Int.self,forKey:.trialDiamonds)
        #endif
    }
    var valid:Bool {
        #if DEBUG
        guard (0...WalkLedger.upperBound).contains(trialDiamonds ?? 0) else {return false}
        #endif
        guard delivered.count==WalkPrize.allCases.count,used.count==delivered.count else {return false}
        if let claims {
            var left=delivered
            for (source,counts) in claims {
                guard UUID(uuidString:source) != nil,counts.count==left.count else {return false}
                for i in counts.indices {
                    guard counts[i]>=0,counts[i]<=left[i] else {return false}
                    left[i]-=counts[i]
                }
            }
        }
        return
            delivered.allSatisfy{(0...WalkLedger.upperBound/500).contains($0)} &&
            wallet.valid && wallet.spent<=earnedDiamonds && WalkPrize.allCases.allSatisfy{item in
                let i=item.rawValue
                return item.storable ? (0...received(item)).contains(used[i]):used[i]==0
            }
    }
    func count(_ item:WalkPrize)->Int {item.storable ? received(item)-used[item.rawValue]:0}
    var diamonds:Int {
        let earned=earnedDiamonds-wallet.spent
        #if DEBUG
        return earned+(trialDiamonds ?? 0)
        #else
        return earned
        #endif
    }
}

extension Profile {
    var walkBag:WalkBag {eventItems ?? WalkBag()}
    // A crash after committing the debit, or restoring a backup profile,
    // replays only undelivered grants. Delivery and use share the hero save.
    @discardableResult mutating func receive(_ ledger:WalkLedger,owner:String?=nil)->Bool {
        let row=ledger.credits(job,owner:owner)
        var bag=walkBag
        let source=owner==nil ? nil:ledger.source?.uuidString
        var previous=bag.delivered
        if let source,let claims=bag.claims {previous=claims[source] ?? row.map{_ in 0}}
        guard row != previous,row.indices.allSatisfy({row[$0]>=previous[$0]}) else {return false}
        for i in row.indices {bag.delivered[i]+=row[i]-previous[i]}
        if let source {
            if bag.claims==nil {bag.claims=[:]}
            bag.claims?[source]=row
        }
        let key=WalkPrize.gold.rawValue
        let delta=(row[key]-previous[key])*WalkPrize.gold.amount
        guard bag.valid,coins<=Int.max-delta else {return false}
        coins+=delta;eventItems=bag
        return true
    }
    func canUse(_ item:WalkPrize)->Bool {
        walkBag.count(item)>0 && !(item == .base && level>=100) && !(item == .job && mastery.level>=120)
            && (item != .gearBox || bag.count<Self.bagLimit)
    }
    enum WalkEffect:Equatable {case exp(Int,Int),card(Int),gear(Gear)}
    mutating func drawCardPrize(_ draw:(Int)->Int)->Int? {
        let id=WalkPrize.card(draw(WalkPrize.denominator),draw)
        guard book.copies[id]<CardBook.copyLimit else {return nil}
        book.collect(id,MonsterCard(id:id).minimum)
        return id
    }
    mutating func useReward(_ item:WalkPrize,draw:(Int)->Int = {Int.random(in:0..<$0)})->WalkEffect? {
        guard canUse(item) else {return nil}
        let result:WalkEffect
        switch item {
        case .base:
            let old=level;gain(boostedEXP(item.amount));result = .exp(old,level)
        case .job:
            let old=mastery.level;mastery.gain(boostedEXP(item.amount));result = .exp(old,mastery.level)
        case .box:
            guard let id=drawCardPrize(draw) else {return nil}
            result = .card(id)
        case .gearBox:
            let gear=WalkPrize.gear(level:level,draw:draw)
            bag.insert(gear,at:0)
            result = .gear(gear)
        default:return nil
        }
        eventItems!.used[item.rawValue]+=1
        return result
    }
}

// Cache only the latest day alongside the balance and exchange counts.
// No history of health samples, individual workouts or source IDs.
protocol WalkStorage {
    func read() throws -> Data?
    func write(_ bytes:Data,creating:Bool) throws
}
enum WalkFailure:Error {case invalid,unavailable,read,changed}
struct WalkPeriod {
    let start,today,end:Date
}
enum WalkReading {case days([Int]),empty,unavailable,error}
typealias WalkReader=(WalkPeriod,Bool,@escaping (WalkReading)->Void)->Void

final class Walking {
    var owner:String?
    private let storage:WalkStorage
    private let reader:WalkReader
    private(set) var ledger:WalkLedger?
    private(set) var status="walk.intro"
    private(set) var busy=false
    private var token=0
    private var lastStart=Date.distantPast
    private var day:DateInterval?
    var notice:String?
    var prompt:WalkPrize?
    var questBox:QuestBox?
    var resultCard:Int?
    var resultGear:Gear?
    var animateAt=0.0
    var eligible:Bool {ledger != nil && status != "walk.storage"}
    var total:Int {ledger?.earned ?? 0}
    var balance:Int {ledger?.balance ?? 0}
    var today:Int {
        guard let latest=ledger?.latest,latest.start==day?.start else {return 0}
        return latest.steps
    }
    init(_ storage:WalkStorage,_ reader:@escaping WalkReader) {
        self.storage=storage;self.reader=reader
        reload()
    }
    private func load() throws -> WalkLedger? {
        guard let bytes=try storage.read() else {return nil}
        let value=try JSONDecoder().decode(WalkLedger.self,from:bytes)
        guard value.valid else {throw WalkFailure.invalid}
        return value
    }
    private func reload() {
        do {
            ledger=try load()
            if var old=ledger,old.source==nil {
                old.identify()
                guard commit(old) else {return}
            }
            status=ledger?.connected==true ? "walk.ready":"walk.intro"
        }
        catch {status="walk.storage"}
    }
    @discardableResult private func commit(_ value:WalkLedger)->Bool {
        do {
            guard value.valid,try load()==ledger else {throw WalkFailure.changed}
            if value != ledger {try storage.write(JSONEncoder().encode(value),creating:ledger==nil)}
            ledger=value;return true
        } catch {status="walk.storage";return false}
    }
    func open(now:Date=Date(),calendar:Calendar = .current) {
        resetPanel()
        day=calendar.dateInterval(of:.day,for:now)
        reload()
        guard status != "walk.storage" else {return}
        if ledger==nil && !commit(WalkLedger(now,calendar:calendar)) {return}
        if ledger?.connected==true {sync(request:false,now:now,calendar:calendar)}
    }
    func refreshIfDue(now:Date=Date(),calendar:Calendar?=nil) {
        if let day,now>=day.end || now<day.start {
            self.day=(calendar ?? .current).dateInterval(of:.day,for:now)
            lastStart = .distantPast
        }
        guard eligible,ledger?.connected==true,prompt==nil,now.timeIntervalSince(lastStart)>=60 else {return}
        sync(request:false,now:now,calendar:calendar ?? .current)
    }
    func sync(request:Bool,now:Date=Date(),calendar:Calendar = .current) {
        guard !busy else {return}
        if status=="walk.storage" {open(now:now,calendar:calendar);if busy {return}}
        guard var current=ledger,eligible,request || current.connected else {return}
        lastStart=now
        guard now>=current.start,let period=calendar.dateInterval(of:.day,for:now) else {status="walk.error";return}
        day=period
        let window=WalkPeriod(start:current.start,today:period.start,end:now)
        if request && !current.connected {
            current.connected=true
            guard commit(current) else {return}
        }
        token+=1
        let version=token
        busy=true;notice=nil
        reader(window,request){[weak self] result in
            guard let self=self,self.token==version,self.busy else {return}
            self.busy=false
            switch result {
            case .days(let counts):
                guard self.refreshLedger() else {return}
                guard var newest=self.ledger,newest.sync(counts,through:window) else {self.status="walk.error";return}
                if self.commit(newest) {self.status=counts.contains(where:{$0>0}) ? "walk.ready":"walk.empty"}
            case .empty:self.status="walk.empty"
            case .unavailable:self.status="walk.unavailable"
            case .error:self.status="walk.error"
            }
        }
    }
    // Another scene may have synced or redeemed since this menu was opened.
    // Only move forward within the same account, then recheck at commit.
    private func refreshLedger()->Bool {
        do {
            guard let old=ledger,let fresh=try load(),fresh.start==old.start,
                  fresh.earned>=old.earned,fresh.spent>=old.spent,
                  old.grants.indices.allSatisfy({ i in
                      old.grants[i].indices.allSatisfy{fresh.grants[i][$0]>=old.grants[i][$0]}
                  }) else {throw WalkFailure.changed}
            ledger=fresh
            return true
        } catch {status="walk.storage";return false}
    }
    func redeem(_ prize:WalkPrize,hero:inout Profile)->Bool {
        guard eligible,refreshLedger(),var value=ledger,value.buy(prize,hero:hero.job,owner:owner) else {return false}
        var next=hero
        guard next.receive(value,owner:owner),next.valid,commit(value) else {return false}
        hero=next
        return true
    }
}

#if os(iOS)
import HealthKit
import Security

// Never replace an inaccessible or corrupt record with a fresh balance.
struct WalkKeychain:WalkStorage {
    private var key:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:(Bundle.main.bundleIdentifier ?? "SweetBrainStory")+".walking",
         kSecAttrAccount as String:"steps-v1",kSecAttrSynchronizable as String:false]
    }
    func read() throws -> Data? {
        var query=key
        query[kSecReturnData as String]=true
        var value:CFTypeRef?
        let code=SecItemCopyMatching(query as CFDictionary,&value)
        if code==errSecItemNotFound {return nil}
        guard code==errSecSuccess,let data=value as? Data else {throw WalkFailure.read}
        return data
    }
    func write(_ bytes:Data,creating:Bool) throws {
        let code:OSStatus
        if creating {
            var item=key
            item[kSecValueData as String]=bytes
            item[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            code=SecItemAdd(item as CFDictionary,nil)
        } else {
            code=SecItemUpdate(key as CFDictionary,[kSecValueData as String:bytes] as CFDictionary)
        }
        if code != errSecSuccess {throw WalkFailure.unavailable}
    }
}

final class StepReader {
    private lazy var store=HKHealthStore()
    private let type=HKQuantityType(.stepCount)
    func read(_ window:WalkPeriod,request:Bool,completion:@escaping (WalkReading)->Void) {
        guard HKHealthStore.isHealthDataAvailable() else {completion(.unavailable);return}
        func finish(_ result:WalkReading) {DispatchQueue.main.async {completion(result)}}
        func query() {
            let dates=HKQuery.predicateForSamples(withStart:window.start,end:window.end,options:[.strictStartDate,.strictEndDate])
            let entered=HKQuery.predicateForObjects(withMetadataKey:HKMetadataKeyWasUserEntered,allowedValues:[NSNumber(value:true)])
            let automatic=NSCompoundPredicate(notPredicateWithSubpredicate:entered)
            let filter=NSCompoundPredicate(andPredicateWithSubpredicates:[dates,automatic])
            // Use calendar days, including 23/25-hour days. Keep overlapping
            // Watch and iPhone sources merged by HealthKit within each bucket.
            let task=HKStatisticsCollectionQuery(quantityType:self.type,quantitySamplePredicate:filter,
                options:.cumulativeSum,anchorDate:window.today,intervalComponents:DateComponents(day:1))
            task.initialResultsHandler={ _,collection,error in
                if let e=error as? HKError {finish(e.code == .errorNoData ? .empty:.error);return}
                guard error==nil,let collection else {finish(.error);return}
                var days=[Int](),today=0,invalid=false
                collection.enumerateStatistics(from:window.start,to:window.end) { stats,stop in
                    guard let count=stats.sumQuantity()?.doubleValue(for:.count()) else {return}
                    guard count.isFinite,count>=0,count<=Double(WalkLedger.upperBound) else {
                        invalid=true;stop.pointee=true;return
                    }
                    if stats.startDate<window.today {days.append(Int(count))}
                    else {today=Int(count)}
                }
                days.append(today)
                finish(invalid ? .error:.days(days))
            }
            self.store.execute(task)
        }
        if request {
            store.requestAuthorization(toShare:[],read:[type]){success,_ in
                if success {query()} else {finish(.error)}
            }
        } else {query()}
    }
}
#endif
extension Saves {
    func isPractice(_ job:Int)->Bool {
        #if DEBUG
        return inTrial(job)
        #else
        return false
        #endif
    }
    func walking()->Walking {
        #if os(iOS)
        let activity=Walking(WalkKeychain(),StepReader().read)
        activity.owner=accountID
        return activity
        #else
        return Walking(TestWalkStorage(defaults:defaults)){_,_,finish in finish(.unavailable)}
        #endif
    }
}
#if !os(iOS)
// Isolated test suites do not access a user's Keychain or Health database.
struct TestWalkStorage:WalkStorage {
    let defaults:UserDefaults
    func read() throws -> Data? {defaults.data(forKey:"test.walking")}
    func write(_ bytes:Data,creating:Bool) throws {defaults.set(bytes,forKey:"test.walking")}
}
#endif
