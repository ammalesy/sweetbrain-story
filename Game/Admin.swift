#if DEBUG
import Foundation

enum AdminCommand:Equatable {
    case open,tab(Int),apply,switchSave,defaultDrops,allDrops
    case base(Int),job(Int),modify(Int,Int),resetRate(Int)
    case oreCount(Int),oreType(Int),oreValue(Int),give(Bool),clearGifts
    case addReward(WalkPrize,Int),resetReward(WalkPrize),clearRewards
    case changeChance(Int,Int,Int),chancePreset(Int,Int),resetChance
}
struct AdminDraft {
    var level:Int,job:Int,rates:[Int],tab=0
    var forge:[ForgeRate],gift=StonePouch(),kind=0,value=1,quantity=10
    var rewards=[WalkPrize:Int]()
    var option:Affix? {kind==0 ? nil:Affix(kind-1,value)}
    init(_ profile:Profile) {
        level=profile.level;job=profile.mastery.level;forge=profile.rates
        rates=LootKind.allCases.map { kind in
            let saved=profile.debugRates ?? []
            return saved.indices.contains(kind.rawValue) ? saved[kind.rawValue].clamped(0,10000):kind.base
        }
    }
}
extension Profile {
    func rewardBalance(_ item:WalkPrize)->Int {
        switch item {
        case .gold:return coins
        case .diamond:return walkBag.diamonds
        default:return walkBag.count(item)
        }
    }
    func grantCapacity(_ item:WalkPrize)->Int {
        switch item {
        case .gold:return max(0,WalkLedger.upperBound-max(0,coins))
        case .diamond:return WalkLedger.upperBound-(walkBag.trialDiamonds ?? 0)
        default:return WalkLedger.upperBound/500-walkBag.delivered[item.rawValue]
        }
    }
    // Grants exist only on the copy passed to beginTrial, never in the shared ledger.
    private mutating func grantTrialRewards(_ draft:AdminDraft) {
        for (item,count) in draft.rewards where count>0 && count<=grantCapacity(item) {
            if item == .gold {coins+=count;continue}
            var bag=walkBag
            if item == .diamond {bag.trialDiamonds=(bag.trialDiamonds ?? 0)+count}
            else {bag.delivered[item.rawValue]+=count}
            eventItems=bag
        }
    }
    mutating func restoreEquipment() {
        var waiting=[Gear]()
        for item in deferredEquipment ?? [] {
            guard item.level<=level else {waiting.append(item);continue}
            if !worn.contains(where:{$0.slot==item.slot}) {worn.append(item)}
            else if bag.count<Profile.bagLimit {bag.append(item)}
            else {waiting.append(item)}
        }
        deferredEquipment=waiting.isEmpty ? nil:waiting
    }
    mutating func setTrial(_ draft:AdminDraft) {
        grantTrialRewards(draft)
        trialForge=draft.forge
        if draft.gift.stones>0 || !draft.gift.available.isEmpty {
            var next=stones
            next.add(draft.gift.stones)
            for key in draft.gift.available {next.add(draft.gift.counts[key],option:Affix(key:key))}
            stones=next
        }
        debugRates=draft.rates.map{$0.clamped(0,10000)}
        if draft.level != level {
            let earned=classIndex
            level=draft.level.clamped(1,100);baseXP=0;expDebt=nil;vitality=nil
            let retained=min(earned,Skill.tierLimit(level))
            unlockedClass=retained
            quests?.trimTrials(after:retained,level:level)
            if points<0 {attributes=[0,0,0,0]}
            let locked=worn.filter{$0.level>level}
            if !locked.isEmpty {
                deferredEquipment=(deferredEquipment ?? [])+locked
                worn.removeAll{$0.level>level}
            }
            restoreEquipment()
        }
        if draft.job != mastery.level {
            mastery.level=draft.job.clamped(1,120);mastery.xp=0
        }
        var m=mastery
        for id in m.ranks.indices where id/3>classIndex {m.ranks[id]=0}
        // Return overspent ranks starting with the highest class, retaining
        // the mandatory basic attack and any bindings that are still valid.
        for id in m.ranks.indices.reversed() where m.points<0 {
            let remove=min(-m.points,m.ranks[id]-(id==0 ? 1:0))
            m.ranks[id]-=remove
        }
        var cleared=false
        for slot in m.slots.indices {
            let id=m.slots[slot]
            if m.ranks.indices.contains(id) && m.ranks[id]==0 {
                m.slots[slot] = -1;cleared=true
            }
        }
        if cleared && m.slots.allSatisfy({$0<=0}) {m.slots=Mastery().slots}
        mastery=m
    }
}
extension Saves {
    func inTrial(_ job:Int)->Bool {defaults.bool(forKey:"admin.enabled.\(job)")}
    func hasTrial(_ job:Int)->Bool {defaults.data(forKey:"admin.slot.\(job)") != nil}
    func beginTrial(_ profile:Profile) {
        guard profile.valid,let data=try? JSONEncoder().encode(profile) else {return}
        if !inTrial(profile.job) {
            if let prior=defaults.data(forKey:"admin.slot.\(profile.job)") {
                defaults.set(prior,forKey:"admin.backup.\(profile.job)")
            }
            defaults.set(data,forKey:"admin.slot.\(profile.job)")
            resetTrialWatchDay()
            defaults.set(true,forKey:"admin.enabled.\(profile.job)")
        } else {write(profile)}
    }
    func switchTrial(_ id:Int)->Bool {
        let previous=inTrial(id)
        guard previous || hasTrial(id) else {return false}
        defaults.set(!previous,forKey:"admin.enabled.\(id)")
        if load(id) != nil {return true}
        defaults.set(previous,forKey:"admin.enabled.\(id)")
        return false
    }
}
extension Game {
    func adminAction(_ command:AdminCommand) {
        guard b.screen == .pause else {return}
        if command == .open {adminDraft=AdminDraft(p);clear();return}
        guard var d=adminDraft else {return}
        switch command {
        case .open:return
        case .tab(let tab):d.tab=tab
        case .base(let delta):d.level=(d.level+delta).clamped(1,100)
        case .job(let delta):d.job=(d.job+delta).clamped(1,120)
        case .defaultDrops:d.rates=LootKind.allCases.map(\.base)
        case .allDrops:d.rates=Array(repeating:10000,count:d.rates.count)
        case .modify(let index,let delta):
            d.rates[index]=(d.rates[index]+delta).clamped(0,10000)
        case .resetRate(let index):d.rates[index]=LootKind.allCases[index].base
        case .oreCount(let n):d.quantity=n.clamped(1,10000)
        case .oreType(let k):d.kind=k.clamped(0,4)
        case .oreValue(let n):d.value=n.clamped(1,15)
        case .give(let all):
            if all {
                d.gift.add(d.quantity)
                for i in 0..<60 {d.gift.add(d.quantity,option:Affix(key:i))}
            } else {d.gift.add(d.quantity,option:d.option)}
        case .clearGifts:d.gift=StonePouch()
        case .addReward(let item,let n):
            let count=d.rewards[item,default:0]
            guard d.tab==6,n>0,n<=p.grantCapacity(item)-count else {return}
            d.rewards[item]=count+n
        case .resetReward(let item):d.rewards.removeValue(forKey:item)
        case .clearRewards:d.rewards.removeAll()
        case .resetChance:d.forge=ForgeRate.normal
        case .changeChance(let row,let field,let step):
            guard d.forge.indices.contains(row) else {return}
            var rate=d.forge[row]
            if field==0 {
                rate.success=(rate.success+step).clamped(0,100)
                rate.lock=min(rate.lock,100-rate.success)
            } else {
                rate.lock=(rate.lock+step).clamped(0,100)
                rate.success=min(rate.success,100-rate.lock)
            }
            d.forge[row]=rate
        case .chancePreset(let row,let mode):
            guard d.forge.indices.contains(row) else {return}
            d.forge[row]=ForgeRate(success:mode==0 ? 100:0,lock:mode==2 ? 100:0)
        case .switchSave:
            saves.write(p)
            guard saves.switchTrial(p.job) else {return}
            adminDraft=nil;play(p.job);b.screen = .pause;return
        case .apply:
            var test=p
            test.setTrial(d)
            guard test.valid else {return}
            let baseUp=test.level>p.level,jobUp=test.mastery.level>p.mastery.level
            let changed=test.level != p.level || test.mastery.level != p.mastery.level
            let gems=test.walkBag.diamonds-p.walkBag.diamonds
            saves.write(p);saves.beginTrial(test)
            raidMenu.resetHero()
            b.p=test
            receivedDiamonds(gems,job:test.job)
            b.celebrate(base:baseUp,job:jobUp)
            if changed {
                b.queue=[];b.invocations=[];b.attack=0;b.swing=0;b.shield=0;b.oathShield=0
                b.cooldowns=Array(repeating:0,count:12);b.buffs=Array(repeating:0,count:12)
                b.hp=p.maxHP;b.mp=p.maxMP
            }
            adminDraft=nil;clear();b.play(.tap);return
        }
        adminDraft=d;clear();b.play(.tap)
    }
    func adminPanel(_ d:AdminDraft) {
        frame("Admin","")
        let trial=saves.inTrial(p.job)
        label("DEBUG",mid-245,519,14,0x7af8d5)
        for i in 0...6 {
            pill(.admin(.tab(i)),tr("admin.tab\(i)"),mid-170+Double(i)*84,519,79,d.tab==i,true,46)
        }
        if d.tab==0 {
            for i in 0...1 {
                let y=406.0-Double(i)*101,value=i==0 ? d.level:d.job,limit=i==0 ? 100:120
                box(mid,y,888,86,17,0x2a426a,0x131e3d,0x566e98)
                label(i==0 ? "Base Lv.":"Job Lv.",mid-369,y+12,22,white)
                label(tr("admin.limit",limit),mid-369,y-16,16,pale)
                label(String(value),mid+58,y,34,gold)
                for (index,delta) in [-limit,-10,-1,1,10,limit].enumerated() {
                    let dx=[-238.0,-135,-38,153,249,355][index]
                    let caption=[tr("sell.min"),"−10","−1","+1","+10",tr("sell.max")][index]
                    pill(.admin(i==0 ? .base(delta):.job(delta)),caption,mid+dx,y,95,false,delta>0 ? value<limit:value>1,50)
                }
            }
            label(tr(trial ? "admin.trial":"admin.normal",p.displayName),mid,226,21,trial ? 0x73ffd9:gold)
            label(tr("admin.desc"),mid,194,17,pale,false,855)
            if saves.hasTrial(p.job) {
                pill(.admin(.switchSave),trial ? tr("admin.return"):tr("admin.restore"),mid,148,310,false,true,43)
            } else {label(tr("admin.copy"),mid,152,17,blue)}
        } else if d.tab==4 {grantPanel(d)}
        else if d.tab==5 {ratePanel(d)}
        else if d.tab==6 {rewardPanel(d)}
        else {
            let indices=d.tab==1 ? 0..<6:d.tab==2 ? 6..<13:13..<LootKind.allCases.count
            for (row,id) in indices.enumerated() {
                let kind=LootKind.allCases[id],rate=d.rates[id]
                let y=439.0-Double(row)*48
                box(mid,y,898,44,11,0x263b5e,0x14213c)
                label(tr("drop.\(kind.rawValue)"),mid-345,y,18,white,false,181)
                label(LootKind.label(rate),mid-203,y,19,rate==kind.base ? blue:gold)
                for (i,delta) in [-1000,-100,-1,1,100,1000].enumerated() {
                    let caption=["−10","−1","−0.01","+0.01","+1","+10"][i]
                    pill(.admin(.modify(id,delta)),caption,mid-119+Double(i)*77,y,70,false,delta<0 ? rate>0:rate<10000,37)
                }
                pill(.admin(.resetRate(id)),tr("admin.reset"),mid+350,y,75,false,rate != kind.base,37)
            }
            if d.tab==1 {
                label(tr("admin.note"),mid,147,16,pale)
            }
        }
        fill(mid,116,884,1,0x5d7596)
        if d.tab==6 {
            pill(.admin(.clearRewards),tr("debug.clear"),mid-341,79,187,false,!d.rewards.isEmpty,48)
            label(tr("debug.testOnly"),mid-114,79,17,0x86eedb,false,243)
        } else {
            pill(.admin(.defaultDrops),tr("admin.defaults"),mid-346,79,177,false,true,48)
            pill(.admin(.allDrops),tr("admin.max"),mid-113,79,258,false,true,48)
        }
        pill(.admin(.apply),trial ? tr("admin.apply"):saves.hasTrial(p.job) ? tr("admin.replace"):tr("admin.start"),mid+214,79,390,true,true,48)
    }
}
#endif

