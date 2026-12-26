import Foundation

// Two rows of three sizes. Item IDs are stable across HUD, shop, loot and saves.
enum Supply {
    static let sizes=["เล็ก","กลาง","ใหญ่"]
    static let percent=[20,35,50],price=[15,28,42]
    static func colour(_ id:Int)->Int {id<3 ? 0xff7d96:0x6ecbff}
    static func name(_ id:Int)->String {(id<3 ? "ยา HP ":"ยา MP ")+sizes[id%3]}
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
    var counts=[100,0,0,100,0,0]
    var shortcuts=[0,3]
    static let limit=9999
    var valid:Bool {
        counts.count==6 && counts.allSatisfy{(0...Self.limit).contains($0)} &&
        shortcuts.count==2 && (0...2).contains(shortcuts[0]) && (3...5).contains(shortcuts[1])
    }
    mutating func add(_ id:Int) {
        guard counts.indices.contains(id),counts[id]<Self.limit else {return}
        counts[id]+=1
    }
    func available(_ row:Int)->Int {
        let current=shortcuts[row]
        if counts[current]>0 {return current}
        return (row*3..<row*3+3).first{counts[$0]>0} ?? current
    }
}

extension Profile {
    func buyLimit(_ id:Int)->Int {
        guard (0...5).contains(id) else {return 0}
        return min(Supplies.limit-supplies.counts[id],coins/Supply.price[id%3])
    }
    func canBuy(_ id:Int,_ quantity:Int)->Bool {
        quantity>0 && quantity<=buyLimit(id)
    }
    @discardableResult mutating func purchase(_ id:Int,_ quantity:Int)->Bool {
        guard canBuy(id,quantity) else {return false}
        coins-=quantity*Supply.price[id%3];supplies.counts[id]+=quantity
        return true
    }
}

extension Battle {
    @discardableResult func drink(_ row:Int)->Bool {
        guard screen == .field,(0...1).contains(row),drinkWait[row]<=0,hp>0 else {return false}
        let id=p.supplies.available(row),health=row==0
        guard p.supplies.counts[id]>0 else {toast(health ? "ยา HP หมดแล้ว":"ยา MP หมดแล้ว");return false}
        let value=health ? hp:mp,limit=health ? p.maxHP:p.maxMP
        guard value<limit else {toast(health ? "HP เต็มแล้ว":"MP เต็มแล้ว");return false}
        let restored=min(limit-value,(limit*Double(Supply.percent[id%3])/100).rounded(.up))
        if health {hp+=restored} else {mp+=restored}
        drinkWait[row]=health ? 5:3
        p.supplies.counts[id]-=1
        let hue=health ? 0x66ffc2:0x75e4ff
        fx(.seal,x,y+50,hue,156,0.48)
        fx(.number,x,y+93,hue,23,0.84,0,67,0,"+\(Int(ceil(restored))) "+(health ? "HP":"MP"))
        play(.loot);save?(p)
        return true
    }
}

