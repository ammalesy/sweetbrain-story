import Foundation

enum DiamondPage {case potions,items,packs}
enum DiamondOrder:Equatable {case item(DiamondItem),pack(Int),starter}
enum DiamondAction:Equatable {
    case previewGear(Int),reviewStarter
    case rollPage(Int),offerWarp,page(DiamondPage),select(DiamondOrder),quantity(DiamondItem,Int),cancel,confirm(DiamondOrder),acknowledge
}
struct DiamondMenu {
    var page=DiamondPage.potions
    var order:DiamondOrder? {didSet {quantity=1;gearIndex=nil;starterReview=nil}}
    var starterReview:(job:Int,price:String)?
    var gearIndex:Int?
    var quantity=1
}

extension Game {
    func diamondAction(_ action:DiamondAction) {
        if b.screen == .shop,gemMenu.order == .starter {
            guard !gemStore.awaitingApple else {return}
            switch action {
            case .reviewStarter:
                guard gemMenu.gearIndex==nil,gemMenu.starterReview==nil,!gemStore.busy,
                      p.starterSpace,saves.firstPurchase(.starter,job:p.job),
                      let price=gemStore.price(.starter) else {return}
                gemMenu.starterReview=(p.job,price)
                shopNotice="";clear();b.play(.tap);return
            case .previewGear(let index):
                guard gemMenu.starterReview==nil,StarterOffer.preview.indices.contains(index) else {return}
                gemMenu.gearIndex=index;clear();b.play(.tap);return
            case .cancel:
                if gemMenu.starterReview != nil {gemMenu.starterReview=nil}
                else if gemMenu.gearIndex != nil {gemMenu.gearIndex=nil}
                else {closeStarter()}
                clear();b.play(.event(.closePage));return
            case .confirm(.starter):
                guard gemMenu.starterReview != nil,gemMenu.gearIndex==nil else {return}
            default:return
            }
        }
        guard !warpBuying,!gemStore.busy else {return}
        if action == .select(.starter) {
            guard b.screen == .field,b.raid==nil,saves.firstPurchase(.starter,job:p.job) else {return}
            shopReturn = .field;shopFromBag=false;ordering=nil;shopNotice=""
            gemMenu=DiamondMenu(page:.packs,order:.starter)
            b.screen = .shop;clear();b.play(.tap);gemStore.refresh(for:.starter);return
        }
        if action == .offerWarp {
            guard b.screen == .atlas || b.screen == .quests else {return}
            shopReturn=b.screen;shopFromBag=false;ordering=nil;shopNotice=""
            b.screen = .shop;gemMenu=DiamondMenu(page:.items,order:.item(.warp))
            clear();return
        }
        guard b.screen == .shop,ordering==nil else {return}
        switch action {
        case .offerWarp,.rollPage,.previewGear,.reviewStarter:return
        case .page(let page):
            if let order=gemMenu.order {
                guard case .item(let item)=order,page == .packs,p.walkBag.diamonds<item.price else {return}
                gemMenu.order=nil
            }
            gemMenu.page=page;shopNotice=""
            if page == .packs {gemStore.refresh(for:DiamondPack.all[0])}
        case .select(let order):
            guard gemMenu.order==nil else {return}
            switch order {
            case .starter:return
            case .item(let item):
                guard gemMenu.page == .items,item != .pass || !p.hasSecretPass else {return}
            case .pack(let i):
                guard gemMenu.page == .packs,DiamondPack.all.indices.contains(i),
                      gemStore.price(DiamondPack.all[i]) != nil else {return}
            }
            gemMenu.order=order;shopNotice=""
        case .quantity(let item,let count):
            guard gemMenu.page == .items,gemMenu.order == .item(item),item != .pass,
                  count>0,count<=shopLimit(item) else {return}
            gemMenu.quantity=count
        case .acknowledge:return // Handled above the shop and all other screens.
        case .cancel:gemMenu.order=nil
        case .confirm(let order):
            guard gemMenu.order==order else {return}
            let count=gemMenu.quantity
            if order != .starter {gemMenu.order=nil}
            switch order {
            case .starter:gemStore.purchase(.starter)
            case .pack(let i):
                guard gemMenu.page == .packs,DiamondPack.all.indices.contains(i) else {return}
                gemStore.purchase(DiamondPack.all[i])
            case .item(let item):
                guard gemMenu.page == .items else {return}
                purchaseItem(item,count)
            }
        }
        buttons.removeAll(keepingCapacity:true);clear();b.play(.tap)
    }
    private func purchaseItem(_ item:DiamondItem,_ count:Int) {
        if item == .warp {purchaseWarp(count);return}
        var next=p
        guard let saved=saves.load(p.job),saved.walkBag==p.walkBag,saved.coins==p.coins,
              saved.pets==p.pets,saved.hasSecretPass==p.hasSecretPass,saved.stones==p.stones,next.buyWithDiamonds(item,quantity:count) else {
            shopNotice=tr("gems.failed");return
        }
        #if DEBUG
        // Simulated passes work across all heroes here without unlocking a Release build.
        if item == .pass && (saves.isPractice(p.job) || (p.walkBag.trialDiamonds ?? 0)>0) {
            next.secretPass=nil;next.testSecretPass=true
        }
        #endif
        saves.write(next)
        guard let saved=saves.load(p.job),saved.walkBag==next.walkBag,saved.coins==next.coins,
              saved.stones==next.stones,saved.pets==next.pets,saved.hasSecretPass==next.hasSecretPass else {
            shopNotice=tr("gems.failed");return
        }
        let previous=p.stones
        b.p=next
        itemReceipt(item,count,previous:previous)
    }
    func shopHeader() {
        frame(tr("bag.shop"),"")
        let page=gemMenu.page
        pill(.diamonds(.page(.potions)),tr("gems.potions"),mid-157,519,151,page == .potions,true,46)
        pill(.diamonds(.page(.items)),tr("gems.store"),mid+7,519,158,page == .items,true,46)
        let x=mid+167
        box(x,516,140,46,16,0x0c1830,0x0c1830)
        box(x,519,140,46,16,page == .packs ? 0x19a9c6:0x22628e,0x153263,0x69e8ff)
        send(.walkIcon(5),x-48,519,34,34)
        label(tr("gems.top"),x+17,519,19,white,true,91)
        button(.diamonds(.page(.packs)),x,519,140,49)
        currency(mid+315,519,132,true)
    }
    private func diamondName(_ item:DiamondItem)->String {
        switch item {
        case .gold:return DiamondItem.goldPerDiamond.formatted()+" G"
        case .petBox:return tr("pet.box")
        case .cards:return tr("walk.box")
        case .equipment:return tr("walk.gearBox")
        case .ore:return tr("forge.ore")
        case .pass:return tr("gems.pass")
        case .warp:return tr("warp.name")
        case .chisel,.tin:return tr(item.tool!.nameKey)
        default:return tr("gems.stone",Affix.names[item.stat!])
        }
    }
    private func itemSymbol(_ item:DiamondItem,_ x:Double,_ y:Double,_ size:Double) {
        let icon:Ink
        switch item {
        case .gold:icon = .walkIcon(4)
        case .petBox:icon = .art("petChest")
        case .cards:icon = .walkIcon(WalkPrize.box.icon)
        case .equipment:icon = .walkIcon(WalkPrize.gearBox.icon)
        case .ore:icon = .jewel(0)
        case .chisel,.tin:icon = .tool(item.tool!)
        case .warp:send(.art("engineerPass"),x,y,size*1.15,size*0.767);return
        case .pass:
            light("sigil",0xe990ff,x,y,size*1.29,0.82,p.reduced ? 0:b.clock*0.32)
            light("ring",0xffc252,x,y,size*1.13,0.86)
            symbol(p.hasSecretPass ? "lock.open.fill":"key.fill",x,y,size*0.76,0xffec96)
            return
        default:icon = .jewel(item.stat!+1)
        }
        send(icon,x,y,size,size)
    }
    private func packSymbol(_ index:Int,_ x:Double,_ y:Double,_ size:Double) {
        let n=index<2 ? 0:index<6 ? 1:2
        for pair in 0..<n {
            for sign in [-1.0,1] {
                let d=Double(pair)
                send(.walkIcon(5),x+sign*size*(0.38+d*0.30),y-size*(0.09+d*0.08),
                     size*(0.75-d*0.23),size*(0.75-d*0.23),1,-sign*0.23)
            }
        }
        send(.walkIcon(5),x,y,size,size)
        if !p.reduced {light("star",0xe2ffff,x+size*0.27,y+size*0.24,size*0.54,0.67+0.31*sin(b.clock*3+Double(index)))}
    }
    func diamondMenu() {
        let packs=gemMenu.page == .packs
        var info=tr("gems.inventory")
        if packs {
            #if DEBUG
            info=tr("gems.debug")
            #else
            info=tr(gemStore.busy ? "gems.busy":"gems.bonus")
            #endif
            for (i,pack) in DiamondPack.all.enumerated() {
                let x=mid+Double(i%5-2)*180,y=i<5 ? 369.0:184.0
                let price=gemStore.price(pack),tint=i>=5 ? gold:0x73ebff
                box(x,y,170,171,17,i>=5 ? 0x513777:0x274f78,0x0d1636,tint)
                light("haze",0x40aafa,x,y+14,121,0.40)
                packSymbol(i,x,y+13,57)
                let first=saves.firstPurchase(pack,job:p.job)
                label(pack.payout(first:first).formatted(),x,y+59,24,white,true,146)
                let usual=pack.bonus>0 ? tr("gems.extra",pack.bonus.formatted()):tr("gems.base")
                if first {box(x,y-20,144,25,10,0xa12f60,0x78234a,0xffc678)}
                label(first ? tr("gems.first"):usual,x,y-20,15,first ? gold:tint,false,136)
                box(x,y-55,145,37,13,price==nil ? 0x344458:0xffe693,price==nil ? 0x192441:0xffa947)
                label(price ?? tr("gems.offline"),x,y-55,20,price==nil ? pale:navy,false,137)
                if price != nil && !gemStore.busy {button(.diamonds(.select(.pack(i))),x,y,170,171)}
            }
        } else {
            featuredItems()
            let inventory:[DiamondItem]=[.cards,.equipment,.ore,.pass,.strength,.intellect,.luck,.dexterity,
                                         .chisel,.tin,.attack,.defense]
            for (i,item) in inventory.enumerated() {
                let x=mid+(Double(i%4)-1.5)*225,y=329.0-Double(i/4)*96
                let owned=item == .pass && p.hasSecretPass
                let tint=item.tool?.tint ?? item.stat.map{SmithArt.colors[$0+1]} ?? (item == .pass ? gold:0x89ddff)
                box(x,y,213,89,15,item == .pass ? 0x57356f:0x293e66,0x101832,tint)
                light("haze",tint,x-70,y+2,73,0.4)
                itemSymbol(item,x-70,y+2,item == .pass ? 43:57)
                label(diamondName(item),x+32,y+25,17,white,true,137)
                let hint:String
                if let tool=item.tool {hint=tr(tool.nameKey+".short")}
                else if item.stat != nil {hint=tr(item.rolls==Affix.combatRange ? "gems.combat":"gems.roll")}
                else {hint=tr(item == .pass ? "gems.once":item == .ore ? "gems.forge":"gems.box")}
                label(hint,x+32,y+2,14,tint,false,137)
                let ready=p.walkBag.diamonds>=item.price && !owned
                box(x+32,y-23,127,29,12,ready ? 0xffec99:0x30436b,ready ? 0xffad54:0x192341)
                if owned {label(tr("gems.owned"),x+32,y-23,16,0x86ffbb,false,120)}
                else {
                    send(.walkIcon(5),x+8,y-23,24,24)
                    label(item.price.formatted(),x+47,y-23,18,ready ? navy:0x87eaff)
                    button(.diamonds(.select(.item(item))),x,y,213,89)
                }
            }
        }
        label(shopNotice.isEmpty ? info:shopNotice,mid,65,17,shopNotice.isEmpty ? pale:gold,false,874)
        if let order=gemMenu.order {diamondPrompt(order)}
        if warpBuying {
            buttons.removeAll(keepingCapacity:true)
            cover(0x040b22,0.61)
            box(mid,300,440,104,20,0x2e486e,0x101b39,0x81ebff)
            send(.art("engineerPass"),mid-164,300,86,57)
            label(tr("warp.busy"),mid+38,300,21,white,false,325)
        }
    }
    private func diamondPrompt(_ order:DiamondOrder) {
        buttons.removeAll(keepingCapacity:true)
        cover(0x05091e,0.82)
        if case .item(let item)=order,item != .pass {
            diamondQuantityPrompt(item)
            return
        }
        box(mid,300,616,394,25,0x334979,0x11172e,0xffde91)
        let title:String,detail:String,sub:String,price:String,confirm:String
        var action=DiamondAction.confirm(order)
        switch order {
        case .starter:return
        case .pack(let i):
            let pack=DiamondPack.all[i]
            guard let display=gemStore.price(pack) else {gemMenu.order=nil;return}
            let first=saves.firstPurchase(pack,job:p.job)
            title=tr("gems.amount",pack.payout(first:first).formatted())
            packSymbol(i,mid,370,92)
            detail=first ? tr("gems.firstDetail",pack.base.formatted()):pack.bonus==0 ? tr("gems.base"):tr("gems.breakdown",pack.base.formatted(),pack.bonus.formatted())
            sub=tr("gems.recipient",p.displayName)
            price=display
            #if DEBUG
            confirm=tr("gems.free")
            #else
            confirm=tr("gems.buy")
            #endif
        case .item(let item):
            title=diamondName(item)
            itemSymbol(item,mid,370,91)
            detail=tr("gems.all");sub=tr("gems.find")
            let left=p.walkBag.diamonds-item.price
            price=left>=0 ? tr("gems.cost",item.price.formatted(),left.formatted()):tr("gems.need",(-left).formatted())
            if left<0 {action = .page(.packs)}
            confirm=tr(left<0 ? "gems.top":"gems.buy")
        }
        label(title,mid,456,27,gold,true,570)
        if case .item(.pass)=order {
            label(detail,mid,302,20,white,false,572)
            label(sub,mid,274,17,gold,false,570)
            label(tr("gems.reveal"),mid,248,17,pale,false,570)
        } else {
            label(detail,mid,296,19,white,false,578)
            label(sub,mid,261,17,pale,false,570)
        }
        label(price,mid,215,22,0x92efff,true,566)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-136,154,247,false,true,51)
        pill(.diamonds(action),confirm,mid+136,154,247,true,true,51)
    }
    private func passOrder(_ count:Int,_ limit:Int,_ days:String,_ scope:String,_ total:Int) {
        let cost=DiamondItem.warp.price,funds=p.walkBag.diamonds
        let topUp=funds<cost,enabled=count<=limit
        box(mid,300,738,534,27,0x164965,0x10172e,0xf7c971)
        box(mid,498,698,100,17,0x174b5b,0x11273f,0x498385)
        itemSymbol(.warp,mid-263,499,107)
        label(tr("warp.name"),mid+60,519,28,gold,true,470)
        label(tr("gems.unit",cost.formatted(),funds.formatted()),mid+60,481,18,0x9deeff,false,470)
        let perks=[("map.fill","warp"),("clock.fill","watch"),("eye.fill","boss"),
                   ("person.2.fill","duo"),("cart.fill","discount"),("shield.fill","gear"),
                   ("dollarsign.circle.fill","gold")]
        for (i,perk) in perks.enumerated() {
            let x=mid+(i==perks.count-1 ? 0:(i%2==0 ? -173.0:173.0)),y=419-Double(i/2)*41
            box(x,y,337,36,10,0x1d3a53,0x14243e)
            symbol(perk.0,x-144,y,20,i<6 ? 0x80f7dc:gold)
            label(tr("engineer."+perk.1),x+14,y,17,i<6 ? white:gold,false,282)
        }
        label(days+"   •   "+scope,mid,251,17,0xabf8ed,false,674)
        quantityControls(count,limit,209){.diamonds(.quantity(.warp,$0))}
        let message=enabled ? tr("gems.cost",total.formatted(),(funds-total).formatted()):
            (topUp ? tr("gems.need",(cost-funds).formatted()):tr("gems.full"))
        label(message,mid-66,145,18,enabled ? gold:0xffaaaa,false,365)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-159,84,287,false,true,52)
        let action:DiamondAction=topUp ? .page(.packs):.confirm(.item(.warp))
        pill(.diamonds(action),topUp ? tr("gems.top"):tr("gems.buy")+" ×"+count.formatted(),mid+159,84,287,true,enabled || topUp,52)
    }
    private func diamondQuantityPrompt(_ item:DiamondItem) {
        let count=gemMenu.quantity,limit=shopLimit(item)
        let total=count*item.price,left=p.walkBag.diamonds-total
        let detail:String,sub:String
        switch item {
        case .warp:
            detail=tr("warp.add",(count*30).formatted())
            sub=tr("warp.scope",warpDuration(saves.warpRemaining(p.job)+Double(count)*Saves.warpPeriod))
        case .gold:
            detail=tr("gems.gold.receive",(count*DiamondItem.goldPerDiamond).formatted())
            sub=tr("gems.gold.balance",p.coins.formatted())
        case .petBox:detail="";sub=""
        case .cards:detail=tr("walk.odds");sub=tr("gems.storeBox")
        case .equipment:detail=tr("walk.gearOdds");sub=tr("walk.gearLevel",Gear.equipmentLevel(p.level),WalkPrize.gearBossLevels)
        case .ore:detail=tr("gems.forge");sub=tr("gems.stock",p.stones.stones.formatted())
        case .chisel,.tin:
            let tool=item.tool!
            detail=tr(tool.nameKey+".hint");sub=tr("tool.have",p.stones[tool].formatted())
        case .attack,.defense:detail=tr("gems.combatChance");sub=tr("gems.eachRoll")
        default:detail=tr("gems.chance");sub=tr("gems.eachRoll")
        }
        if item == .warp {
            passOrder(count,limit,detail,sub,total)
            return
        }
        let dy:Double=item == .petBox ? 60:0
        box(mid,300+dy/2,616,440+dy,25,0x334979,0x11172e,0xffde91)
        itemSymbol(item,mid-229,458+dy,78)
        let title=item == .gold ? tr("gems.gold"):tr("potion.qty",diamondName(item))
        let unit=item == .gold ? tr("gems.gold.rate",DiamondItem.goldPerDiamond.formatted())+"   •   "+tr("gems.gold.funds",p.walkBag.diamonds.formatted()):
            tr("gems.unit",item.price.formatted(),p.walkBag.diamonds.formatted())
        label(title,mid+39,476+dy,26,gold,true,453)
        label(unit,mid+39,440+dy,18,0x92efff,false,448)
        fill(mid,405+dy,540,1,0x6483ad)
        if item == .petBox {petOdds(411)}
        else {
            label(detail,mid,379,19,white,false,564)
            label(sub,mid,349,17,pale,false,564)
        }
        quantityControls(count,limit,290){.diamonds(.quantity(item,$0))}
        let topUp=p.walkBag.diamonds<item.price
        let enabled=count<=limit
        let message=enabled ? tr("gems.cost",total.formatted(),left.formatted()):
            (topUp ? tr("gems.need",(-left).formatted()):tr("gems.full"))
        label(message,mid-62,225,19,enabled ? gold:0xff9cae,false,358)
        fill(mid,185,540,1,0x52658e)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-136,136,247,false,true,51)
        let action:DiamondAction=topUp ? .page(.packs):.confirm(.item(item))
        let caption=topUp ? tr("gems.top"):tr(item == .gold ? "gems.gold.confirm":"gems.buy")+" ×"+count.formatted()
        pill(.diamonds(action),caption,mid+136,136,247,true,enabled || topUp,51)
    }
}

