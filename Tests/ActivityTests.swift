import Foundation
import CoreGraphics
import ImageIO

@main struct ActivityTests {
    final class Memory:WalkStorage {
        var data:Data?,writes=0
        var broken=false
        func read() throws ->Data? {data}
        func write(_ bytes:Data,creating:Bool) throws {
            guard !broken,creating==(data==nil) else {throw WalkFailure.unavailable}
            writes+=1;data=bytes
        }
    }
    static func accounting() {
        let disk=Memory()
        var callbacks=[(WalkReading)->Void]()
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(identifier:"Asia/Bangkok")!
        let opened=calendar.date(from:DateComponents(year:2026,month:12,day:24,hour:17,minute:30))!
        let start=calendar.startOfDay(for:opened)
        let reader:WalkReader={from,_,callback in
            precondition(from.start==start)
            callbacks.append(callback)
        }
        let a=Walking(disk,reader)
        a.open(now:opened,calendar:calendar)
        precondition(callbacks.isEmpty && a.ledger?.start==start)
        a.sync(request:true,now:opened);a.sync(request:true,now:opened)
        precondition(callbacks.count==1 && a.busy)
        callbacks[0](.days([12456]));callbacks[0](.days([77777]))
        precondition(a.total==12456 && !a.busy)
        let writes=disk.writes
        var heroes=(0..<4).map{Profile(job:$0)}
        for _ in 0..<100 {
            a.sync(request:false,now:opened);callbacks.last!(.days([12456]))
        }
        precondition(disk.writes==writes && a.balance==12456)
        for result in [WalkReading.empty,.error,.days([-1]),.days([0]),.days([80]),.days([Int.max]),.days([12456])] {
            a.sync(request:false,now:opened);callbacks.last!(result)
            precondition(a.total==12456)
        }
        a.sync(request:false,now:opened)
        for job in 0...3 {
            precondition(a.redeem(.gold,hero:&heroes[job]) && heroes[job].coins==10000)
        }
        callbacks.last!(.days([13000]))
        precondition(a.total==13000 && a.balance==11000)
        precondition(a.redeem(.diamond,hero:&heroes[2]) && a.balance==1000)
        precondition(!a.redeem(.box,hero:&heroes[1]) && heroes[2].walkBag.diamonds==10)
        // Interruption between durable debit and writing a hero's UserDefaults.
        var restored=Profile(job:2)
        let newSession=Walking(disk,reader)
        calendar.timeZone=TimeZone(identifier:"America/Chicago")!
        newSession.open(now:opened+86400,calendar:calendar);callbacks.last!(.days([13000]))
        precondition(restored.receive(newSession.ledger!) && !restored.receive(newSession.ledger!))
        precondition(restored.coins==10000 && restored.walkBag.diamonds==10 && newSession.balance==1000)
        disk.broken=true
        precondition(!newSession.redeem(.base,hero:&restored) && restored.walkBag.count(.base)==0)
        disk.broken=false
        newSession.open(now:opened+86400);callbacks.last!(.days([13000]))
        precondition(newSession.redeem(.base,hero:&restored) && newSession.balance==0)
        precondition(!a.redeem(.base,hero:&heroes[1]))
        precondition(!newSession.redeem(.gold,hero:&restored))
        let empty=Walking(disk,reader)
        empty.open(now:opened+86400);callbacks.last!(.days([13240]))
        precondition(empty.total==13240 && empty.balance==240)
        disk.data=Data([1,2,3])
        let malformed=Walking(disk,reader)
        malformed.open(now:opened)
        precondition(!malformed.eligible && disk.data==Data([1,2,3]))
        print("First local midnight, timezone change, 100 duplicate reads, lower totals, delayed reply, concurrent saves, locked storage, 4 heroes and interrupted delivery passed")
    }
    static func uncappedDays() throws {
        let disk=Memory()
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(identifier:"Asia/Bangkok")!
        let midnight=calendar.date(from:DateComponents(year:2026,month:12,day:26))!
        var windows=[WalkPeriod](),reply:((WalkReading)->Void)?
        let reader:WalkReader={period,_,finish in windows.append(period);reply=finish}
        let game=Walking(disk,reader)
        game.open(now:midnight-30,calendar:calendar)
        game.sync(request:true,now:midnight-30,calendar:calendar)
        reply?(.days([49_999]))
        precondition(game.today==49_999 && game.balance==49_999)
        game.sync(request:false,now:midnight-25,calendar:calendar)
        reply?(.days([50_000]))
        var hero=Profile(job:1)
        precondition(game.today==50_000 && game.redeem(.diamond,hero:&hero))
        precondition(game.today==50_000 && game.balance==40_000)
        game.sync(request:false,now:midnight-10,calendar:calendar)
        reply?(.days([80_000]))
        precondition(game.today==80_000 && game.balance==70_000)
        // The open panel rolls over even inside the usual 60-second throttle.
        game.refreshIfDue(now:midnight,calendar:calendar)
        precondition(windows.count==4 && windows.last?.today==midnight && game.today==0)
        reply?(.days([80_000,0]))
        precondition(game.balance==70_000 && game.today==0)
        game.sync(request:true,now:midnight+3600,calendar:calendar)
        reply?(.days([80_000,12_345]))
        precondition(game.balance==82_345 && game.today==12_345)
        let restored=Walking(disk,reader)
        restored.open(now:midnight+4000,calendar:calendar)
        precondition(restored.balance==82_345 && restored.today==12_345)
        reply?(.days([90_000,12_345]))
        precondition(restored.balance==92_345 && restored.today==12_345)
        // Missed days, late data from a watch and a duplicate read.
        let later=midnight+3*86400+100
        for days in [[90_000,12_345,99_000,90_000,1200],[90_000,15_000,99_000,90_000,1200]] {
            restored.open(now:later,calendar:calendar)
            reply?(.days(days))
            precondition(restored.balance==270_200+days[1] && restored.today==1200)
        }
        let value=restored.ledger
        for invalid in [[],[10,-1],[WalkLedger.upperBound,1]] {
            restored.sync(request:false,now:later,calendar:calendar)
            reply?(.days(invalid))
            precondition(restored.status=="walk.error" && restored.ledger==value)
        }
        // Build 70 had uncapped earnings and an existing debit of 10,000.
        let legacy=Memory()
        legacy.data=Data(#"{"start":0,"connected":true,"earned":78000,"spent":10000,"grants":[[0,0,0,0,1,0],[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0]]}"#.utf8)
        let upgrade=Walking(legacy,reader)
        upgrade.open(now:midnight,calendar:calendar)
        reply?(.days([80_000,0]))
        precondition(upgrade.balance==70_000 && upgrade.today==0)
        for _ in 0..<2 {
            upgrade.open(now:midnight+4000,calendar:calendar)
            reply?(.days([85_000,1800]))
            precondition(upgrade.balance==76_800 && upgrade.today==1800)
        }
        let saved=try JSONDecoder().decode(WalkLedger.self,from:legacy.data!)
        precondition(saved.valid && saved.grants[0][WalkPrize.diamond.rawValue]==1)
        calendar.timeZone=TimeZone(identifier:"Asia/Tokyo")!
        upgrade.open(now:midnight+4500,calendar:calendar)
        reply?(.days([85_000,1850]))
        precondition(upgrade.balance==76_850 && upgrade.today==1850)
        print("Uncapped days, midnight reset, persistent balance, late sync, skipped days and pre-cap credit passed")
    }
    static func online() throws {
        let key="WalkCloud."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let owner=UUID().uuidString,disk=Memory(),job=1
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(defaults,accountID:owner))
        let now=Date(),day=EngineerWatch.day(at:now.timeIntervalSince1970)!
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(secondsFromGMT:25200)!
        let start=calendar.startOfDay(for:now)
        var prior=WalkLedger(now,calendar:calendar)
        precondition(prior.sync([8000],through:WalkPeriod(start:start,today:start,end:now)))
        precondition(prior.buy(.gold,hero:0,owner:owner))
        disk.data=try JSONEncoder().encode(prior)
        var reads=0,operations=[String](),fail=false
        let activity=Walking(disk){window,_,done in
            precondition(window.thai && window.start==start)
            reads+=1;done(.days([60_000]))
        }
        activity.changed={ [weak game] in game?.claimWalkRewards($0) }
        game.walking=activity
        activity.owner=owner;activity.preferences=defaults
        var state=WalkState(today:day)
        activity.api={data,finish in
            let op=data["op"] as! String
            operations.append(op)
            switch op {
            case "state":break
            case "start":
                precondition(data["legacy"] as? Int==7500 && data["credited"] as? Int==8000 && data["consent"] as? Bool==true)
                state=WalkState(today:day,wallet:UUID(),first:day,legacy:7500,earned:0,spent:0,
                    grants:Array(repeating:Array(repeating:0,count:6),count:4),version:0)
            case "sync":
                precondition(data["totals"] as? [Int]==[60_000] && data["consent"] as? Bool==true)
                state.earned=52_000;state.version=1
            case "redeem":
                let item=data["item"] as! Int
                precondition(data["version"] as? Int==state.version && data["job"] as? Int==job)
                state.spent!+=WalkPrize(rawValue:item)!.cost
                state.grants![job][item]+=1;state.version!+=1
                if fail {finish(nil);return}
            default:fatalError()
            }
            finish(state)
        }
        game.play(job);game.act(.menu(.events))
        game.checkInView.calendar=false
        precondition(operations==["state"] && reads==0 && !activity.sharing)
        game.act(.activity(.sync));game.render()
        precondition(game.buttons.contains{$0.action == .activity(.sharing(true))})
        game.act(.activity(.cancel));precondition(!activity.sharing && reads==0)
        game.act(.activity(.sync));game.act(.activity(.sharing(true)))
        precondition(reads==1 && activity.balance==59500 && activity.sharing)
        precondition(activity.ledger?.reservedFor==owner && activity.lastSteps==60_000)
        precondition(!activity.redeem(.diamond,hero:&game.b.p))
        game.act(.activity(.sync));game.act(.activity(.sharing(false)))
        precondition(!activity.sharing && activity.balance==59500)
        activity.open()
        precondition(reads==1 && activity.canSpend)
        game.act(.activity(.select(.gearBox)));game.act(.activity(.confirm(.gearBox)))
        game.act(.activity(.confirm(.gearBox)))
        precondition(activity.balance==54500 && game.p.walkBag.count(.gearBox)==1)
        precondition(game.purchaseResult?.balance==54500)
        game.act(.diamonds(.acknowledge))
        fail=true
        game.act(.activity(.select(.gold)));game.act(.activity(.confirm(.gold)))
        precondition(game.p.coins==0)
        activity.open();activity.open()
        precondition(game.p.coins==10000 && activity.balance==54000 && reads==1)
        precondition(game.p.walkBag.count(.gearBox)==1 && game.p.valid)
        var restored=game.p
        precondition(!restored.receiveWalk(state.grants![job],source:state.wallet!.uuidString,central:true))
        precondition(operations.filter{$0=="redeem"}.count==2)
        print("PASS permission, migration, no guest reuse, debit, no duplicate grants after lost response")
    }
    static func drops() {
        var rare=0
        precondition(WalkPrize.denominator==2_000)
        for roll in 0..<WalkPrize.denominator {
            let id=WalkPrize.card(roll){$0-1}
            precondition(id==29 || id==24)
            if id>=25 {rare+=1}
        }
        precondition(rare==1)
        var ledger=WalkLedger(Date())
        let day=ledger.start+3*86400
        let period=WalkPeriod(start:ledger.start,today:day,end:day+3600)
        precondition(ledger.sync(Array(repeating:50_000,count:4),through:period))
        for id in 0...28 {
            var hero=Profile(job:0)
            precondition(ledger.buy(.box,hero:0))
            hero.receive(ledger)
            let draw:(Int)->Int={bound in
                if bound==WalkPrize.denominator {return id>=25 ? 0:1}
                return id>=25 ? id-25:id
            }
            precondition(hero.useReward(.box,draw:draw) == .card(id) && hero.book.ranks[id]==1)
            precondition(hero.book.levels[id]==MonsterCard(id:id).minimum)
        }
        var hero=Profile(job:1)
        for item in [WalkPrize.job,.base,.box,.box] {precondition(ledger.buy(item,hero:1))}
        hero.receive(ledger)
        hero.level=100;hero.mastery.level=120
        precondition(hero.useReward(.base)==nil && hero.useReward(.job)==nil)
        precondition(hero.walkBag.count(.base)==1 && hero.walkBag.count(.job)==1)
        for _ in 0...1 {precondition(hero.useReward(.box,draw:{_ in 0}) == .card(25))}
        precondition(hero.book.ranks[25]==1 && hero.book.copies[25]==1 && hero.useReward(.box)==nil)
        print("1 boss roll and 1,999 regular rolls, all 30 cards reachable, duplicate cards, Base 100 and Job 120 caps passed")
    }
    static func walkPotions() {
        var hero=Profile(job:0),bag=WalkBag()
        bag.delivered[0]=6;bag.delivered[1]=6;hero.eventItems=bag
        precondition(hero.useReward(.base) == .exp(1,1,amount:1))
        precondition(hero.useReward(.job) == .exp(1,1,amount:1))
        hero.level=20;hero.baseXP=hero.need-1
        hero.mastery.level=35;hero.mastery.xp=hero.mastery.need-1
        for item in [WalkPrize.base,.job] {
            let table=item == .base ? Experience.base:Experience.job
            let old=item == .base ? hero.level:hero.mastery.level
            var run=BagRun(source:.reward(item),requested:2,before:hero)
            run.advance(&hero)
            let expected=(table[old]+25)/50+(table[old+1]+25)/50
            precondition(run.finished && run.used==2 && run.total==expected)
            precondition((item == .base ? hero.baseXP:hero.mastery.xp)==expected-1)
        }
        hero.level=99;hero.baseXP=hero.need-3
        hero.mastery.level=119;hero.mastery.xp=hero.mastery.need-7
        for item in [WalkPrize.base,.job] {
            var run=BagRun(source:.reward(item),requested:3,before:hero)
            run.advance(&hero)
            precondition(run.finished && run.used==1 && run.total==(item == .base ? 3:7))
            precondition(hero.walkBag.count(item)==2 && hero.useReward(item)==nil)
        }
        precondition(hero.level==100 && hero.mastery.level==120)
        print("2% walking potions, rounding, separate bars, recalculation on level up and keeping unused bottles at cap passed")
    }
    static func gearBoxes() throws {
        let old=Data(#"{"start":0,"connected":true,"earned":28000,"spent":17000,"grants":[[1,1,1,0,1],[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0]]}"#.utf8)
        let oldItems=Data(#"{"delivered":[1,1,1,0,1],"used":[0,1,0]}"#.utf8)
        let disk=Memory();disk.data=old
        let walk=Walking(disk){_,_,_ in}
        var p=Profile(job:0)
        p.eventItems=try JSONDecoder().decode(WalkBag.self,from:oldItems)
        precondition(p.valid && walk.balance==11000 && !p.receive(walk.ledger!))
        precondition(p.walkBag.count(.job)==0 && p.walkBag.count(.box)==1 && p.walkBag.diamonds==10)
        precondition(walk.redeem(.gearBox,hero:&p) && walk.balance==6000 && p.walkBag.count(.gearBox)==1)
        let next=Walking(disk){_,_,_ in}
        precondition(next.balance==6000 && !p.receive(next.ledger!))
        p.level=57
        p.autoOptions=AutoOptions(dropSale:DropSale(scope:.always,filter:GearFilter(mode:2)))
        p.bag=(0..<Profile.bagLimit).map{_ in Gear(slot:3,level:5,rarity:0)}
        // Already-awarded boss gear from pre-55 boxes keeps its original rolls.
        let existing=Gear.loot(level:100,slot:0,starred:true,bossID:28){$0-1}
        p.bag[0]=existing
        precondition(p.useReward(.gearBox,draw:{_ in fatalError()})==nil && p.walkBag.count(.gearBox)==1)
        p.bag.removeLast()
        guard case .gear(let item)=p.useReward(.gearBox,draw:{$0-1}) else {fatalError()}
        precondition(item.level==100 && item.bossID==29 && item.starred && item.slot==5 && p.bag.first==item)
        precondition(item.atk==165 && item.hp==618.75 && item.crit==6.25)
        precondition(p.valid && p.bag.count==150 && p.walkBag.count(.gearBox)==0 && p.coins==0)
        let restored=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(p))
        precondition(restored.valid && restored.bag[0]==item && restored.bag[1]==existing)
        var draws=[97,0,1,0,8]
        let blade=WalkPrize.gear(level:40){_ in draws.removeFirst()}
        precondition(draws.isEmpty && blade.slot==0 && blade.bossID==26 && blade.starred && blade.allAP==10)
        let tiers=[20,40,60,80,100]
        for level in 1...100 {
            var tally=[0,0,0],slots=Set<Int>(),bosses=Set<Int>()
            for roll in 0..<100 {
                let g=WalkPrize.gear(level:level){$0==100 ? roll:roll%$0}
                if let id=g.bossID {
                    precondition(g.level==tiers[id-25])
                    bosses.insert(id);tally[g.starred ? 2:1]+=1
                } else {
                    precondition(g.starred && g.level==Gear.equipmentLevel(level))
                    tally[0]+=1
                }
                slots.insert(g.slot)
            }
            precondition(tally==[92,5,3] && slots==Set(0...5) && bosses==Set(25...29))
        }
        // Both ends of each stat range must match a real drop from that boss.
        for (index,tier) in tiers.enumerated() {
            for slot in Gear.slots.indices {
                for star in [false,true] {
                    for high in [false,true] {
                        func pick(_ n:Int)->Int {high ? n-1:0}
                        var rolls=[star ? 97:92,slot,index]
                        let box=WalkPrize.gear(level:100){n in rolls.isEmpty ? pick(n):rolls.removeFirst()}
                        let drop=Gear.drop(level:tier,bossID:25+index,roll:star ? 0:25,slot:slot,draw:pick)!
                        precondition(box.level==tier && box.bossID==drop.bossID && box.starred==star && box.slot==slot)
                        precondition(box.bonuses==drop.bonuses && box.allAP==drop.allAP)
                    }
                }
            }
        }
        print("PASS legacy grants, full bag, all 100 player levels, 92/5/3 odds, boss levels 20/40/60/80/100 and stat ranges for all 6 slots")
    }
    static func menus() {
        let key="EventTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        let disk=Memory()
        game.walking=Walking(disk){_,_,cb in cb(.days([42500]))}
        game.play(1)
        let b=game.b
        func tap(_ action:Action) {
            game.render()
            guard let r=game.buttons.first(where:{$0.action==action})?.bounds else {fatalError("no \(action)")}
            game.touch(88,CGPoint(x:r.midX,y:r.midY),true);game.touch(88,nil)
        }
        func bounds() {
            game.render()
            for (idx,btn) in game.buttons.enumerated() {
                precondition(btn.bounds.minX>=0 && btn.bounds.maxX<=game.w)
                for other in game.buttons.dropFirst(idx+1) {
                    let r=btn.bounds.intersection(other.bounds)
                    precondition(r.width<=0.5 || r.height<=0.5,"\(btn.action) overlaps \(other.action)")
                }
            }
        }
        let age=b.age
        for (width,inset) in [(1067.0,16.0),(1067,80),(1300,80),(1440,94)] {
            game.w=width;game.inset=inset;game.render()
            precondition(!game.buttons.contains{$0.action == .menu(.events)})
            tap(.menu(.more));game.render()
            let events=game.buttons.filter{$0.action == .menu(.events)}
            precondition(events.count==1)
            let target=events[0].bounds
            let cards=game.buttons.first{$0.action == .menu(.album)}!.bounds
            precondition(target.minX>cards.maxX && target.midY==cards.midY && target.size==cards.size)
            for button in game.buttons where button.action != .menu(.events) {
                let overlap=target.intersection(button.bounds)
                precondition(overlap.width<0.01 || overlap.height<0.01)
            }
            tap(.resume)
        }
        game.w=1300;game.inset=80
        snapshot(game,"EventHUD")
        tap(.menu(.bag));tap(.category(true));bounds()
        precondition(game.stockedItems.isEmpty && game.bagLastPage==0)
        precondition(!game.buttons.contains{$0.action == .smith(.pick(-1))})
        snapshot(game,"NewBag")
        let starter=b.p
        b.p.supplies.counts=[0,0,3,0,5,0,0,0]
        b.p.stones.add(1,option:Affix(2,10))
        bounds()
        for id in 0..<6 {
            let slot=game.buttons.first{$0.action == .bind(id)}
            if id==2 || id==4 {precondition(slot?.bounds.midY==373)}
            else {precondition(slot==nil)}
        }
        precondition(game.stockedItems == [.option(39)])
        for id in 0..<16 {b.p.stones.add(1,option:Affix(key:id))}
        tap(.smith(.page(1)));bounds()
        precondition(game.itemPage==1)
        b.p.stones.counts[39]=0;bounds()
        precondition(game.itemPage==0 && game.bagLastPage==0)
        b.p=starter;tap(.resume)
        tap(.menu(.more));tap(.menu(.events));b.tick(0.6)
        precondition(b.screen == .events && b.age==age)
        snapshot(game,"WalkConnect")
        tap(.activity(.select(.box)));game.render()
        precondition(!game.buttons.contains{$0.action == .activity(.confirm(.box))})
        tap(.activity(.cancel));tap(.activity(.sync));b.tick(0.62)
        for width in [1067.0,1300,1440] {game.w=width;bounds()}
        game.w=1300
        tap(.activity(.select(.gold)));tap(.activity(.cancel))
        precondition(b.p.coins==0 && game.walking.total==42500)
        let order:[WalkPrize]=[.base,.job,.box,.gold,.diamond,.base,.box,.job]
        var cost=0
        for item in order {
            tap(.activity(.select(item)));bounds()
            if item == .box {snapshot(game,"WalkOrder")}
            tap(.activity(.confirm(item)))
            game.act(.activity(.confirm(item)))
            if item == .diamond {
                bounds()
                precondition(game.gemResult?.amount==10 && game.buttons.map(\.action)==[.diamonds(.acknowledge)])
                tap(.diamonds(.acknowledge))
                precondition(game.b.screen == .events && game.walking.prompt==nil)
            } else {
                precondition(game.purchaseResult?.item == .reward(item) && game.purchaseResult?.cost==item.cost)
                precondition(game.purchaseResult?.balance==game.walking.balance)
                if item == .gold {snapshot(game,"GoldReceipt")}
                tap(.diamonds(.acknowledge))
            }
            precondition(game.gemResult==nil)
            cost+=item.cost
            precondition(game.walking.balance==42500-cost && game.walking.today==42500)
        }
        precondition(cost==24500 && b.p.coins==10000 && b.p.walkBag.diamonds==10)
        tap(.activity(.sync));b.tick(0.5);snapshot(game,"Events")
        precondition(game.walking.balance==18000 && game.walking.total==42500 && b.p.valid)
        var captions=[String]()
        game.draw={ink,_,frame,_,_,_,_ in
            switch ink {
            case .label(let text,_,_,_):captions.append(text)
            default:break
            }
        }
        game.render();game.draw=nil
        precondition(captions.contains("กิจกรรมถาวร"))
        precondition(captions.contains(game.tr("walk.left",18000.formatted())))
        precondition(captions.contains(game.tr("walk.progress",42500.formatted())))
        precondition(captions.contains(game.tr("walk.ready")))
        tap(.activity(.select(.gearBox)));bounds();snapshot(game,"GearOffer")
        tap(.activity(.confirm(.gearBox)));game.act(.activity(.confirm(.gearBox)))
        precondition(game.walking.balance==13000 && b.p.walkBag.count(.gearBox)==1)
        tap(.diamonds(.acknowledge))
        tap(.resume)
        for n in 0..<12 {b.p.stones.add(4,option:Affix(n%4,15-n/4))}
        b.p.stones.add(73)
        tap(.menu(.bag));tap(.category(true));snapshot(game,"EventBag")
        tap(.activity(.select(.gearBox)));bounds();snapshot(game,"GearOpen")
        tap(.activity(.confirm(.gearBox)))
        game.act(.activity(.confirm(.gearBox)))
        precondition(game.walking.resultGear==b.p.bag.first && b.p.bag.count==1 && b.p.walkBag.count(.gearBox)==0)
        bounds();snapshot(game,"GearWon");tap(.activity(.cancel))
        precondition(saves.load(1)?.bag==b.p.bag && game.walking.resultGear==nil)
        for width in [1067.0,1300,1440] {game.w=width;bounds()}
        game.w=1300
        let before=b.p
        for item in [WalkPrize.base,.job,.box] {
            precondition(b.p.walkBag.count(item)==2)
            tap(.activity(.select(item)));tap(.activity(.confirm(item)));game.act(.activity(.confirm(item)))
            precondition(b.p.walkBag.count(item)==1)
            if item == .box {snapshot(game,"WalkCard");tap(.closeCard)}
        }
        var expected=before
        expected.gain(max(1,(before.need+25)/50));expected.mastery.gain(max(1,(before.mastery.need+25)/50))
        precondition(b.p.level==expected.level && b.p.baseXP==expected.baseXP && b.p.mastery.xp==expected.mastery.xp && b.p.mastery.level==expected.mastery.level)
        precondition(b.p.book.collected==1 && saves.load(1)?.walkBag==b.p.walkBag)
        tap(.activity(.select(.job)));tap(.activity(.confirm(.job)));bounds()
        precondition(game.stockedItems.prefix(3).elementsEqual([.reward(.base),.reward(.box),.ore]))
        precondition(!game.buttons.contains{$0.action == .activity(.select(.job))})
        print("More menu event shortcut, empty stacks, potion fallback, last item removal and page compaction passed")
        tap(.resume);game.play(2)
        tap(.menu(.more));tap(.menu(.events))
        precondition(game.walking.balance==13000 && game.p.coins==0 && game.p.walkBag.diamonds==0)
        tap(.resume);game.play(1)
        precondition(game.p.coins==10000 && game.p.walkBag.count(.box)==1 && game.p.walkBag.diamonds==10)
        game.language = .en;game.words=game.language.resources(game.paint.root)
        tap(.menu(.more));tap(.menu(.events));game.b.tick(0.8);snapshot(game,"EventsEN")
        tap(.activity(.select(.gearBox)));bounds();snapshot(game,"GearOfferEN");tap(.activity(.cancel))
        #if DEBUG
        saves.beginTrial(game.p);game.play(1);tap(.menu(.more));tap(.menu(.events))
        tap(.activity(.select(.gold)));game.act(.activity(.confirm(.gold)))
        precondition(game.walking.balance==13000 && game.p.coins==10000)
        let ledgerBefore=game.walking.ledger
        let initial=game.p
        func admin(_ cmd:AdminCommand) {tap(.admin(cmd))}
        tap(.resume);tap(.menu(.more));tap(.menu(.pause));admin(.open);admin(.tab(6))
        admin(.addReward(.diamond,100));admin(.addReward(.gold,1000000))
        admin(.resetReward(.gold));precondition(game.adminDraft!.rewards == [.diamond:100])
        admin(.clearRewards);precondition(game.adminDraft!.rewards.isEmpty)
        admin(.addReward(.base,10));tap(.resume)
        precondition(game.p.walkBag==initial.walkBag)
        tap(.language(.th));admin(.open);admin(.tab(6))
        let grants:[WalkPrize:Int]=[.base:100,.job:10,.box:1000,.gold:1000000,.diamond:1,.gearBox:10]
        for item in WalkPrize.allCases {admin(.addReward(item,grants[item]!))}
        for width in [1067.0,1300,1440] {game.w=width;bounds()}
        game.w=1300
        snapshot(game,"AdminRewards")
        admin(.apply);game.act(.admin(.apply))
        precondition(game.gemResult?.amount==1)
        tap(.diamonds(.acknowledge))
        precondition(game.walking.ledger==ledgerBefore && game.p.valid)
        for item in WalkPrize.allCases {
            precondition(game.p.rewardBalance(item)==initial.rewardBalance(item)+grants[item]!)
        }
        tap(.resume);game.play(1)
        precondition(game.p.walkBag.diamonds==11 && game.p.coins==1010000)
        tap(.menu(.bag));tap(.category(true))
        for item in [WalkPrize.base,.job,.box] {
            tap(.activity(.select(item)));tap(.activity(.confirm(item)))
            precondition(game.p.rewardBalance(item)==initial.rewardBalance(item)+grants[item]!-1)
            if item == .box {tap(.closeCard)}
        }
        let savedTrial=game.p
        tap(.resume);tap(.menu(.more));tap(.menu(.pause));tap(.language(.en));admin(.open);admin(.tab(6))
        for width in [1067.0,1300,1440] {game.w=width;bounds()}
        game.w=1300
        snapshot(game,"AdminRewardsEN")
        admin(.tab(0));admin(.switchSave)
        precondition(!saves.inTrial(1) && game.p.coins==initial.coins && game.p.walkBag==initial.walkBag)
        precondition(game.p.book==initial.book && game.walking.ledger==ledgerBefore)
        admin(.open);admin(.switchSave)
        precondition(saves.inTrial(1) && game.p.walkBag==savedTrial.walkBag && game.p.book==savedTrial.book)
        print("DEBUG grants: six exact amounts, cancel, row reset, clear, apply once, consume, trial restart, no main save or step ledger changes, TH/EN bounds passed")
        #endif
        print("All six prices, actual UI confirmation, no stale taps, trial protection, card reveal, EXP, Job EXP, currency and item persistence, 3 screen widths and 2 languages passed")
    }
    static func main() throws {
        setbuf(stdout,nil)
        accounting();try uncappedDays();try online();drops();walkPotions();try gearBoxes();menus()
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
