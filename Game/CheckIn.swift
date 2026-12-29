import Foundation

enum GiftPotion:Int,CaseIterable {
    case base,job
    var amount:Int {self == .base ? 50_000:25_000}
    var stat:String {self == .base ? "EXP":"Job EXP"}
    var label:String {"\(stat) \(amount.formatted())"}
    var icon:Ink {.walkIcon(self == .base ? WalkPrize.base.icon:WalkPrize.job.icon)}
    func count(_ hero:Profile)->Int {self == .base ? hero.giftEXP ?? 0:hero.giftJob ?? 0}
    func capped(_ hero:Profile)->Bool {self == .base ? hero.level>=100:hero.mastery.level>=120}

    func drink(_ hero:inout Profile)->DailyReceipt? {
        let stock=count(hero)
        guard stock>0,!capped(hero) else {return nil}
        var next=hero
        let granted:Int
        if self == .base {
            granted=min(amount,Experience.base[hero.level...].reduce(0,+)-hero.balanceXP)
            next.giftEXP=stock==1 ? nil:stock-1
            next.gain(granted)
        } else {
            granted=min(amount,Experience.job[hero.mastery.level...].reduce(0,+)-hero.mastery.xp)
            next.giftJob=stock==1 ? nil:stock-1
            next.mastery.gain(granted)
        }
        guard granted>0,next.valid else {return nil}
        hero=next
        return DailyReceipt(prize:.gift(self,granted),bonus:false)
    }
}

enum CheckInReward:Equatable {
    case gold(Int),potion(GiftPotion),ore(Int),gems(Int),oni
    static let outfit=6...8
    static let duplicateGems=1_000
    static func reward(_ day:Int)->Self {
        switch day {
        case 10:return .gems(500)
        case 20:return .gems(2_000)
        case 30:return .oni
        default:
            // Milestones replace a day, without consuming a regular gift.
            return [Self.gold(20_000),.potion(.base),.potion(.job),.ore(10)][(day-1-day/10)%4]
        }
    }
    fileprivate func deliver(to hero:inout Profile)->Bool {
        switch self {
        case .gold(let n):
            guard hero.coins<=Int.max-n else {return false}
            hero.coins+=n
        case .ore(let n):
            guard hero.stones.stones<=StonePouch.limit-n else {return false}
            hero.stones.add(n)
        case .potion(let kind):
            let stock=kind.count(hero)
            guard stock<WalkLedger.upperBound else {return false}
            if kind == .base {hero.giftEXP=stock+1} else {hero.giftJob=stock+1}
        case .gems(let n):
            var bag=hero.walkBag
            guard bag.wallet.purchased<=WalkLedger.upperBound-n else {return false}
            bag.wallet.purchased+=n
            hero.eventItems=bag
        case .oni:
            let copies=hero.looks.owned.intersection(Self.outfit).count
            if copies>0 && !Self.gems(copies*Self.duplicateGems).deliver(to:&hero) {return false}
            hero.looks.owned.formUnion(Self.outfit)
        }
        return true
    }
}

// Each revision contains all four slots. The claim and its grant are saved
// together on the receiving hero. Merge receipts before switching or claiming.
struct CheckIn:Codable,Equatable {
    let start:Int
    private(set) var claimed=0
    var valid:Bool {(0...EngineerWatch.lastDay).contains(start) && (0..<(1<<30)).contains(claimed)}
    static func shared(_ logs:[CheckIn])->CheckIn? {
        guard let start=logs.map(\.start).min() else {return nil}
        return CheckIn(start:start,claimed:logs.reduce(0){$0 | $1.claimed})
    }
    func current(_ day:Int)->Int? {
        let index=day-start+1
        return (1...30).contains(index) ? index:nil
    }
    func received(_ index:Int)->Bool {(1...30).contains(index) && claimed & (1<<(index-1)) != 0}
    func available(_ index:Int,on day:Int)->Bool {
        guard let today=current(day) else {return false}
        return (max(1,today-3)...today).contains(index) && !received(index)
    }
    func due(on day:Int)->[Int] {
        guard let today=current(day) else {return []}
        return (max(1,today-3)...today).filter{!received($0)}
    }
    func collect(_ index:Int,on day:Int,into hero:inout Profile)->Bool {
        guard available(index,on:day),hero.checkIn?.received(index) != true else {return false}
        var next=hero,log=self
        guard CheckInReward.reward(index).deliver(to:&next) else {return false}
        log.claimed |= 1<<(index-1)
        next.checkIn=log
        guard next.valid else {return false}
        hero=next
        return true
    }
}

