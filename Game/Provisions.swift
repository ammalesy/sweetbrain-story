import Foundation

// IDs 0...5 remain the six loot bottles. Elixirs are sold only in the shop.
enum Supply {
    static let sizes=["เล็ก","กลาง","ใหญ่"]
    static let percent=[20,35,50],price=[15,100,8_000]
    static let attack=6,armor=7
    static let duration=600.0,boost=300.0
    static func cost(_ id:Int)->Int {
        if ForgeTool(rawValue:id) != nil {return ForgeTool.price}
        return id<attack ? price[id%3]:LiveRules.current.elixirPrice
    }
    static func colour(_ id:Int)->Int {
        if id>=attack {return id==attack ? 0xffb454:0x69ffb4}
        return id<3 ? 0xff7d96:0x6ecbff
    }
    static func stat(_ id:Int)->String {id==attack ? "ATK":"DEF"}
    static func time(_ seconds:Double)->String {
        let n=Int(ceil(seconds))
        return String(format:"%d:%02d",n/60,n%60)
    }
    static func name(_ id:Int)->String {id>=attack ? stat(id)+" +300":(id<3 ? "ยา HP ":"ยา MP ")+sizes[id%3]}
    static let kinds:[LootKind]=[.smallHP,.mediumHP,.largeHP,.smallMP,.mediumMP,.largeMP]
    static func drop(_ roll:Int)->Int? {
        guard roll>=0 else {return nil}
        var edge=0
        for (id,kind) in kinds.enumerated() {
            edge+=kind.base
            if roll<edge {return id}
        }
        return nil
    }
}

struct Supplies:Codable,Equatable {
    var counts:[Int],shortcuts:[Int]
    static let limit=9999
    init(counts:[Int]=[100,0,0,100,0,0],shortcuts:[Int]=[0,3]) {
        self.counts=counts.count==6 ? counts+[0,0]:counts
        // Older builds let players bind a second HP/MP bottle here. Slots
        // on the right stay user-selected, the two elixirs now equip themselves.
        self.shortcuts=shortcuts.count==2 || shortcuts.count==4 ? Array(shortcuts.prefix(2))+[Supply.attack,Supply.armor]:shortcuts
    }
    init(from decoder:Decoder) throws {
        let data=try decoder.container(keyedBy:CodingKeys.self)
        self.init(counts:try data.decode([Int].self,forKey:.counts),
                  shortcuts:try data.decode([Int].self,forKey:.shortcuts))
    }
    var valid:Bool {
        counts.count==8 && counts.allSatisfy{(0...Self.limit).contains($0)} &&
        shortcuts.count==4 && (0...2).contains(shortcuts[0]) && (3...5).contains(shortcuts[1]) &&
        shortcuts.suffix(2)==[Supply.attack,Supply.armor]
    }
    mutating func add(_ id:Int) {
        guard counts.indices.contains(id),counts[id]<Self.limit else {return}
        counts[id]+=1
    }
    func available(_ row:Int)->Int {
        let current=shortcuts[row]
        if row>=2 || counts[current]>0 {return current}
        return (row*3..<row*3+3).first{counts[$0]>0} ?? current
    }
}

extension Profile {
    func buyLimit(_ id:Int,pass:Bool=false)->Int {
        if let tool=ForgeTool(rawValue:id) {return min(StonePouch.limit-stones[tool],coins/EngineerPass.price(ForgeTool.price,active:pass))}
        guard supplies.counts.indices.contains(id) else {return 0}
        return min(Supplies.limit-supplies.counts[id],coins/EngineerPass.price(Supply.cost(id),active:pass))
    }
    func canBuy(_ id:Int,_ quantity:Int,pass:Bool=false)->Bool {
        quantity>0 && quantity<=buyLimit(id,pass:pass)
    }
    @discardableResult mutating func purchase(_ id:Int,_ quantity:Int,pass:Bool=false)->Bool {
        guard canBuy(id,quantity,pass:pass) else {return false}
        coins-=quantity*EngineerPass.price(Supply.cost(id),active:pass)
        if let tool=ForgeTool(rawValue:id) {stones[tool]+=quantity}
        else {supplies.counts[id]+=quantity}
        return true
    }
}

