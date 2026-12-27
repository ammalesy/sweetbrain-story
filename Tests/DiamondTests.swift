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
        precondition(DiamondItem.allCases.map(\.price)==[15,15,5,35,35,35,35,399])
        var p=hero(1)
        precondition(!p.buyWithDiamonds(.pass) && !p.hasSecretPass)
        precondition(p.simulatePack(DiamondPack.all.last!))
        for (item,stat) in [(DiamondItem.strength,0),(.intellect,2),(.luck,3),(.dexterity,1)] {
            for value in [4,5,15,16] {
                let before=p.walkBag.diamonds,ok=(5...15).contains(value)
                precondition(p.buyWithDiamonds(item,roll:{value})==ok)
                precondition(p.walkBag.diamonds==before-(ok ? 35:0))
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
        funds.wallet.purchased=1_000
        p.eventItems=funds
        precondition(p.diamondLimit(.cards)==66 && p.diamondLimit(.pass)==1)
        for n in [-1,0,67,Int.max] {
            precondition(!p.buyWithDiamonds(.cards,quantity:n) && p.walkBag==funds)
        }
        precondition(!p.buyWithDiamonds(.pass,quantity:2) && !p.hasSecretPass && p.walkBag==funds)
        precondition(p.buyWithDiamonds(.cards,quantity:8) && p.walkBag.count(.box)==8)
        precondition(p.buyWithDiamonds(.equipment,quantity:6) && p.walkBag.count(.gearBox)==6)
        for item in DiamondItem.allCases where item.stat != nil {
            var rolls=[5,15,5]
            precondition(p.buyWithDiamonds(item,quantity:3,roll:{rolls.removeFirst()}))
            precondition(rolls.isEmpty && p.stones.counts[Affix(item.stat!,5).key]==2)
            precondition(p.stones.counts[Affix(item.stat!,15).key]==1)
        }
        precondition(p.walkBag.diamonds==370)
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
        precondition(p.stones.stones==StonePouch.limit && p.walkBag.diamonds==360)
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
        tap(.menu(.skills));tap(.pickSkill(seeker))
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
            precondition(g.p.walkBag.diamonds==before+pack.amount && g.gemResult?.amount==pack.amount)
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
            precondition(g.gemResult==nil && g.p.walkBag.diamonds==before+pack.amount)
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
            let before=g.p.walkBag.diamonds
            tap(.diamonds(.select(.item(item))))
            precondition(g.gemMenu.quantity==1)
            if item == .pass {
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
        }
        precondition(g.p.walkBag.diamonds==total-574 && g.p.hasSecretPass && g.p.stones.stones==1)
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
            switch item {
            case .cards:precondition(saved.walkBag.count(.box)==12)
            case .equipment:precondition(saved.walkBag.count(.gearBox)==12)
            case .ore:precondition(saved.stones.stones==13)
            default:precondition(saved.stones.counts.reduce(0,+)==prior.stones.counts.reduce(0,+)+12)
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
        precondition(s.load(0)!.walkBag.diamonds==770 && g.p.walkBag.diamonds==0 && d.integer(forKey:"lastHero")==1)
        precondition(g.gemResult==nil)
        let next=Game(root,Saves(d))
        next.play(0)
        precondition(next.gemResult?.amount==770)
        let age=next.b.age
        next.render();next.simulate(2)
        precondition(next.b.age==age && next.buttons.map(\.action)==[.diamonds(.acknowledge)])
        next.act(.diamonds(.acknowledge))
        precondition(next.creditPack(id,transaction:11,token:token,quantity:2) && next.p.walkBag.diamonds==770)
        precondition(next.gemResult==nil)
        next.act(.duel(.open))
        precondition(next.creditPack(id,transaction:12,token:token,quantity:1) && next.p.walkBag.diamonds==1155)
        precondition(!next.showingDiamondResult)
        next.act(.duel(.back))
        precondition(next.showingDiamondResult && next.gemResult?.amount==385)
        next.act(.diamonds(.acknowledge))
        let restart=Game(root,Saves(d))
        restart.play(0)
        precondition(restart.gemResult==nil && restart.p.walkBag.diamonds==1155)
        var p=next.p
        precondition(p.buyWithDiamonds(.pass) && !p.buyWithDiamonds(.pass) && p.walkBag.diamonds==756)
        s.write(p)
        d.removeObject(forKey:"shop.secret.v1")
        precondition(Saves(d).load(1)!.hasSecretPass && Saves(d).loadOrCreate(3).hasSecretPass)
        print("PASS simulated verified-delivery handler, recipient, duplicate replay and pass recovery")
    }
    static func main() throws {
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