struct CheckInView {
    var calendar=false
    var receipt:Int?
    var duplicates=Set<Int>()
    var full=false
}

extension Game {
    // Use the same server clock and Bangkok midnight as Daily Quests.
    func beginCheckIn() {
        guard p.checkIn==nil else {return}
        if let today=b.dailyDay {b.p.checkIn=CheckIn(start:today)}
        else {saves.bossClock.refresh();return}
        saves.write(p)
    }
    var checkInDue:Bool {
        guard let today=b.dailyDay,let log=p.checkIn else {return false}
        guard let index=log.current(today) else {return false}
        return (max(1,index-3)...index).contains{!log.received($0)}
    }
    var checkInActive:Bool {
        guard let today=b.dailyDay else {return false}
        return p.checkIn?.current(today) != nil
    }
    func claimCheckIn(_ index:Int) {
        guard b.screen == .events,checkInView.calendar,checkInView.receipt==nil,
              let today=b.dailyDay,let old=p.checkIn else {return}
        let log=CheckIn.shared([old,saves.checkIns(for:p.job)].compactMap{$0})!
        guard log.available(index,on:today) else {b.p.checkIn=log;return}
        let duplicates=index==30 ? p.looks.owned.intersection(CheckInReward.outfit):[]
        guard log.collect(index,on:today,into:&b.p) else {checkInView.full=true;return}
        saves.write(p)
        checkInView.duplicates=duplicates
        checkInView.full=false
        checkInView.receipt=index
        b.play(index%10==0 ? .win:.loot)
    }
}

extension CheckInReward {
    var tint:Int {
        switch self {
        case .gold:return 0xffda84
        case .potion(.base):return 0x80eaff
        case .potion(.job):return 0xe7afff
        case .ore:return 0x91f8cd
        case .gems:return 0x8cffff
        case .oni:return 0xffbf72
        }
    }
    func name(_ g:Game)->String {
        switch self {
        case .gold(let n):return "\(n.formatted()) G"
        case .gems(let n):return g.tr("check.gems",n.formatted())
        case .ore(let n):return g.tr("forge.ore")+" ×\(n)"
        case .potion(let kind):return kind.label
        case .oni:return g.tr("check.set")
        }
    }
    var icon:Ink {
        switch self {
        case .gold:return .walkIcon(4)
        case .potion(let kind):return kind.icon
        case .ore:return .jewel(0)
        case .gems:return .walkIcon(5)
        case .oni:return .art("look6")
        }
    }
}

extension Game {
    func eventTabs() {
        for calendar in [true,false] {
            let x=mid+(calendar ? -155:0),active=calendar==checkInView.calendar
            box(x,519,146,43,15,active ? 0xffebae:0x374a72,active ? 0xffb357:0x1c274a,active ? 0xffeda5:0x687eab)
            label(tr(calendar ? "check.tab":"check.walk"),x,519,19,active ? navy:white,false,132)
            if !active {button(.activity(.calendar(calendar)),x,519,146,47)}
            if calendar && checkInDue {alertDot(x+62,536)}
        }
    }

