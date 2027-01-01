#if DEBUG
import Foundation
import CoreGraphics
import ImageIO

@main struct ForgeTests {
    static func royalBonus() {
        for boss in [nil,25,26,27,28,29] {
            for slot in Gear.slots.indices {
                for star in [false,true] {
                    let items=(0...8).map { roll in
                        Gear.loot(level:100,slot:slot,starred:star,bossID:boss){$0==9 ? roll:0}
                    }
                    if boss==nil || slot != 0 || !star {
                        precondition(items.allSatisfy{$0.allAP==0 && $0.statRows.count==$0.detailRows.count})
                        continue
                    }
                    precondition(items.map(\.allAP)==Array(2...10))
                    for item in items {
                        precondition(item.scoreParts.options==item.allAP*12 && item.canInfuse)
                        for job in 0..<4 {
                            var p=Profile(job:job)
                            p.level=100;p.bag=[item]
                            let base=(0..<4).map(p.stat)
                            precondition(p.equip(0) && p.points==495)
                            precondition((0..<4).map(p.stat)==base.map{$0+item.allAP})
                            p.stones.add(2,option:Affix(0,4));p.stones.add(200)
                            for _ in 0..<2 {precondition(p.smith(p.worn[0],.infuse(Affix(0,4))) != nil)}
                            for _ in 0..<20 {precondition(p.smith(p.worn[0],.strike){_ in 0}?.outcome == .success)}
                            let g=p.worn[0]
                            precondition(g.allAP==item.allAP && p.str==base[0]+item.allAP+8+1+6)
                            precondition(g.socketCount==2 && g.options.count==4)
                            let restored=try! JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(p))
                            precondition(restored.valid && restored.worn[0]==g && restored.str==p.str)
                            precondition(p.equip(0) && (0..<4).map(p.stat)==base)
                        }
                    }
                }
            }
        }
        let legacy=Data(#"{"id":"47C9A00E-AE02-4CD2-A7C4-A122E68210B2","level":40,"slot":0,"bossID":26,"star":true,"rarity":0}"#.utf8)
        let item=try! JSONDecoder().decode(Gear.self,from:legacy)
        precondition((2...10).contains(item.allAP))
        precondition((try! JSONDecoder().decode(Gear.self,from:legacy)).allAP==item.allAP)
        let invalid=Data(String(decoding:legacy,as:UTF8.self).replacingOccurrences(of:"}",with:",\"rolledAP\":11}").utf8)
        precondition((try? JSONDecoder().decode(Gear.self,from:invalid))==nil)
        print("All nine ALL AP rolls, four jobs, exclusions, two sockets, +10/+20 stacking, save validation and unequip passed")
    }
    static func dismantling() {
        let a=Affix(0,15),b=Affix(2,8)
        func gear(_ rank:Int,_ first:Affix?=nil,_ second:Affix?=nil,slot:Int=0)->Gear {
            var g=Gear(slot:slot,level:20,rarity:0,star:true,bossID:25)
            var u=Upgrade(rank:rank,socket:first,socket2:second)
            u.awardStars{_,_ in 0}
            g.upgrade=u
            return g
        }
        var cost=0
        for n in 1...20 {
            cost += n<=5 ? 1:n<=10 ? 2:n<=15 ? 5:10
            var profile=Profile(job:0)
            let item=gear(n,slot:n%6)
            profile.bag=[item]
            let receipt=profile.dismantle(item){_ in fatalError("No socket to roll")}!
            precondition(receipt.stones==cost/2 && profile.stones.stones==cost/2)
            precondition(profile.coins==item.sale && profile.bag.isEmpty && profile.valid)
            precondition(profile.dismantle(item)==nil)
        }
        precondition([5,10,15,20].map{gear($0).dismantleStones}==[2,7,20,45])
        for rolls in [[0,49],[49,50],[50,49],[50,99]] {
            var p=Profile(job:0)
            let target=gear(20,a,b),other=gear(20,a,b)
            p.bag=[other,target];p.stones.add(7);p.coins=30
            var draws=0
            let receipt=p.dismantle(target){bound in
                precondition(bound==100);defer {draws+=1}
                return rolls[draws]
            }!
            let expected=zip([a,b],rolls).compactMap{$1<50 ? $0:nil}
            precondition(draws==2 && receipt.returned==expected)
            precondition(p.stones.stones==52 && p.coins==target.sale+30 && p.bag==[other])
            precondition(p.stones.counts.reduce(0,+)==expected.count && p.valid)
            for o in expected {precondition(p.stones.counts[o.key]==1)}
        }
        let item=gear(5,a,a),plain=gear(0,a)
        var p=Profile(job:0)
        p.bag=[plain];p.worn=[item]
        precondition(p.dismantle(plain)==nil && p.dismantle(item)==nil)
        p.worn=[];p.bag=[item]
        p.stones.add(StonePouch.limit-1,option:a)
        precondition(p.dismantle(item){_ in fatalError("Full pouch")}==nil && p.bag==[item])
        p.stones=StonePouch(stones:StonePouch.limit)
        precondition(p.dismantle(item)==nil && p.coins==0)
        p.stones=StonePouch()
        p.bag[0].upgrade?.locked=true
        precondition(p.dismantle(item)==nil)
        let locked=p.bag[0]
        precondition(p.dismantle(locked){_ in 0}?.returned==[a,a])
        precondition(p.stones.counts[a.key]==2 && p.stones.stones==2)

        let key="Dismantle."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let store=Saves(defaults)
        let candidate=gear(20,a,b)
        var hero=Profile(job:0)
        hero.bag=[candidate,plain,gear(1)]
        hero.coins=135
        store.write(hero)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        game.play(0)
        func tap(_ action:Action) {
            game.render()
            guard let r=game.buttons.first(where:{$0.action==action})?.bounds else {fatalError("Missing \(action)")}
            game.touch(1,CGPoint(x:r.midX,y:r.midY),true);game.touch(1,nil)
        }
        func inspect()->[String] {
            var labels=[String]()
            game.draw={ink,_,_,_,_,_,_ in if case .label(let text,_,_,_)=ink {labels.append(text)}}
            game.render();game.draw=nil
            for (k,btn) in game.buttons.enumerated() {
                precondition(btn.bounds.minX>=0 && btn.bounds.maxX<=game.w)
                for next in game.buttons.dropFirst(k+1) {
                    let section=btn.bounds.intersection(next.bounds)
                    precondition(section.width<=0.5 || section.height<=0.5)
                }
            }
            return labels
        }
        tap(.menu(.bag));tap(.gear(1))
        precondition(!inspect().contains(game.tr("salvage.open")))
        game.act(.smith(.dismantle(plain.id)));precondition(game.workshop==nil)
        tap(.detailsClose);tap(.gear(0))
        for lang in Language.allCases {
            game.language=lang;game.words=lang.resources(game.paint.root)
            for width in [1000.0,1145.0,1300.0] {
                game.w=width
                precondition(inspect().contains(game.tr("salvage.open")))
                if width==1145 {snapshot(game,"DismantleItem-"+lang.rawValue)}
                tap(.smith(.dismantle(candidate.id)))
                let labels=inspect()
                precondition(labels.filter{$0=="50%"}.count==2 && labels.contains(a.caption) && labels.contains(b.caption))
                precondition(labels.contains("+\(candidate.sale.formatted()) G") && labels.contains(game.tr("salvage.ore")+" ×45"))
                if width==1145 {snapshot(game,"DismantleCheck-"+lang.rawValue)}
                tap(.smith(.back))
                precondition(game.p.bag==hero.bag && game.p.coins==hero.coins && game.detailOpen)
            }
        }
        game.language = .th;game.words=game.language.resources(game.paint.root)
        game.w=1145
        tap(.smith(.dismantle(candidate.id)))
        game.act(.smith(.accept))
        precondition(game.p.bag==hero.bag)
        tap(.smith(.confirmDismantle))
        let receipt=game.workshop!.receipt!
        let saved=store.load(0)!
        precondition(saved.bag==[plain,hero.bag[2]] && saved.coins==hero.coins+candidate.sale && saved.stones.stones==45)
        precondition(saved.stones==game.p.stones && saved.stones.counts.reduce(0,+)==receipt.returned.count)
        game.b.tick(0.75)
        for _ in 0..<3 {
            game.act(.smith(.confirmDismantle))
            let labels=inspect()
            precondition(game.p.coins==saved.coins && game.p.stones==saved.stones && game.workshop?.receipt==receipt)
            precondition(!labels.contains("50%") && labels.contains(game.tr("salvage.success")) && labels.contains("×45"))
            for stone in [a,b] {precondition(labels.contains(stone.caption)==receipt.returned.contains(stone))}
        }
        snapshot(game,"DismantleActual")
        for n in 0...2 {
            game.workshop?.receipt=DismantleReceipt(item:candidate,returned:Array([a,b].prefix(n)))
            snapshot(game,"DismantleResult\(n)")
        }
        tap(.smith(.done))
        precondition(game.workshop==nil && !game.detailOpen && game.b.screen == .bag)
        tap(.gear(1));tap(.smith(.dismantle(hero.bag[2].id)))
        precondition(inspect().contains(game.tr("salvage.noSockets")))
        tap(.smith(.confirmDismantle))
        precondition(!inspect().contains("×0") && game.p.stones==saved.stones)
        tap(.smith(.done));tap(.gear(0));tap(.smith(.sell(plain.id)));tap(.smith(.accept))
        precondition(game.p.stones==saved.stones && game.p.bag.isEmpty)
        print("Dismantle: 20 ranks, 6 slots, 50% per infused stone, no bonus affixes, rollback, both languages, saved receipt and replay passed")
    }

