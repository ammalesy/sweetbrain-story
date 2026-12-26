import Foundation

enum DiamondPage {case potions,items,packs}
enum DiamondOrder:Equatable {case item(DiamondItem),pack(Int)}
enum DiamondAction:Equatable {
    case page(DiamondPage),select(DiamondOrder),cancel,confirm(DiamondOrder)
}
struct DiamondMenu {
    var page=DiamondPage.potions
    var order:DiamondOrder?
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
        case .cancel:gemMenu.order=nil
        case .confirm(let order):
            guard gemMenu.order==order else {return}
            gemMenu.order=nil
            switch order {
            case .pack(let i):
                guard gemMenu.page == .packs,DiamondPack.all.indices.contains(i) else {return}
                gemStore.purchase(DiamondPack.all[i])
            case .item(let item):
                guard gemMenu.page == .items else {return}
                purchaseItem(item)
            }
        }
        buttons.removeAll(keepingCapacity:true);clear();b.play(.tap)
    }
    private func purchaseItem(_ item:DiamondItem) {
        var next=p
        guard let saved=saves.load(p.job),saved.walkBag==p.walkBag,
              saved.hasSecretPass==p.hasSecretPass,next.buyWithDiamonds(item) else {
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
        if let index=next.stones.counts.indices.first(where:{next.stones.counts[$0]>p.stones.counts[$0]}) {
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
            switch item {
            case .cards:detail=tr("walk.odds");sub=tr("gems.storeBox")
            case .equipment:detail=tr("walk.gearOdds");sub=tr("walk.gearLevel",Gear.equipmentLevel(p.level),WalkPrize.gearBossLevels)
            case .pass:detail=tr("gems.all");sub=tr("gems.find")
            case .ore:detail=tr("gems.forge");sub=tr("gems.stock",p.stones.stones.formatted())
            default:detail=tr("gems.chance");sub=tr("gems.socket")
            }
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
}