#if DEBUG
extension Game {
    private func rewardPanel(_ d:AdminDraft) {
        let names=["walk.shortExp","walk.shortJob","walk.shortBox","debug.gold","debug.diamonds","walk.shortGear"]
        let colors=[gold,0xe5adff,0xb2caff,0xffda7d,0x82eeff,0xffa4bd]
        for (row,item) in WalkPrize.allCases.enumerated() {
            let y=441.0-Double(row)*52,queued=d.rewards[item,default:0]
            let available=p.grantCapacity(item)-queued
            let current=p.rewardBalance(item)
            box(mid,y,902,49,14,0x283f66,0x121d39,queued>0 ? 0x8c7757:0x405887)
            send(.walkIcon(item.icon),mid-416,y,49,49)
            label(tr(names[item.rawValue]),mid-320,y+11,18,colors[item.rawValue],false,139)
            label(current.formatted(),mid-320,y-12,15,pale,false,137)
            let steps=item == .gold ? [1,100,1000,10000,100000,1000000]:[1,10,100,1000,10000,100000]
            for (i,n) in steps.enumerated() {
                let caption=n==1000000 ? "+1M":n>=1000 ? "+\(n/1000)K":"+\(n)"
                pill(.admin(.addReward(item,n)),caption,mid-208+Double(i)*73,y,67,false,n<=available,41)
            }
            label("+\(queued.formatted())",mid+272,y+10,18,queued>0 ? gold:pale,true,140)
            label("→ \((current+queued).formatted())",mid+272,y-12,15,0x81ffde,false,140)
            pill(.admin(.resetReward(item)),tr("admin.reset"),mid+394,y,86,false,queued>0,41)
        }
        label(tr("debug.rewardsHint"),mid,136,17,pale,false,880)
    }
    private func grantPanel(_ d:AdminDraft) {
        for i in 0...4 {
            let x=mid-356+Double(i)*178
            box(x,419,166,84,16,0x344367,0x151934,i==d.kind ? gold:0x485e84)
            send(.jewel(i),x-47,419,58,58)
            label(i==0 ? tr("forge.ore"):Profile.perks[i-1],x+29,434,18,SmithArt.colors[i],false,92)
            let n=i==0 ? p.stones.stones:p.stones.counts[(i-1)*15+d.value-1]
            label("×\(n.formatted())",x+29,404,17,white,false,92)
            button(.admin(.oreType(i)),x,419,165,84)
        }
        if let option=d.option {
            for i in 1...15 {
                pill(.admin(.oreValue(i)),"\(i)",mid+Double(i-8)*58,344,53,i==option.value,true,45)
            }
        } else {label(tr("debug.ore"),mid,343,19,blue)}
        let name=d.option?.caption ?? tr("forge.ore")
        label(name,mid-362,278,20,gold,false,154)
        for (i,n) in [1,10,100,1000,10000].enumerated() {
            pill(.admin(.oreCount(n)),"×\(n)",mid-232+Double(i)*91,278,84,d.quantity==n,true,45)
        }
        pill(.admin(.give(false)),tr("debug.queue"),mid+313,278,250,true,true,46)
        let queued=d.gift.counts.reduce(d.gift.stones,+)
        let count=d.option.map{d.gift.counts[$0.key]} ?? d.gift.stones
        label(tr("debug.pending",name,count,queued),mid-214,205,18,white,false,443)
        pill(.admin(.give(true)),tr("debug.all",d.quantity),mid+137,205,235,false,true,46)
        pill(.admin(.clearGifts),tr("debug.clear"),mid+356,205,151,false,queued>0,46)
        label(tr("debug.save"),mid,147,17,pale,false,862)
    }
    private func ratePanel(_ d:AdminDraft) {
        for (caption,dx) in [(tr("forge.step"),-394.0),(tr("forge.ok"),-208),(tr("forge.lock"),75),(tr("forge.fail"),266),(tr("debug.force"),384)] {
            label(caption,mid+dx,448,17,pale,false,112)
        }
        for (row,rate) in d.forge.enumerated() {
            let y=397-Double(row)*64
            box(mid,y,900,59,12,0x273e62,0x121d39)
            label("+\(row*5+1)–\(row*5+5)",mid-395,y,17,white,false,94)
            for field in 0...1 {
                let cx=mid+(field==0 ? -208:75)
                label("\(field==0 ? rate.success:rate.lock)%",cx,y,20,field==0 ? 0x89ffcc:0xff97a9)
                for (i,step) in [-10,-1,1,10].enumerated() {
                    pill(.admin(.changeChance(row,field,step)),step>0 ? "+\(step)":"\(step)",cx+[-108.0,-59,59,108][i],y,47,false,true,40)
                }
            }
            label("\(rate.miss)%",mid+266,y,19,gold)
            for i in 0..<3 {
                let x=mid+332+Double(i)*43
                box(x,y,39,40,10,0x354466,0x111734,0x54668a)
                symbol(["checkmark","minus","lock.fill"][i],x,y,19,[0x8bffca,gold,0xff8397][i])
                button(.admin(.chancePreset(row,i)),x,y,41,44)
            }
        }
        label(tr("debug.auto"),mid-103,149,16,pale,false,669)
        pill(.admin(.resetChance),tr("debug.reset"),mid+341,150,199,false,true,41)
    }
}
#endif