// This is a receipt, not a currency grant. Only the wallet credits diamonds.
// Pending amounts are local to the recipient's save, including practice mode.
struct DiamondResult {
    let amount:Int
    var starter=false
    var started:Double?
}

extension Game {
    private func receiptKey(_ job:Int)->String {
        let scope=saves.isPractice(job) ? "admin.":""
        return scope+"shop.receipt.\(job)"
    }

    private func starterKey(_ job:Int)->String {
        (saves.isPractice(job) ? "admin.":"")+"shop.starter.\(job)"
    }

    func receivedDiamonds(_ amount:Int,job:Int,starter:Bool=false) {
        guard amount>0,let saved=saves.load(job),saved.walkBag.diamonds>=amount else {return}
        let key=receiptKey(job)
        let pending=saves.defaults.integer(forKey:key)
        let total=(0...saved.walkBag.diamonds-amount).contains(pending) ? pending+amount:amount
        saves.defaults.set(total,forKey:key)
        if starter {saves.defaults.set(true,forKey:starterKey(job))}
        if starter,b.screen == .shop,gemMenu.order == .starter {closeStarter()}
        if b.screen != .select,p.job==job {
            gemResult=DiamondResult(amount:total,starter:saves.defaults.bool(forKey:starterKey(job)))
            if showingDiamondResult {clear()}
        }
    }

