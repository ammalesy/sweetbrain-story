import Foundation

// Stored only on the buyer. Keep the day even after the last watch expires.
struct EngineerWatch:Codable,Equatable {
    static var price:Int {LiveRules.current.watchPrice}
    static let duration=2_400.0
    static let maxStacks=3
    private static let legacyDuration=7_200.0
    static let name="Engineer Watch"
    private static let calendarEnd=253_402_300_800.0 // 1 January 10000 UTC
    static let lastDay=Int(calendarEnd/86_400)
    private(set) var day:Int
    // Legacy watches represent one purchase on their saved day, even after use.
    private(set) var dailyBought:Int?
    var boughtToday:Int {dailyBought ?? 1}
    private(set) var count=1, stacks=0
    // Keep the original field within the range understood by pre-182 saves.
    // Only a timer longer than two hours needs an additional field.
    private var countdown=0.0
    private var extraTime:Double?
    private enum CodingKeys:String,CodingKey {
        case day,dailyBought,count,stacks,countdown="remaining",extraTime
    }
    private(set) var remaining:Double {
        get {countdown+(extraTime ?? 0)}
        set {
            countdown=min(newValue,Self.legacyDuration)
            extraTime=newValue>countdown ? newValue-countdown:nil
        }
    }
    init(day:Int) {self.day=day}

    // Bangkok has a fixed UTC+7 offset. Do not use the device's time zone.
    static func day(at timestamp:Double)->Int? {
        guard timestamp>0,timestamp<calendarEnd else {return nil}
        return Int((timestamp+7*3600)/86_400)
    }
    var valid:Bool {
        (0...Self.lastDay).contains(day) && (1...3).contains(boughtToday) &&
        (0...(day+1)*3).contains(count) && (0...((day+1)*3-count)).contains(stacks) && (0...Self.legacyDuration).contains(countdown) &&
        (0...Double((day+1)*3-count)*Self.duration).contains(extraTime ?? 0) &&
        (extraTime==nil || (countdown==Self.legacyDuration && stacks==Self.maxStacks)) &&
        (stacks==0)==(remaining==0)
    }
    // Previously saved stacks can exceed three. Keep those saves readable.
    var capped:Bool {stacks>=Self.maxStacks}
    var multiplier:Int {max(1,min(stacks,Self.maxStacks)*2)}
    var time:String {
        let seconds=Int(ceil(remaining))
        return String(format:"%d:%02d:%02d",seconds/3600,seconds/60%60,seconds%60)
    }
    fileprivate mutating func restock(on today:Int) {
        dailyBought=day==today ? boughtToday+1:1
        day=today;count+=1
    }
    fileprivate mutating func activate() {
        count-=1
        if capped {
            stacks=Self.maxStacks
            remaining+=Self.duration
        } else {
            stacks+=1
            remaining=Self.duration
        }
    }
    mutating func tick(_ dt:Double) {
        remaining-=dt
        if remaining<=1e-6 {remaining=0;stacks=0}
    }
}

extension Profile {
    var expMultiplier:Int {watch?.multiplier ?? 1}
    func experience(for foe:Foe)->Experience.Reward {
        let amount=foe.habitat.map{(base:$0.exp,job:$0.job)} ?? Experience.reward(foe.level,boss:foe.boss)
        let r=LiveRules.current
        let base=r.scaled(amount.base,foe.species,"exp",r.exp)
        let job=r.scaled(amount.job,foe.species,"job",r.job)
        guard !foe.boss else {return (base,job)}
        let percent=Experience.huntPercent(hero:level,enemy:foe.level)
        func adjusted(_ value:Int)->Int {
            value==0 ? 0:max(1,(value*percent+50)/100)*expMultiplier
        }
        return (adjusted(base),adjusted(job))
    }
    mutating func buyWatch(on day:Int,accountDay:Int,accountCount:Int=1,pass:Bool=false)->Bool {
        let price=EngineerPass.price(EngineerWatch.price,active:pass)
        let used=max(day==accountDay ? accountCount:0,watch?.day==day ? watch?.boughtToday ?? 0:0)
        guard (0...EngineerWatch.lastDay).contains(day),day>=max(accountDay,watch?.day ?? -1),
              used<EngineerPass.watches(pass),coins>=price else {return false}
        var next=self
        if next.watch==nil {next.watch=EngineerWatch(day:day)}
        else {next.watch?.restock(on:day)}
        next.coins-=price
        guard next.valid else {return false}
        self=next
        return true
    }
    mutating func useWatch()->Bool {
        guard let current=watch,current.count>0,current.valid else {return false}
        watch?.activate()
        return true
    }
}

enum WatchAction:Equatable {case offer,inspect,buy,use,cancel}

