import Foundation

enum SaleAction:Equatable {
    case open,close,lower(Int),upper(Int),filter(Int),page(Int)
    case toggle(UUID),all,review,back,confirm
}

struct GearFilter:Codable,Equatable {
    var low=1,high=100,mode=0
    var valid:Bool {low>=1 && low<=high && high<=100 && (0...2).contains(mode)}
    func matches(_ g:Gear)->Bool {
        !g.isProtected && !g.invested && (low...high).contains(g.level) && (mode==2 || (mode==1)==g.starred)
    }
    mutating func change(_ command:SaleAction) {
        switch command {
        case .lower(let n):low=(low+n).clamped(1,high)
        case .upper(let n):high=(high+n).clamped(low,100)
        case .filter(let i):mode=i.clamped(0,2)
        default:break
        }
    }
}

struct BatchSale {
    var filter=GearFilter(),page=0
    var chosen=Set<UUID>()
    var review:[Gear]?
    func matches(_ g:Gear)->Bool {filter.matches(g)}
    func selected(_ bag:[Gear])->[Gear] {bag.filter{chosen.contains($0.id) && matches($0)}}
    mutating func change(_ command:SaleAction,_ bag:[Gear]) {
        if review != nil {
            if command == .back {review=nil}
            return
        }
        switch command {
        case .lower,.upper,.filter:filter.change(command)
        case .page(let i):
            page=i.clamped(0,max(0,bag.filter(matches).count-1)/10);return
        case .toggle(let id):
            guard bag.contains(where:{$0.id==id && matches($0)}) else {return}
            if chosen.remove(id)==nil {chosen.insert(id)}
            return
        case .all:
            let ids=Set(bag.filter(matches).map(\.id))
            chosen=chosen==ids ? []:ids;return
        case .review:
            let list=selected(bag)
            if !list.isEmpty {review=list}
            return
        default:return
        }
        page=0;chosen.removeAll()
    }
}

extension Game {
    func sellBatch(_ command:SaleAction) {
        guard b.screen == .bag,workshop==nil,!dressing,!consumables,!detailOpen else {return}
        defer {clear()}
        if command == .open {sale=BatchSale();return}
        guard var plan=sale else {return}
        if command == .close {sale=nil;return}
        if command == .confirm {
            guard let list=plan.review,!list.isEmpty,plan.selected(p.bag)==list,
                  plan.chosen.count==list.count, !p.worn.contains(where:{plan.chosen.contains($0.id)})
            else {return}
            b.p.bag.removeAll{plan.chosen.contains($0.id)}
            b.p.coins+=list.reduce(0){$0+$1.sale}
            sale=nil;page=0;index=0;chosenSlot=nil
            saves.write(p);return
        }
        plan.change(command,p.bag);sale=plan;b.play(.tap)
    }

    func levelRange(_ filter:GearFilter,_ y:Double,_ make:(SaleAction)->Action) {
        for side in [0,1] {
            let x=mid+(side==0 ? -220.0:220)
            box(x,y,428,69,15,0x334776,0x1a2443,0x58689a)
            label(tr(side==0 ? "sell.min":"sell.max"),x-164,y,17,pale,false,72)
            let level=side==0 ? filter.low:filter.high
            label("Lv. \(level)",x+28,y,20,white,false,83)
            for i in 0...3 {
                let n=[-10,-1,1,10][i],px=x+[-97.0,-40,98,155][i]
                let limit=side==0 ? 1...filter.high:filter.low...100
                let command:SaleAction=side==0 ? .lower(n):.upper(n)
                pill(make(command),n>0 ? "+\(n)":"\(n)",px,y,53,false,limit.contains(level+(n>0 ? 1:-1)),44)
            }
        }
    }
    func saleMenu(_ plan:BatchSale) {
        let list=p.bag.filter(plan.matches),selected=plan.selected(p.bag)
        let value=selected.reduce(0){$0+$1.sale}
        let last=max(0,list.count-1)/10
        box(mid,301,966,543,30,0x465476,0x10152e,0xf2c775)
        box(mid,301,950,527,24,0x293861,0x121a36,0x636da0)
        menuArt(9,mid-417,519,54)
        label(tr("sell.title"),mid-275,519,26,gold,false,218)
        label(tr("sell.filter"),mid+30,519,18,pale,false,321)
        currency(mid+292,519,164,true)
        orb(.bulk(.close),"xmark",mid+424,519,54)
        levelRange(plan.filter,447,Action.bulk)
        for i in 0...2 {
            let title=tr(["sell.plain","sell.star","sell.all"][i])
            pill(.bulk(.filter(i)),i==1 ? "★ "+title:title,mid-338+Double(i)*181,375,170,i==plan.filter.mode,true,46)
        }
        let every=plan.chosen.count==list.count && !list.isEmpty
        pill(.bulk(.all),tr(every ? "sell.clear":"sell.any"),mid+179,375,155,false,!list.isEmpty,46)
        label("\(plan.page+1) / \(last+1)",mid+357,375,17,pale)
        if plan.page>0 {orb(.bulk(.page(plan.page-1)),"chevron.left",mid+293,375,44)}
        if plan.page<last {orb(.bulk(.page(plan.page+1)),"chevron.right",mid+422,375,44)}
        if list.isEmpty {label(tr("sell.empty"),mid,234,22,pale)}
        for (i,g) in list.dropFirst(plan.page*10).prefix(10).enumerated() {
            let x=mid+Double(i%5-2)*174,y=284-Double(i/5)*104
            let chosen=plan.chosen.contains(g.id)
            box(x,y,163,93,15,chosen ? 0x436c72:0x303d61,0x10162b,g.frameColor)
            picture(g,x-42,y+3,56)
            if g.locked {gearRank(g,x-81,y+46)}
            label((g.starred ? "★ ":"")+"Lv. \(g.level)",x+27,y+12,16,g.color,false,83)
            label("\(g.sale) G",x+27,y-13,16,gold,false,90)
            if g.royal {label("BOSS",x-46,y-32,13,0xffb9ff,true)}
            if chosen {symbol("checkmark.circle.fill",x+63,y+29,27,0x81ffba)}
            button(.bulk(.toggle(g.id)),x,y,163,93)
        }
        label(tr("sell.qty",selected.count),mid-315,85,21,white,false,204)
        label(tr("sell.value",value),mid-73,85,22,gold,false,237)
        pill(.bulk(.review),tr("sell.preview"),mid+261,85,307,true,!selected.isEmpty,53)
        if let items=plan.review {
            buttons.removeAll()
            cover(0x070a20,0.84)
            box(mid,300,630,340,26,0x35426c,0x121529,0xe5b669)
            menuArt(9,mid-147,414,59)
            label(tr("sell.qty",items.count),mid+26,414,28,white)
            label(tr("sell.warning",items.filter(\.starred).count,items.filter(\.royal).count),mid,356,22,0xffc4a8)
            label(tr("sell.value",value),mid,303,28,gold)
            label(tr("sell.body"),mid,257,17,pale)
            pill(.bulk(.back),tr("sell.cancel"),mid-141,190,239)
            pill(.bulk(.confirm),tr("sell.confirm"),mid+141,190,239,true)
        }
    }
}