    func restoreDiamondResult() {
        let key=receiptKey(p.job),amount=saves.defaults.integer(forKey:key)
        gemResult=nil
        guard amount>0 else {return}
        guard amount<=p.walkBag.diamonds else {
            saves.defaults.removeObject(forKey:key);saves.defaults.removeObject(forKey:starterKey(p.job));return
        }
        gemResult=DiamondResult(amount:amount,starter:saves.defaults.bool(forKey:starterKey(p.job)))
    }

    var showingReceipt:Bool {purchaseResult != nil || showingDiamondResult}

    var showingDiamondResult:Bool {
        gemResult != nil && purchaseResult==nil && !warpBuying && b.screen != .select &&
            duel==nil && entry==nil && lesson==nil && !lessonList
    }

    func dismissDiamondResult() {
        guard showingDiamondResult else {return}
        saves.defaults.removeObject(forKey:receiptKey(p.job))
        saves.defaults.removeObject(forKey:starterKey(p.job))
        gemResult=nil
        clear();b.play(.event(.closePage))
    }

    func diamondResultPanel() {
        guard let result=gemResult else {return}
        if result.started==nil {
            gemResult?.started=b.clock
            clear();b.play(.win)
        }
        buttons.removeAll(keepingCapacity:true)
        let quiet=p.reduced,t=quiet ? 0:max(0,b.clock-(result.started ?? b.clock))
        let open=quiet ? 1:eased(t,0,0.32)
        let aqua=0x89faff
        cover(0x060920,0.81)
        light("haze",0x4863de,mid,312,838,0.38)
        box(mid,297,574,464,30,0x090e2c,0x060a22,0x90764b)
        box(mid,301,574,464,30,0x304b85,0x10142e,0xffd580)
        box(mid,301,560,450,24,0x203762,0x0e1630,0x6885ad)
        for sign in [-1.0,1] {
            fill(mid+sign*203,475,88,2,gold,0.64)
            send(.panel(14,14,3,0xffffd6,0xf8b64a,-1),mid+sign*248,475,11,11,1,.pi/4)
        }
        label(tr(result.starter ? "starter.title":"gems.result"),mid,476,35,0xffe5a5,true,305)
        let cy=366+sin(t*2.6)*3
        light("haze",0x3cd5ff,mid,cy,298,0.48)
        light("sigil",0x6fddff,mid,cy,145+open*39,0.39,t*0.26)
        light("ring",0x60edff,mid,cy-51,165,0.66,0,0.16)
        for i in 0..<14 {
            let k=Double(i),side=i%2==0 ? 1.0 : -1.0
            let x=mid+side*(84+Double(i*37%136))
            let y=cy+Double(i*49%138)-69
            let phase=k*1.81+t*2.6
            light("star",i%3==0 ? gold:aqua,x,y,13+7*sin(phase),0.70+0.26*cos(phase),phase*0.4)
        }
        let size=127*(0.65+0.35*open+0.09*sin(open * .pi))
        send(result.starter ? .art("firstTopUp"):.walkIcon(5),mid,cy,size,size)
        light("star",0xffffff,mid+33,cy+31,31+7*cos(t*3),0.86,t*0.5)
        if result.starter {
            label(tr("gems.amount",result.amount.formatted()),mid,287,30,aqua,true,476)
            label(tr("starter.gear"),mid,249,18,gold,true,520)
        } else {label("+\(result.amount.formatted())",mid,271,46,aqua,true,476)}
        box(mid,204,408,48,21,0x101e3c,0x192949,0x385783)
        label(tr("gems.balance"),mid-92,204,19,pale,false,177)
        send(.walkIcon(5),mid+20,204,32,32)
        label(p.walkBag.diamonds.formatted(),mid+110,204,22,white,false,148)
        pill(.diamonds(.acknowledge),tr("quest.ok"),mid,129,236,true,true,55)
    }
}

