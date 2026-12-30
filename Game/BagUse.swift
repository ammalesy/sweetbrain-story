import Foundation

// Inventory sources stay distinct. A quest box consumes a quest receipt, whereas
// a shop, raid or walking box consumes one credit in the existing inventory.
enum BagUse:Equatable {
    case petBox,reward(WalkPrize),quest(QuestBox),gold,dailyEXP,gift(GiftPotion)

    func stock(_ hero:Profile)->Int {
        switch self {
        case .petBox:return hero.kennel.boxes
        case .reward(let item):return hero.walkBag.count(item)
        case .quest(let box):return hero.journal.count(box)
        case .gold:return hero.dailyBoxes ?? 0
        case .dailyEXP:return hero.dailyBottles ?? 0
        case .gift(let kind):return kind.count(hero)
        }
    }
    var isGear:Bool {
        switch self {case .reward(.gearBox),.quest(.gear):return true;default:return false}
    }
    var isCard:Bool {self == .reward(.box) || self == .quest(.card)}
    var isJob:Bool {self == .reward(.job) || self == .gift(.job)}
    var isBox:Bool {isGear || isCard || self == .gold || self == .petBox}
    func limit(_ hero:Profile)->Int {
        let available=stock(hero)
        if isGear {return min(available,max(0,Profile.bagLimit-hero.bag.count))}
        if isBox {return available}
        if self == .dailyEXP {return hero.dailyEXP>0 ? available:0}
        let remaining=isJob ? Experience.job.dropFirst(hero.mastery.level).reduce(0,+)-hero.mastery.xp :
            Experience.base.dropFirst(hero.level).reduce(0,+)-hero.balanceXP
        let amount:Int
        switch self {
        case .reward(let item):amount=hero.boostedEXP(item.amount)
        case .gift(let kind):amount=kind.amount
        default:return 0
        }
        return min(available,max(0,(remaining+amount-1)/amount))
    }
}

// Compact receipts even for very large stacks. Each successful iteration uses
// the actual single-item operation, including its own RNG and level checks.
struct BagRun {
    let source:BagUse,requested:Int
    let before:Profile
    private(set) var used=0,total=0,finished=false
    private(set) var gear=[Gear](),cards=[Int:Int](),cardOrder=[Int]()
    var hatched=[PetKind:Int]()
    var page=0
    var pages:Int {max(1,(max(gear.count,cardOrder.count)+5)/6)}
    mutating func advance(_ hero:inout Profile,draw:(Int)->Int={Int.random(in:0..<$0)}) {
        guard !finished else {return}
        // Spread very large stacks over frames without dropping touches or
        // repeating already committed grants on interruption.
        let end=used+min(128,requested-used)
        while used<end {
            let result:Profile.WalkEffect
            switch source {
            case .petBox:
                guard let kind=hero.hatchPet(draw(60)) else {finished=true;return}
                hatched[kind,default:0]+=1
                used+=1;continue
            case .reward(let item):
                guard let effect=hero.useReward(item,draw:draw) else {finished=true;return}
                result=effect
            case .quest(let box):
                guard let effect=hero.openQuestBox(box,draw:draw) else {finished=true;return}
                result=effect
            case .gold:
                guard hero.openDailyBox(draw:{$0.lowerBound+draw($0.count)}) != nil else {finished=true;return}
                total=hero.coins-before.coins;used+=1;continue
            case .dailyEXP:
                guard case .exp(let amount)=hero.drinkDailyBottle()?.prize else {finished=true;return}
                total+=amount;used+=1;continue
            case .gift(let kind):
                guard case .gift(_,let amount)=kind.drink(&hero)?.prize else {finished=true;return}
                total+=amount;used+=1;continue
            }
            switch result {
            case .exp:
                // The last bottle may overfill the level cap or pay off EXP debt.
                if source.isJob {
                    total=Experience.job[before.mastery.level..<hero.mastery.level].reduce(0,+)+hero.mastery.xp-before.mastery.xp
                } else {
                    total=Experience.base[before.level..<hero.level].reduce(0,+)+hero.balanceXP-before.balanceXP
                }
            case .gear(let piece):gear.append(piece)
            case .card(let id):
                if cards[id]==nil {cardOrder.append(id)}
                cards[id,default:0]+=1
            }
            used+=1
        }
        finished=used==requested
    }
}

extension Game {
    var bagUse:BagUse? {
        guard consumables,workshop==nil,!detailOpen,watchPrompt==nil,bagRun==nil else {return nil}
        if b.screen == .bag {
            if petView.opening {return .petBox}
            if let box=walking.questBox {return .quest(box)}
            if let item=walking.prompt,item.storable {return .reward(item)}
        } else if b.screen == .daily && dailyView.origin == .bag {
            switch dailyView.page {
            case .box:return .gold
            case .bottle:return .dailyEXP
            case .gift(let kind):return .gift(kind)
            default:break
            }
        }
        return nil
    }