extension Battle {
    @discardableResult func drink(_ row:Int)->Bool {
        guard fieldActionsAllowed,p.supplies.shortcuts.indices.contains(row),hp>0 else {return false}
        let id=p.supplies.available(row)
        if id>=Supply.attack {
            guard p.elixirTime(id)<=0 else {toast(Supply.name(id)+"  •  "+Supply.time(p.elixirTime(id)));return false}
            guard p.supplies.counts[id]>0 else {toast(Supply.name(id)+" หมดแล้ว");return false}
            if id==Supply.attack {p.attackTime=Supply.duration} else {p.armorTime=Supply.duration}
            p.supplies.counts[id]-=1
            let hue=Supply.colour(id)
            fx(.seal,x,y+52,hue,189,0.55)
            fx(.number,x,y+96,hue,23,1,0,65,0,Supply.name(id))
            play(.event(.drink));save?(p)
            return true
        }
        let group=id/3,health=group==0
        guard drinkWait[group]<=0 else {return false}
        guard p.supplies.counts[id]>0 else {toast(health ? "ยา HP หมดแล้ว":"ยา MP หมดแล้ว");return false}
        let value=health ? hp:mp,limit=health ? p.maxHP:p.maxMP
        guard value<limit else {toast(health ? "HP เต็มแล้ว":"MP เต็มแล้ว");return false}
        let restored=min(limit-value,(limit*Double(Supply.percent[id%3])/100).rounded(.up))
        if health {hp+=restored} else {mp+=restored}
        drinkWait[group]=health ? 5:3
        p.useBottle(id)
        let hue=health ? 0x66ffc2:0x75e4ff
        fx(.seal,x,y+50,hue,156,0.48)
        fx(.number,x,y+93,hue,23,0.84,0,67,0,"+\(Int(ceil(restored))) "+(health ? "HP":"MP"))
        play(.event(.drink));save?(p)
        return true
    }
}

