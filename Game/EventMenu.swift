import Foundation

enum EventAction:Equatable {
    #if DEBUG
    case mainSave(WalkPrize)
    #endif
    case calendar(Bool),claimDay(Int),closeGift
    case sharing(Bool),sync,select(WalkPrize),confirm(WalkPrize),cancel
    case selectQuest(QuestBox),openQuest(QuestBox)
}
extension Walking {
    func resetPanel() {consentPrompt=false;notice=nil;prompt=nil;questBox=nil;resultCard=nil;resultGear=nil}
}

extension Game {
    func eventIcon(_ x:Double,_ y:Double,_ diameter:Double) {
        let t=p.reduced ? 0:b.clock
        send(.panel(88,88,44,0x392043,0x150e2e,0x815142),x,y-3,diameter,diameter)
        send(.panel(88,88,44,0x15a3aa,0x122e58,0xffda85),x,y,diameter,diameter)
        light("haze",0x44faff,x,y,diameter+8,0.37)
        send(.walkIcon(0),x,y+2+sin(t*3.6),diameter*0.83,diameter*0.83)
        light("star",0xfff4a1,x-diameter*0.32,y+diameter*0.37,17,0.63+0.36*sin(t*4),t)
    }

    func currency(_ x:Double,_ y:Double,_ width:Double,_ stacked:Bool) {
        for i in 0...1 {
            let cx=stacked ? x:x+Double(i*2-1)*(width/2+7)
            let cy=stacked ? y+Double(1-2*i)*13:y
            let size=stacked ? 29.0:36.0
            if !stacked {box(cx,cy,width,37,17,0x0f1833,0x192347,0x526791)}
            send(.walkIcon(4+i),cx-width/2+14,cy,size,size)
            label(i==0 ? "\(p.coins.formatted()) G":p.walkBag.diamonds.formatted(),cx+13,cy,stacked ? 16:18,i==0 ? gold:0x8cffff,false,width-32)
        }
    }