extension Game {
    func quickPotion(_ row:Int,_ x:Double,_ y:Double,locked:Bool=false,touchWidth:Double=72) {
        let id=p.supplies.available(row),quantity=p.supplies.counts[id],wait=b.drinkWait[row]
        let hue=Supply.colour(id)
        send(.panel(80,80,40,0x354874,0x0c132c,hue),x,y,62,62,0.94)
        art("potion\(id)",x,y+3,44,locked || wait>0 || quantity==0 ? 0.41:1)
        box(x+15,y-21,49,22,10,0x212847,0x0a0e22,hue)
        if locked {symbol("lock.fill",x+15,y-21,14,pale);return}
        label("×\(quantity)",x+15,y-21,13,white,true,43)
        if wait>0 {label(String(format:"%.1f",wait),x,y+3,22,white,true)}
        button(.drink(row),x,y,touchWidth,72)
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
        label(tr("bag.potions"),left,437,21,gold)
        for row in 0..<2 {
            let ids=(row*3..<row*3+3).filter{items.counts[$0]>0}
            let x=left+(row==0 ? -89.0:89.0)
            for index in 0..<3 {
                let y=364-Double(index)*106
                guard index<ids.count else {
                    box(x,y,170,98,13,0x1a294c,0x111932,0x3d5077)
                    symbol("diamond",x,y,15,0x3a4a67)
                    continue
                }
                let id=ids[index],tier=id%3
                let active=items.available(row)==id,tint=Supply.colour(id)
                box(x,y,170,98,13,row==0 ? 0x502e4a:0x204366,0x101933,active ? gold:row==0 ? 0x82465e:0x42628c)
                light("haze",tint,x-47,y+6,75,0.25)
                art("potion\(id)",x-48,y+6,61+Double(tier)*3)
                label((row==0 ? "HP ":"MP ")+"\(Supply.percent[tier])%",x+31,y+23,17,tint,false,98)
                label("×\(items.counts[id].formatted())",x+31,y-2,17,white,false,94)
                if active {
                    symbol("checkmark.circle.fill",x-28,y-30,17,gold)
                    label(tr("bag.bound"),x+21,y-30,14,gold,false,79)
                } else {label(tr("bag.size.\(tier)"),x+31,y-29,14,pale,false,97)}
                button(.bind(id),x,y,171,100)
            }
        }
        label(tr("bag.pickPotion"),left,76,15,pale,false,352)

        itemGrid(right)
        eventPrompt()
    }
    func potionName(_ id:Int)->String {
        tr(["potion.small","potion.medium","potion.large"][id%3],id<3 ? "HP":"MP")
    }
    func shopMenu() {
        shopHeader()
        if gemMenu.page != .potions {diamondMenu();return}
        for id in 0..<6 {
            let row=id/3,tier=id%3,x=mid+Double(tier-1)*295,y=row==0 ? 366.0:183.0
            let amount=p.supplies.counts[id],tint=Supply.colour(id)
            box(x,y,278,169,17,row==0 ? 0x4c304e:0x253e68,0x0c1429,row==0 ? 0x8e5572:0x486c99)
            light("haze",tint,x-78,y+20,128,0.25)
            art("potion\(id)",x-78,y+21,93+Double(tier)*5)
            label(potionName(id),x+46,y+51,21,tint,false,149)
            label(tr("potion.value",Supply.percent[tier]),x+46,y+21,18,white)
            label(tr("potion.have",amount.formatted()),x+46,y-4,15,pale)
            pill(.openOrder(id),tr("potion.price",Supply.price[tier]),x,y-49,239,true,true,42)
        }
        label(shopNotice.isEmpty ? tr("potion.cap"):shopNotice,mid,63,17,shopNotice.isEmpty ? pale:gold)
        if let id=ordering {orderSheet(id)}
    }
    private func orderSheet(_ id:Int) {
        buttons.removeAll()
        fill(mid,300,w,600,0x060920,0.77)
        let limit=p.buyLimit(id),total=quantity*Supply.price[id%3]
        box(mid,300,570,378,26,0x3a507c,0x10152b,0xffdc93)
        box(mid,300,555,363,21,0x23345b,0x141c38,0x556e99)
        art("potion\(id)",mid-198,413,89)
        label(tr("potion.qty",potionName(id)),mid+42,436,26,Supply.colour(id),false,418)
        label(tr("potion.unit",Supply.price[id%3],p.coins.formatted()),mid+42,398,18,pale)
        fill(mid,364,486,1,0x6483ad)
        box(mid,311,108,57,12,0x090f26,0x1b2945,0x516a93)
        label(quantity.formatted(),mid,311,26,white)
        for (i,step) in [-10,-1,1,10].enumerated() {
            let dx=[-186.0,-100,100,186][i]
            let next=(quantity+step).clamped(1,max(1,limit))
            pill(.quantity(next),(step>0 ? "+":"")+String(step),mid+dx,311,74,false,next != quantity,51)
        }
        let message=limit==0 ? tr(p.supplies.counts[id]>=Supplies.limit ? "potion.full":"potion.funds"):tr("potion.total",total.formatted(),(p.coins-total).formatted())
        label(message,mid-57,245,19,limit==0 ? 0xff91a6:gold,false,346)
        pill(.quantity(limit),tr("potion.max"),mid+178,246,106,false,limit>quantity,39)
        pill(.cancelOrder,tr("walk.cancel"),mid-120,174,220,false,true,54)
        pill(.purchase(id),tr("potion.confirm",quantity),mid+120,174,220,true,p.canBuy(id,quantity),54)
    }
}
