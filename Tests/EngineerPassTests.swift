#if DEBUG
import Foundation
import CoreGraphics

@main struct EngineerPassTests {
    static func main() throws {
        let key="Pass175."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let store=Saves(d,accountID:UUID().uuidString)
        let clock=1_900_000_000.0
        var elapsed=0.0
        store.bossClock=BossClock(signedIn:true,elapsed:{elapsed})
        store.bossClock.accept(clock)
        store.accountWarpUntil=clock+86400
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        func tap(_ a:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==a})?.bounds else {fatalError("missing \(a) in \(g.b.screen)")}
            for other in g.buttons where other.action != a {
                let overlap=r.intersection(other.bounds)
                precondition(overlap.width<=0.5 || overlap.height<=0.5,"\(a) overlaps \(other.action)")
            }
            g.touch(7,CGPoint(x:r.midX,y:r.midY),true);g.touch(7,nil)
        }
        for job in 0..<4 {
            var h=Profile(job:job)
            h.coins=4_000_000;h.lessons=LessonRecord(muted:true)
            store.write(h)
        }
        let old=try JSONDecoder().decode(EngineerWatch.self,from:Data(#"{"day":20210,"count":0,"stacks":0,"remaining":0}"#.utf8))
        precondition(old.valid && old.boughtToday==1)
        for job in [0,0,1] {
            g.play(job)
            tap(.menu(.shop));let before=g.p.coins
            tap(.watch(.offer));tap(.watch(.buy))
            precondition(g.purchaseResult?.cost==700 && g.p.coins==before-700)
            tap(.diamonds(.acknowledge))
        }
        precondition(Saves(d).watchPurchases(for:3).count==3)
        g.play(3)
        tap(.menu(.shop));g.render()
        precondition(!g.buttons.contains{$0.action == .watch(.offer)})
        for id in 0...9 {
            let base=Supply.cost(id),price=base*7/10
            precondition(EngineerPass.price(base,active:true)==price)
            precondition(EngineerPass.price(base,active:false)==base)
            var h=Profile(job:0);h.coins=price*2
            precondition(h.buyLimit(id,pass:true)==2 && !h.purchase(id,3,pass:true))
            precondition(h.purchase(id,2,pass:true) && h.coins==0)
        }
        tap(.openOrder(8));tap(.quantity(2));tap(.purchase(8))
        precondition(g.purchaseResult?.cost==3_500_000 && g.p.coins==500_000)
        tap(.diamonds(.acknowledge));tap(.resume)
        let oldRules=LiveRules.current
        defer {LiveRules.current=oldRules}
        for kind in [LootKind.gear,.bossGear] {LiveRules.current.drops[kind.rawValue]=100}
        precondition(g.b.dropLabel(.gear)=="1.3%" && g.b.dropLabel(.bossStar)=="0.325%")
        precondition(g.b.dropLabel(.bossCard)=="0.01%" && g.b.dropLabel(.fashion)=="2%")
        for boss in [nil,25,26,27,28,29] {
            for slot in 0..<6 {
                func roll(_ n:Int)->Gear? {Gear.drop(level:20,bossID:boss,roll:n,slot:slot,pass:true,draw:{_ in 0})}
                precondition(roll(324)?.starred==true && roll(325)?.starred==false && roll(1624) != nil && roll(1625)==nil)
            }
        }
        let enemy=Foe(0,2,100,0,0),coins=g.p.coins
        precondition(enemy.goldReward==10)
        g.b.reward(enemy,persist:false)
        precondition(g.p.coins==coins+30)
        elapsed=86400
        precondition(!g.b.warpAllowed() && g.b.lootGold(enemy)==10 && g.b.dropLabel(.gear)=="1%")
        tap(.menu(.shop));tap(.watch(.offer));tap(.watch(.buy))
        precondition(g.purchaseResult?.cost==1000)
        tap(.diamonds(.acknowledge));g.render()
        precondition(!g.buttons.contains{$0.action == .watch(.offer)})
        tap(.resume)
        print("PASS 7 benefits, 3 watches across jobs, day rollover and expiration")
        var gear=Gear(slot:0,level:1,rarity:0)
        let extra=Gear(slot:0,level:1,rarity:0)
        var upgraded=Gear(slot:0,level:1,rarity:0,upgrade:Upgrade(rank:5,locked:true))
        g.b.p.bag=[gear,extra,upgraded];store.write(g.p)
        tap(.menu(.bag));tap(.gear(0));tap(.smith(.protect(gear.id,true)))
        gear=g.p.bag[0]
        precondition(gear.isProtected && !gear.locked && store.load(3)?.bag[0].isProtected==true)
        precondition(!DropSale(scope:.always).sells(gear,hunting:true))
        let before=g.p.coins
        g.act(.sell);g.b.p.sell(0);g.act(.smith(.sell(gear.id)))
        precondition(g.p.coins==before && g.p.bag.count==3 && g.workshop==nil)
        precondition(g.p.donors(upgraded)==[extra])
        precondition(g.b.p.smith(upgraded,.repair([gear.id,extra.id]))==nil)
        tap(.detailsClose);tap(.gear(2));tap(.smith(.protect(upgraded.id,true)))
        upgraded=g.p.bag[2]
        precondition(upgraded.locked && upgraded.isProtected)
        var badge=false
        g.draw={k,_,r,_,_,_,_ in
            if k == .glyph("lock.fill",g.gold) && r.midX>300 && r.midY<300 {badge=true}
        }
        g.gearCell(upgraded,300,300,98,88);g.draw=nil
        precondition(badge)
        g.render()
        precondition(!g.buttons.contains{$0.action == .smith(.dismantle(upgraded.id))})
        g.act(.smith(.dismantle(upgraded.id)));precondition(g.workshop==nil)
        precondition(g.b.p.dismantle(upgraded)==nil)
        tap(.detailsClose)
        for a in [SaleAction.open,.filter(2),.all,.review,.confirm] {g.sellBatch(a)}
        precondition(g.p.bag==[gear,upgraded] && g.p.coins==before+extra.sale)
        tap(.gear(0));tap(.equip);tap(.off(0));tap(.smith(.protect(gear.id,false)))
        precondition(g.p.item(gear.id)?.isProtected==false)
        tap(.detailsClose);tap(.gear(1));tap(.smith(.protect(upgraded.id,false)))
        precondition(!g.p.bag[1].isProtected && g.p.bag[1].locked && g.p.canDismantle(g.p.bag[1]))
        print("PASS lock persistence, equip, unlock, repair, sell, bulk, AUTO and dismantle")
    }
}
#endif