    func eventAction(_ command:EventAction) {
        let store=b.screen == .events
        guard store || (b.screen == .bag && consumables && workshop==nil && !detailOpen) else {return}
        guard walking.resultCard==nil,walking.resultGear==nil || command == .cancel else {return}
        defer {clear();buttons.removeAll(keepingCapacity:true)}
        if store && checkInView.calendar && checkInActive {
            switch command {case .calendar,.claimDay:break;default:return}
        }
        switch command {
        case .calendar(let show):
            guard store,walking.prompt==nil,!show || checkInActive else {return}
            checkInView=CheckInView(calendar:show)
            walking.animateAt=b.clock;b.play(.tap)
        case .claimDay(let index):claimCheckIn(index)
        case .closeGift:return
        #if DEBUG
        case .mainSave(let item):
            // Never deliver a paid grant into the disposable admin profile.
            // Reopen the same offer in the main save for a separate confirmation.
            let job=p.job
            guard store,walking.prompt==item,saves.isPractice(job) else {return}
            saves.write(p)
            guard saves.switchTrial(job) else {walking.resetPanel();walking.notice=tr("walk.retry");return}
            adminDraft=nil;play(job);act(.menu(.events))
            if b.screen == .events {checkInView.calendar=false;walking.prompt=item}
        #endif
        case .sharing:return // Handled only in the consent dialog.
        case .sync:
            guard store,walking.prompt==nil,!walking.isBusy else {return}
            walking.sync(request:true);b.play(.tap)
        case .cancel:
            walking.resetPanel();b.play(.tap)
        case .selectQuest(let box):
            guard !store,walking.prompt==nil,walking.questBox==nil,p.journal.count(box)>0 else {return}
            bagQuantity=1;walking.notice=nil;walking.questBox=box;b.play(.tap)
        case .openQuest(let box):
            guard !store,walking.questBox==box else {return}
            if bagQuantity>1 {startBagRun(.quest(box));return}
            walking.resetPanel()
            var next=p
            guard let result=next.openQuestBox(box),next.valid else {walking.notice=tr("walk.cannot");return}
            let old=p
            b.p=next;saves.write(p);b.itemUsed(after:old)
            switch result {
            case .card(let id):walking.resultCard=id
            case .gear(let gear):walking.resultGear=gear
            case .exp:break
            }
        case .select(let item):
            guard walking.prompt==nil,walking.questBox==nil,store || (item.storable && p.walkBag.count(item)>0) else {return}
            bagQuantity=1;walking.notice=nil;walking.prompt=item;b.play(.tap)
        case .confirm(let item):
            guard walking.prompt==item else {return}
            if !store && bagQuantity>1 {startBagRun(.reward(item));return}
            let previousGems=p.walkBag.diamonds
            walking.resetPanel()
            if store && walking.online {
                guard !saves.isPractice(p.job),walking.canSpend,walking.balance>=item.cost else {return}
                let job=p.job,previousCount=p.walkBag.delivered[item.rawValue]
                walking.exchange(item,job:job){[weak self] paid in
                    guard let self,self.p.job==job,self.b.screen == .events else {return}
                    guard paid,self.p.walkBag.delivered[item.rawValue]>previousCount else {
                        self.walking.notice=self.tr("walk.verify");return
                    }
                    if item != .diamond {self.walkReceipt(item)}
                    self.clear()
                }
                return
            }
            if store {
                guard !saves.isPractice(p.job),walking.redeem(item,hero:&b.p) else {
                    walking.notice = !walking.eligible ? tr("walk.storage"):
                        walking.balance<item.cost ? tr("walk.missing",(item.cost-walking.balance).formatted()):tr("walk.retry")
                    return
                }
                if item != .diamond {walkReceipt(item)}
            } else {
                var next=p
                guard let result=next.useReward(item),next.valid else {walking.notice=tr("walk.cannot");return}
                let previous=p
                b.p=next;b.itemUsed(after:previous)
                switch result {
                case .exp(let old,let new):
                    let level=item == .base ? "Lv.":"Job Lv."
                    walking.notice="+\(p.boostedEXP(item.amount).formatted()) "+(item == .base ? "EXP":"Job EXP")+"    •    \(level) \(old) → \(new)"
                case .card(let id):
                    walking.resultCard=id
                case .gear(let gear):
                    walking.resultGear=gear
                }
            }
            saves.write(p)
            receivedDiamonds(p.walkBag.diamonds-previousGems,job:p.job)
        }
    }

