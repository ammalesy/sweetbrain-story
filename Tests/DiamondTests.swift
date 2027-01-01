import Foundation
import CoreGraphics
import ImageIO

@main struct DiamondTests {
    static let seeker=Skill.seeker,daruma=MonsterCard.daruma
    static func hero(_ job:Int,_ rank:Int=1)->Profile {
        var p=Profile(job:job)
        p.nickname="Nui";p.level=100;p.highest=50;p.stage=10;p.mastery.level=120
        p.lessons=LessonRecord(muted:true);p.recommend()
        for id in [daruma,MonsterCard.takomaru] {
            for _ in 0..<15 {p.book.collect(id,MonsterCard(id:id).minimum)}
            for _ in 1..<rank {precondition(p.book.upgrade(id))}
            precondition(p.book.toggle(id))
        }
        p.bindSkill(seeker,to:1);p.bindSkill(Skill.teleport,to:2)
        precondition(p.valid && p.seekerRank==rank && p.mastery.slots[1]==seeker)
        return p
    }

    static func detection() throws {
        var ninja=hero(3)
        ninja.mastery.learn(2,base:100)
        precondition(MonsterCard(id:daruma).name=="Daruma-Q" && MonsterCard(id:daruma).stat==nil)
        for rank in 1...5 {
            let delay=Double(31-rank)
            for job in 0...3 {
                let p=hero(job,rank),b=Battle(p)
                b.mp=0;b.activate(1)
                precondition(b.remaining(seeker)==delay && b.mp==0 && b.p.valid)
                b.p.book.toggle(daruma)
                precondition(b.slotID(1) == -1 && b.slotID(2)==Skill.teleport && b.p.valid)
                b.timers(1);b.p.book.toggle(daruma);b.p.bindSkill(seeker,to:1);b.activate(1)
                precondition(b.remaining(seeker)==delay-1)
                b.timers(delay-1);b.activate(1)
                precondition(b.remaining(seeker)==delay)
                let remote=try JSONDecoder().decode(DuelHero.self,from:JSONEncoder().encode(DuelHero(p)))
                precondition(remote.valid && remote.skill(seeker).cooldown==delay)
                for dir in [-1.0,1] {
                    for (front,y,reveal) in [(true,0.0,true),(false,0,false),(true,74,true),(true,150,false)] {
                        let m=DuelMatch(remote,DuelHero(ninja))
                        m.frame.time=2
                        m.frame.players[0].x=DuelMatch.width/2
                        m.frame.players[0].face=dir
                        m.frame.players[1].x=DuelMatch.width/2+(front ? dir:-dir)*(DuelMatch.viewWidth+100)
                        m.frame.players[1].y=y
                        m.input(1,.cast(2))
                        m.frame.players[1].shield=1
                        let foe=m.frame.players[1],mp=m.frame.players[0].mp
                        precondition(foe.hidden && m.frame.protected)
                        m.input(0,.cast(seeker))
                        let after=m.frame.players[1]
                        precondition(after.hidden != reveal && after.hp==foe.hp && after.shield==1 && after.cooldown[2]==foe.cooldown[2])
                        precondition(m.frame.players[0].mp==mp && m.frame.players[0].cooldown[seeker]==delay)
                        let wire=try JSONDecoder().decode(DuelFrame.self,from:JSONEncoder().encode(m.frame))
                        precondition(wire.valid && wire.players[1].hidden==after.hidden && wire.effects.last?.id==seeker)
                        m.input(0,.cast(seeker))
                        precondition(m.frame.effects.count==wire.effects.count)
                    }
                }
            }
        }
        print("PASS Seeker across 4 jobs, 5 ranks, offscreen front/back, tiers, protection, cooldowns and wire data")
    }