extension Game {
    private func warpDuration(_ seconds:TimeInterval)->String {
        let minutes=Int(ceil(seconds/60))
        let days=minutes/1440,hours=minutes%1440/60
        if days>0 {return tr("warp.days",days.formatted(),hours)}
        if hours>0 {return tr("warp.hours",hours,minutes%60)}
        return tr("warp.minutes",minutes)
    }
    var warpStatus:String {
        guard saves.warpEnd(p.job)>0 else {return tr("warp.none")}
        let remaining=saves.warpRemaining(p.job)
        return remaining>0 ? tr("warp.left",warpDuration(remaining)):tr("warp.expired")
    }
    func warpShopButton(_ x:Double,_ y:Double,_ width:Double) {
        box(x,y-3,width,52,16,0x0b1430,0x0b1430)
        box(x,y,width,52,16,0x34476a,0x17203d,0xdaba78)
        symbol("lock.fill",x-width/2+26,y,21,gold)
        label(tr("warp.shop"),x+15,y+1,19,gold,false,width-57)
        button(.diamonds(.offerWarp),x,y,width,56)
    }
    private func featuredItems() {
        let y=422.0,active=b.warpAllowed()
        let pass=mid-227
        box(pass,y,434,80,17,0x204f71,0x11243c,0x70d8e6)
        light("haze",0x02dbff,pass-173,y,107,0.42)
        itemSymbol(.warp,pass-173,y,70)
        label(tr("warp.name"),pass-36,y+21,18,gold,true,187)
        label(warpStatus,pass-36,y,15,active ? 0x8effd6:gold,false,187)
        label(tr("warp.shared"),pass-36,y-21,14,pale,false,187)
        let bx=pass+136
        box(bx,y+10,139,39,15,0xffec99,0xffad54,0xfff6c3)
        send(.walkIcon(5),bx-48,y+10,24,24)
        label(tr(active ? "warp.extend":"warp.buy",DiamondItem.warp.price),bx+14,y+11,17,navy,false,101)
        label(tr("warp.features"),bx,y-20,14,pale,false,150)
        button(.diamonds(.select(.item(.warp))),pass,y,434,80)

        for item in [DiamondItem.petBox,.gold] {
            let pet=item == .petBox,x=mid+(pet ? 114:341),width=pet ? 224.0:206.0
            let icon=x-(pet ? 71:62)
            box(x,y,width,80,17,pet ? 0x79458a:0x80512c,pet ? 0x271536:0x301e21,0xffd07b)
            light("haze",0xf7bc62,icon,y,100,0.52)
            itemSymbol(item,icon,y,pet ? 72:58)
            if !p.reduced {light("star",0xfffbe4,icon-22,y+21,26,0.60+0.38*sin(b.clock*3))}
            label(diamondName(item),x+34,y+17,19,gold,true,width-80)
            send(.walkIcon(5),x+10,y-14,27,27)
            label(item.price.formatted(),x+51,y-14,20,0x96faff,true,65)
            button(.diamonds(.select(.item(item))),x,y,width,80)
        }
    }
    private func shopLimit(_ item:DiamondItem)->Int {
        let limit=p.diamondLimit(item)
        #if DEBUG
        if item == .warp,!saves.isPractice(p.job),let trial=p.walkBag.trialDiamonds,trial>0 {
            return min(limit,trial/item.price)
        }
        #endif
        return limit
    }
    private func purchaseWarp(_ count:Int) {
        guard count>0,count<=shopLimit(.warp),let now=saves.warpNow,
              saves.load(p.job)?.walkBag==p.walkBag else {shopNotice=tr("gems.failed");return}
        let job=p.job,cost=DiamondItem.warp.price*count
        if let key=saves.localWarpKey(p) {
            let until=max(now,saves.warpEnd(job))+Double(count)*Saves.warpPeriod
            var hero=p,bag=hero.walkBag
            bag.debit(cost);hero.eventItems=bag
            guard hero.valid else {shopNotice=tr("gems.failed");return}
            saves.write(hero)
            guard saves.load(job)?.walkBag==bag else {shopNotice=tr("gems.failed");return}
            b.p=hero
            saves.defaults.set(until,forKey:key)
            itemReceipt(.warp,count)
            return
        }
        guard let orderWarp else {shopNotice=tr("gems.failed");return}
        warpBuying=true
        orderWarp(job,count){[weak self] spent in
            guard let self else {return}
            self.warpBuying=false
            guard let spent,self.p.job==job,spent==self.p.walkBag.wallet.spent+cost else {
                self.shopNotice=self.tr("warp.sync");return
            }
            // A StoreKit delivery or Duo gift can arrive during the request.
            // Change just the server-confirmed debit, retaining new credits.
            var bag=self.p.walkBag
            bag.wallet.spent=spent
            self.b.p.eventItems=bag
            self.saves.write(self.p)
            self.itemReceipt(.warp,count)
        }
    }
}