    func claimWalkRewards(_ state:WalkState) {
        // The server stores cumulative deliveries by hero. A lost purchase response
        // can be recovered on the next read without paying or granting twice.
        guard let wallet=state.wallet,let rows=state.grants,state.valid,
              b.screen == .events,!saves.isPractice(p.job) else {return}
        let before=p.walkBag.diamonds
        var next=p
        guard next.receiveWalk(rows[p.job],source:wallet.uuidString,central:true),next.valid else {return}
        b.p=next;saves.write(next)
        receivedDiamonds(p.walkBag.diamonds-before,job:p.job)
    }
    private func walkReceipt(_ item:WalkPrize) {
        let detail=item.storable ? tr("watch.stock",p.walkBag.count(item)):tr("receipt.gold",p.coins.formatted())
        presentPurchase(PurchaseResult(item:.reward(item),count:1,currency:.steps,
            cost:item.cost,balance:walking.balance,detail:detail,started:b.clock))
    }
    private func walkConsent() {
        buttons.removeAll(keepingCapacity:true)
        cover(0x040920,0.84)
        box(mid,300,678,410,27,0x304e72,0x101737,0x77eada)
        send(.walkIcon(0),mid,443,71,71)
        label(tr("walk.shareTitle"),mid,386,26,gold,true,619)
        for (i,key) in ["walk.shareDays","walk.shareMax","walk.shareLegacy","walk.shareStop"].enumerated() {
            label(tr(key),mid,332-Double(i)*32,18,i==1 ? 0x9bffed:white,false,614)
        }
        if walking.cloud==nil,let ledger=walking.ledger,ledger.reservedFor==nil || ledger.reservedFor==walking.owner {
            label(tr("walk.carry",ledger.balance.formatted()),mid,204,15,gold,false,602)
        }
        let controls=walking.sharing
        pill(.activity(.cancel),tr("walk.cancel"),mid-(controls ? 202:135),166,controls ? 180:240,false,true,54)
        if controls {pill(.activity(.sharing(false)),tr("walk.stop"),mid,166,184,false,true,54)}
        pill(.activity(.sharing(true)),tr(controls ? "walk.sync":"walk.allow"),mid+(controls ? 202:135),166,controls ? 180:240,true,true,54)
    }
    func eventMenu() {
        walking.refreshIfDue()
        let t=p.reduced ? 0:b.clock
        let balance=walking.balance,trial=saves.isPractice(p.job)
        cover(0x080f23)
        light("haze",0x155586,mid-383,428,869,0.55)
        light("haze",0x633471,mid+467,149,894,0.52)
        light("sigil",0x5290cf,mid-495,307,693,0.10,t*0.04)
        if checkInActive || checkInView.receipt != nil {
            frame(tr("walk.menu"),"")
            eventTabs()
            if checkInView.calendar {
                checkInMenu()
                if let day=checkInView.receipt {checkInResult(day)}
                return
            }
        } else {
            frame(tr("walk.permanent"),"")
        }
        currency(mid+232,519,125,false)
        box(mid,354,900,217,18,0xffdb94,0x337d8e,0xffdf91)
        send(.walkBanner,mid,354,896,213)
        if !p.reduced {
            for i in 0..<17 {
                let n=Double(i),u=(t*0.37+n*0.618).truncatingRemainder(dividingBy:1)
                let x=mid-36+Double(i*67%402)+39*u,y=263+u*165
                light("star",i%3==0 ? 0x8fffff:0xffee85,x,y,13+Double(i%4)*5,sin(u * .pi)*0.92,t*1.4+n)
            }
            light("haze",0xffd257,mid+372,425,167,0.20+0.1*sin(t*2.6))
        }
        let l=mid-260
        label(tr("walk.title"),l,426,28,0xffecaf,true,355)
        label(tr("walk.left",balance.formatted()),l,384,28,white,true,363)
        let today=walking.lastSteps
        box(l,344,318,35,16,0x103456,0x0c2345,0x58adbf,0.91)
        label(tr("walk.progress",today.formatted()),l,344,18,0xa8ffee,false,304)
        let busy=walking.isBusy || walking.exchanging
        let reconnect=walking.online ? !walking.sharing:walking.ledger?.connected != true || ["walk.empty","walk.unavailable"].contains(walking.status)
        pill(.activity(.sync),tr(busy ? "walk.loading":walking.online ? (reconnect ? "walk.cloud":"walk.manage"):reconnect ? "walk.connect":"walk.sync"),l,289,268,false,!busy,45)
        label(tr("walk.shop"),mid-352,222,21,gold,false,175)
        let status=trial ? "walk.trial":busy ? "walk.loading":walking.status
        let note=walking.notice ?? tr(status)
        label(note,mid+90,222,16,walking.notice==nil ? pale:0x77ffcf,false,696)
        let offers:[WalkPrize]=[.base,.job,.box,.gearBox,.gold,.diamond]
        for (i,item) in offers.enumerated() {
            let n=item.rawValue,x=mid+(Double(i)-2.5)*151
            let hue=[0xffbf50,0xdd88ff,0x89a4ff,0xffc655,0x56f4ff,0xff97b8][n]
            let earned=balance>=item.cost && walking.canSpend
            box(x,131,143,151,15,[0x563748,0x472962,0x3d326f,0x544035,0x164775,0x743049][n],0x0b1631,earned ? hue:0x58709a)
            light("haze",hue,x,160,111,0.42)
            let dy=p.reduced ? 0:sin(t*2.4+Double(n))*2.4
            send(.walkIcon(item.icon),x,166+dy,68,68)
            if earned {
                light("star",0xffffcf,x+33,185,20,0.65+0.31*cos(t*3+Double(n)),t)
            }
            label(tr(item.nameKey),x,118,17,white,false,134)
            box(x,82,129,34,14,earned ? 0xffed92:0x233858,earned ? 0xffa43b:0x111a33,earned ? 0xffeba0:0x455679)
            send(.walkIcon(0),x-47,83,28,28)
            label(tr("walk.cost",item.cost.formatted()),x+13,83,17,earned ? navy:pale,false,94)
            button(.activity(.select(item)),x,131,143,151)
        }
        if walking.consentPrompt {walkConsent();return}
        if walking.exchanging {
            buttons.removeAll(keepingCapacity:true);cover(0x080b1e,0.77)
            label(tr("walk.loading"),mid,300,25,white,true);return
        }
        eventPrompt()
    }