    static func catalog() {
        precondition(DiamondPack.all.map(\.amount)==[35,77,116,193,385,578,770,1155,1925,3850])
        precondition(DiamondPack.all.map(\.cents)==[99,199,299,499,999,1499,1999,2999,4999,9999])
        precondition(Set(DiamondPack.all.map(\.productID)).count==10)
        precondition(DiamondItem.allCases.map(\.price)==[300,200,10,99,99,99,99,399,349,1500,1500,1500,1500,999,1])
        var exchange=hero(0)
        precondition(!exchange.buyWithDiamonds(.gold))
        exchange.coins=123
        exchange.eventItems=WalkBag()
        exchange.eventItems!.wallet.purchased=10
        for n in [-1,0,11,Int.max] {
            precondition(!exchange.buyWithDiamonds(.gold,quantity:n))
            precondition(exchange.coins==123 && exchange.walkBag.diamonds==10)
        }
        var full=exchange
        full.coins=WalkLedger.upperBound-10_000
        precondition(full.diamondLimit(.gold)==1 && !full.buyWithDiamonds(.gold,quantity:2))
        precondition(full.buyWithDiamonds(.gold) && full.coins==WalkLedger.upperBound)
        precondition(!full.buyWithDiamonds(.gold) && full.walkBag.diamonds==9)
        precondition(exchange.buyWithDiamonds(.gold,quantity:10) && exchange.coins==100_123)
        precondition(exchange.walkBag.diamonds==0 && exchange.walkBag.wallet.spent==10)
        for item in [DiamondItem.attack,.defense] {
            var buyer=hero(1),funds=WalkBag()
            funds.wallet.purchased=1499
            buyer.eventItems=funds
            precondition(buyer.diamondLimit(item)==0 && !buyer.buyWithDiamonds(item))
            precondition(buyer.walkBag==funds && buyer.stones.available.isEmpty)
            funds.wallet.purchased=3_000
            buyer.eventItems=funds
            precondition(buyer.diamondLimit(item)==2 && buyer.buyWithDiamonds(item,quantity:2,roll:{75}))
            precondition(buyer.walkBag.diamonds==0 && buyer.stones.count(Affix(item.stat!,75).key)==2)
        }
        var p=hero(1)
        precondition(!p.buyWithDiamonds(.pass) && !p.hasSecretPass)
        precondition(p.simulatePack(DiamondPack.all.last!,first:true))
        for (item,stat) in [(DiamondItem.strength,0),(.intellect,2),(.luck,3),(.dexterity,1)] {
            for value in [4,5,15,16] {
                let before=p.walkBag.diamonds,ok=(5...15).contains(value)
                precondition(p.buyWithDiamonds(item,roll:{value})==ok)
                precondition(p.walkBag.diamonds==before-(ok ? 99:0))
                if ok {precondition(p.stones.counts[Affix(stat,value).key]==1)}
            }
        }
        p.stones.add(StonePouch.limit)
        let before=p.walkBag
        precondition(!p.buyWithDiamonds(.ore) && p.walkBag==before)
        for map in [10,20,30,40,50] {
            let b=Battle(p)
            b.load(map,secret:SecretVisit(map:map,regularKills:0,bossSlain:false))
            precondition(!b.inSecret && b.secretEntrance==nil)
        }
        print("PASS catalog, stat types and inclusive endpoints, insufficient funds, storage limits and locked maps")
    }

    static func bulkOrders() {
        var p=hero(0),funds=WalkBag()
        funds.wallet.purchased=9_608
        p.eventItems=funds
        precondition(p.diamondLimit(.cards)==32 && p.diamondLimit(.pass)==1)
        for n in [-1,0,33,Int.max] {
            precondition(!p.buyWithDiamonds(.cards,quantity:n) && p.walkBag==funds)
        }
        precondition(!p.buyWithDiamonds(.pass,quantity:2) && !p.hasSecretPass && p.walkBag==funds)
        precondition(p.buyWithDiamonds(.cards,quantity:8) && p.walkBag.count(.box)==8)
        precondition(p.buyWithDiamonds(.equipment,quantity:6) && p.walkBag.count(.gearBox)==6)
        for item in DiamondItem.allCases where item.stat != nil && item.rolls == 5...15 {
            var rolls=[5,15,5]
            precondition(p.buyWithDiamonds(item,quantity:3,roll:{rolls.removeFirst()}))
            precondition(rolls.isEmpty && p.stones.counts[Affix(item.stat!,5).key]==2)
            precondition(p.stones.counts[Affix(item.stat!,15).key]==1)
        }
        precondition(p.walkBag.diamonds==4820)
        var failed=[7,16]
        let before=p.walkBag,stones=p.stones
        precondition(!p.buyWithDiamonds(.strength,quantity:2,roll:{failed.removeFirst()}))
        precondition(p.walkBag==before && p.stones==stones)
        p.stones.add(StonePouch.limit-1,option:Affix(0,7))
        let nearlyFull=p.stones
        precondition(!p.buyWithDiamonds(.strength,quantity:2,roll:{7}))
        precondition(p.walkBag==before && p.stones==nearlyFull)
        p.stones.add(StonePouch.limit-2)
        precondition(p.diamondLimit(.ore)==2 && !p.buyWithDiamonds(.ore,quantity:3))
        precondition(p.walkBag==before && p.buyWithDiamonds(.ore,quantity:2))
        precondition(p.stones.stones==StonePouch.limit && p.walkBag.diamonds==4800)
        precondition(p.buyWithDiamonds(.equipment,quantity:24) && p.walkBag.diamonds==0 && p.valid)
        print("PASS bulk cost, separate rolls, full storage, atomic rejection, pass limit and exact funds")
    }