// Immutable summary of a completed delivery. Repainting or dismissing it
// cannot reroll an option, open a box or spend any more currency.
struct PurchaseResult {
    enum Item:Equatable {case shop(DiamondItem),potion(Int),watch,reward(WalkPrize)}
    enum Currency:Int {case gold=4,diamonds=5,steps=0}
    struct Roll:Equatable {
        let option:Affix
        let count:Int
    }
    let item:Item
    let count:Int
    let currency:Currency
    let cost,balance:Int
    let detail:String
    let started:Double
    var rolls=[Roll]()

    var page=0
    static let perPage=12
    var lastPage:Int {max(0,rolls.count-1)/Self.perPage}

    // Compare the committed stacks, including stacks the buyer already owned.
    static func breakdown(_ stat:Int,from before:StonePouch,to after:StonePouch)->[Roll] {
        let values=stat==Affix.attack || stat==Affix.defense ? Affix.combatRange:5...15
        return values.reversed().compactMap { value in
            let option=Affix(stat,value)
            let delta=after.count(option.key)-before.count(option.key)
            return delta>0 ? Roll(option:option,count:delta):nil
        }
    }
}

extension Game {
    func presentPurchase(_ result:PurchaseResult) {
        purchaseResult=result
        shopNotice=""
        clear()
        b.play(.loot)
    }