extension Game {
    func quickPotion(_ row:Int,_ x:Double,_ y:Double,locked:Bool=false) {
        let id=p.supplies.available(row),quantity=p.supplies.counts[id]
        if row>=2 && quantity==0 {
            send(.panel(80,80,40,0x354568,0x101831,0x889ec6),x,y,62,62,0.78)
            symbol("plus",x,y,26,0xc8dcfa)
            if !locked {button(.menu(.shop),x,y,72,72)}
            return
        }
        let wait=id>=Supply.attack ? p.elixirTime(id):b.drinkWait[id/3]
        let hue=Supply.colour(id)
        send(.panel(80,80,40,0x354874,0x0c132c,hue),x,y,62,62,0.94)
        art("potion\(id)",x,y+3,44,locked || wait>0 || quantity==0 ? 0.41:1)
        box(x+15,y-21,49,22,10,0x212847,0x0a0e22,hue)
        if locked {symbol("lock.fill",x+15,y-21,14,pale);return}
        label("×\(quantity)",x+15,y-21,13,white,true,43)
        if wait>0 {label(id>=Supply.attack ? Supply.time(wait):String(format:"%.1f",wait),x,y+3,21,white,true,60)}
        button(.drink(row),x,y,72,72)
    }
    func bagHeader() {
        frame(tr("bag.title"),"")
        pill(.category(false),tr("bag.gear"),mid-156,519,145,!consumables,true,46)
        pill(.category(true),tr("bag.items"),mid+4,519,157,consumables,true,46)
        pill(.menu(.shop),tr("bag.shop"),mid+164,519,144,false,true,46)
        currency(mid+310,519,130,true)
    }
    func itemBag() {
        let left=mid-260,right=mid+191
        let items=p.supplies
        box(left,257,374,412,19,0x273c62,0x101a32,0x47638c)
        label(tr("bag.potions"),left,441,20,gold)
        for column in 0...1 {
            let x=left+(column==0 ? -89.0:89.0)
            let ids=(column*3..<column*3+3).filter{items.counts[$0]>0}
            for index in 0..<4 {
                let y=373-Double(index)*84
                guard index==3 ? items.counts[6+column]>0:index<ids.count else {
                    box(x,y,170,68,12,0x1a294c,0x111932,0x3d5077)
                    symbol("diamond",x,y,15,0x3a4a67)
                    continue
                }
                let id=index==3 ? 6+column:ids[index],tint=Supply.colour(id)
                let active=items.shortcuts.contains(id) || items.available(column)==id
                let title=id>=6 ? Supply.name(id):(column==0 ? "HP ":"MP ")+"\(Supply.percent[id%3])%"
                box(x,y,170,68,12,column==0 ? 0x502e4a:0x204366,0x101933,active ? gold:0x42628c)
                art("potion\(id)",x-50,y,51,items.counts[id]>0 ? 1:0.38)
                label(title,x+28,y+12,17,tint,false,105)
                let spare=id<6 ? (p.pets?.sparePotions?[id] ?? 0):0
                label("×"+items.counts[id].formatted()+(spare>0 ? " +"+spare.formatted():""),x+28,y-12,16,white,false,94)
                if active {symbol("checkmark.circle.fill",x-32,y-18,17,gold)}
                if id<Supply.attack {button(.bind(id),x,y,170,68)}
            }
        }
        label(tr("bag.autoElixir"),left,69,15,pale,false,351)
        itemGrid(right)
        eventPrompt()
        watchSheet()
        if petView.opening {
            buttons.removeAll(keepingCapacity:true)
            cover(0x06091d,0.78)
            bagQuantityPanel(.petBox,tr("pet.box"),.art("petChest"),"","",
                             confirm:.pet(.open),cancel:.pet(.cancel))
        }
    }
    func potionName(_ id:Int)->String {
        if let tool=ForgeTool(rawValue:id) {return tr(tool.nameKey)}
        if id>=6 {return Supply.name(id)}
        return tr(["potion.small","potion.medium","potion.large"][id%3],id<3 ? "HP":"MP")
    }
    private func shopPrice(_ id:Int)->Int {EngineerPass.price(Supply.cost(id),active:b.warpAllowed())}
    func shopMenu() {
        if gemMenu.order == .starter {starterPanel();return}
        shopHeader()
        if gemMenu.page != .potions {diamondMenu();return}
        for id in p.supplies.counts.indices {
            let buff=id>=6,row=buff ? id-6:id/3,tier=id%3
            let x=mid+Double((buff ? 3:tier))*222-333,y=row==0 ? 392.0:242.0
            let amount=p.supplies.counts[id],tint=Supply.colour(id)
            let top=buff ? (row==0 ? 0x714026:0x185643):(row==0 ? 0x4c304e:0x253e68)
            box(x,y,212,140,17,top,0x0c1429,buff ? tint:row==0 ? 0x8e5572:0x486c99)
            light("haze",tint,x-60,y+20,100,0.25)
            art("potion\(id)",x-60,y+21,74+Double(tier)*3)
            label(potionName(id),x+37,y+46,19,tint,false,124)
            label(buff ? tr("potion.duration"):tr("potion.value",Supply.percent[tier]),x+37,y+20,16,white,false,123)
            label(tr("potion.have",amount.formatted()),x+37,y-4,15,pale,false,123)
            pill(.openOrder(id),tr("potion.price",shopPrice(id).formatted()),x,y-41,192,true,true,42)
        }
        watchOffer()
        for (i,tool) in ForgeTool.allCases.enumerated() {
            let x=mid+111+Double(i)*222
            box(x,124,212,79,15,0x2d4367,0x101932,tool.tint)
            send(.tool(tool),x-72,124,55,55)
            label(tr(tool.nameKey),x+21,142,17,tool.tint,true,147)
            label(tr("tool.price",shopPrice(tool.rawValue).formatted()),x+21,109,17,white,false,137)
            button(.openOrder(tool.rawValue),x,124,212,79)
        }
        label(shopNotice.isEmpty ? (b.warpAllowed() ? tr("engineer.discount")+"    •    ":"")+tr("potion.cap"):shopNotice,mid,63,17,shopNotice.isEmpty ? pale:gold)
        if let id=ordering {orderSheet(id)}
        watchSheet()
    }
    private func orderSheet(_ id:Int) {
        buttons.removeAll()
        cover(0x060920,0.77)
        let limit=p.buyLimit(id,pass:b.warpAllowed()),total=quantity*shopPrice(id)
        box(mid,300,570,378,26,0x3a507c,0x10152b,0xffdc93)
        box(mid,300,555,363,21,0x23345b,0x141c38,0x556e99)
        let tool=ForgeTool(rawValue:id)
        if let tool {
            send(.tool(tool),mid-198,418,78,78)
            label(tr(tool.nameKey+".hint"),mid+40,382,16,pale,false,402)
        } else {art("potion\(id)",mid-198,413,89)}
        label(tr("potion.qty",potionName(id)),mid+42,tool==nil ? 436:450,26,tool?.tint ?? Supply.colour(id),false,418)
        label(tr(tool==nil ? "potion.unit":"tool.unit",shopPrice(id).formatted(),p.coins.formatted()),mid+42,tool==nil ? 398:414,18,pale,false,418)
        fill(mid,364,486,1,0x6483ad)
        quantityControls(quantity,limit,311,Action.quantity)
        let full=tool.map{p.stones[$0]>=StonePouch.limit} ?? (p.supplies.counts[id]>=Supplies.limit)
        let message=limit==0 ? tr(full ? "gems.full":tool==nil ? "potion.funds":"tool.funds"):tr("potion.total",total.formatted(),(p.coins-total).formatted())
        label(message,mid-57,245,19,limit==0 ? 0xff91a6:gold,false,346)
        pill(.cancelOrder,tr("walk.cancel"),mid-120,174,220,false,true,54)
        pill(.purchase(id),tr("potion.confirm",quantity),mid+120,174,220,true,p.canBuy(id,quantity,pass:b.warpAllowed()),54)
    }
    func quantityControls(_ count:Int,_ limit:Int,_ y:Double,_ action:(Int)->Action) {
        box(mid,y,108,57,12,0x090f26,0x1b2945,0x516a93)
        label(count.formatted(),mid,y,26,white,false,96)
        for (i,step) in [-10,-1,1,10].enumerated() {
            let dx=[-186.0,-100,100,186][i]
            let next=(count+step).clamped(1,max(1,limit))
            pill(action(next),(step>0 ? "+":"")+String(step),mid+dx,y,74,false,next != count,51)
        }
        pill(action(limit),tr("potion.max"),mid+178,y-65,106,false,limit>count,39)
    }
}
