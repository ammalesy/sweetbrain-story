import Foundation

enum DiamondPage {case potions,items,packs}
enum DiamondOrder:Equatable {case item(DiamondItem),pack(Int)}
enum DiamondAction:Equatable {
    case page(DiamondPage),select(DiamondOrder),quantity(DiamondItem,Int),cancel,confirm(DiamondOrder),acknowledge
}
struct DiamondMenu {
    var page=DiamondPage.potions
    var order:DiamondOrder? {didSet {quantity=1}}
    var quantity=1
}

extension Game {
    func diamondAction(_ action:DiamondAction) {
        guard b.screen == .shop,ordering==nil,!gemStore.busy else {return}
        switch action {
        case .page(let page):
            if let order=gemMenu.order {
                guard case .item(let item)=order,page == .packs,p.walkBag.diamonds<item.price else {return}
                gemMenu.order=nil
            }
            gemMenu.page=page;shopNotice=""
            if page == .packs {gemStore.refresh()}
        case .select(let order):
            guard gemMenu.order==nil else {return}
            switch order {
            case .item(let item):
                guard gemMenu.page == .items,item != .pass || !p.hasSecretPass else {return}
            case .pack(let i):
                guard gemMenu.page == .packs,DiamondPack.all.indices.contains(i),
                      gemStore.price(DiamondPack.all[i]) != nil else {return}
            }
            gemMenu.order=order;shopNotice=""
        case .quantity(let item,let count):
            guard gemMenu.page == .items,gemMenu.order == .item(item),item != .pass,
                  count>0,count<=p.diamondLimit(item) else {return}
            gemMenu.quantity=count
        case .acknowledge:return // Handled above the shop and all other screens.
        case .cancel:gemMenu.order=nil
        case .confirm(let order):
            guard gemMenu.order==order else {return}
            let count=gemMenu.quantity
            gemMenu.order=nil
            switch order {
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
        var next=p
        guard let saved=saves.load(p.job),saved.walkBag==p.walkBag,
              saved.hasSecretPass==p.hasSecretPass,next.buyWithDiamonds(item,quantity:count) else {
            shopNotice=tr("gems.failed");return
        }
        #if DEBUG
        // Simulated passes work across all heroes here without unlocking a Release build.
        if item == .pass && (saves.isPractice(p.job) || (p.walkBag.trialDiamonds ?? 0)>0) {
            next.secretPass=nil;next.testSecretPass=true
        }
        #endif
        saves.write(next)
        guard let saved=saves.load(p.job),saved.walkBag==next.walkBag,
              saved.stones==next.stones,saved.hasSecretPass==next.hasSecretPass else {
            shopNotice=tr("gems.failed");return
        }
        var title=diamondName(item)
        if count>1 {
            title+=" ×"+count.formatted()
        } else if let index=next.stones.counts.indices.first(where:{next.stones.counts[$0]>p.stones.counts[$0]}) {
            title=Affix(key:index).caption
        }
        b.p=next
        shopNotice=item == .pass ? tr("gems.unlocked"):tr("gems.received",title)
        b.play(.loot)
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
        case .cards:return tr("walk.box")
        case .equipment:return tr("walk.gearBox")
        case .ore:return tr("forge.ore")
        case .pass:return tr("gems.pass")
        default:return tr("gems.stone",Profile.perks[item.stat!])
        }
    }
    private func itemSymbol(_ item:DiamondItem,_ x:Double,_ y:Double,_ size:Double) {
        let icon:Ink
        switch item {
        case .cards:icon = .walkIcon(WalkPrize.box.icon)
        case .equipment:icon = .walkIcon(WalkPrize.gearBox.icon)
        case .ore:icon = .jewel(0)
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
                label(pack.amount.formatted(),x,y+59,24,white,true,146)
                label(pack.bonus>0 ? tr("gems.extra",pack.bonus.formatted()):tr("gems.base"),x,y-20,15,tint,false,151)
                box(x,y-55,145,37,13,price==nil ? 0x344458:0xffe693,price==nil ? 0x192441:0xffa947)
                label(price ?? tr("gems.offline"),x,y-55,20,price==nil ? pale:navy,false,137)
                if price != nil && !gemStore.busy {button(.diamonds(.select(.pack(i))),x,y,170,171)}
            }
        } else {
            let inventory:[DiamondItem]=[.cards,.equipment,.ore,.pass,.strength,.intellect,.luck,.dexterity]
            for (i,item) in inventory.enumerated() {
                let x=mid+(Double(i%4)-1.5)*225,y=i<4 ? 369.0:184.0
                let owned=item == .pass && p.hasSecretPass
                let tint=[0xb698ff,0xffacdf,0x85d9ff,0xffd270,0xff9477,0x85c4ff,0xdca7ff,0x70efce][i]
                box(x,y,213,171,17,item == .pass ? 0x57356f:0x293e66,0x101832,tint)
                label(diamondName(item),x,y+61,20,white,true,199)
                light("haze",tint,x,y+13,113,0.40)
                itemSymbol(item,x,y+16,item == .pass ? 48:59)
                let hint=item.stat != nil ? tr("gems.roll"):item == .pass ? tr("gems.once"):item == .ore ? tr("gems.forge"):tr("gems.box")
                label(hint,x,y-22,15,tint,false,197)
                let ready=p.walkBag.diamonds>=item.price && !owned
                box(x,y-55,169,36,15,ready ? 0xffec99:0x30436b,ready ? 0xffad54:0x192341,ready ? 0xfff6c3:0x5476a4)
                if owned {label(tr("gems.owned"),x,y-55,17,0x86ffbb,false,155)}
                else {
                    send(.walkIcon(5),x-25,y-55,30,30)
                    label(item.price.formatted(),x+15,y-55,20,ready ? navy:0x87eaff)
                    button(.diamonds(.select(.item(item))),x,y,213,171)
                }
            }
        }
        label(shopNotice.isEmpty ? info:shopNotice,mid,65,17,shopNotice.isEmpty ? pale:gold,false,874)
        if let order=gemMenu.order {diamondPrompt(order)}
    }
    private func diamondPrompt(_ order:DiamondOrder) {
        buttons.removeAll(keepingCapacity:true)
        fill(mid,300,w,600,0x05091e,0.82)
        if case .item(let item)=order,item != .pass {
            diamondQuantityPrompt(item)
            return
        }
        box(mid,300,616,394,25,0x334979,0x11172e,0xffde91)
        let title:String,detail:String,sub:String,price:String,confirm:String
        var action=DiamondAction.confirm(order)
        switch order {
        case .pack(let i):
            let pack=DiamondPack.all[i]
            guard let display=gemStore.price(pack) else {gemMenu.order=nil;return}
            title=tr("gems.amount",pack.amount.formatted())
            packSymbol(i,mid,370,92)
            detail=pack.bonus==0 ? tr("gems.base"):tr("gems.breakdown",pack.base.formatted(),pack.bonus.formatted())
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
        label(detail,mid,296,19,white,false,578)
        label(sub,mid,261,17,pale,false,570)
        label(price,mid,215,22,0x92efff,true,566)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-136,154,247,false,true,51)
        pill(.diamonds(action),confirm,mid+136,154,247,true,true,51)
    }
    private func diamondQuantityPrompt(_ item:DiamondItem) {
        let count=gemMenu.quantity,limit=p.diamondLimit(item)
        let total=count*item.price,left=p.walkBag.diamonds-total
        let detail:String,sub:String
        switch item {
        case .cards:detail=tr("walk.odds");sub=tr("gems.storeBox")
        case .equipment:detail=tr("walk.gearOdds");sub=tr("walk.gearLevel",Gear.equipmentLevel(p.level),WalkPrize.gearBossLevels)
        case .ore:detail=tr("gems.forge");sub=tr("gems.stock",p.stones.stones.formatted())
        default:detail=tr("gems.chance");sub=tr("gems.eachRoll")
        }
        box(mid,300,616,440,25,0x334979,0x11172e,0xffde91)
        itemSymbol(item,mid-229,458,78)
        label(tr("potion.qty",diamondName(item)),mid+39,476,26,gold,true,453)
        label(tr("gems.unit",item.price.formatted(),p.walkBag.diamonds.formatted()),mid+39,440,18,0x92efff,false,448)
        fill(mid,405,540,1,0x6483ad)
        label(detail,mid,379,19,white,false,564)
        label(sub,mid,349,17,pale,false,564)
        quantityControls(count,limit,290){.diamonds(.quantity(item,$0))}
        let topUp=p.walkBag.diamonds<item.price
        let enabled=count<=limit
        let message=enabled ? tr("gems.cost",total.formatted(),left.formatted()):
            (topUp ? tr("gems.need",(-left).formatted()):tr("gems.full"))
        label(message,mid-62,225,19,enabled ? gold:0xff9cae,false,358)
        fill(mid,185,540,1,0x52658e)
        pill(.diamonds(.cancel),tr("walk.cancel"),mid-136,136,247,false,true,51)
        let action:DiamondAction=topUp ? .page(.packs):.confirm(.item(item))
        let caption=topUp ? tr("gems.top"):tr("gems.buy")+" ×"+count.formatted()
        pill(.diamonds(action),caption,mid+136,136,247,true,enabled || topUp,51)
    }
}