    func buyPotion(_ id:Int,_ count:Int) {
        var next=p
        guard next.purchase(id,count,pass:b.warpAllowed()),next.valid else {return}
        let paid=p.coins-next.coins
        ordering=nil;quantity=1
        saves.write(next)
        guard let saved=saves.load(next.job),saved.coins==next.coins,saved.supplies==next.supplies,saved.stones==next.stones else {
            clear();shopNotice=tr("gems.failed");return
        }
        b.p=next
        let tool=ForgeTool(rawValue:id)
        let stock=tool.map{p.stones[$0]} ?? p.supplies.counts[id]
        presentPurchase(PurchaseResult(item:.potion(id),count:count,currency:.gold,cost:paid,
            balance:p.coins,detail:tr(tool==nil ? "potion.have":"tool.have",stock.formatted()),started:b.clock))
    }

    private func itemReceipt(_ item:DiamondItem,_ count:Int,previous:StonePouch?=nil) {
        let detail:String
        switch item {
        case .pass:detail=tr("gems.unlocked")
        case .warp:detail=tr("warp.receipt",(count*30).formatted(),warpStatus)
        case .gold:detail=tr("gems.gold.balance",p.coins.formatted())
        case .petBox:detail=tr("pet.store")
        case .cards,.equipment:detail=tr("gems.box")
        case .ore:detail=tr("gems.stock",p.stones.stones.formatted())
        case .chisel,.tin:detail=tr("tool.have",p.stones[item.tool!].formatted())
        default:detail=tr("receipt.rolls")
        }
        var result=PurchaseResult(item:.shop(item),count:count,currency:.diamonds,
            cost:item.price*count,balance:p.walkBag.diamonds,detail:detail,started:b.clock)
        if let stat=item.stat,let previous {
            result.rolls=PurchaseResult.breakdown(stat,from:previous,to:p.stones)
        }
        presentPurchase(result)
    }

    private func receiptItem(_ result:PurchaseResult,_ x:Double,_ y:Double,_ size:Double)->String {
        let name:String
        switch result.item {
        case .shop(let item):
            itemSymbol(item,x,y,size)
            if item == .gold {return "+"+(result.count*DiamondItem.goldPerDiamond).formatted()+" G"}
            name=diamondName(item)
        case .potion(let id):
            if let tool=ForgeTool(rawValue:id) {send(.tool(tool),x,y,size,size)}
            else {art("potion\(id)",x,y,size)}
            name=potionName(id)
        case .watch:
            art("engineerWatch",x,y,size);name=EngineerWatch.name
        case .reward(let item):
            send(.walkIcon(item.icon),x,y,size,size)
            return tr(item.nameKey)
        }
        return result.count==1 ? name:name+"  ×"+result.count.formatted()
    }

    func purchasePanel(_ result:PurchaseResult) {
        buttons.removeAll(keepingCapacity:true)
        let t=p.reduced ? 0:max(0,b.clock-result.started)
        let scale=p.reduced ? 1:0.76+0.24*eased(t,0,0.25)
        let rolls=result.rolls,many=rolls.count>1
        let width=many ? 736.0:614.0,top=many ? 538.0:509.0
        let hue=rolls.first.map{SmithArt.colors[$0.option.stat+1]} ?? 0x7deaff
        cover(0x060920,0.81)
        light("haze",0x4852c9,mid,305,904,0.35)
        box(mid,296,width,2*(top-262),30,0x0a1030,0x060a22,0x786043)
        box(mid,300,width,2*(top-262),30,0x385488,0x10142e,0xffd580)
        box(mid,300,width-14,2*(top-269),24,0x203762,0x0e1630,0x6885ad)
        for sign in [-1.0,1] {
            fill(mid+sign*197,top,82,2,gold,0.60)
            send(.panel(14,14,3,0xffffd6,0xf8b64a,-1),mid+sign*242,top,11,11,1,.pi/4)
        }
        label(tr(result.currency == .steps ? "receipt.exchange":"receipt.title"),mid,top,32,0xffe5a5,true,296)
        if many {
            let y=top-66
            light("haze",hue,mid-120,y,107,0.42)
            let title=receiptItem(result,mid-120,y,66*scale)
            label(title,mid+47,y+12,26,white,true,270)
            label(result.detail,mid+47,y-16,17,pale,false,270)
            let page=result.page
            rollGrid(Array(rolls.dropFirst(page*PurchaseResult.perPage).prefix(PurchaseResult.perPage)),hue)
            if result.lastPage>0 {
                label("\(page+1) / \(result.lastPage+1)",mid+185,95,17,pale)
                if page>0 {orb(.diamonds(.rollPage(page-1)),"chevron.left",mid-259,95,43)}
                if page<result.lastPage {orb(.diamonds(.rollPage(page+1)),"chevron.right",mid+259,95,43)}
            }
        } else {
            let cy=top-98+sin(t*2.6)*3
            light("haze",hue,mid,cy,254,0.46)
            light("sigil",hue,mid,cy,158,0.39,t*0.22)
            light("ring",hue,mid,cy-45,148,0.58,0,0.15)
            for i in 0..<12 {
                let side=i%2==0 ? 1.0 : -1.0,phase=Double(i)*1.8+t*2.4
                let x=mid+side*Double(80+i*37%126),y=cy+Double(i*47%112)-56
                light("star",i%3==0 ? gold:hue,x,y,13+6*sin(phase),0.70+0.25*cos(phase),phase*0.4)
            }
            let title=receiptItem(result,mid,cy,112*scale)
            label(title,mid,326,28,white,true,width-72)
            if let roll=rolls.first {
                box(mid,279,260,45,17,0x2b3f65,0x122040,hue)
                label(roll.option.caption+"   ×"+roll.count.formatted(),mid,279,24,hue,true,232)
            } else {
                label(result.detail,mid,283,19,0x99f7de,false,width-64)
            }
        }
        let y=many ? 167.0:215.0
        box(mid,y,534,54,17,0x101d38,0x1a2c4d,0x4b6491)
        fill(mid,y,1,30,0x607ba4)
        for i in 0...1 {
            let cx=mid+Double(2*i-1)*133
            let value=i==0 ? result.cost:result.balance
            label(tr(i==0 ? "receipt.spent":"receipt.left"),cx-80,y,18,pale,false,78)
            send(.walkIcon(result.currency.rawValue),cx-20,y,33,33)
            label(value.formatted(),cx+58,y,21,i==0 ? gold:white,true,116)
        }
        pill(.diamonds(.acknowledge),tr("quest.ok"),mid,y-72,238,true,true,53)
    }