    func checkInMenu() {
        guard let day=b.dailyDay,let log=p.checkIn,let current=log.current(day) else {return}
        let t=p.reduced ? 0:b.clock
        let left=mid-316.0
        box(left,259,271,413,18,0xffde88,0xc15d40,0xffcb76)
        send(.oniBanner,left,259,268,410)
        label(tr("check.title"),left,440,23,0xffe793,true,243)
        for n in 0..<6 {
            let phase=t*1.6+Double(n)*2.2
            light("star",0xffedaf,left+Double((n*83)%209-105),150+Double((n*71)%211),13+Double(n%3)*4,0.47+0.37*cos(phase),phase)
        }
        label(tr("check.grand"),left,110,16,0xffdb88,true,242)
        label(tr("check.set"),left,86,20,white,true,244)
        label(tr("check.exchange"),left,62,15,0x9beeff,false,241)
        let cx=mid+143
        label(tr("check.day",current),cx-211,448,21,gold,true,151)
        let due=log.due(on:day)
        let note=checkInView.full ? tr("check.full"):tr("check.back")
        label(note,cx+64,448,16,checkInView.full ? 0xffb18f:pale,false,418)
        for index in 1...30 {
            let x=cx+Double((index-1)%6)*99-247.5,y=396.0-Double((index-1)/6)*64
            let reward=CheckInReward.reward(index)
            let earned=log.received(index),available=log.available(index,on:day)
            let missed=index<current && !earned && !available
            let highlight=index%10==0,hot=available && index==current
            let edge=available ? (hot ? 0xffec9c:0x79edff):earned ? 0x459785:highlight ? 0xe9a769:0x42547a
            let top=available ? (hot ? 0x9c572c:0x216b90):earned ? 0x20484f:highlight ? 0x694064:0x2a3e64
            box(x,y,93,60,11,top,0x111b36,edge)
            if available {box(x,y,88,55,9,top,0x182143,edge,0.70+sin(t*3)*0.20)}
            if highlight || available {light("haze",reward.tint,x+6,y+6,70,0.32)}
            let alpha=missed ? 0.24:earned ? 0.5:1.0
            let number=String(format:"%02d",index)
            label(number,x-31,y+19,14,hot || highlight ? gold:pale,true,23)
            send(reward.icon,x+4,y+7,36,36,alpha)
            let caption:String
            switch reward {
            case .potion(let kind):caption=kind == .base ? "EXP 50K":"JOB 25K"
            case .ore(let n):caption="×\(n)"
            case .gems(let n):caption=n.formatted()
            case .gold(let n):caption="\(n.formatted()) G"
            case .oni:caption=tr("check.outfit")
            }
            label(caption,x,y-18,14,missed ? 0x8493b0:reward.tint,true,83)
            if earned {
                symbol("checkmark.circle.fill",x+27,y+16,20,0x6bffbc)
            } else if missed {
                symbol("minus.circle.fill",x+28,y+17,16,0x8b9bbb)
            } else if available {
                alertDot(x+33,y+20)
                button(.activity(.claimDay(index)),x,y,95,62)
            }
        }
        let next=due.first
        label(next.map{CheckInReward.reward($0).name(self)} ?? tr("check.done"),cx-113,78,18,white,false,332)
        if let next {
            pill(.activity(.claimDay(next)),tr("check.claim",next),cx+181,78,222,true,true,46)
        } else {
            symbol("checkmark.seal.fill",cx+180,78,32,0x7fffb8)
        }
    }

    func checkInResult(_ index:Int) {
        buttons.removeAll(keepingCapacity:true)
        cover(0x030618,0.84)
        let reward=CheckInReward.reward(index),t=p.reduced ? 0:b.clock
        let c=reward.tint
        box(mid,300,596,410,27,0x354971,0x101737,c)
        label(tr("daily.result")+"   •   "+tr("check.day",index),mid,460,25,gold,true,523)
        light("haze",c,mid,349,352,0.53)
        light("sigil",c,mid,349,184,0.45,t*0.32)
        if reward == .oni {
            for id in CheckInReward.outfit {
                let x=mid+Double(id-7)*144
                if checkInView.duplicates.contains(id) {
                    send(.walkIcon(5),x,352,75,75)
                    label("+"+CheckInReward.duplicateGems.formatted(),x,300,18,0x8cffff,true,131)
                } else {
                    art("look\(id)",x,345,id==7 ? 59:103)
                }
            }
        } else {send(reward.icon,mid,348,122,122)}
        let refund=checkInView.duplicates.count*CheckInReward.duplicateGems
        label(refund>0 ? tr("check.gems",refund.formatted()):reward.name(self),mid,246,26,c,true,513)
        let detail:String
        switch reward {
        case .gold:detail=p.coins.formatted()+" G"
        case .gems:detail=tr("check.gems",p.walkBag.diamonds.formatted())
        case .oni:
            let parts=language == .th ? ["หมวก","ปีก","ชุด"]:["Hat","Wings","Costume"]
            let new=CheckInReward.outfit.filter{!checkInView.duplicates.contains($0)}.map{parts[$0-6]}
            detail=refund==0 ? tr("check.fashion"):new.isEmpty ? tr("check.allOwned"):tr("check.new",new.joined(separator:" + "))
        default:detail=tr("daily.stored")
        }
        label(detail,mid,209,18,pale,false,518)
        pill(.activity(.closeGift),tr("walk.done"),mid,149,260,true,true,49)
    }
}