    func eventPrompt() {
        if let id=walking.resultCard {fullCard(id);return}
        if let g=walking.resultGear {
            buttons.removeAll(keepingCapacity:true)
            cover(0x040920,0.82)
            box(mid,300,583,446,26,0x2a3c62,0x11162f,g.frameColor)
            label(tr("walk.gearWon"),mid,477,25,gold)
            light("haze",g.frameColor,mid,373,337,0.5)
            light("sigil",g.frameColor,mid,373,210,0.53,p.reduced ? 0:b.clock*0.42)
            gearCell(g,mid,372,126,128)
            label(g.name(for:p.job),mid,270,25,white,true,517)
            label(g.tier+"    •    "+g.bonuses,mid,232,18,g.frameColor,false,527)
            label(tr("walk.gearStored",p.bag.count,Profile.bagLimit),mid,194,17,pale,false,517)
            pill(.activity(.cancel),tr("walk.done"),mid,134,263,true)
            return
        }
        let quest=walking.questBox
        guard let item=walking.prompt ?? quest?.item else {return}
        buttons.removeAll(keepingCapacity:true)
        let store=b.screen == .events,trial=saves.isPractice(p.job)
        let ready:Bool
        if let quest {ready=p.journal.count(quest)>0 && (item != .gearBox || p.bag.count<Profile.bagLimit)}
        else {ready=store ? (!trial && walking.canSpend && walking.balance>=item.cost):p.canUse(item)}
        cover(0x040920,0.82)
        if !store,ready,let source=bagUse,source.stock(p)>1 {
            let detail,hint:String
            if source.isGear {
                detail=tr(quest == .gear(100) ? "quest.skyOdds":"walk.gearOdds")
                let slots=tr("batch.slots",Profile.bagLimit-p.bag.count)
                if case .gear(let level)=quest {hint=tr("quest.fixed",level)+"  •  "+slots}
                else {hint=tr("walk.gearLevel",Gear.equipmentLevel(p.level),WalkPrize.gearBossLevels)+"  •  "+slots}
            } else if source.isCard {
                detail=tr("walk.odds");hint=tr(trial ? "batch.trial":"batch.card")
            } else {
                detail=tr("batch.per",p.boostedEXP(item.amount).formatted(),source.isJob ? "Job EXP":"EXP")
                hint=tr("batch.limit")
            }
            bagQuantityPanel(source,quest.map{questBoxName($0)} ?? tr(item.nameKey),.walkIcon(item.icon),detail,hint,
                confirm:.activity(quest.map(EventAction.openQuest) ?? .confirm(item)),cancel:.activity(.cancel))
            return
        }
        box(mid,300,587,442,26,0x274975,0x101530,0xffd373)
        label(tr(store ? "walk.redeem":"walk.use"),mid,482,23,gold)
        light("haze",0x429fff,mid,407,187,0.5)
        light("sigil",0xacdeff,mid,407,143,0.43,p.reduced ? 0:b.clock*0.55)
        send(.walkIcon(item.icon),mid,409,105,105)
        label(quest.map{questBoxName($0)} ?? tr(item.nameKey),mid,332,26,white,true,508)
        let detail=item == .gearBox ? tr(quest == .gear(100) ? "quest.skyOdds":"walk.gearOdds"):item == .box ? tr("walk.odds"):tr(item.storable ? "walk.storeInfo":"walk.payInfo",p.displayName)
        label(detail,mid,291,18,blue,false,535)
        let cap=item == .base ? 100:120,amt=quest.map(p.journal.count) ?? p.walkBag.count(item)
        let change=store ? tr("walk.exchange",item.cost.formatted(),walking.balance.formatted(),max(0,walking.balance-item.cost).formatted()):
            tr("walk.useInfo",amt.formatted(),max(0,amt-1).formatted())
        label(change,mid,248,20,white,false,537)
        let hint:String
        if !ready {
            if !store {hint=item == .gearBox ? tr("walk.gearFull"):tr("walk.maximum",cap)}
            else if walking.online && !trial && !walking.canSpend {hint=tr(walking.isBusy ? "walk.loading":walking.status)}
            else if trial || !walking.eligible {hint=tr(trial ? "walk.trial":"walk.storage")}
            else {hint=tr("walk.missing",(item.cost-walking.balance).formatted())}
        } else if case .gear(let level)=quest {
            hint=tr("quest.fixed",level)
        } else if item == .gearBox {
            hint=store ? tr("walk.gearBag",WalkPrize.gearBossLevels)
                       : tr("walk.gearLevel",Gear.equipmentLevel(p.level),WalkPrize.gearBossLevels)
        } else if item == .box {
            hint=store ? tr("walk.storeInfo",p.displayName):tr(trial ? "walk.openTrial":"walk.openInfo")
        } else {hint=store ? tr("walk.shared"):tr("walk.consume")}
        let boosted=ready && !store && p.expMultiplier>1 && (item == .base || item == .job)
        let bonus=boosted ? "×\(p.expMultiplier)  •  +\(p.boostedEXP(item.amount).formatted()) "+(item == .base ? "EXP":"Job EXP"):hint
        label(bonus,mid,208,17,ready ? 0x84ffdc:0xffaba0,false,523)
        pill(.activity(.cancel),tr("walk.cancel"),mid-126,137,233,false,true,54)
        #if DEBUG
        if store && trial {
            pill(.activity(.mainSave(item)),tr("walk.mainSave"),mid+126,137,233,true,true,54)
            return
        }
        #endif
        let confirm=quest.map(EventAction.openQuest) ?? .confirm(item)
        pill(.activity(confirm),tr(store ? "walk.accept":"walk.take"),mid+126,137,233,true,ready,54)
    }