    private func rollGrid(_ rolls:[PurchaseResult.Roll],_ hue:Int) {
        let columns=rolls.count<=6 ? 2:3,rows=(rolls.count+columns-1)/columns
        let dx=columns==2 ? 244.0:222.0,dy=rows==4 ? 56.0:66.0
        for (i,roll) in rolls.enumerated() {
            let row=i/columns,length=min(columns,rolls.count-row*columns)
            let x=mid+(Double(i%columns)-Double(length-1)/2)*dx
            let y=322+(Double(rows-1)/2-Double(row))*dy
            let best=roll.option.maxed
            box(x,y,dx-10,48,13,best ? 0x624a42:0x324b76,0x121d3b,best ? gold:0x54719a)
            send(.jewel(roll.option.stat+1),x-dx/2+30,y,34,34)
            label(roll.option.caption,x-16,y,20,best ? gold:white,true,97)
            label("×"+roll.count.formatted(),x+dx/2-44,y,18,hue,false,68)
        }
    }
}

extension Game {
    func appleWaitPanel() {
        buttons.removeAll(keepingCapacity:true)
        cover(0x040719,0.78)
        box(mid,301,394,168,23,0x303f67,0x101834,0x82c6f5)
        send(.walkIcon(5),mid,328,48,48)
        for i in 0..<12 {
            let a=Double(i)*Double.pi/6
            let opacity=p.reduced ? 0.7:0.58+0.42*cos(a+b.clock*5)
            light("star",0x78ecff,mid+35*cos(a),328+35*sin(a),12,opacity)
        }
        label(language == .th ? "กำลังติดต่อ App Store…":"Contacting the App Store…",mid,256,22,white,false,352)
    }
}

extension Game {
    private func closeStarter() {
        b.screen = .field;shopReturn=nil;gemMenu=DiamondMenu();shopNotice=""
    }

    private func starterArt(_ x:Double,_ y:Double,_ size:Double,rayHeight:Double=1) {
        let t=p.reduced ? 0:b.clock,pulse=sin(t*2.55)
        let cy=y+size*0.033*pulse
        light("haze",0xffae38,x,cy,size*1.44,0.65+0.08*pulse,0,rayHeight,false,false)
        light("giftRays",0xffdf76,x,cy,size*(1.45+0.04*pulse),0.84+0.10*pulse,0,rayHeight)
        send(.art("firstTopUp"),x,cy,size,size)
        for i in 0..<4 {
            let phase=Double(i)*1.56+t*3.3
            let px=x+size*[-0.43,0.35,0.46,-0.13][i]
            let py=cy+size*[0.19,-0.30,0.41,-0.04][i]
            light("star",i==3 ? 0x97ffff:0xffefad,px,py,size*(0.22+0.11*cos(phase)),0.64+0.35*cos(phase),phase*0.25)
        }
    }

    func starterShortcut(_ x:Double,_ y:Double) {
        let action=Action.diamonds(.select(.starter))
        starterArt(x,y+3,pressed.values.contains(action) ? 43:51)
        box(x,y-22,56,19,8,0xa73050,0x66112f,0xffcf72)
        label(tr("starter.short"),x,y-22,12,0xfff6cc,true,50)
        button(action,x,y-3,56,60)
    }