// This is a receipt, not a currency grant. Only the wallet credits diamonds.
// Pending amounts are local to the recipient's save, including practice mode.
struct DiamondResult {
    let amount:Int
    var started:Double?
}

extension Game {
    private func receiptKey(_ job:Int)->String {
        let scope=saves.isPractice(job) ? "admin.":""
        return scope+"shop.receipt.\(job)"
    }

    func receivedDiamonds(_ amount:Int,job:Int) {
        guard amount>0,let saved=saves.load(job),saved.walkBag.diamonds>=amount else {return}
        let key=receiptKey(job)
        let pending=saves.defaults.integer(forKey:key)
        let total=(0...saved.walkBag.diamonds-amount).contains(pending) ? pending+amount:amount
        saves.defaults.set(total,forKey:key)
        if b.screen != .select,p.job==job {
            gemResult=DiamondResult(amount:total)
            if showingDiamondResult {clear()}
        }
    }

    func restoreDiamondResult() {
        let key=receiptKey(p.job),amount=saves.defaults.integer(forKey:key)
        gemResult=nil
        guard amount>0 else {return}
        guard amount<=p.walkBag.diamonds else {saves.defaults.removeObject(forKey:key);return}
        gemResult=DiamondResult(amount:amount)
    }

    var showingDiamondResult:Bool {
        gemResult != nil && b.screen != .select && duel==nil && entry==nil && lesson==nil && !lessonList
    }