extension Game {
    private var shopDay:Int? {
        let clock=saves.bossClock
        if let now=clock.estimate {return EngineerWatch.day(at:now)}
        if !clock.signedIn {return EngineerWatch.day(at:Date().timeIntervalSince1970)}
        clock.refresh()
        return nil
    }
    private var watchPrice:Int {EngineerPass.price(EngineerWatch.price,active:b.warpAllowed())}
    private var watchLimit:Int {EngineerPass.watches(b.warpAllowed())}
    private var watchesLeft:Int {
        guard let day=shopDay else {return 0}
        let record=saves.watchPurchases(for:p.job)
        guard day>=record.day else {return 0}
        return max(0,watchLimit-(day==record.day ? record.count:0))
    }
    private var watchSold:Bool {shopDay != nil && watchesLeft==0}
    func watchAction(_ action:WatchAction) {
        let buying=b.screen == .shop && gemMenu.page == .potions && ordering==nil
        let using=b.screen == .bag && consumables && workshop==nil && !detailOpen &&
            walking.prompt==nil && walking.questBox==nil && walking.resultCard==nil && walking.resultGear==nil
        guard buying || using else {return}
        switch action {
        case .offer:
            guard buying,watchPrompt==nil,shopDay != nil,!watchSold else {return}
            watchPrompt = .buy;shopNotice=""
        case .inspect:
            guard using,watchPrompt==nil,(p.watch?.count ?? 0)>0 else {return}
            watchPrompt = .use;walking.notice=nil
        case .cancel:
            watchPrompt=nil
        case .buy,.use:
            guard watchPrompt==action else {return}
            watchPrompt=nil
            var next=p
            if action == .buy {
                let record=saves.watchPurchases(for:p.job)
                guard buying,let day=shopDay,next.buyWatch(on:day,accountDay:record.day,accountCount:record.count,pass:b.warpAllowed()) else {clear();return}
            } else {
                guard using,next.useWatch(),next.valid else {clear();return}
            }
            saves.write(next)
            if buying {
                guard let saved=saves.load(next.job),saved.watch==next.watch,saved.coins==next.coins else {
                    shopNotice=tr("gems.failed");clear();return
                }
                presentPurchase(PurchaseResult(item:.watch,count:1,currency:.gold,cost:p.coins-next.coins,
                    balance:next.coins,detail:tr("watch.stock",next.watch?.count ?? 0),started:b.clock))
            }
            let old=p
            b.p=next
            if !buying {walking.notice=tr("watch.active",p.expMultiplier,p.watch?.time ?? "");b.itemUsed(after:old)}
        }
        clear()
    }
}

extension Game {
    func watchOffer() {
        let sold=watchSold,ready=shopDay != nil
        let price=tr("watch.price",watchPrice.formatted())
        let title=sold ? tr("watch.sold"):ready ? price:tr("watch.sync")
        box(mid-222,124,434,79,17,0x215470,0x11223b,0xc69b55)
        art("engineerWatch",mid-403,124,62)
        label(EngineerWatch.name+(ready ? "  \(watchesLeft)/\(watchLimit)":""),mid-269,142,19,gold,true,186)
        label(tr("watch.bonus"),mid-269,110,15,0x92ffed,false,192)
        pill(.watch(.offer),title,mid-88,126,142,true,ready && !sold,51)
    }

    func watchSheet() {
        guard let action=watchPrompt else {return}
        let buy=action == .buy,stock=p.watch?.count ?? 0
        let enough=p.coins>=watchPrice
        let enabled=buy ? (enough && shopDay != nil && !watchSold):stock>0
        let active=(p.watch?.stacks ?? 0)>0
        let extend=p.watch?.capped==true
        var preview=p.watch
        if !buy && stock>0 {preview?.activate()}
        let next=preview?.multiplier ?? 2
        let change=active ? "×\(p.expMultiplier)  →  ×\(next)":"×2"
        buttons.removeAll(keepingCapacity:true)
        cover(0x040920,0.80)
        box(mid,300,596,452,26,0x2e4b72,0x0d142c,0xeec075)
        box(mid,300,582,438,21,0x223d65,0x101934,0x507798)
        label(EngineerWatch.name,mid,481,30,gold,true)
        light("haze",0x4cf3e9,mid,398,221,0.38)
        light("sigil",0x98fffc,mid,398,147,0.38,p.reduced ? 0:b.clock*0.3)
        art("engineerWatch",mid,398,111)
        label(buy ? tr("watch.bonus"):"EXP + Job EXP   "+change,mid,319,24,0x8affea,true,539)
        label(tr("watch.scope"),mid,292,17,0x8affea,false,539)
        label(tr(buy ? "watch.stack":extend ? "watch.extend":active ? "watch.reset":"watch.duration"),mid,264,18,white,false,540)
        label(buy ? tr("watch.daily",watchesLeft,watchLimit):tr("walk.useInfo",stock.formatted(),max(0,stock-1).formatted()),mid,236,17,pale,false,530)
        let spend=enough ? tr("potion.total",watchPrice.formatted(),(p.coins-watchPrice).formatted()):tr("watch.funds")
        let effect=active ? tr("watch.time",p.watch?.time ?? "",preview?.time ?? ""):tr("watch.stack")
        label(buy ? spend:effect,mid,205,19,enabled ? gold:0xffa3aa,false,533)
        pill(.watch(.cancel),tr("walk.cancel"),mid-130,140,234,false,true,54)
        let confirm=buy ? tr("watch.price",watchPrice.formatted()):extend ? tr("watch.addTime"):tr("watch.use",next)
        pill(.watch(action),confirm,mid+130,140,234,true,enabled,54)
    }
}