    func starterPanel() {
        if let index=gemMenu.gearIndex {starterGearPanel(index);return}
        let left=mid-298,right=mid+147
        let price=gemStore.price(.starter)
        let ready=price != nil && !gemStore.busy && p.starterSpace && saves.firstPurchase(.starter,job:p.job)
        box(mid,298,948,510,30,0x1a1230,0x0a0a22,0xba8545)
        box(mid,302,948,510,30,0x394f81,0x101835,0xffd784)
        box(mid,302,934,496,25,0x233e6c,0x131735,0x6486ac)
        label(tr("starter.title"),mid,521,31,0xffe9ac,true,408)
        label(tr("starter.inspect"),mid,483,17,0xadf5ef,false,690)
        for sign in [-1.0,1] {
            fill(mid+sign*282,519,138,1,0xffd582,0.67)
            send(.panel(14,14,3,0xfff9db,0xe6a439,-1),mid+sign*210,519,11,11,1,.pi/4)
        }
        orb(.diamonds(.cancel),"xmark",mid+418,507,46)
        box(left,330,268,273,22,0x652755,0x241735,0xf4bf71)
        starterArt(left,338,144,rayHeight:0.79)
        box(left,439,203,33,14,0x9f3151,0x712041,0xffbd76)
        label(tr("starter.once"),left,439,18,0xffefbb,true,182)
        send(.walkIcon(5),left-62,231,42,42)
        label(tr("gems.amount","35"),left+25,231,28,0x99f7ff,true,144)
        for (row,level) in StarterOffer.levels.enumerated() {
            let y=381.0-141*Double(row)
            label(tr("starter.set",level),right,y+70,19,gold,true,539)
            for slot in Gear.slots.indices {
                let i=row*Gear.slots.count+slot,x=right+(Double(slot)-2.5)*96
                gearCell(StarterOffer.preview[i],x,y,87,93)
                button(.diamonds(.previewGear(i)),x,y,90,97)
            }
        }
        fill(mid,175,861,1,0x677fb0)
        let trial=gemStore.simulates(.starter)
        let detail=tr(trial ? "starter.trial":"starter.gear")
        let confirm=tr(trial ? "starter.try":"starter.buy")
        let hint=gemStore.busy ? tr("gems.busy"):price==nil ? tr("gems.unavailable"):!p.starterSpace ? tr("starter.room"):detail
        label(tr("starter.to",p.displayName),mid-171,140,21,white,true,499)
        label(shopNotice.isEmpty ? hint:shopNotice,mid-171,101,17,ready && shopNotice.isEmpty ? pale:gold,false,509)
        let caption=price.map{confirm+"   ·   "+$0} ?? tr("gems.offline")
        pill(.diamonds(.reviewStarter),caption,mid+269,119,310,true,ready,62)
        if let review=gemMenu.starterReview {
            starterConfirmation(review.price,ready:ready && review.job==p.job && review.price==price)
        }
    }

    private func starterConfirmation(_ price:String,ready:Bool) {
        buttons.removeAll(keepingCapacity:true)
        cover(0x04091d,0.81)
        box(mid,314,660,388,26,0x354e7e,0x101630,0xffdb8b)
        box(mid,314,646,374,21,0x233b64,0x101932,0x5b779d)
        label(tr("starter.confirmTitle"),mid,464,28,gold,true,585)
        box(mid,373,574,112,17,0x364675,0x172443,0x6a81a5)
        send(.art("firstTopUp"),mid-222,373,87,87)
        send(.walkIcon(5),mid-22,397,33,33)
        label(tr("gems.amount",DiamondPack.starter.base.formatted()),mid+68,397,23,0x99f7ff,true,137)
        label(tr("starter.gear"),mid+54,349,18,white,false,443)
        label(tr("starter.to",p.displayName),mid,285,20,white,true,552)
        let trial=gemStore.simulates(.starter)
        let note=tr("starter.once")+(trial ? "  •  "+tr("starter.trial"):"")
        let confirm=tr(trial ? "starter.confirmTrial":"gems.buy")
        label(ready ? note:tr("gems.failed"),mid,244,17,ready ? pale:gold,false,555)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-148,189,261,false,true,55)
        pill(.diamonds(.confirm(.starter)),confirm+"   ·   "+price,mid+133,189,291,true,ready,55)
    }

    private func starterGearPanel(_ index:Int) {
        let item=StarterOffer.preview[index],artX=mid-289,statsX=mid+130
        let slotKey=item.slot==0 ? EquipmentBook.weapons[p.job]:GearPreview.slotNames[item.slot]
        box(mid,300,948,510,30,0x394f81,0x101835,0xffd784)
        box(mid,300,934,496,25,0x233e6c,0x131735,0x6486ac)
        label(item.name(for:p.job)+item.rankSuffix,mid,506,30,gold,true,650)
        orb(.diamonds(.cancel),"xmark",mid+418,506,47)
        fill(mid,470,860,1,0x6784ac)
        box(artX,345,256,211,19,0x583a75,0x171a36,item.frameColor)
        light("sigil",gold,artX,356,151,0.42,p.reduced ? 0:b.clock*0.13)
        picture(item,artX,357,122)
        symbol("star.fill",artX+102,424,24,gold)
        label(tr(slotKey)+"   •   Lv. \(item.level)",artX,265,20,white,true,226)
        let rows=item.detailRows
        let headers=["starter.stat","starter.base","starter.upgrade","starter.total"]
        let centers=[statsX-210,statsX-66,statsX+81,statsX+216]
        for (i,key) in headers.enumerated() {
            label(tr(key),centers[i],434,18,i==1 ? gold:pale,false,137)
        }
        for (i,row) in rows.enumerated() {
            let y=338+Double(rows.count-1)*25-Double(i)*50
            box(statsX,y,566,43,12,0x2a456b,0x1a2a49)
            label(row.name,centers[0],y,20,pale)
            label(statText(row.base),centers[1],y,22,gold,true)
            label(row.bonus>0 ? "+\(row.bonus)":"—",centers[2],y,21,row.bonus>0 ? 0x88ffcf:pale)
            label(statText(row.total),centers[3],y,24,white,true)
        }
        label(tr("equipment.set")+" "+item.setName+"   •   "+tr("forge.rating",item.score),statsX,244,18,blue,false,530)
        fill(mid,222,860,1,0x6583aa)
        // Both sets stay selectable while checkout is hidden.
        for (i,gear) in StarterOffer.preview.enumerated() {
            let x=mid+(Double(i)-5.5)*70+(gear.level==StarterOffer.levels[0] ? -10:10)
            let selected=i==index
            box(x,162,64,85,11,selected ? 0x885836:0x314b70,selected ? 0x50324d:0x121937,selected ? gold:0x57719c)
            picture(gear,x,171,41)
            label("Lv.\(gear.level)",x,134,14,selected ? gold:pale,false,60)
            button(.diamonds(.previewGear(i)),x,162,68,88)
        }
        pill(.diamonds(.cancel),tr("starter.back"),mid,85,266,false,true,45)
    }
}