    static func combinations() {
        for stat in 0..<4 {
            for roll in 5...15 {
                let input=[Affix(stat,1),Affix(stat,1),Affix(stat,9)]
                var stock=StonePouch()
                stock.stones=33
                for o in input {stock.add(1,option:o)}
                let keys=input.map(\.key)
                for bad in [[Int](),keys+[keys[0]],Array(keys.prefix(2)),[keys[0],keys[0],keys[0]],[keys[0],keys[0],60]] {
                    let previous=stock
                    precondition(stock.combine(bad)==nil && stock==previous)
                }
                let result=stock.combine(keys,roll:{roll})!
                precondition(result==Affix(stat,roll) && result.caption.contains("★")==(roll==15))
                precondition(stock.counts.reduce(0,+)==1 && stock.counts[result.key]==1 && stock.stones==33)
            }
        }
        var sample=StonePouch()
        for i in [0,0,15] {sample.add(1,option:Affix(key:i))}
        let before=sample
        precondition(sample.combine([0,0,15])==nil && sample==before)
        sample.add(1,option:Affix(key:0))
        sample.add(StonePouch.limit,option:Affix(0,15))
        let full=sample
        precondition(sample.combine([0,0,0])==nil && sample==full)
        precondition(sample.combine([0,0,14],roll:{15}) != nil && sample.counts[14]==StonePouch.limit)
        for lang in Language.allCases {
            let key="Combination."+UUID().uuidString,d=UserDefaults(suiteName:key)!
            defer {d.removePersistentDomain(forName:key)}
            let saves=Saves(d)
            var p=Profile(job:0)
            p.stones.stones=8
            for i in 0..<60 where i%4 != 1 {p.stones.add(1+i%8,option:Affix(key:i))}
            saves.write(p)
            let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
            g.play(0);g.language=lang;g.words=lang.resources(g.paint.root)
            func tap(_ action:Action) {
                g.render()
                guard let hit=g.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action)")}
                g.touch(1,CGPoint(x:hit.bounds.midX,y:hit.bounds.midY),true);g.touch(1,nil)
            }
            func layout() {
                g.render()
                for (index,button) in g.buttons.enumerated() {
                    let a=button.bounds
                    precondition(a.minX>=0 && a.maxX<=g.w && a.minY>=0 && a.maxY<=g.h)
                    for other in g.buttons.dropFirst(index+1) {
                        let value=a.intersection(other.bounds)
                        precondition(value.width<=0.5 || value.height<=0.5)
                    }
                }
            }
            tap(.menu(.bag));tap(.category(true))
            layout();snapshot(g,"CombineBag-"+lang.rawValue)
            tap(.smith(.combine));tap(.smith(.color(1)))
            tap(.smith(.pick(15)));tap(.smith(.pick(15)))
            g.act(.smith(.pick(0)));g.act(.smith(.mix))
            precondition(g.p.stones==p.stones && g.workshop?.materials==[15,15])
            tap(.smith(.removeStone(0)));tap(.smith(.back));precondition(g.p.stones==p.stones)
            tap(.smith(.combine))
            for id in [2,2,4] {tap(.smith(.pick(id)))}
            layout();snapshot(g,"Combine-"+lang.rawValue)
            tap(.smith(.mix));layout();snapshot(g,"Combined-"+lang.rawValue)
            let item=g.workshop!.mixed!
            var expected=p.stones.afterSelecting([2,2,4])!
            expected.add(1,option:item)
            g.act(.smith(.mix))
            precondition(g.p.stones==expected && item.stat==0 && (5...15).contains(item.value))
            precondition(saves.load(0)?.stones==expected)
            tap(.smith(.again));precondition(g.workshop?.materials==[] && g.workshop?.mixed==nil)
            tap(.smith(.back));precondition(g.workshop==nil && g.consumables)
        }
        print("Stone combinations: 4 colors, all 11 rolls, duplicates, limits, stale picks, save and TH/EN touch flow passed")
    }

    static func forgeTools() {
        for boss in [nil,25,26,27,28,29] {
            for slot in Gear.slots.indices {
                let level=boss.map{($0-24)*20} ?? 10
                let plain=Gear(slot:slot,level:level,rarity:0,star:false,bossID:boss)
                let rare=Gear(slot:slot,level:level,rarity:0,star:true,bossID:boss)
                var seller=Profile(job:0)
                seller.coins=0;seller.bag=[rare];seller.sell(0)
                precondition(seller.coins==plain.sale*10 && seller.bag.isEmpty)
            }
        }
        var hero=Profile(job:0),funds=WalkBag()
        hero.level=100;hero.coins=5_000_000;hero.reduced=true
        hero.lessons=LessonRecord(muted:true)
        funds.wallet.purchased=6_000;hero.eventItems=funds
        var weapon=Gear(slot:0,level:100,rarity:0,star:true,bossID:29)
        var u=Upgrade(rank:20)
        u.awardStars{_,_ in 0};weapon.upgrade=u
        hero.worn=[weapon]
        let attack=Affix(4,50),defense=Affix(5,100)
        for key in 0..<Affix.total {
            let stone=Affix(key:key)
            precondition(stone.valid && stone.key==key)
        }
        precondition(hero.valid && hero.purchase(8,1) && hero.coins==2_500_000)
        precondition(hero.purchase(9,1) && hero.coins==0 && !hero.purchase(8,1))
        precondition(hero.buyWithDiamonds(.chisel) && hero.walkBag.diamonds==4_500)
        precondition(hero.buyWithDiamonds(.tin) && hero.walkBag.diamonds==3_000)
        precondition(hero.stones[.chisel]==2 && hero.stones[.tin]==2)
        for item in [DiamondItem.attack,.defense] {
            for invalid in [49,101] {
                var draws=[invalid,75]
                precondition(!hero.buyWithDiamonds(item,quantity:2,roll:{draws.removeLast()}))
                precondition(hero.walkBag.diamonds==3_000 && hero.stones.available.isEmpty)
            }
        }
        precondition(hero.buyWithDiamonds(.attack,roll:{50}) && hero.walkBag.diamonds==1_500)
        precondition(hero.buyWithDiamonds(.defense,roll:{100}) && hero.walkBag.diamonds==0)
        let baseAttack=hero.atk,baseDefense=hero.defense
        precondition(hero.smith(weapon,.infuse(attack)) != nil)
        precondition(hero.smith(hero.worn[0],.infuse(defense)) != nil)
        precondition(hero.atk==baseAttack+50 && hero.defense==baseDefense+100)
        let full=hero.worn[0]
        let restored=try! JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(hero))
        precondition(restored.valid && restored.worn==hero.worn && restored.stones==hero.stones)
        precondition(hero.smith(weapon,.tin)==nil && hero.smith(full,.chisel(2))==nil)
        precondition(hero.smith(full,.tin,random:{$0-1})?.outcome == .rerolled)
        let rolled=hero.worn[0]
        precondition(rolled.plus==20 && rolled.allAP==full.allAP && rolled.infusedStones==[attack,defense])
        precondition(rolled.upgrade?.star10==Affix(3,5) && rolled.upgrade?.star20==Affix(3,15))
        precondition(hero.stones[.tin]==1 && hero.stones[.chisel]==2)
        precondition(hero.smith(rolled,.chisel(1))?.outcome == .removed)
        precondition(hero.worn[0].infusedStones==[attack] && hero.stones[.chisel]==1 && hero.stones.available.isEmpty)
        let ordinary=Affix(1,7)
        hero.stones.add(1,option:ordinary)
        precondition(hero.smith(hero.worn[0],.infuse(ordinary)) != nil)
        precondition(hero.worn[0].infusedStones==[ordinary,attack] && hero.valid)
        precondition(hero.smith(hero.worn[0],.chisel(0)) != nil && hero.stones[.chisel]==0)
        precondition(hero.smith(hero.worn[0],.chisel(0))==nil && hero.worn[0].infusedStones==[attack])
        var hat=Gear(slot:1,level:10,rarity:0,star:true)
        var locked=Upgrade(rank:10,locked:true,socket:ordinary)
        locked.awardStars{_,_ in 0};hat.upgrade=locked;hero.bag=[hat];hero.stones[.chisel]=1
        precondition(hero.smith(hat,.chisel(0))==nil && hero.stones[.chisel]==1)
        precondition(hero.smith(hat,.tin,random:{$0-1}) != nil)
        precondition(hero.bag[0].locked && hero.bag[0].upgrade?.star20==nil && hero.bag[0].upgrade?.star10==Affix(3,5))
        precondition(hero.bag[0].infusedStones==[ordinary] && hero.valid)
        let key="ForgeTools."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        hero.worn=[full];hero.coins=5_000_000;hero.stones=StonePouch()
        let rare=Gear(slot:0,level:10,rarity:0,star:true),plain=Gear(slot:0,level:10,rarity:0,star:false)
        hero.bag=[rare,plain];saves.write(hero)
        // Exercise the 30% shop discount with an active pass.
        defaults.set(saves.warpNow!+Saves.warpPeriod,forKey:"shop.warp.guest")
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0);game.w=1067
        func tap(_ action:Action) {
            game.render()
            guard let hit=game.buttons.first(where:{$0.action==action}) else {fatalError("missing \(action) in \(game.b.screen)")}
            game.touch(1,CGPoint(x:hit.bounds.midX,y:hit.bounds.midY),true);game.touch(1,nil)
        }
        tap(.menu(.shop))
        for id in [8,9] {
            tap(.openOrder(id));tap(.purchase(id))
            precondition(game.purchaseResult?.cost==1_750_000)
            tap(.diamonds(.acknowledge))
        }
        tap(.resume)
        var stock=StonePouch()
        for v in 50...100 {stock.add(1,option:Affix(4,v))}
        let rolls=PurchaseResult.breakdown(4,from:StonePouch(),to:stock)
        precondition(rolls.count==51)
        game.presentPurchase(PurchaseResult(item:.shop(.attack),count:51,currency:.diamonds,cost:51*DiamondItem.attack.price,
            balance:0,detail:"",started:game.b.clock,rolls:rolls))
        for n in 1...4 {
            tap(.diamonds(.rollPage(n)));precondition(game.purchaseResult?.page==n)
        }
        tap(.diamonds(.rollPage(3)));tap(.diamonds(.acknowledge))
        tap(.menu(.bag))
        for action in [SaleAction.open,.filter(2),.all,.review,.confirm] {game.sellBatch(action)}
        precondition(game.p.coins==1_500_000+11*plain.sale && game.p.bag.isEmpty)
        tap(.category(true));tap(.smith(.tool(.chisel)));tap(.smith(.target(full.id)))
        game.act(.smith(.accept));precondition(game.p.worn==[full])
        tap(.smith(.chooseSocket(1)));tap(.smith(.back));precondition(game.p.stones[.chisel]==1)
        tap(.smith(.target(full.id)));tap(.smith(.chooseSocket(0)));tap(.smith(.accept))
        game.act(.smith(.accept))
        precondition(game.p.worn[0].infusedStones==[defense] && game.p.stones[.chisel]==0)
        tap(.smith(.done));tap(.smith(.tool(.tin)));tap(.smith(.accept));tap(.smith(.done))
        let saved=saves.load(0)!
        precondition(saved.valid && saved.stones[.tin]==0 && saved.worn==game.p.worn && saved.worn[0].allAP==full.allAP)
        print("10x resale, tool orders, rerolls, socket removal, combat stats and receipt pages passed")
    }
    static func main() {
        forgeTools()
        combinations()
        dismantling()
        royalBonus()
        setbuf(stdout,nil)
        let rates=ForgeRate.normal
        var checked=0
        for level in [1,2,30,50,70,99,100] {
            for slot in 0..<6 {
                for variant in 0...3 {
                    var piece=Gear(slot:slot,level:level,rarity:variant,star:variant%2==1,bossID:variant>=2 ? 28:nil)
                    let raw=piece.statRows
                    var prev=raw
                    for n in 1...20 {
                        piece=piece.nextPreview
                        let rows=piece.statRows
                        precondition(!piece.bonuses.contains("."))
                        precondition(rows.count==raw.count)
                        for (i,line) in rows.enumerated() {
                            let flat=(line.name=="ATK" || line.name=="DEF") ? n:0
                            precondition(line.base==raw[i].total.rounded(.up))
                            precondition(line.bonus==Int((line.base*Double(3*n)/100).rounded())+flat)
                            precondition(line.total==line.total.rounded() && line.total>=prev[i].total)
                        }
                        precondition(rows.map(\.total)==[piece.atk,piece.def,piece.hp,piece.crit,piece.speed].filter{$0>0})
                        prev=rows;checked+=1
                    }
                }
            }
        }
        precondition(GearStat(name:"ATK",base:222,bonus:12).caption=="ATK 222 + 12")
        print("\(checked) enhanced pieces with whole-number base, bonus, total and nondecreasing combat stats passed")
        let expected=[[100,0,0],[60,35,5],[50,45,5],[20,50,30]]
        for rank in 0..<20 {
            var g=Gear(slot:2,level:1,rarity:0)
            g.upgrade=Upgrade(rank:rank)
            var counts=[0,0,0]
            for roll in 0..<100 {
                var p=Profile(job:0)
                p.worn.append(g)
                guard p.smith(g,.strike)==nil else {fatalError("Free strike")}
                p.stones.add([1,2,5,10][rank/5])
                let r=p.smith(g,.strike){_ in roll}!
                counts[r.outcome.rawValue]+=1
                precondition(r.after.plus==rank+(r.outcome == .success ? 1:0))
                precondition(r.after.locked==(r.outcome == .locked) && p.stones.stones==0)
                if r.after.locked {
                    p.stones.add(100)
                    precondition(p.smith(r.after,.strike)==nil && p.stones.stones==100)
                    let required=rank<10 ? 2:5
                    let wrong=Gear(slot:2,level:10,rarity:0),wrongSlot=Gear(slot:4,level:1,rarity:0)
                    let spare=(0..<required).map{_ in Gear(slot:2,level:1,rarity:0)}
                    p.bag=spare+[wrong,wrongSlot]
                    let short=Set(spare.dropLast().map(\.id))
                    precondition(p.smith(r.after,.repair(short))==nil)
                    for x in [wrong,wrongSlot,g,p.worn[0]] {
                        precondition(p.smith(r.after,.repair(short.union([x.id])))==nil)
                    }
                    let repair=p.smith(r.after,.repair(Set(spare.map(\.id))))!
                    precondition(repair.after.plus==rank && !repair.after.locked && p.bag==[wrong,wrongSlot])
                    precondition(p.stones.stones==100 && p.valid)
                }
            }
            precondition(counts==expected[rank/5])
        }
        print("2,000 rolls across 20 ranks, materials, all outcomes, locks and exact repairs passed")
        for boss in [false,true] {
            var dist=[0,0,0]
            for n in 0..<100 {
                let range=Affix.band(boss:boss,roll:n)
                dist[[1...4,5...9,10...15].firstIndex(of:range)!]+=1
            }
            precondition(dist==(boss ? [95,3,2]:[97,2,1]))
        }
        precondition([LootKind.stoneOne,.stoneTen,.optionStone,.bossOption].map(\.base)==[100,500,25,500])
        var legacy=Profile(job:1)
        legacy.debugRates=Array(repeating:0,count:13)
        let old=try! JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(legacy))
        precondition(old.valid && old.stones.stones==0 && old.worn[0].plus==0)
        let battle=Battle(old,seed:99)
        precondition(battle.odds(.stoneOne)==100 && battle.odds(.bossOption)==500)
        battle.p.debugRates=Array(repeating:0,count:13)+[10000,10000,10000,10000]
        for i in 0..<30 {battle.reward(Foe(i,i>=25 ? (i-24)*20:1,500,0,0))}
        precondition(battle.p.stones.stones==75 && battle.p.stones.counts.reduce(0,+)==30)
        print("25 monsters and 5 bosses, independent ore and option rewards, both conditional tables and legacy saves passed")
        for job in 0..<4 {
            for high in [true,false] {
                var p=Profile(job:job)
                p.worn=(0...5).map{Gear(slot:$0,level:1,rarity:0,star:true)}
                p.stones.add(1000)
                for slot in 0..<6 {
                    let g=p.worn[slot],option=Affix(slot%4,15),base=p.stat(slot%4)
                    let previousCount=p.stones.counts[option.key]
                    p.stones.add(2,option:option)
                    precondition(p.smith(g,.infuse(option)) != nil)
                    precondition(p.stat(slot%4)==base+15 && p.stones.counts[option.key]==previousCount+1)
                    precondition(p.smith(g,.infuse(option))==nil)
                    precondition(p.smith(p.worn[slot],.infuse(option)) != nil)
                    precondition(p.stat(slot%4)==base+30 && p.stones.counts[option.key]==previousCount)
                    precondition(p.worn[slot].score==g.score+90 && !p.worn[slot].canInfuse)
                    p.stones.add(1,option:option)
                    precondition(p.smith(p.worn[slot],.infuse(option))==nil && p.smith(g,.strike)==nil)
                    precondition(p.stones.counts[option.key]==previousCount+1)
                    for rank in 1...20 {
                        let r=p.smith(p.worn[slot],.strike){n in n==100 || !high ? 0:n-1}!
                        precondition(r.after.plus==rank && r.after.validUpgrade)
                        let item=r.after
                        precondition(item.score>r.before.score && item.socketCount==2)
                        let score=Int(item.atk*6+item.def*4+item.hp+item.crit*9+item.speed)
                        let award=(rank>=10 ? (high ? 5:1):0)+(rank>=20 ? (high ? 15:6):0)
                        precondition(item.score==score+3*(30+award))
                        precondition(r.after.atk>r.before.atk || r.after.def>r.before.def)
                        if rank==10 || rank==20 {
                            precondition(r.awarded==Affix(high ? 3:0,rank==10 ? (high ? 5:1):(high ? 15:6)))
                        } else {precondition(r.awarded==nil)}
                    }
                    precondition(p.smith(p.worn[slot],.strike)==nil)
                }
                let q=try! JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(p))
                precondition(q.valid && q.worn==p.worn && q.stones.stones==460 && q.stones==p.stones)
            }
        }
        print("Four jobs, every slot, permanent infusion, star bonuses in all six slots, +20 cap and save roundtrip passed")
        // Recreate a 0.13.0 save, including locked gear and a socket sharing the same stat.
        var older=Profile(job:0)
        older.level=70
        older.worn=(0...5).map {slot in
            Gear(slot:slot,level:70,rarity:0,star:true,bossID:26,
                 upgrade:Upgrade(rank:20,socket:Affix(0,9),star10:slot==0 ? Affix(0,2):nil,
                                 star20:slot==0 ? Affix(0,7):nil))
        }
        older.bag=[Gear(slot:2,level:40,rarity:0,star:true,upgrade:Upgrade(rank:10,locked:true)),
                   Gear(slot:5,level:40,rarity:0,star:false,upgrade:Upgrade(rank:20)),
                   Gear(slot:3,level:40,rarity:0,star:true,upgrade:Upgrade(rank:9)),
                   Gear(slot:4,level:40,rarity:0,star:true,upgrade:Upgrade(rank:20,star10:Affix(3,4)))]
        older.deferredEquipment=[Gear(slot:1,level:90,rarity:0,star:true,upgrade:Upgrade(rank:13))]
        let oldData=try! JSONEncoder().encode(older)
        var choose=Profile(job:2)
        let plain=Gear(slot:0,level:1,rarity:0)
        var strong=Gear(slot:0,level:1,rarity:0)
        strong.upgrade=Upgrade(rank:1,socket:Affix(2,10))
        choose.worn=[strong]
        choose.bag=[plain]
        choose.stones.add(2,option:Affix(1,8))
        precondition(choose.smith(plain,.infuse(Affix(1,8))) != nil)
        choose.best()
        precondition(choose.worn[0].id==strong.id)
        let first=choose.bag[0]
        precondition(choose.smith(first,.infuse(Affix(1,8))) != nil)
        choose.best()
        precondition(choose.worn[0].id==plain.id && choose.gearStat(1)==16)
        print("Double infusion, same-stat stacking, enhancement and option weights, third-stone rejection and best-gear selection passed")
        func decode(_ data:Data)->Profile {try! JSONDecoder().decode(Profile.self,from:data)}
        let fixed=decode(oldData)
        precondition(fixed.valid && fixed.worn[0]==older.worn[0])
        var upgraded=fixed
        let legacyPiece=upgraded.worn[1]
        let second=Affix(1,3)
        upgraded.stones.add(1,option:second)
        precondition(upgraded.smith(legacyPiece,.infuse(second)) != nil)
        precondition(upgraded.worn[1].score==legacyPiece.score+9 && upgraded.worn[1].options.count==4)
        precondition(upgraded.worn[1].upgrade?.socket==legacyPiece.upgrade?.socket)
        precondition(decode(try! JSONEncoder().encode(upgraded)).worn==upgraded.worn)
        for g in fixed.worn {
            precondition(g.options.count==3 && g.upgrade?.socket==Affix(0,9))
            precondition((1...5).contains(g.upgrade!.star10!.value) && (6...15).contains(g.upgrade!.star20!.value))
        }
        precondition(fixed.bag[0].locked && fixed.bag[0].options.count==1)
        precondition(fixed.bag[1]==older.bag[1] && fixed.bag[2]==older.bag[2])
        precondition(fixed.bag[3].upgrade?.star10==Affix(3,4) && fixed.bag[3].options.count==2)
        precondition(fixed.deferredEquipment!.first!.options.count==1)
        precondition(decode(oldData).worn==fixed.worn && decode(oldData).bag==fixed.bag)
        let resaved=decode(try! JSONEncoder().encode(fixed))
        precondition(resaved.worn==fixed.worn && resaved.bag==fixed.bag)
        for stat in 0...3 {
            let all=fixed.worn.flatMap(\.options).filter{$0.stat==stat}.map(\.value).reduce(0,+)
            precondition(fixed.gearStat(stat)==all+fixed.worn[0].allAP)
        }
        print("Build 16 backfill on equipped, bag, locked and deferred gear, stable reload and existing affixes passed")
        let key="ForgeTests."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let store=Saves(d)
        var player=Profile(job:0)
        player.level=70;player.mastery.level=61;player.attributes=[187,119,12,0]
        player.worn=(0...5).map{Gear(slot:$0,level:60,rarity:0)}
        var weapon=Gear(slot:0,level:70,rarity:0,star:true,bossID:27)
        weapon.upgrade=Upgrade(rank:9)
        player.bag=[weapon]+(0..<5).map{_ in Gear(slot:0,level:70,rarity:0)}
        precondition(player.valid)
        store.write(player)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        game.play(0)
        bossBows(game)
        restingWeapons(game)
        bossFinishes(game)
        func tap(_ a:Action) {
            game.render()
            guard let pt=game.buttons.first(where:{$0.action==a})?.bounds else {fatalError("Missing \(a), \(game.b.screen)")}
            game.touch(1,CGPoint(x:pt.midX,y:pt.midY),true);game.touch(1,nil)
        }
        func labels()->[String] {
            var items=[String]()
            game.draw={ink,_,_,_,_,_,_ in if case .label(let text,_,_,_)=ink {items.append(text)}}
            game.render();game.draw=nil
            return items
        }
        func separateButtons() {
            game.render()
            for (idx,a) in game.buttons.enumerated() {
                for b in game.buttons.dropFirst(idx+1) {
                    let overlap=a.bounds.intersection(b.bounds)
                    precondition(overlap.width<=0.5 || overlap.height<=0.5,"Overlap: \(a.action) and \(b.action)")
                }
            }
        }
        func cmd(_ c:AdminCommand) {tap(.admin(c))}
        func work(_ c:SmithAction) {tap(.smith(c))}
        tap(.menu(.more));tap(.menu(.pause));cmd(.open);cmd(.tab(3));cmd(.modify(13,100))
        cmd(.tab(4));cmd(.oreType(1));cmd(.oreValue(15));cmd(.oreCount(100));cmd(.give(false))
        cmd(.clearGifts);cmd(.give(true));cmd(.oreCount(10));cmd(.give(false))
        snapshot(game,"AdminStones")
        cmd(.tab(5));cmd(.chancePreset(1,0));cmd(.chancePreset(2,2));cmd(.chancePreset(3,1))
        cmd(.changeChance(2,0,1));precondition(game.adminDraft!.forge[2]==ForgeRate(success:1,lock:99))
        cmd(.changeChance(2,1,10));snapshot(game,"AdminForge")
        precondition(game.p.stones.stones==0 && game.p.rates==rates)
        cmd(.apply);tap(.resume)
        precondition(store.inTrial(0) && game.p.stones.stones==100 && game.p.stones.counts[14]==110)
        precondition(game.p.stones.available.count==60 && game.b.odds(.stoneOne)==200)
        tap(.menu(.bag));tap(.category(true));snapshot(game,"Stones")
        var stoneKeys=[Int]()
        precondition(game.bagLastPage==3)
        for page in 0...game.bagLastPage {
            if page>0 {work(.page(page))}
            separateButtons()
            let controls=game.buttons.map{$0.action}
            precondition(controls.contains(.bind(0)) && controls.contains(.bind(3)) && controls.contains(.smith(.pick(-1))) == (page==0))
            stoneKeys += controls.compactMap{action -> Int? in
                if case .smith(.pick(let key))=action,key>=0 {return key}
                return nil
            }
            if page==1 {
                work(.pick(29));work(.back)
                precondition(game.workshop==nil && game.consumables && game.itemPage==1)
                tap(.menu(.shop));tap(.resume)
                precondition(game.b.screen == .bag && game.consumables && game.itemPage==1)
            }
        }
        precondition(stoneKeys==game.p.stones.available)
        for n in (0..<game.bagLastPage).reversed() {work(.page(n))}
        work(.pick(14));work(.target(weapon.id))
        snapshot(game,"ForgeBind");work(.accept)
        precondition(labels().contains("กำลังหลอมออปชัน"))
        game.b.tick(1.5);work(.done)
        precondition(game.p.bag[0].upgrade?.socket==Affix(0,15))
        work(.back);tap(.category(false))
        tap(.gear(0))
        precondition(labels().contains(game.tr("forge.compare")) && labels().contains("+ 47"))
        snapshot(game,"ForgeCompare");work(.open(weapon.id));snapshot(game,"ForgeReady")
        work(.strike);game.b.tick(0.47);snapshot(game,"ForgeHit")
        precondition(labels().contains("กำลังตีบวก"))
        game.act(.smith(.strike));game.act(.smith(.done))
        precondition(game.workshop?.result != nil && game.p.stones.stones==98 && store.load(0)!.bag[0].plus==10)
        game.b.tick(0.61);snapshot(game,"ForgeWon")
        precondition(labels().contains("ATK 140 + 52   •   ALL AP +\(weapon.allAP)") && game.p.bag[0].atk==192)
        precondition(labels().contains("โบนัสดาว +10") && labels().contains(game.p.bag[0].upgrade!.star10!.caption))
        work(.done)
        work(.strike);game.b.tick(1.11);snapshot(game,"ForgeRed")
        precondition(game.p.bag[0].locked && game.p.stones.stones==93)
        work(.done);work(.repair)
        for g in game.p.bag.dropFirst() {work(.toggle(g.id))}
        work(.review);snapshot(game,"ForgeRepair");work(.accept);precondition(labels().contains("กำลังซ่อมอุปกรณ์"));game.b.tick(2);work(.done)
        precondition(!game.p.bag[0].locked && game.p.bag.count==1 && game.p.bag[0].plus==10)
        work(.back);tap(.equip)
        precondition(game.p.worn.contains{$0.id==weapon.id} && game.p.str>=player.str+15)
        tap(.resume);tap(.menu(.stats));snapshot(game,"StatsPlus")
        let beforeGuide=game.p.attributes
        let statusText=labels()
        precondition(statusText.contains("คำอธิบายดาเมจ") && !statusText.contains(game.tr("panel.out")))
        precondition(!game.buttons.contains{$0.action == .formula(1)})
        tap(.formula(0));snapshot(game,"StatsFormula")
        precondition(labels().contains("P = "+game.p.powerFormula) && game.buttons.count==3)
        tap(.formula(1));snapshot(game,"StatsGuard")
        precondition(labels().contains(game.tr("panel.phys")) && game.buttons.count==3)
        tap(.formula(nil))
        precondition(game.formulaPage==nil && game.b.screen == .stats && game.p.attributes==beforeGuide)
        tap(.resume)
        tap(.menu(.more));tap(.menu(.pause));cmd(.open);cmd(.tab(5));cmd(.chancePreset(2,1));cmd(.apply);tap(.resume)
        tap(.menu(.bag));tap(.off(0))
        snapshot(game,"WornGear")
        let itemText=labels()
        precondition(!itemText.contains(game.tr("forge.compare")) && !itemText.contains(game.tr("forge.selected")))
        precondition(itemText.contains("140") && itemText.contains("+ 52"))
        precondition(game.buttons.count==4 && game.buttons.contains{$0.action == .equip})
        precondition(game.buttons.contains{$0.action == .smith(.protect(weapon.id,true))})
        work(.open(weapon.id));work(.strike);game.b.tick(1.1)
        snapshot(game,"ForgeMiss")
        precondition(game.workshop?.result?.outcome == .unchanged && game.p.stones.stones==88)
        work(.done);work(.back);tap(.detailsClose);tap(.resume)
        tap(.menu(.more));tap(.menu(.pause));cmd(.open);cmd(.tab(5));cmd(.resetChance);cmd(.apply)
        precondition(game.p.rates==rates)
        cmd(.open);cmd(.switchSave)
        precondition(!store.inTrial(0) && game.p.bag==player.bag && game.p.stones.stones==0 && game.b.odds(.stoneOne)==100)
        cmd(.open);cmd(.switchSave)
        precondition(store.inTrial(0) && game.p.stones.stones==88 && game.p.valid)
        tap(.language(.en))
        for locale in [Language.en,.th] {
            tap(.language(locale));tap(.resume)
            tap(.menu(.bag));tap(.category(true));work(.page(1))
            for width in [1067.0,1300,1440] {game.w=width;separateButtons()}
            tap(.resume);tap(.menu(.stats))
            for width in [1067.0,1300,1440] {
                game.w=width;separateButtons()
                tap(.formula(0));separateButtons();tap(.formula(1));separateButtons();tap(.formula(nil))
            }
            game.w=1300;tap(.resume);tap(.menu(.more));tap(.menu(.pause))
            cmd(.open)
            for tab in [3,4,5] {
                cmd(.tab(tab))
                if tab==4 {
                    cmd(.oreType(4));cmd(.oreValue(14));cmd(.oreCount(10000));cmd(.give(false))
                    precondition(game.adminDraft!.gift.counts[58]==10000)
                    if locale == .en {snapshot(game,"AdminGrantEN")}
                }
                for width in [1067.0,1300,1440] {game.w=width;separateButtons()}
            }
            game.w=1300;tap(.resume)
        }
        print("Combined bag, all 60 stones across 4 pages, shop/forge return, damage guide and back with TH/EN hit testing on 3 widths passed")
        tap(.resume);tap(.menu(.bag));tap(.category(true));work(.pick(-1))
        work(.target(game.p.worn.first{$0.slot==2}!.id))
        game.b.p.reduced=true
        work(.socket);work(.pick(14));work(.back);work(.pick(13));work(.accept)
        precondition(game.workshop?.result?.outcome == .infused)
        work(.done);work(.strike);work(.done)
        precondition(game.p.worn.first{$0.slot==2}!.plus==1)
        work(.back);tap(.resume)
        let stats=[20,12,8,4,19,17]
        game.b.p.worn=(0...5).map{slot in
            let item=Gear(slot:slot,level:70,rarity:0,star:true,bossID:27,upgrade:
                Upgrade(rank:stats[slot],locked:slot==4,socket:Affix(slot%4,12),socket2:Affix((slot+1)%4,15),
                        star10:stats[slot]>=10 ? Affix(0,4):nil,star20:slot==0 ? Affix(1,14):nil))
            precondition(item.validUpgrade)
            return item
        }
        game.b.p.bag=(0..<12).map {i in
            Gear(slot:i%6,level:60,rarity:0,star:i%2==1,bossID:i<4 ? 26:nil,
                 upgrade:Upgrade(rank:i+1,locked:i==8,socket:i%3==0 ? nil:Affix(i%4,5),socket2:i%3==2 ? Affix((i+1)%4,7):nil,star10:i>=9 && i%2==1 ? Affix(2,3):nil))
        }
        tap(.menu(.bag));snapshot(game,"GearIcons")
        for slot in 0..<6 {
            tap(.off(slot));separateButtons()
            precondition(!labels().contains(game.tr("forge.compare")))
            if slot==0 {snapshot(game,"WornMax")}
            if slot==4 {snapshot(game,"WornBoots")}
            tap(.detailsClose)
        }
        tap(.gear(4));snapshot(game,"BootsCompare");tap(.detailsClose)
        // Include the smallest repair cell and Lv.100, the widest level label.
        let cellSizes:[(Double,Double)]=[(78,84),(83,84),(98,88),(85,89),(102,106),(141,146)]
        var layouts=0
        for (w,h) in cellSizes {
            for count in 0...2 {
                let current=game.p.worn[0]
                var item=Gear(slot:0,level:100,rarity:current.rarity,star:current.star,bossID:current.bossID,upgrade:current.upgrade)
                if count<2 {item.upgrade?.socket2=nil}
                if count==0 {item.upgrade?.socket=nil}
                var stamp:CGRect?,levelLabel:CGRect?,gems=[CGRect]()
                game.draw={ink,_,rect,_,_,_,_ in
                    switch ink {
                    case .label("+20",let font,_,let stroke):precondition(font<=13 && !stroke);stamp=rect
                    case .label("Lv. 100",_,_,_):levelLabel=rect
                    case .jewel:gems.append(rect)
                    case .panel(36,21,_,_,_,_):preconditionFailure("Unexpected rank border")
                    default:break
                    }
                }
                game.gearCell(item,300,300,w,h);game.draw=nil
                precondition(stamp!.midX<300 && stamp!.minX>=300-w/2 && stamp!.midY>320)
                precondition(gems.count==count)
                for gem in gems {
                    precondition(gem.width<=12 && gem.maxX<300 && gem.maxY<300-h/2+18)
                    precondition(gem.minX>300-w/2 && gem.minY>300-h/2 && !gem.intersects(levelLabel!))
                }
                if count==2 {precondition(gems[0].maxX<gems[1].minX && gems[0].midY==gems[1].midY)}
                var hammer:CGRect?,rank:CGRect?
                game.draw={ink,_,frame,_,_,_,_ in
                    switch ink {
                    case .brokenHammer:precondition(hammer==nil);hammer=frame
                    case .label("+19",_,_,_):rank=frame
                    default:break
                    }
                }
                game.gearCell(item,300,300,w,h)
                precondition(hammer==nil)
                item.upgrade?.rank=19;item.upgrade?.star20=nil;item.upgrade?.locked=true
                game.gearCell(item,300,300,w,h);game.draw=nil
                let icon=hammer!
                precondition(icon.midX==rank!.midX && icon.maxY<rank!.midY-7)
                precondition(icon.minX>300-w/2 && icon.maxX<300 && icon.minY>levelLabel!.midY+9)
                precondition(!gems.contains(where:icon.intersects))
                layouts+=1
            }
        }
        print("\(layouts) cell layouts with borderless +20, zero to two lower-left gems and Lv.100 passed")
        tap(.off(4));precondition(labels().contains(game.p.worn[4].starLabels[0]));tap(.detailsClose)
        game.b.p.reduced=false
        game.b.p.trialForge=Array(repeating:ForgeRate(success:100,lock:0),count:4)
        game.b.p.worn[5].upgrade=Upgrade(rank:9,socket:Affix(3,15))
        tap(.off(5));work(.open(game.p.worn[5].id));work(.strike)
        game.b.tick(1.35)
        let ring=game.p.worn[5]
        precondition(ring.plus==10 && ring.upgrade?.star10 != nil && ring.upgrade?.socket==Affix(3,15))
        precondition(labels().contains("โบนัสดาว +10") && labels().contains(ring.upgrade!.star10!.caption))
        snapshot(game,"RingBonus");work(.done);work(.back)
        precondition(labels().contains(ring.starLabels[0]) && store.load(0)!.worn[5]==ring)
        snapshot(game,"RingDetails")
        work(.open(ring.id));work(.socket)
        snapshot(game,"SecondOptionPicker");work(.pick(14))
        snapshot(game,"SecondOptionReview")
        let strOld=game.p.str
        work(.accept);game.b.tick(1.15);snapshot(game,"SecondOptionResult")
        precondition(game.p.str==strOld+15 && game.p.worn[5].score==ring.score+45)
        let upgradedRing=game.p.worn[5]
        precondition(upgradedRing.socketCount==2 && upgradedRing.upgrade?.socket2==Affix(0,15))
        work(.done);snapshot(game,"SecondOptionFull")
        precondition(!game.buttons.contains{$0.action == .smith(.socket)})
        work(.back);snapshot(game,"RingTwoOptions");tap(.detailsClose)
        tap(.category(true));work(.pick(14));game.render()
        precondition(!game.buttons.contains{$0.action == .smith(.target(ring.id))})
        let id=game.p.bag[0].id
        work(.target(id));work(.accept);game.b.tick(1.15);work(.done)
        work(.back);work(.pick(13));work(.target(id));work(.accept);game.b.tick(1.15);work(.done)
        precondition(game.p.bag[0].socketCount==2 && store.load(0)!.bag[0].socketCount==2)
        print("Two stones through both inventory pathways, existing +10 kept, full item excluded, save and reload passed")
        print("Non-weapon star award, simultaneous socket, result presentation and persistence passed")
        print("Borderless top-left rank, six single-item details, bag comparisons and all three progress labels passed")
        print("TH/EN Admin touch bounds on 3 viewport widths, grant x10,000, reduced motion and gear selection from stones passed")
        print("Touch replay, all 60 stones, grant queue, rate clamps and presets, mid-animation save, no double spending, repair, compare, AP formulas and trial isolation passed")
    }
    static func restingWeapons(_ game:Game) {
        // The staff's casting focus is short of its tip. Measure the visible end
        // along the shaft and allow only the side ornaments to overlap the floor.
        func check(_ gear:Gear,_ job:Int) {
            let tier=gear.set
            let name=job==0 ? "sword\(tier)":"arms\(tier/2)"
            let image=game.paint.fetch(gear.texture(name))
            let data=image.dataProvider!.data!,px=CFDataGetBytePtr(data)!
            let w=Double(image.width),h=Double(image.height)
            var rim=[Joint]()
            for row in 0..<image.height {
                let start=row*image.bytesPerRow
                let cols=0..<image.width
                guard let left=cols.first(where:{px[start+4*$0+3]>4}),
                      let right=cols.last(where:{px[start+4*$0+3]>4}) else {continue}
                for x in [left,right+1] {
                    for y in [image.height-row-1,image.height-row] {
                        rim.append(Joint(Double(x)/w,Double(y)/h))
                    }
                }
            }
            precondition(!rim.isEmpty)
            let royal=gear.bossID != nil
            let mount=HeroPose(job:job,motion:HeroMotion(),tier:tier,royal:royal).mount
            let width=mount.height*mount.widthFactor*w/h
            let outline=rim.map { point in
                Joint((point.x-mount.gripX)*width,(point.y-mount.gripY)*mount.height).rotated(-mount.axis)
            }
            let end=outline.map(\.x).max()!
            let tip=outline.filter{$0.x>=end-1}
            for frame in 0..<32 {
                let t=Double(frame)/32
                let idle=HeroMotion(idleTime:t*4*Double.pi/2.2)
                for (motion,armor) in [(idle,false),(idle,true),(HeroMotion.running(t),false),(HeroMotion(airborne:1),false)] {
                    let pose=HeroPose(job:job,motion:motion,tier:tier,royal:royal,bladeArmor:armor)
                    let sole=max(0,min(pose.frontLeg.end.y,pose.rearLeg.end.y)-4.6)
                    let dx=sin(pose.weaponAngle),dy=cos(pose.weaponAngle)
                    func clearance(_ points:[Joint])->Double {
                        pose.palm.y-sole+points.reduce(Double.infinity){min($0,$1.x*dx+$1.y*dy)}
                    }
                    precondition(pose.weaponAngle < -0.06 && pose.weaponTip.y>sole && clearance(tip)>0,
                                 "\(name) tip clearance \(clearance(tip)) at frame \(frame), \(motion)")
                    precondition(clearance(outline) >= -5,
                                 "\(name) side clearance \(clearance(outline)) at frame \(frame), \(motion)")
                }
            }
        }
        for job in [0,1] {
            for star in [false,true] {
                for level in stride(from:10,through:100,by:10) {
                    check(Gear(slot:0,level:level,rarity:0,star:star),job)
                }
                for id in Species.bosses {
                    check(Gear(slot:0,level:Gear.bossLevel(id),rarity:0,star:star,bossID:id),job)
                }
            }
        }
        print("Sword and staff clearance passed for all levels, boss weapons and starred variants")
    }
    static func bossFinishes(_ game:Game) {
        let staff=WeaponMount.bossMount(1)
        precondition(abs(staff.height-100.8)<0.001 && staff.gripX==0.5)
        precondition(abs(staff.gripY-(1-577.0/836))<0.001)
        precondition(abs(staff.reach-443*100.8/836)<0.001)
        for rank in [0,14,15,19,20] {
            let gold:WeaponGlow?=rank<15 ? nil:rank==20 ? .full:.standard
            let red:WeaponGlow?=rank<15 ? nil:rank==20 ? .crimsonFull:.crimson
            for starred in [false,true] {
                let item=Gear(slot:0,level:80,rarity:0,star:starred,upgrade:Upgrade(rank:rank))
                precondition(item.weaponGlow==gold)
                for id in Species.bosses {
                    let boss=Gear(slot:0,level:Gear.bossLevel(id),rarity:0,star:starred,bossID:id,upgrade:Upgrade(rank:rank))
                    precondition(boss.weaponGlow==(starred ? red:gold))
                }
            }
            precondition(gold?.sizeScale==red?.sizeScale && gold?.intensity==red?.intensity)
        }
        for job in 0...3 {
            var designs=Set<Data>()
            for id in Species.bosses {
                let level=Gear.bossLevel(id)
                let name=["sword9","arms0","arms9","arms10"][job]
                let normal=Gear(slot:0,level:level,rarity:0,bossID:id)
                let rare=Gear(slot:0,level:level,rarity:0,star:true,bossID:id)
                for held in job==2 ? [nil,9] as [Int?]:[nil] {
                    let key=normal.texture(name,held)
                    precondition(key==rare.texture(name,held))
                    let image=game.paint.fetch(key)
                    let data=image.dataProvider!.data!
                    precondition(designs.insert(data as Data).inserted)
                    if job==3 || (job==0 && id==Species.axiom) {
                        let grip=WeaponMount.bossMount(job)
                        let y=Int((1-grip.gripY)*Double(image.height))
                        let x=Int(grip.gripX*Double(image.width))
                        let pixels=CFDataGetBytePtr(data)!
                        precondition(pixels[y*image.bytesPerRow+4*x+3]>200)
                        // The tip should meet the slash trail in either hand.
                        precondition((1...7).contains{row in
                            ((x-2)...(x+2)).contains{col in pixels[row*image.bytesPerRow+4*col+3]>100}
                        })
                        if job==0 {
                            precondition(abs(grip.height-116*0.90)<0.001)
                            // The gold collar sits just above the other swords' grip line.
                            let edge=4*(x+9)+3
                            precondition(pixels[315*image.bytesPerRow+edge]>127)
                            precondition(pixels[333*image.bytesPerRow+edge]<32)
                        } else {
                            // Only the blade grows. Keep both hands at the original
                            // distance from the pommel and track the new tip.
                            let unit=62.0/423
                            precondition(abs(grip.height*grip.gripY-107*unit)<0.001)
                            precondition(abs(grip.height/Double(image.height)-unit)<0.001)
                            precondition(abs(grip.reach-(106+207*1.10*1.20)*unit)<0.001)
                        }
                    }
                }
            }
        }
        // Mirroring must keep the inside dagger in front of its glove and
        // the outside glove in front of the other dagger in both cuts.
        for boss in [nil,Species.axiom] as [Int?] {
            let item=Gear(slot:0,level:100,rarity:0,bossID:boss)
            var rogue=Profile(job:3)
            rogue.level=100;rogue.unlockedClass=3;rogue.worn=[item]
            let weapon=item.texture("arms"+String(10+item.set/2))
            for tier in 0...3 {
                let glove=Regalia(rogue,previewClass:tier).glove(palm:false)
                for dir in [-1.0,1] {
                    for motion in [HeroMotion(),HeroMotion(attack:0.45,style:.nearCut),HeroMotion(attack:0.45,style:.farCut)] {
                        var order=[Ink]()
                        game.draw={ink,_,_,_,_,_,_ in if ink==weapon || ink==glove {order.append(ink)}}
                        game.avatar(rogue,game.mid,120,130,dir,1,motion,previewClass:tier)
                        game.draw=nil
                        precondition(order==[glove,weapon,weapon,glove])
                    }
                }
            }
        }
        // Rest angles may differ. Bones and grip points stay on the original animation.
        for job in [0,1,3] {
            for step in 0...100 {
                let t=Double(step)/100
                let samples=[HeroMotion(idleTime:t),.running(t),HeroMotion(airborne:1,dash:t),
                             HeroMotion(attack:t),HeroMotion(attack:t,style:.thrust),
                             HeroMotion(attack:t,style:.farCut)]
                for m in samples {
                    let regular=HeroPose(job:job,motion:m),boss=HeroPose(job:job,motion:m,royal:true)
                    precondition(regular.guardAngle==boss.guardAngle)
                    if job==3 || m.attack==AttackStyle.contact {
                        precondition(regular.weaponAngle==boss.weaponAngle)
                    }
                    for (a,b) in [(regular.frontArm,boss.frontArm),(regular.rearArm,boss.rearArm)] {
                        precondition(a.start==b.start && a.joint==b.joint && a.end==b.end)
                    }
                }
            }
        }
        print("20 boss weapons share art across rarities, only Rare boss halos are red, regular poses preserved")
    }
    static func bossBows(_ game:Game) {
        let bow=Bow.royal,name="arms\(bow.asset)"
        var frames=Set<Data>()
        for id in Species.bosses {
            let item=Gear(slot:0,level:Gear.bossLevel(id),rarity:0,bossID:id)
            let held=game.paint.fetch(item.texture(name,bow.asset))
            let icon=game.paint.fetch(item.texture(name))
            precondition(icon.width==icon.height && held.height>held.width)
            let data=held.dataProvider!.data!
            precondition(frames.insert(data as Data).inserted)
            let bytes=CFDataGetBytePtr(data)!
            for point in [bow.lower,bow.upper,bow.grip] {
                precondition(bytes[(held.height-Int(point.y))*held.bytesPerRow+4*Int(point.x)+3]>128)
            }
            var rim=[Joint]()
            for x in 0..<held.width {
                let ys=(0..<held.height).filter{bytes[$0*held.bytesPerRow+4*x+3]>96}
                guard let top=ys.first,let bottom=ys.last else {continue}
                for y in [top,bottom] {
                    let p=Joint(Double(x)+0.5,Double(held.height-y)-0.5)-bow.grip
                    rim.append(Joint(-p.x,p.y).rotated(-bow.axis)*(Bow.height/164))
                }
            }
            let span=rim.map{$0.y}
            precondition(span.max()!-span.min()!>Bow.height*1.45)
            for aim in [-0.45,-0.25,0.0,0.24,0.54] {
                for step in 0...100 {
                    let t=Double(step)/100
                    var m=HeroMotion.running(t)
                    m.aim=aim;m.attack=t
                    let pose=HeroPose(job:2,motion:m,tier:item.set,royal:true)
                    let sine=sin(pose.weaponAngle),cosine=cos(pose.weaponAngle)
                    precondition(rim.allSatisfy{pose.palm.y+$0.x*sine+$0.y*cosine>0})
                    if (0.16...0.405).contains(t) {
                        precondition((pose.nock-pose.rearArm.end).length<0.001)
                    }
                }
            }
        }
        print("Distinct boss bows, grip and hook coverage, draw and ground clearance passed")
    }
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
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

#endif