    func startBagRun(_ source:BagUse) {
        guard bagUse==source,bagQuantity>=(source == .petBox ? 1:2),bagQuantity<=source.limit(p) else {return}
        bagRun=BagRun(source:source,requested:bagQuantity,before:p)
        petView.opening=false
        bagQuantity=1;walking.resetPanel();dailyView=DailyView()
        b.screen = .bag;clear()
        advanceBagRun()
    }
    func advanceBagRun() {
        guard var run=bagRun,!run.finished else {return}
        var next=p
        run.advance(&next)
        guard run.used>0,next.valid else {
            bagRun=nil;walking.notice=tr("walk.cannot");clear();return
        }
        b.p=next;bagRun=run
        if run.finished {
            saves.write(next);b.itemUsed(after:run.before);clear()
        }
    }
    func bagRunAction(_ a:Action) {
        guard let run=bagRun,run.finished else {return}
        switch a {
        case .bagResults(let page) where (0..<run.pages).contains(page):bagRun?.page=page
        case .resume,.activity(.cancel):bagRun=nil;b.play(.event(.closePage))
        default:return
        }
        clear()
    }

    func bagQuantityPanel(_ source:BagUse,_ title:String,_ icon:Ink,_ detail:String,_ hint:String,
                          confirm:Action,cancel:Action) {
        buttons.removeAll(keepingCapacity:true)
        let available=source.stock(p),limit=source.limit(p),n=bagQuantity
        box(mid,302,632,478,26,0x344878,0x111933,0xffd781)
        light("haze",0x5aadff,mid-211,462,157,0.53)
        send(icon,mid-211,462,97,97)
        label(title,mid+47,486,26,gold,true,405)
        label(tr("batch.stock",available.formatted()),mid+47,444,19,pale,false,401)
        fill(mid,402,543,1,0x7688ae)
        label(detail,mid,375,18,white,false,554)
        label(hint,mid,342,17,0x91f3ec,false,556)
        quantityControls(n,limit,279){.bagCount($0)}
        label(tr("batch.left",(available-n).formatted()),mid-63,214,18,pale,false,339)
        fill(mid,175,543,1,0x6176a5)
        pill(cancel,tr("walk.cancel"),mid-134,123,242,false,true,53)
        let labelKey=source.isBox ? "batch.open":"batch.drink"
        pill(confirm,tr(labelKey,n.formatted()),mid+134,123,242,true,n>0 && n<=limit,53)
    }

    func bagResults(_ run:BagRun) {
        buttons.removeAll(keepingCapacity:true)
        cover(0x040920,0.82)
        if !run.finished {
            box(mid,300,480,152,22,0x2d406b,0x131b39,0xa7cff8)
            label(tr("batch.progress",run.used.formatted(),run.requested.formatted()),mid,324,21,gold,false,433)
            bar(Double(run.used)/Double(run.requested),mid,270,388,15,0x75ecdc)
            return
        }
        if run.source == .petBox {petOpeningResult(run);return}
        let src=run.source,grid=src.isGear || src.isCard
        box(mid,302,grid ? 782:608,486,27,0x354778,0x12182f,0xffdb8f)
        label(tr("daily.result"),mid,501,27,gold,true,510)
        let left=src.stock(p)
        label(tr("batch.done",run.used.formatted(),left.formatted()),mid,461,19,0xbfeaff,false,540)
        if grid {
            for i in 0..<6 {
                let index=run.page*6+i,x=mid+Double(i%3-1)*238,y=i<3 ? 375.0:237.0
                if run.gear.indices.contains(index) {
                    let piece=run.gear[index]
                    gearCell(piece,x,y+9,106,96)
                    label(piece.name(for:p.job),x,y-56,17,piece.frameColor,true,225)
                } else if run.cardOrder.indices.contains(index) {
                    let id=run.cardOrder[index],card=MonsterCard(id:id)
                    cardPortrait(id,x,y+12,84)
                    box(x+36,y-19,72,27,12,0x253a60,0x10182c,0x82a5cc)
                    label("×"+(run.cards[id] ?? 0).formatted(),x+36,y-19,16,white,true,67)
                    label(card.name,x,y-54,18,card.boss ? gold:white,true,218)
                }
            }
            if run.pages>1 {
                label("\(run.page+1) / \(run.pages)",mid,150,16,pale)
                if run.page>0 {orb(.bagResults(run.page-1),"chevron.left",mid-198,111,45)}
                if run.page+1<run.pages {orb(.bagResults(run.page+1),"chevron.right",mid+198,111,45)}
            } else if run.used<run.requested {
                label(tr("batch.partial"),mid,148,16,0xffcf97,false,680)
            }
        } else {
            let image:Ink
            switch src {
            case .gift(let kind):image=kind.icon
            case .reward(let prize):image = .walkIcon(prize.icon)
            case .gold:image = .walkIcon(4)
            default:image = .dailyBottle
            }
            light("haze",0x4eabff,mid,353,263,0.6)
            light("sigil",0xc4eaff,mid,353,149,0.5,p.reduced ? 0:b.clock*0.42)
            send(image,mid,353,107,107)
            let unit=src == .gold ? "G":src.isJob ? "Job EXP":"EXP"
            label("+\(run.total.formatted()) "+unit,mid,238,30,gold,true,504)
            let levels=src.isJob ? "Job Lv. \(run.before.mastery.level) → \(p.mastery.level)":"Lv. \(run.before.level) → \(p.level)"
            label(src == .gold ? "\(p.coins.formatted()) G":levels,mid,190,20,white)
            if run.used<run.requested {label(tr("batch.partial"),mid,152,16,0xffcf97,false,528)}
        }
        pill(.activity(.cancel),tr("walk.done"),mid,106,258,true,true,48)
    }
}