    // Compact before paging. A disappearing stack must not leave an empty page or an invisible tap target.
    enum BagSlot:Equatable {
        case petBox,gift(GiftPotion),tool(ForgeTool),dailyBottle,dailyGold,watch,reward(WalkPrize),quest(QuestBox),ore,option(Int)
        static let perPage=16
    }
    var stockedItems:[BagSlot] {
        var slots=WalkPrize.allCases.filter{p.walkBag.count($0)>0}.map(BagSlot.reward)
        if (p.watch?.count ?? 0)>0 {slots.insert(.watch,at:0)}
        if (p.dailyBoxes ?? 0)>0 {slots.insert(.dailyGold,at:0)}
        if (p.dailyBottles ?? 0)>0 {slots.insert(.dailyBottle,at:0)}
        for kind in GiftPotion.allCases.reversed() where kind.count(p)>0 {slots.insert(.gift(kind),at:0)}
        if p.kennel.boxes>0 {slots.insert(.petBox,at:0)}
        var seen=Set<QuestBox>()
        for id in p.journal.unopened {
            if let box=Quest.byID[id]?.box,seen.insert(box).inserted {slots.append(.quest(box))}
        }
        for tool in ForgeTool.allCases where p.stones[tool]>0 {slots.append(.tool(tool))}
        if p.stones.stones>0 {slots.append(.ore)}
        slots.append(contentsOf:p.stones.available.map(BagSlot.option))
        return slots
    }
    var bagLastPage:Int {max(0,stockedItems.count-1)/BagSlot.perPage}
    func itemGrid(_ x:Double) {
        let stock=p.stones,slots=stockedItems
        let last=max(0,slots.count-1)/BagSlot.perPage
        itemPage=itemPage.clamped(0,last)
        box(x,257,508,412,19,0x273c62,0x101a32,0x47638c)
        label(tr("bag.items"),x-153,436,20,gold,false,143)
        pill(.smith(.combine),tr("mix.title"),x-17,437,120,true,true,37)
        label("\(itemPage+1) / \(last+1)",x+142,436,17,white)
        if itemPage>0 {orb(.smith(.page(itemPage-1)),"chevron.left",x+74,436,38)}
        if itemPage<last {orb(.smith(.page(itemPage+1)),"chevron.right",x+213,436,38)}
        for i in 0..<BagSlot.perPage {
            let cx=x+Double(i%4)*121-181.5,cy=372.0-Double(i/4)*83
            let k=i+itemPage*BagSlot.perPage
            guard k<slots.count else {
                box(cx,cy,112,76,12,0x1a294c,0x111932,0x3d5077)
                symbol("diamond",cx,cy,15,0x3a4a67)
                continue
            }
            let icon:Ink,name:String,tint:Int,count:Int,action:Action,bg:Int
            switch slots[k] {
            case .petBox:
                icon = .art("petChest");name=tr("pet.short");tint=gold;count=p.kennel.boxes
                action = .pet(.inspect);bg=0x634191
            case .gift(let kind):
                icon=kind.icon;name=kind.label;tint=kind == .base ? 0x94faff:0xf0b4ff
                count=kind.count(p);action = .daily(.gift(kind));bg=0x293e78
            case .dailyBottle:
                icon = .dailyBottle;name=tr("daily.bottle");tint=0x91f4ff
                count=p.dailyBottles ?? 0;action = .daily(.bottle);bg=0x50398a
            case .dailyGold:
                icon = .dailyBox;name=tr("daily.box");tint=gold
                count=p.dailyBoxes ?? 0;action = .daily(.box);bg=0x623990
            case .watch:
                icon = .art("engineerWatch");name=EngineerWatch.name;tint=gold
                count=p.watch?.count ?? 0;action = .watch(.inspect);bg=0x22556c
            case .quest(let box):
                icon = .walkIcon(box.item.icon)
                name=questBoxName(box,short:true)
                tint=gold;count=p.journal.count(box)
                action = .activity(.selectQuest(box));bg=0x554064
            case .reward(let item):
                icon = .walkIcon(item.icon)
                name=tr(item == .gearBox ? "walk.shortGear":["walk.shortExp","walk.shortJob","walk.shortBox"][item.rawValue])
                tint=item == .gearBox ? 0xffa4bd:[gold,0xe18aff,0x95d5ff][item.rawValue]
                count=p.walkBag.count(item)
                action = .activity(.select(item));bg=0x34355b
            case .tool(let tool):
                icon = .tool(tool);name=tr(tool.nameKey);tint=tool.tint;count=stock[tool]
                action = .smith(.tool(tool));bg=0x3d4266
            case .ore:
                icon = .jewel(0);name=tr("forge.ore");tint=0x77ffe9
                count=stock.stones;action = .smith(.pick(-1));bg=0x34355b
            case .option(let key):
                let affix=Affix(key:key)
                icon = .jewel(affix.stat+1);name=affix.caption
                tint=SmithArt.colors[affix.stat+1];count=stock.count(key)
                action = .smith(.pick(key));bg=0x293f64
            }
            box(cx,cy,112,76,12,bg,0x101932,tint)
            send(icon,cx-20,cy+9,49,49)
            label("×\(count.formatted())",cx+26,cy+9,16,white,true,49)
            label(name,cx,cy-24,15,tint,false,101)
            button(action,cx,cy,112,76)
        }
        label(walking.notice ?? tr("walk.tap"),x,70,15,walking.notice==nil ? pale:0x87ffdb,false,483)
    }
}
