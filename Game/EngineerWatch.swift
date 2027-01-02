import Foundation

// Stored only on the buyer. Keep the day even after the last watch expires.
struct EngineerWatch:Codable,Equatable {
    static var price:Int {LiveRules.current.watchPrice}
    static let minutes=[60,30,20]
    static let maxStacks=minutes.count
    // Only older saves can contain extensions beyond the original two-hour field.
    private static let legacyExtension=2_400.0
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
        (0...Double((day+1)*3-count)*Self.legacyExtension).contains(extraTime ?? 0) &&
        (extraTime==nil || (countdown==Self.legacyDuration && stacks==Self.maxStacks)) &&
        (stacks==0)==(remaining==0)
    }
    // Previously saved stacks can exceed three. Keep those saves readable.
    var multiplier:Int {max(1,min(stacks,Self.maxStacks)*2)}
    var time:String {
        let seconds=Int(ceil(remaining))
        return String(format:"%d:%02d:%02d",seconds/3600,seconds/60%60,seconds%60)
    }
    fileprivate mutating func restock(on today:Int) {
        dailyBought=day==today ? boughtToday+1:1
        day=today;count+=1
    }
    // Replace the buff from the new selection alone, including any legacy extra time.
    fileprivate func afterUse(_ quantity:Int,pass:Bool)->Self? {
        guard valid,(1...Self.maxStacks).contains(quantity),
              quantity<=count,quantity==1 || pass else {return nil}
        var next=self
        next.count-=quantity
        next.stacks=quantity
        next.remaining=Double(Self.minutes[quantity-1]*60)
        return next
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
    mutating func useWatch(_ quantity:Int=1,pass:Bool=false)->Bool {
        guard let next=watch?.afterUse(quantity,pass:pass) else {return false}
        watch=next
        return true
    }
}

enum WatchAction:Equatable {case offer,inspect,buy,select(Int),use(Int),cancel}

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
            watchPrompt = .use(1);walking.notice=nil
        case .select(let quantity):
            guard using,case .use=watchPrompt,
                  p.watch?.afterUse(quantity,pass:b.warpAllowed()) != nil else {return}
            watchPrompt = .use(quantity)
        case .cancel:
            watchPrompt=nil
        case .buy,.use:
            guard watchPrompt==action else {return}
            var next=p
            if action == .buy {
                watchPrompt=nil
                let record=saves.watchPurchases(for:p.job)
                guard buying,let day=shopDay,next.buyWatch(on:day,accountDay:record.day,accountCount:record.count,pass:b.warpAllowed()) else {clear();return}
            } else if case .use(let quantity)=action {
                // Recheck the live pass and stock. Never substitute one watch after a pass expires.
                guard using,next.useWatch(quantity,pass:b.warpAllowed()),next.valid else {clear();return}
                watchPrompt=nil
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
        label(tr("watch.bonus",EngineerWatch.minutes[0]),mid-269,110,15,0x92ffed,false,192)
        pill(.watch(.offer),title,mid-88,126,142,true,ready && !sold,51)
    }

    func watchSheet() {
        guard let action=watchPrompt else {return}
        let buying=action == .buy,pass=b.warpAllowed()
        let watch=p.watch,active=(watch?.remaining ?? 0)>0
        let selected:Int
        if case .use(let quantity)=action {selected=quantity} else {selected=0}
        let preview=watch?.afterUse(selected,pass:pass)
        buttons.removeAll(keepingCapacity:true)
        cover(0x040920,0.80)
        box(mid,300,658,486,26,0x2e4b72,0x0d142c,0xeec075)
        box(mid,300,644,472,21,0x223d65,0x101934,0x507798)
        light("haze",0x4cf3e9,mid-221,460,163,0.4)
        light("sigil",0x98fffc,mid-221,460,113,0.4,p.reduced ? 0:b.clock*0.3)
        art("engineerWatch",mid-221,460,89)
        label(EngineerWatch.name,mid+50,492,29,gold,true)
        label(tr("watch.scope"),mid+50,457,19,0x8affea,false,463)
        label(tr("watch.duration"),mid+50,430,16,pale,false,463)
        fill(mid,399,578,1,0x7798bf,0.65)

        let prompt=buying ? tr("watch.choices"):active ? tr("watch.active",p.expMultiplier,watch?.time ?? ""):
            tr(pass ? "watch.choose":"watch.pass")
        label(prompt,mid,373,19,active && !buying ? gold:white,false,590)
        for (index,minutes) in EngineerWatch.minutes.enumerated() {
            let n=index+1,x=mid+Double(index-1)*198
            let enabled = !buying && watch?.afterUse(n,pass:pass) != nil
            let picked=enabled && n==selected
            let muted = !buying && !enabled
            let tint=muted ? 0xa0b2cb:picked ? gold:white
            box(x,290,186,106,16,picked ? 0x336880:muted ? 0x263956:0x314f78,
                picked ? 0x183858:0x142540,picked ? gold:muted ? 0x475976:0x7597c1)
            if picked {symbol("checkmark.circle.fill",x+68,319,21,gold)}
            else if n>1 && !pass && !buying {symbol("lock.fill",x+68,319,18,pale)}
            label(tr(n==1 ? "watch.one":"watch.many",n),x,319,18,tint,false,119)
            label("×\(n*2)",x,289,30,muted ? tint:picked ? gold:0x8affea,true)
            label(tr("watch.minutes",minutes),x,257,17,tint,false,163)
            if enabled {button(.watch(.select(n)),x,290,186,106)}
        }

        let enabled:Bool,confirm:String
        if buying {
            let enough=p.coins>=watchPrice
            enabled=enough && shopDay != nil && !watchSold
            confirm=tr("watch.price",watchPrice.formatted())
            label(tr("watch.pass"),mid,212,17,pale,false,598)
            label(tr("watch.daily",watchesLeft,watchLimit),mid,185,16,white,false,590)
            let spend=enough ? tr("potion.total",watchPrice.formatted(),(p.coins-watchPrice).formatted()):tr("watch.funds")
            label(spend,mid,157,19,enough ? gold:0xffa3aa,false,585)
        } else {
            enabled=preview != nil
            let stock=watch?.count ?? 0
            let detail=preview.map{tr("walk.useInfo",stock.formatted(),$0.count.formatted())} ?? tr("watch.stock",stock)
            label(detail,mid,207,18,pale,false,590)
            label(tr(active ? "watch.replace":"watch.rule"),mid,171,18,active ? 0xffb0a3:gold,false,590)
            confirm=preview.map{tr("watch.use",selected,$0.multiplier)} ?? tr("watch.reselect")
        }
        pill(.watch(.cancel),tr("walk.cancel"),mid-149,108,281,false,true,52)
        pill(.watch(action),confirm,mid+149,108,281,true,enabled,52)
    }
}