    static func shop(_ practice:Bool) {
        let key="DiamondShop."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let s=Saves(d)
        s.write(hero(1));s.write(hero(0))
        if practice {s.beginTrial(hero(0));s.beginTrial(hero(1))}
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),s)
        g.play(0)
        func tap(_ action:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==action})?.bounds else {fatalError("missing \(action) in \(g.b.screen)")}
            g.touch(88,CGPoint(x:r.midX,y:r.midY),true);g.touch(88,nil)
        }
        func bounds() {
            for width in [1067.0,1440,1300] {
                g.w=width;g.render()
                for (i,b) in g.buttons.enumerated() {
                    precondition(b.bounds.minX>=0 && b.bounds.maxX<=g.w)
                    for other in g.buttons.dropFirst(i+1) {
                        let r=b.bounds.intersection(other.bounds)
                        precondition(r.width<=0.5 || r.height<=0.5,"\(b.action) overlaps \(other.action)")
                    }
                }
            }
        }
        tap(.menu(.more));tap(.menu(.skills));tap(.pickSkill(seeker))
        if !practice {snapshot(g,"SeekerSkills")}
        tap(.resume);tap(.menu(.shop));bounds()
        if !practice {snapshot(g,"PotionStore")}
        tap(.openOrder(0));tap(.cancelOrder)
        tap(.diamonds(.page(.items)));bounds()
        tap(.diamonds(.select(.item(.cards))));bounds()
        precondition(!g.buttons.contains{$0.action == .diamonds(.confirm(.item(.cards)))})
        tap(.diamonds(.page(.packs)));tap(.diamonds(.page(.items)))
        tap(.diamonds(.select(.item(.pass))))
        tap(.diamonds(.page(.packs)));bounds()
        if !practice {snapshot(g,"ShopPacks")}
        var wins=0
        g.cues={if $0 == .win {wins+=1}}
        for (i,pack) in DiamondPack.all.enumerated() {
            let before=g.p.walkBag.diamonds
            precondition(g.gemStore.price(pack)==pack.usd)
            tap(.diamonds(.select(.pack(i))))
            if i==0 {
                tap(.diamonds(.cancel))
                precondition(g.gemResult==nil && g.p.walkBag.diamonds==before)
                tap(.diamonds(.select(.pack(i))))
            }
            tap(.diamonds(.confirm(.pack(i))))
            g.act(.diamonds(.confirm(.pack(i))))
            precondition(g.p.walkBag.diamonds==before+pack.base*2 && g.gemResult?.amount==pack.base*2)
            g.act(.resume);g.act(.diamonds(.page(.items)))
            bounds()
            precondition(g.buttons.map(\.action)==[.diamonds(.acknowledge)] && wins==i+1)
            precondition(g.gemMenu.page == .packs && g.b.screen == .shop)
            g.simulate(0.52)
            if !practice && i==9 {
                snapshot(g,"DiamondResult")
                g.words=Language.en.resources(g.paint.root);g.b.p.reduced=true
                g.w=1067;snapshot(g,"DiamondResultEN")
                g.words=Language.th.resources(g.paint.root);g.b.p.reduced=false
            }
            tap(.diamonds(.acknowledge))
            precondition(g.gemResult==nil && g.p.walkBag.diamonds==before+pack.base*2)
        }
        // Fund one of each product, then twelve more of each repeatable item.
        let catalogTotal=DiamondItem.allCases.reduce(0){$0+$1.price}
        let required=catalogTotal+12*(catalogTotal-DiamondItem.pass.price)
        let shortfall=max(0,required-g.p.walkBag.diamonds)
        let packSize=DiamondPack.all[9].amount
        for _ in 0..<((shortfall+packSize-1)/packSize) {
            tap(.diamonds(.select(.pack(9))))
            tap(.diamonds(.confirm(.pack(9))))
            tap(.diamonds(.acknowledge))
        }
        let total=g.p.walkBag.diamonds
        tap(.diamonds(.page(.items)))
        if !practice {
            snapshot(g,"GemStore")
            g.language = .en;g.words=Language.en.resources(g.paint.root)
            snapshot(g,"GemStoreEN")
            g.language = .th;g.words=Language.th.resources(g.paint.root)
        }
        for item in DiamondItem.allCases {
            let before=g.p.walkBag.diamonds,goldBefore=g.p.coins
            tap(.diamonds(.select(.item(item))))
            precondition(g.gemMenu.quantity==1)
            if item == .pass {
                if !practice {snapshot(g,"SecretMapPass")}
                g.act(.diamonds(.quantity(.pass,2)));g.render()
                precondition(g.gemMenu.quantity==1 && g.buttons.count==2)
            } else {
                tap(.diamonds(.quantity(item,11)));bounds()
                tap(.diamonds(.quantity(item,10)))
                tap(.diamonds(.quantity(item,g.p.diamondLimit(item))))
                precondition(g.gemMenu.quantity==g.p.diamondLimit(item) && g.p.walkBag.diamonds==before)
                tap(.diamonds(.cancel))
                precondition(g.gemMenu.quantity==1 && g.p.walkBag.diamonds==before)
                tap(.diamonds(.select(.item(item))))
            }
            if !practice && item == .strength {snapshot(g,"GemOption")}
            tap(.diamonds(.confirm(.item(item))))
            g.act(.diamonds(.confirm(.item(item))))
            precondition(g.gemResult==nil && g.p.walkBag.diamonds==before-item.price,"failed \(item)")
            guard let result=g.purchaseResult else {fatalError("Missing item result")}
            precondition(result.item == .shop(item) && result.count==1 && result.cost==item.price)
            precondition(result.balance==before-item.price && result.currency == .diamonds)
            precondition(g.p.coins==goldBefore+(item == .gold ? 10_000:0))
            if let stat=item.stat {
                let roll=result.rolls.first!
                precondition(roll.count==1 && roll.option.stat==stat && g.p.stones.count(roll.option.key)==1)
            }
            g.act(.resume);g.act(.diamonds(.page(.packs)));bounds()
            precondition(g.buttons.map(\.action)==[.diamonds(.acknowledge)] && g.gemMenu.page == .items)
            if !practice && [.strength,.pass,.warp,.gold].contains(item) {snapshot(g,"Receipt-\(item)")}
            tap(.diamonds(.acknowledge))
            precondition(!g.showingReceipt)
        }
        precondition(g.p.walkBag.diamonds==total-catalogTotal && g.p.hasSecretPass && g.p.stones.stones==1)
        precondition(g.b.secretEntrance != nil && !d.bool(forKey:"shop.secret.v1"))
        g.render();precondition(!g.buttons.contains{$0.action == .diamonds(.select(.item(.pass)))})
        var restored=Saves(d).load(0)!
        precondition(restored.walkBag==g.p.walkBag && restored.stones==g.p.stones)
        precondition(restored.walkBag.count(.box)==1 && restored.walkBag.count(.gearBox)==1)
        precondition(restored.useReward(.box) != nil && restored.useReward(.gearBox) != nil)
        precondition(restored.useReward(.box)==nil && restored.useReward(.gearBox)==nil && restored.valid)
        tap(.resume);tap(.menu(.bag));tap(.category(true))
        for item in [WalkPrize.box,.gearBox] {
            tap(.activity(.select(item)));tap(.activity(.confirm(item)))
            precondition(Saves(d).load(0)?.walkBag.count(item)==0)
            tap(item == .box ? .closeCard:.activity(.cancel))
        }
        precondition(g.p.bag.count==1 && g.p.valid)
        tap(.resume);tap(.menu(.shop));tap(.diamonds(.page(.items)))
        for item in DiamondItem.allCases where item != .pass {
            let prior=g.p
            tap(.diamonds(.select(.item(item))))
            tap(.diamonds(.quantity(item,11)));tap(.diamonds(.quantity(item,12)));bounds()
            if !practice && item == .gold {snapshot(g,"GoldExchange")}
            if !practice && item == .equipment {
                snapshot(g,"GemBulkTH")
                g.w=1067;g.words=Language.en.resources(g.paint.root)
                snapshot(g,"GemBulkEN");g.words=Language.th.resources(g.paint.root)
            }
            tap(.diamonds(.confirm(.item(item))))
            g.act(.diamonds(.confirm(.item(item))))
            let saved=Saves(d).load(0)!
            precondition(saved.walkBag.diamonds==prior.walkBag.diamonds-12*item.price)
            precondition(saved.stones==g.p.stones && saved.walkBag==g.p.walkBag)
            let result=g.purchaseResult!
            precondition(result.item == .shop(item) && result.count==12 && result.cost==12*item.price)
            if let stat=item.stat {
                precondition(result.rolls.reduce(0){$0+$1.count}==12)
                var pouch=prior.stones
                for roll in result.rolls {
                    precondition(roll.option.stat==stat && item.rolls.contains(roll.option.value))
                    pouch.add(roll.count,option:roll.option)
                }
                precondition(pouch==saved.stones)
            }
            tap(.diamonds(.acknowledge))
            switch item {
            case .cards:precondition(saved.walkBag.count(.box)==12)
            case .equipment:precondition(saved.walkBag.count(.gearBox)==12)
            case .gold:precondition(saved.coins==prior.coins+120_000 && saved.coins==g.p.coins)
            case .petBox:precondition(saved.kennel.boxes==13)
            case .ore:precondition(saved.stones.stones==13)
            case .warp:precondition(g.b.warpAllowed())
            case .chisel,.tin:precondition(saved.stones[item.tool!]==prior.stones[item.tool!]+12)
            default:precondition(saved.stones.available.reduce(0){$0+saved.stones.count($1)}==prior.stones.available.reduce(0){$0+prior.stones.count($1)}+12)
            }
        }
        for job in 0...3 {
            var other=Saves(d).loadOrCreate(job)
            precondition(other.hasSecretPass && !other.buyWithDiamonds(.pass))
            other.highest=50
            let b=Battle(other)
            for map in [10,20,30,40,50] {b.load(map);precondition(b.secretEntrance != nil)}
        }
        print("PASS shop, free packs, inventory, double taps, saves, shared debug pass, practice \(practice)")
    }

    static func firstTopUp() throws {
        let key="FirstPack."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let s=Saves(d),root=URL(fileURLWithPath:"Art",isDirectory:true)
        let starter=DiamondPack.starter,regular=DiamondPack.all[1]
        precondition(starter.productID=="com.nuizoro.sweetbrainstory.firsttopup" && starter.usd=="$0.99")
        precondition(Set(DiamondPack.products.map(\.productID)).count==11)
        precondition(starter.payout(first:true)==35 && regular.payout(first:true)==140 && regular.amount==77)
        func verify(_ p:Profile) {
            let items=p.bag.prefix(12)
            precondition(items.count==12 && Set(items.map(\.id)).count==12)
            for (piece,preview) in zip(items,StarterOffer.preview) {
                let high=Gear.loot(level:piece.level,slot:piece.slot,starred:true,bossID:nil){$0-1}
                var base=piece;base.upgrade=nil
                precondition(base.detailRows.map(\.base)==high.detailRows.map(\.base))
                precondition(base.detailRows.map(\.name)==high.detailRows.map(\.name))
                precondition(piece.id != preview.id && piece.detailRows.map(\.caption)==preview.detailRows.map(\.caption))
                precondition(piece.score==preview.score && piece.name(for:p.job)==preview.name(for:p.job))
            }
            for level in [10,20] {
                precondition(items.filter{$0.level==level && $0.starred && $0.plus==5}.map(\.slot)==Array(0...5))
            }
        }
        s.write(hero(0));s.write(hero(1))
        let g=Game(root,s)
        g.play(1);g.w=1280;g.words=Language.th.resources(g.paint.root)
        func tap(_ action:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==action})?.bounds else {fatalError("missing \(action)")}
            g.touch(88,CGPoint(x:r.midX,y:r.midY),true);g.touch(88,nil)
        }
        // The field and the offer use the same fixed rays, even with Reduce Motion.
        let clock=g.b.clock,reduced=g.b.p.reduced
        for quiet in [false,true] {
            g.b.p.reduced=quiet
            var widths=[Double]()
            for time in [0.0,0.6] {
                g.b.clock=time
                g.draw={ink,_,bounds,angle,_,_,_ in
                    guard case .flare(let key,_)=ink else {return}
                    precondition(key != "sigil")
                    if key=="giftRays" {
                        precondition(angle==0 && bounds.width<=51*1.5)
                        widths.append(bounds.width)
                    }
                }
                g.starterShortcut(200,240);g.draw=nil
            }
            precondition(widths.count==2 && (widths[0]==widths[1])==quiet)
        }
        g.b.clock=clock;g.b.p.reduced=reduced;g.clear()
        snapshot(g,"FirstIcon")
        tap(.diamonds(.select(.starter)))
        snapshot(g,"FirstTopUp")
        precondition(g.gemStore.price(.starter)=="$0.99" && starter.productID != DiamondPack.all[0].productID)
        precondition(!g.buttons.contains{$0.action == .diamonds(.confirm(.starter))})
        g.act(.diamonds(.confirm(.starter)));g.gemStore.purchase(.starter)
        precondition(g.p.walkBag.diamonds==0 && g.p.bag.isEmpty && s.firstPurchase(.starter,job:0))
        let buyRect=g.buttons.first{$0.action == .diamonds(.reviewStarter)}!.bounds
        tap(.diamonds(.reviewStarter))
        snapshot(g,"ConfirmFirstTopUp")
        let confirmRect=g.buttons.first{$0.action == .diamonds(.confirm(.starter))}!.bounds
        precondition(!buyRect.intersects(confirmRect))
        precondition(g.buttons.map(\.action)==[.diamonds(.cancel),.diamonds(.confirm(.starter))])
        precondition(g.gemMenu.starterReview?.job==1 && g.gemMenu.starterReview?.price=="$0.99")
        g.touch(88,CGPoint(x:buyRect.midX,y:buyRect.midY),true);g.touch(88,nil)
        g.act(.diamonds(.reviewStarter));g.act(.diamonds(.previewGear(3)))
        precondition(g.gemMenu.gearIndex==nil && g.gemMenu.starterReview != nil && g.gemResult==nil)
        tap(.diamonds(.cancel))
        precondition(g.b.screen == .shop && g.gemMenu.order == .starter && g.gemMenu.starterReview==nil)
        g.act(.diamonds(.confirm(.starter)));g.gemStore.purchase(.starter)
        precondition(g.p.walkBag.diamonds==0 && g.p.bag.isEmpty && s.firstPurchase(.starter,job:0))
        tap(.diamonds(.reviewStarter));g.gemMenu.starterReview=(1,"old price")
        g.act(.diamonds(.confirm(.starter)))
        precondition(g.gemMenu.starterReview==nil && g.p.walkBag.diamonds==0 && s.firstPurchase(.starter,job:0))
        g.act(.diamonds(.previewGear(12)))
        precondition(g.gemMenu.gearIndex==nil)
        for i in StarterOffer.preview.indices {
            tap(.diamonds(.previewGear(i)))
            g.render()
            precondition(g.gemMenu.gearIndex==i && g.gemMenu.order == .starter)
            precondition(!g.buttons.contains{$0.action == .diamonds(.confirm(.starter))})
            g.act(.diamonds(.confirm(.starter)));g.gemStore.purchase(.starter)
            precondition(g.p.bag.isEmpty && g.p.walkBag.diamonds==0 && s.firstPurchase(.starter,job:0))
            if i==6 {snapshot(g,"FirstWeapon")}
            if i==10 {snapshot(g,"FirstGearStats")}
            for (n,button) in g.buttons.enumerated() {
                precondition(button.bounds.minX>=0 && button.bounds.maxX<=g.w)
                for other in g.buttons.dropFirst(n+1) {
                    precondition(!button.bounds.intersects(other.bounds))
                }
            }
        }
        tap(.diamonds(.cancel))
        precondition(g.b.screen == .shop && g.gemMenu.gearIndex==nil)
        g.w=1067;g.words=Language.en.resources(g.paint.root);snapshot(g,"FirstEN")
        tap(.diamonds(.reviewStarter));snapshot(g,"ConfirmFirstTopUpEN")
        g.act(.resume);precondition(g.gemMenu.starterReview==nil && g.b.screen == .shop)
        tap(.diamonds(.previewGear(11)));snapshot(g,"FirstGearStatsEN")
        g.act(.resume);precondition(g.b.screen == .shop && g.gemMenu.gearIndex==nil)
        tap(.diamonds(.cancel))
        precondition(g.b.screen == .field && g.p.bag.isEmpty)
        g.words=Language.th.resources(g.paint.root)
        g.b.p.bag=(0..<(Profile.bagLimit-11)).map{_ in Gear(slot:0,level:1,rarity:0)}
        tap(.diamonds(.select(.starter)));g.render()
        precondition(!g.buttons.contains{$0.action == .diamonds(.reviewStarter)})
        g.act(.diamonds(.reviewStarter));g.act(.diamonds(.confirm(.starter)))
        precondition(g.gemMenu.starterReview==nil && g.p.walkBag.diamonds==0 && s.firstPurchase(.starter,job:0))
        tap(.diamonds(.previewGear(4)));tap(.diamonds(.cancel))
        g.b.p.bag.removeLast()
        tap(.diamonds(.reviewStarter))
        precondition(g.gemResult==nil && g.p.walkBag.diamonds==0 && s.firstPurchase(.starter,job:0))
        tap(.diamonds(.confirm(.starter)));g.act(.diamonds(.confirm(.starter)))
        verify(g.p)
        verify(s.load(1)!)
        var early=g.p
        var old=Gear.loot(level:10,slot:0,starred:true,bossID:nil){$0/2}
        old.id=early.bag[0].id;old.upgrade=Upgrade(rank:7);old.protected=true
        early.bag[0]=old
        precondition(early.equip(0))
        let unrelated=early.bag
        early.refreshStarterTrial()
        precondition(early.bag==unrelated)
        let weapon=early.worn.first{$0.id==old.id}!
        precondition(weapon.isProtected && weapon.plus==7 && weapon.atk>old.atk)
        precondition(g.p.walkBag.diamonds==35 && g.p.bag.count==Profile.bagLimit && g.gemResult?.starter==true)
        g.render();g.simulate(0.5);snapshot(g,"FirstReceipt")
        tap(.diamonds(.acknowledge))
        precondition(!Saves(d).firstPurchase(.starter,job:0) && s.firstPurchase(regular,job:0))
        precondition(CloudSave(s).heroes[1]?.bag.count==Profile.bagLimit-12 && CloudSave(s).valid)
        g.play(0);g.render()
        precondition(!g.buttons.contains{$0.action == .diamonds(.select(.starter))})
        tap(.menu(.shop));tap(.diamonds(.page(.packs)))
        snapshot(g,"FirstDouble")
        tap(.diamonds(.select(.pack(1))));snapshot(g,"FirstConfirm")
        tap(.diamonds(.confirm(.pack(1))));tap(.diamonds(.acknowledge))
        precondition(g.p.walkBag.diamonds==140 && !Saves(d).firstPurchase(regular,job:1))
        snapshot(g,"FirstRepeat")
        for job in 0...3 {
            let account=try CloudSave.open(UUID().uuidString),other=(job+1)%4
            defer {CloudSave.erase(account)}
            var prior=hero(job);var bag=prior.walkBag;bag.wallet.transactions=[73];prior.eventItems=bag
            account.write(prior);account.write(hero(other))
            let game=Game(root,account),token=account.paymentToken(job)
            game.play(other)
            precondition(game.creditPack(regular.productID,transaction:73,token:token,quantity:1))
            precondition(account.firstPurchase(regular,job:job))
            precondition(game.creditPack(regular.productID,transaction:74,token:token,quantity:1))
            precondition(!game.creditPack(starter.productID,transaction:75,token:token,quantity:2))
            precondition(game.creditPack(starter.productID,transaction:UInt64.max,token:token,quantity:1))
            precondition(game.creditPack(starter.productID,transaction:UInt64.max,token:token,quantity:1))
            precondition(game.p.walkBag.diamonds==0 && game.p.bag.isEmpty)
            let raw=try CloudSave(account).encode()
            let target=try CloudSave.open(UUID().uuidString)
            defer {CloudSave.erase(target)}
            let restored=try CloudSave.restore(raw,to:target,revision:1)
            let buyer=restored.load(job)!
            verify(buyer)
            precondition(buyer.walkBag.diamonds==175 && buyer.bag.count==12)
            let replay=Game(root,restored),second=restored.paymentToken(other)
            replay.play(other)
            precondition(!restored.firstPurchase(starter,job:other) && restored.firstPurchase(DiamondPack.all[0],job:other))
            precondition(!replay.creditPack(starter.productID,transaction:76,token:second,quantity:1))
            precondition(replay.creditPack(regular.productID,transaction:77,token:second,quantity:1))
            precondition(replay.p.walkBag.diamonds==77 && replay.p.bag.isEmpty)
        }
        print("PASS first top-up, inspect all 12 max-stat starred +5 pieces, all four jobs, 140 then 77, old saves, restore and replay")
    }

    static func delivery() {
        let key="DiamondStore."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let s=Saves(d),root=URL(fileURLWithPath:"Art",isDirectory:true)
        s.write(hero(0));s.write(hero(1))
        let g=Game(root,s),token=s.paymentToken(0),id=DiamondPack.all[4].productID
        g.play(1)
        precondition(!g.creditPack("unknown",transaction:11,token:token,quantity:1))
        precondition(!g.creditPack(id,transaction:11,token:UUID(),quantity:1))
        precondition(!g.creditPack(id,transaction:11,token:token,quantity:0))
        precondition(g.creditPack(id,transaction:11,token:token,quantity:2))
        precondition(s.load(0)!.walkBag.diamonds==1085 && g.p.walkBag.diamonds==0 && d.integer(forKey:"lastHero")==1)
        precondition(g.gemResult==nil)
        let next=Game(root,Saves(d))
        next.play(0)
        precondition(next.gemResult?.amount==1085)
        let age=next.b.age
        next.render();next.simulate(2)
        precondition(next.b.age>age && next.buttons.map(\.action)==[.diamonds(.acknowledge)])
        next.act(.diamonds(.acknowledge))
        precondition(next.creditPack(id,transaction:11,token:token,quantity:2) && next.p.walkBag.diamonds==1085)
        precondition(next.gemResult==nil)
        next.act(.duel(.open))
        precondition(next.creditPack(id,transaction:12,token:token,quantity:1) && next.p.walkBag.diamonds==1470)
        precondition(!next.showingDiamondResult)
        next.act(.duel(.back))
        precondition(next.showingDiamondResult && next.gemResult?.amount==385)
        next.act(.diamonds(.acknowledge))
        let restart=Game(root,Saves(d))
        restart.play(0)
        precondition(restart.gemResult==nil && restart.p.walkBag.diamonds==1470)
        var p=next.p
        precondition(p.buyWithDiamonds(.pass) && !p.buyWithDiamonds(.pass) && p.walkBag.diamonds==1071)
        s.write(p)
        d.removeObject(forKey:"shop.secret.v1")
        precondition(Saves(d).load(1)!.hasSecretPass && Saves(d).loadOrCreate(3).hasSecretPass)
        print("PASS simulated verified-delivery handler, recipient, duplicate replay and pass recovery")
    }
    static func rollReceipts() {
        let key="Receipt."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let s=Saves(d),g=Game(URL(fileURLWithPath:"Art",isDirectory:true),s)
        var p=hero(0),bag=p.walkBag
        bag.wallet.purchased=9999*99;p.eventItems=bag
        p.stones.add(12,option:Affix(2,15))
        s.write(p);g.play(0);g.act(.menu(.shop));g.act(.diamonds(.page(.items)))
        let before=p.stones
        var n=0
        precondition(p.buyWithDiamonds(.intellect,quantity:9999){defer {n+=1};return 5+n%11})
        let groups=PurchaseResult.breakdown(2,from:before,to:p.stones)
        precondition(groups.count==11 && groups.allSatisfy{$0.count==909} && groups.first?.option==Affix(2,15))
        s.write(p);g.b.p=p
        g.presentPurchase(PurchaseResult(item:.shop(.intellect),count:9999,currency:.diamonds,cost:n*99,
            balance:0,detail:g.tr("receipt.rolls"),started:0,rolls:groups))
        g.w=1067;g.b.p.reduced=true;snapshot(g,"ReceiptMax")
        g.b.p.reduced=false
        let token=s.paymentToken(0),pack=DiamondPack.all[0]
        precondition(g.creditPack(pack.productID,transaction:974,token:token,quantity:1))
        precondition(g.purchaseResult?.rolls==groups && !g.showingDiamondResult)
        g.act(.diamonds(.acknowledge))
        precondition(g.purchaseResult==nil && g.showingDiamondResult)
        g.act(.diamonds(.acknowledge))
        precondition(!g.showingReceipt && g.p.walkBag.diamonds==pack.base*2 && g.p.stones==p.stones)
        print("PASS receipt for 9999 stones, eleven grouped values, concurrent pack credit and no repeated grant")
    }

    static func warpPass() {
        let key="Astra137."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let store=Saves(d,accountID:UUID().uuidString)
        var seconds=0.0
        let base=1_900_000_000.0,period=Saves.warpPeriod
        store.bossClock=BossClock(signedIn:true,elapsed:{seconds})
        store.bossClock.accept(base)
        store.accountWarpUntil=base+period
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        var p=hero(0),bag=p.walkBag
        bag.wallet.purchased=2443;p.eventItems=bag
        store.write(p);store.write(hero(1));g.play(0)
        precondition(period==2592000 && g.b.warpAllowed() && g.p.diamondLimit(.warp)==7)
        precondition(!p.buyWithDiamonds(.warp) && p.walkBag.diamonds==2443)
        g.b.load(1,visit:CampVisit(origin:1,viaGate:true))
        g.b.load(4);g.b.load(3)
        g.act(.menu(.atlas));g.act(.map(4));g.render()
        precondition(g.buttons.contains{$0.action == .travel} && g.buttons.contains{$0.action == .travelCamp(0)})
        seconds=period
        g.act(.travel);g.act(.travelCamp(0))
        precondition(g.b.stage.id==3 && g.b.screen == .atlas && !g.b.warpAllowed())
        snapshot(g,"AtlasExpired")
        precondition(!g.buttons.contains{$0.action == .travel || $0.action == .travelCamp(0)})
        g.act(.diamonds(.offerWarp));snapshot(g,"WarpExpired")
        precondition(g.b.screen == .shop && g.gemMenu.order == .item(.warp))
        var requests=0
        var complete:((Int?)->Void)?
        g.orderWarp={job,count,reply in
            precondition(job==0 && (1...7).contains(count))
            requests+=1;complete=reply
        }
        let submit=Action.diamonds(.confirm(.item(.warp)))
        g.act(submit);g.act(submit);g.act(.resume)
        precondition(g.warpBuying && requests==1 && g.p.walkBag.diamonds==2443 && g.b.screen == .shop)
        complete?(nil)
        precondition(!g.showingReceipt)
        precondition(!g.warpBuying && g.p.walkBag.diamonds==2443 && !g.b.warpAllowed())
        g.act(.diamonds(.select(.item(.warp))));g.act(.diamonds(.quantity(.warp,8)))
        precondition(g.gemMenu.quantity==1)
        g.act(.diamonds(.quantity(.warp,2)));snapshot(g,"WarpBuy")
        g.act(submit)
        precondition(requests==2 && g.warpBuying)
        store.accountWarpUntil=base+seconds+2*period
        complete?(698)
        precondition(g.purchaseResult?.count==2 && g.purchaseResult?.cost==698)
        g.act(.diamonds(.acknowledge))
        precondition(g.b.warpAllowed() && store.warpRemaining(0)==2*period && g.p.walkBag.diamonds==1745)
        g.act(.resume);precondition(g.b.screen == .atlas && g.location==4)
        g.act(.travel);precondition(g.b.stage.id==4 && g.b.screen == .field)
        seconds+=86400
        g.play(1)
        precondition(g.b.warpAllowed() && store.warpRemaining(1)==59*86400 && g.p.walkBag.diamonds==0)
        g.play(0);g.act(.menu(.shop));g.act(.diamonds(.page(.items)))
        g.act(.diamonds(.select(.item(.warp))));g.act(.diamonds(.quantity(.warp,5)))
        g.act(submit)
        store.accountWarpUntil!+=5*period;complete?(2443)
        precondition(g.p.walkBag.diamonds==0 && store.warpRemaining(2)==209*86400)
        g.play(3);precondition(g.b.warpAllowed())
        precondition(store.realHero(0)?.walkBag.wallet.spent==2443 && store.realHero(1)?.walkBag.wallet.spent==0)
        seconds+=209*86400
        precondition(!g.b.warpAllowed())
        precondition(g.warpStatus==g.tr("warp.expired"))
        let freshKey="Guest216."+UUID().uuidString,guestDefaults=UserDefaults(suiteName:freshKey)!
        defer {guestDefaults.removePersistentDomain(forName:freshKey)}
        func guestGame()->Game {
            let local=Saves(guestDefaults)
            local.bossClock=BossClock(signedIn:false,elapsed:{0})
            local.bossClock.accept(base)
            return Game(URL(fileURLWithPath:"Art",isDirectory:true),local)
        }
        let guest=guestGame()
        guest.play(0)
        precondition(!guest.b.warpAllowed() && guest.warpStatus==guest.tr("warp.none"))
        let returning=guestGame()
        returning.play(1)
        precondition(!returning.b.warpAllowed() && guestDefaults.object(forKey:"shop.warp.guest")==nil)
        var funded=hero(0),wallet=funded.walkBag
        wallet.wallet.purchased=349;funded.eventItems=wallet
        returning.saves.write(funded);returning.play(0)
        returning.act(.menu(.shop));returning.act(.diamonds(.page(.items)))
        returning.act(.diamonds(.select(.item(.warp))));returning.act(submit)
        precondition(returning.saves.warpEnd(0)==base+period && returning.p.walkBag.diamonds==0)
        let again=guestGame()
        again.play(1)
        precondition(again.b.warpAllowed() && again.saves.warpEnd(1)==base+period && !g.b.warpAllowed())
        print("PASS New guest has no pass, one purchase grants exactly 30 days and survives restart")
        print("PASS Warp Pass deadline, blocked map/camp, purchase failure, double tap, balance, extension and shared ID")
    }
    static func main() throws {
        try firstTopUp();rollReceipts();warpPass()
        try detection();catalog();bulkOrders();shop(false);shop(true);delivery()
    }
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.4) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render();game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