    func dismissDiamondResult() {
        guard showingDiamondResult else {return}
        saves.defaults.removeObject(forKey:receiptKey(p.job))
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
        fill(mid,300,w,h,0x060920,0.81)
        light("haze",0x4863de,mid,312,838,0.38)
        box(mid,297,574,464,30,0x090e2c,0x060a22,0x90764b)
        box(mid,301,574,464,30,0x304b85,0x10142e,0xffd580)
        box(mid,301,560,450,24,0x203762,0x0e1630,0x6885ad)
        for sign in [-1.0,1] {
            fill(mid+sign*203,475,88,2,gold,0.64)
            send(.panel(14,14,3,0xffffd6,0xf8b64a,-1),mid+sign*248,475,11,11,1,.pi/4)
        }
        label(tr("gems.result"),mid,476,35,0xffe5a5,true,305)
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
        send(.walkIcon(5),mid,cy,size,size)
        light("star",0xffffff,mid+33,cy+31,31+7*cos(t*3),0.86,t*0.5)
        label("+\(result.amount.formatted())",mid,271,46,aqua,true,476)
        box(mid,204,408,48,21,0x101e3c,0x192949,0x385783)
        label(tr("gems.balance"),mid-92,204,19,pale,false,177)
        send(.walkIcon(5),mid+20,204,32,32)
        label(p.walkBag.diamonds.formatted(),mid+110,204,22,white,false,148)
        pill(.diamonds(.acknowledge),tr("quest.ok"),mid,129,236,true,true,55)
    }
}
