import Foundation
import CoreGraphics
import ImageIO

@main struct HuntTests {
    static func hero(_ job:Int,_ stage:Int=1)->Profile {
        var hero=Profile(job:job)
        hero.level=100;hero.unlockedClass=3;hero.recommend();hero.stage=stage;hero.highest=50;hero.mastery.level=30
        hero.mastery.learn(6,base:70)
        hero.mastery.assign(6,slot:0)
        return hero
    }
    static func vanish() {
        var p=hero(3)
        for id in [1,2,3,9] {p.mastery.learn(id,base:100)}
        let dt=1.0/120
        for id in [0,1,6,9] {
            let b=Battle(p,seed:123)
            b.enemies=[];b.cast(2)
            let cooldown=b.remaining(2)
            precondition(b.concealed && b.heroOpacity==0.70)
            b.cast(3);precondition(b.concealed && b.buffs[3]>0)
            if id>0 {
                let mana=b.mp;b.mp=0;b.cast(id);b.mp=mana
                precondition(b.concealed && b.swing==0)
            }
            b.cast(id)
            precondition(b.swing>0 && !b.concealed && b.remaining(2)==cooldown)
        }
        let b=Battle(p,seed:123),f=Foe(0,1,285,0,20)
        b.enemies=[f];f.active=true
        b.bullets=[Bullet(x:b.x,y:b.y+44,vx:1,vy:0,damage:8,r:12,color:0,kind:.bolt)]
        b.cast(2);precondition(!f.active)
        b.think(f,dt);precondition(!f.active)
        b.inv=0;b.shield=1;b.hurt(30,0);precondition(b.concealed && b.hp==p.maxHP)
        b.shield=0;b.tick(dt)
        precondition(!b.concealed && b.hp<p.maxHP && b.remaining(2)>0 && b.bullets.isEmpty)
        b.think(f,dt);precondition(f.active)
        let c=Battle(p,seed:4)
        c.enemies=[Foe(0,1,c.x,0,0)];c.inv=0;c.cast(2);c.tick(dt)
        precondition(!c.concealed && c.hp<p.maxHP)
        // Both sources can be active at once. Only the skill breaks.
        p.book.collect(28,80);precondition(p.book.toggle(28))
        p.book.collect(MonsterCard.daruma,80);precondition(p.book.toggle(MonsterCard.daruma))
        for outgoing in [false,true] {
            let card=Battle(p,seed:10)
            card.timers(dt);card.inv=0
            let remaining=card.p.book.veilTime
            card.cast(2);card.cast(Skill.seeker)
            precondition(card.remaining(Skill.seeker)>0 && card.concealed && card.p.veiled)
            if outgoing {card.cast(0)} else {card.hurt(12,0)}
            precondition(!card.concealed && card.p.veiled && card.p.book.veilTime==remaining)
            precondition(card.p.crit==100 && card.remaining(2)>0)
        }
        let duo=Battle(hero(0),seed:3)
        var member=hero(3);member.mastery.learn(2,base:100)
        let partner=Companion(member,lease:"test",owner:"duo",life:1)
        duo.ally=partner;partner.summon=false;partner.x=duo.x
        let mob=Foe(0,1,duo.x+75,0,0);mob.stun=5;duo.enemies=[mob]
        partner.tick(duo,dt)
        precondition(partner.opacity==0.70)
        for _ in 0..<60 {partner.tick(duo,dt)}
        precondition(partner.opacity==1 && partner.motion.attack != nil)
        print("PASS Vanish, 70% opacity, threat, contact, incoming shots, Duo and independent Rift Ryujin")
    }
    static func swordProtection() {
        for rank in 1...10 {
            var p=hero(0)
            p.mastery.ranks[10]=rank
            let duration=rank<=5 ? 10.0:20.0
            let b=Battle(p,seed:1)
            b.inv=0;b.hp=p.maxHP*0.25
            b.mp=0;b.cast(10);precondition(b.shieldTime==0)
            b.mp=p.maxMP;b.cast(10)
            precondition(b.shieldTime==duration && p.skill(10).text.contains("อมตะ \(Int(duration)) วิ"))
            b.hurt(99,0,contact:true)
            precondition(b.hp==p.maxHP*0.25 && b.inv==0)
            b.pauseForInterruption();b.tick(1);b.screen = .field
            b.timers(duration-0.01);b.cast(10)
            let prior=b.hp
            b.hurt(99,0,spell:true)
            precondition(b.hp==prior && b.shieldTime>0)
            b.timers(0.01)
            precondition(b.shieldTime==0 && b.buffs[10]>0 && b.hp>prior)
            precondition(abs(b.hp-p.maxHP*(0.25+duration*0.02))<1e-6)
            let before=b.hp
            b.hurt(99,0);precondition(b.hp==before-99)
        }
        for job in 1...3 {
            var p=hero(job);p.mastery.learn(10,base:100)
            let b=Battle(p,seed:1);b.cast(10)
            precondition(b.shieldTime==0 && b.buffs[10]>0)
        }
        var p=hero(0);p.mastery.ranks[10]=6
        for elapsed in [0.0,18.0] {
            let b=Battle(p,seed:3)
            b.cast(10);b.timers(elapsed);b.cast(6)
            precondition(b.queue.count==3)
            b.resolve(b.queue[2])
            precondition(b.shield==5 && b.shieldTime==max(20-elapsed,5))
            b.timers(2);precondition(b.shieldTime==max(18-elapsed,3))
            b.load(1);precondition(b.shieldTime==0)
        }
        let b=Battle(p,seed:4),raid=WorldFight(UUID(),0)
        raid.setup(b,WorldFight.maxHP);b.inv=0;b.cast(10)
        raid.beam=0.5;raid.advance(b,0.01);precondition(b.hp==p.maxHP)
        b.timers(20);raid.advance(b,0.01);precondition(b.hp<p.maxHP)
        print("PASS sword immunity: all ranks, HP regen, overlaps, expiry, resets, other jobs and raid beam")
    }
    static func buffTimings() {
        for job in 0...3 {
            let ids=job==3 ? [2,3,7,10]:[3,7,10]
            precondition((0..<12).filter{hero(job).skill($0).buff}==ids)
            for id in ids {
                let vanish=id==2
                let duration=vanish ? 10.0:120.0,delay=vanish ? 15.0:60.0
                var p=hero(job)
                for rank in 1...10 {
                    p.mastery.learn(id,base:100)
                    let skill=p.skill(id)
                    precondition(skill.rank==rank && skill.cooldown==delay)
                    precondition(abs(skill.duration-duration-Double(rank-1)*(vanish ? 0.15:0.32))<1e-9)
                    let b=Battle(p,seed:42)
                    b.cast(id)
                    precondition(b.buffs[id]==skill.duration && b.remaining(id)==delay)
                    b.pauseForInterruption();b.tick(2);b.screen = .field
                    precondition(b.buffs[id]==skill.duration && b.remaining(id)==delay)
                    b.timers(skill.duration-0.01)
                    precondition(b.buffs[id]>0 && b.concealed==vanish)
                    b.timers(0.01)
                    precondition(b.buffs[id]==0 && !b.concealed)
                }
                p.book.collect(27,60);p.book.toggle(27)
                precondition(p.skill(id).cooldown==delay-1)
                var first=hero(job)
                first.mastery.learn(id,base:100)
                let b=Battle(first,seed:8)
                b.cast(id);b.timers(delay-0.01)
                let mp=b.mp
                b.cast(id);precondition(b.mp==mp && b.remaining(id)>0)
                b.timers(0.01);b.cast(id)
                precondition(b.mp==mp-Double(first.skill(id).mp) && b.buffs[id]==duration)
            }
        }
        // An available button must not cause AUTO to refresh a live buff.
        var p=hero(0);p.mastery.learn(3,base:100);p.mastery.slots=[0,3,-1,-1,-1]
        let b=Battle(p,seed:7)
        let target=Foe(0,85,b.x+55,0,0)
        b.enemies=[target];b.toggleHunt();b.hunter.target=target
        b.cast(3)
        for _ in 0..<7200 {b.timers(1.0/120)}
        let mp=b.mp
        b.autoAttack()
        precondition(b.mp==mp && b.cooldowns[3]==0 && abs(b.buffs[3]-60)<1e-8)
        for _ in 0..<7200 {b.timers(1.0/120)}
        precondition(b.buffs[3]==0)
        b.swing=0;b.attack=0;b.autoAttack()
        precondition(b.mp<mp && b.buffs[3]==120 && b.cooldowns[3]==60)
        print("12 buffs and Vanish at all ranks, pause, recast, cooldown card and AUTO renewal passed")
    }
    static func elixirs() {
        let legacy=Data(#"{"counts":[5,4,3,2,1,0],"shortcuts":[2,4]}"#.utf8)
        let stock=try! JSONDecoder().decode(Supplies.self,from:legacy)
        precondition(stock.valid && stock.counts==[5,4,3,2,1,0,0,0] && stock.shortcuts==[2,4,6,7])
        let key="Elixirs."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(d))
        game.play(0)
        let b=game.b
        b.p.coins=19_999
        for id in [Supply.attack,Supply.armor] {
            precondition(Supply.cost(id)==20_000 && b.p.buyLimit(id)==0 && !b.p.purchase(id,1))
            precondition(b.p.coins==19_999)
        }
        b.p.coins=80_000
        precondition(!b.p.purchase(6,5) && b.p.buyLimit(6)==4)
        precondition(b.p.purchase(6,2) && b.p.purchase(7,2) && b.p.coins==0 && !b.p.purchase(7,1))
        let base=b.p,peer=DuelHero(base)
        precondition(b.drink(2) && !b.drink(2) && b.p.atk==base.atk+300 && b.p.defense==base.defense)
        b.timers(41)
        precondition(b.drink(3) && !b.drink(3) && b.p.defense==base.defense+300)
        precondition(b.p.supplies.counts.suffix(2)==[1,1])
        precondition(DuelHero(b.p).power==peer.power && DuelHero(b.p).armor==peer.armor)
        b.timers(85.5)
        snapshot(game,"ElixirHUD")
        game.suspend()
        let reload=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(d))
        reload.play(0)
        let field=reload.b
        precondition(field.p.attackTime==473.5 && field.p.armorTime==514.5)
        field.pauseForInterruption();field.tick(8000)
        precondition(field.p.attackTime==473.5 && field.p.atk==base.atk+300)
        field.screen = .field;field.timers(473.5)
        precondition(field.p.attackTime==nil && field.p.atk==base.atk && field.p.armorTime==41)
        field.timers(41)
        precondition(field.p.defense==base.defense && field.p.armorTime==nil)
        reload.act(.menu(.bag));reload.act(.category(true))
        reload.act(.bind(0));reload.act(.resume)
        precondition(field.p.supplies.shortcuts==[0,3,6,7])
        precondition(field.drink(2) && field.drink(3))
        snapshot(reload,"EmptyElixirs")
        precondition(!reload.buttons.contains{$0.action == .drink(2) || $0.action == .drink(3)})
        precondition(reload.buttons.filter{$0.action == .menu(.shop)}.count==3)
        print("PASS shop, active timers after last dose, old stock, suspend/reload, PvP and automatic slots")
    }
    static func engineerWatch() throws {
        let suite=UUID().uuidString
        let store=try CloudSave.open(suite)
        defer {CloudSave.erase(store)}
        var elapsed=0.0
        let midnight=20_800.0*86400-7*3600
        store.bossClock=BossClock(signedIn:true,elapsed:{elapsed})
        var hero=Profile(job:2)
        hero.coins=4_000;hero.lessons=LessonRecord(muted:true)
        store.write(hero)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        game.play(2)
        let b=game.b
        func tap(_ action:Action) {
            game.render()
            guard let pt=game.buttons.first(where:{$0.action==action})?.bounds else {fatalError("Missing \(action)")}
            game.touch(1,CGPoint(x:pt.midX,y:pt.midY),true);game.touch(1,nil)
        }
        func checkBounds() {
            for width in [1067.0,1300,1440] {
                game.w=width;game.render()
                for (index,button) in game.buttons.enumerated() {
                    precondition(button.bounds.minX>=0 && button.bounds.maxX<=width)
                    for other in game.buttons.dropFirst(index+1) {
                        let r=button.bounds.intersection(other.bounds)
                        precondition(r.width<=0.5 || r.height<=0.5,"\(button.action) overlaps \(other.action)")
                    }
                }
            }
            game.w=1300
        }
        tap(.menu(.shop))
        game.render()
        precondition(!game.buttons.contains{$0.action == .watch(.offer)})
        store.bossClock.accept(midnight-1)
        precondition(EngineerWatch.day(at:b.now())==20799)
        checkBounds()
        snapshot(game,"EngineerShop")
        tap(.watch(.offer));checkBounds();tap(.watch(.cancel))
        game.act(.watch(.buy))
        precondition(b.p.watch==nil && b.p.coins==4000)
        b.p.coins=999
        tap(.watch(.offer));game.act(.watch(.buy))
        precondition(b.p.watch==nil && b.p.coins==999)
        b.p.coins=4000
        tap(.watch(.offer));snapshot(game,"EngineerBuy");tap(.watch(.buy))
        game.act(.watch(.buy));game.render()
        precondition(b.p.watch?.count==1 && b.p.coins==3000 && b.p.expMultiplier==1)
        precondition(!game.buttons.contains{$0.action == .watch(.offer)})
        precondition(game.purchaseResult?.item == .watch && game.purchaseResult?.cost==1000)
        snapshot(game,"WatchReceipt");tap(.diamonds(.acknowledge));snapshot(game,"EngineerSold")
        var other=store.loadOrCreate(1)
        other.coins=1_000
        precondition(!other.buyWatch(on:20799,accountDay:store.lastWatchDay(for:1)) && !other.useWatch())
        precondition(try! CloudSave.open(suite).lastWatchDay(for:3)==20799)
        elapsed=1
        precondition(EngineerWatch.day(at:b.now())==20800)
        tap(.watch(.offer));tap(.watch(.buy));tap(.diamonds(.acknowledge));tap(.resume)
        tap(.menu(.bag));tap(.category(true));checkBounds()
        snapshot(game,"EngineerBag")
        tap(.watch(.inspect));snapshot(game,"EngineerUse")
        precondition(!game.buttons.contains{$0.action == .watch(.select(2))})
        let inBag=b.p.watch
        for n in [Int.min,0,2,3,4,Int.max] {
            precondition(!b.p.useWatch(n) && b.p.watch==inBag)
            if n != 2 {precondition(!b.p.useWatch(n,pass:true) && b.p.watch==inBag)}
            game.act(.watch(.select(n)));game.act(.watch(.use(n)))
            precondition(game.watchPrompt == .use(1) && b.p.watch==inBag)
        }
        tap(.watch(.cancel))
        game.act(.watch(.use(1)))
        precondition(b.p.watch?.count==2 && b.p.expMultiplier==1)
        tap(.watch(.inspect));tap(.watch(.use(1)));game.act(.watch(.use(1)))
        precondition(b.p.expMultiplier==2 && b.p.watch?.time=="1:00:00" && b.p.watch?.count==1)
        b.tick(1);precondition(b.p.watch?.remaining==3599)
        tap(.resume);b.timers(599);precondition(b.p.watch?.time=="0:50:00")
        game.suspend()
        let reopened=try CloudSave.open(suite)
        precondition(reopened.load(2)?.watch==b.p.watch)
        tap(.resume);tap(.menu(.bag));tap(.category(true));tap(.watch(.inspect))
        checkBounds()
        // A new selection replaces ×2 only on confirmation. Keep the original timer on cancel or error.
        tap(.watch(.cancel));tap(.resume)
        store.accountWarpUntil=b.now()+60
        tap(.menu(.shop));tap(.watch(.offer));tap(.watch(.buy));tap(.diamonds(.acknowledge));tap(.resume)
        b.timers(2700)
        precondition(b.p.watch?.time=="0:05:00" && b.p.watch?.count==2)
        tap(.menu(.bag));tap(.category(true));tap(.watch(.inspect))
        snapshot(game,"EngineerFiveLeft")
        let fiveLeft=b.p.watch
        precondition(!b.p.useWatch(3,pass:true) && b.p.watch==fiveLeft)
        checkBounds();tap(.watch(.select(2)));snapshot(game,"EngineerTwo")
        precondition(!game.buttons.contains{$0.action == .watch(.select(3))})
        precondition(b.p.watch==fiveLeft)
        tap(.watch(.cancel))
        precondition(b.p.watch==fiveLeft && store.load(2)?.watch==fiveLeft)
        tap(.watch(.inspect))
        precondition(game.watchPrompt == .use(1))
        tap(.watch(.select(2)))
        elapsed+=60
        game.act(.watch(.use(2)));game.render()
        precondition(!b.warpAllowed() && b.p.watch==fiveLeft && store.load(2)?.watch==fiveLeft)
        precondition(!game.buttons.contains{$0.action == .watch(.use(2))})
        precondition(game.buttons.contains{$0.action == .watch(.select(1))})
        store.accountWarpUntil=b.now()+90000
        tap(.watch(.select(2)));tap(.watch(.use(2)));game.act(.watch(.use(2)));tap(.resume)
        precondition(b.p.expMultiplier==4 && b.p.watch?.remaining==1800 && b.p.watch?.count==0)
        precondition(!game.stockedItems.contains(.watch))
        snapshot(game,"EngineerHUD")
        let clean=b.p
        b.p.attackTime=600;b.p.armorTime=600;b.shield=1
        for i in [3,7,10] {b.buffs[i]=120}
        for i in [25,28] {b.p.book.collect(i,MonsterCard(id:i).minimum);b.p.book.toggle(i)}
        b.p.book.healing=CardHealing(duration:5)
        game.w=1067;game.render()
        let badges=game.buttons.filter{if case .inspectBuff=$0.action {return true};return false}
        precondition(badges.count==6 && badges.allSatisfy{$0.bounds.minX>=game.inset+117 && $0.bounds.maxX<game.mid-138})
        precondition(Set(badges.map{$0.bounds.midY}).count==2)
        for item in badges {
            precondition(!game.buttons.contains{$0.action != item.action && $0.bounds.intersects(item.bounds)})
        }
        snapshot(game,"EngineerBuffs")
        game.w=1300;b.p=clean;b.shield=0
        for i in [3,7,10] {b.buffs[i]=0}
        b.timers(7.5);elapsed+=86400
        game.words=Language.en.resources(game.paint.root)
        b.p.coins=4100
        tap(.menu(.shop))
        for i in 0..<3 {
            tap(.watch(.offer))
            if i==0 {snapshot(game,"EngineerBuyEN")}
            tap(.watch(.buy));tap(.diamonds(.acknowledge))
        }
        tap(.resume)
        precondition(b.p.watch?.remaining==1792.5 && b.p.coins==2000 && b.p.watch?.count==3)
        tap(.menu(.bag));tap(.category(true));tap(.watch(.inspect))
        let fourActive=b.p.watch
        elapsed+=3600
        precondition(!b.warpAllowed() && !b.p.useWatch(3) && b.p.watch==fourActive)
        store.accountWarpUntil=b.now()+1
        tap(.watch(.select(3)));checkBounds();snapshot(game,"EngineerUseSix")
        game.act(.watch(.use(1)))
        precondition(b.p.watch==fourActive && game.watchPrompt == .use(3))
        tap(.watch(.use(3)));game.act(.watch(.use(3)));tap(.resume)
        elapsed+=1
        precondition(!b.warpAllowed() && b.p.expMultiplier==6 && b.p.watch?.remaining==1200 && b.p.watch?.count==0)
        let restore=try CloudSave.open(UUID().uuidString)
        defer {CloudSave.erase(restore)}
        let cloud=try CloudSave.restore(CloudSave(store).encode(),to:restore,revision:1)
        precondition(cloud.load(2)?.watch==b.p.watch && cloud.lastWatchDay(for:0)==20801)
        precondition(cloud.loadOrCreate(0).watch==nil && cloud.loadOrCreate(0).expMultiplier==1)
        precondition(!other.buyWatch(on:20801,accountDay:cloud.lastWatchDay(for:1)))
        precondition(other.buyWatch(on:20802,accountDay:cloud.lastWatchDay(for:1)) && other.coins==0)
        // Without a pass, replace a running ×6 with a single ×2. A double tap spends only one.
        let beforeExtra=b.p
        let extraKey="WatchExtra-"+UUID().uuidString
        let extraDefaults=UserDefaults(suiteName:extraKey)!
        defer {extraDefaults.removePersistentDomain(forName:extraKey)}
        let extraStore=Saves(extraDefaults)
        var initial=b.p
        precondition(initial.buyWatch(on:20802,accountDay:20801))
        initial.watch?.tick(600)
        extraStore.write(initial)
        let extraGame=Game(URL(fileURLWithPath:"Art",isDirectory:true),extraStore)
        extraGame.play(2)
        extraGame.act(.menu(.bag));extraGame.act(.category(true));extraGame.act(.watch(.inspect))
        snapshot(extraGame,"EngineerReplaceSix")
        precondition(extraGame.buttons.contains{$0.action == .watch(.use(1))})
        precondition(!extraGame.buttons.contains{$0.action == .watch(.select(2))})
        precondition(extraGame.p.watch==initial.watch && initial.watch?.time=="0:10:00")
        extraGame.act(.watch(.use(1)));extraGame.act(.watch(.use(1)))
        precondition(extraGame.p.expMultiplier==2 && extraGame.p.watch?.time=="1:00:00")
        precondition(extraGame.p.watch?.count==0 && extraStore.load(2)?.watch==extraGame.p.watch)
        // Cover every switch, including the same tier, with spare stock and partial seconds left.
        for old in 1...3 {
            var running=Profile(job:2)
            running.coins=20_000
            for day in 1...7 {precondition(running.buyWatch(on:day,accountDay:day-1))}
            precondition(running.useWatch(old,pass:true))
            running.watch?.tick(75.5)
            for (i,seconds) in [3600.0,1800.0,1200.0].enumerated() {
                let n=i+1
                var changed=running
                precondition(changed.useWatch(n,pass:n>1))
                precondition(changed.valid && changed.expMultiplier==2*n && changed.watch?.remaining==seconds)
                precondition(changed.watch?.count==7-old-n && changed.watch?.day==7)
            }
        }
        var legacy=beforeExtra
        for json in [#"{"day":20801,"count":1,"stacks":6,"remaining":7100}"#,
                     #"{"day":20801,"count":1,"stacks":3,"remaining":7200,"extraTime":6600}"#] {
            let prior=try JSONDecoder().decode(EngineerWatch.self,from:Data(json.utf8))
            legacy.watch=prior
            precondition(legacy.valid && legacy.expMultiplier==6 && legacy.watch==prior)
            let loaded=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(legacy))
            precondition(loaded.valid && loaded.watch==prior)
            precondition(legacy.useWatch() && legacy.expMultiplier==2 && legacy.watch?.remaining==3600)
            precondition(legacy.watch?.count==0 && legacy.valid)
        }
        // An expired buff can still be replaced while its selection sheet is open.
        extraGame.b.p=initial
        extraGame.act(.watch(.inspect))
        extraGame.b.timers(600)
        extraGame.render()
        precondition(extraGame.p.expMultiplier==1 && extraGame.buttons.contains{$0.action == .watch(.use(1))})
        extraGame.act(.watch(.use(1)))
        precondition(extraGame.p.expMultiplier==2 && extraGame.p.watch?.remaining==3600)
        var saved=b.p
        saved.level=40;saved.mastery.level=45
        func base(_ p:Profile)->Int {Experience.base[..<p.level].reduce(0,+)+p.baseXP}
        func job(_ p:Profile)->Int {Experience.job[..<p.mastery.level].reduce(0,+)+p.mastery.xp}
        for (gap,percent) in [(-1,100),(5,100),(6,75),(10,75),(11,50),(15,50),(16,25),(20,25),(21,10),(25,10),(26,5),(60,5)] {
            let foe=Foe(0,saved.level+gap,1000,0,0)
            let raw=Experience.reward(foe.level,boss:false)
            let result=saved.experience(for:foe)
            precondition(Experience.huntPercent(hero:saved.level,enemy:foe.level)==percent)
            precondition(result.base==max(1,(raw.base*percent+50)/100)*6)
            precondition(result.job==max(1,(raw.job*percent+50)/100)*6)
        }
        for id in [0,25,29] {
            let field=Battle(saved,seed:34)
            let f=Foe(id,id==29 ? 100:20,1000,0,0)
            let amount=Experience.reward(f.level,boss:f.boss)
            field.reward(f,persist:false)
            let scale=f.boss ? 1:6
            precondition(field.exp==scale*amount.base && field.jobExp==scale*amount.job)
            precondition(base(field.p)-base(saved)==field.exp && job(field.p)-job(saved)==field.jobExp)
            precondition(field.gold==f.goldReward)
        }
        var rewards=saved
        let q=Quest.all[0]
        precondition(rewards.transact(q,at:q.giver) && rewards.transact(q,at:q.recipient))
        precondition(base(rewards)-base(saved)==q.baseEXP(for:saved) && job(rewards)==job(saved))
        var bag=WalkBag()
        bag.delivered[0]=1;bag.delivered[1]=1;rewards.eventItems=bag
        let baseBottle=max(1,(rewards.need+25)/50),jobBottle=max(1,(rewards.mastery.need+25)/50)
        precondition(rewards.useReward(.base) != nil && rewards.useReward(.job) != nil)
        precondition(base(rewards)-base(saved)==q.baseEXP(for:saved)+baseBottle && job(rewards)-job(saved)==jobBottle)
        rewards.level=99;rewards.mastery.level=119
        rewards.baseXP=rewards.need-1;rewards.mastery.xp=rewards.mastery.need-1
        let capped=Battle(rewards,seed:5)
        capped.reward(Foe(0,1,1200,0,0),persist:false)
        precondition(capped.p.level==100 && capped.p.mastery.level==120 && capped.p.valid)
        b.timers(1199.75);precondition(b.p.expMultiplier==6 && !b.p.useWatch())
        b.timers(0.25);precondition(b.p.expMultiplier==1 && b.p.watch?.stacks==0 && b.p.watch?.day==20801)
        precondition(store.load(2)?.expMultiplier==1 && store.lastWatchDay(for:3)==20801)
        precondition(b.p.buyWatch(on:20802,accountDay:20801) && b.p.useWatch() && b.p.expMultiplier==2)
        var countdown=b.p.watch!
        for _ in 0..<431999 {countdown.tick(1.0/120)}
        precondition(countdown.multiplier==2 && countdown.time=="0:00:01")
        countdown.tick(1.0/120)
        precondition(countdown.remaining==0 && countdown.multiplier==1 && countdown.valid)
        print("PASS Engineer Watch: Bangkok midnight, four slots, cloud, price, double taps, pause, ×2 60 min / ×4 30 min / ×6 20 min, pass, stock, all 9 replacements, cancel, legacy, expiry, kills, quests, bottles, level caps")
    }
    static func main() {
        try! engineerWatch()
        elixirs()
        setbuf(stdout,nil)
        swordProtection();vanish();buffTimings()
        for j in 0...3 {
            for direction in [-1.0,1.0] {
                let b=Battle(hero(j),seed:1)
                b.viewWidth=1200;b.cam=400;b.camY=345;b.x=1000;b.y=390;b.face=direction
                let coords=[(400.0,450.0),(600,200),(600,800),(601,450),(300,610),(-300,450),(100,451),(150,580)]
                func foe(_ dx:Double,_ mid:Double)->Foe {
                    let f=Foe(0,100,1000+direction*dx,mid-Species.all[0].size*0.44,10)
                    f.stun=100;return f
                }
                let targets=coords.map{foe($0.0,$0.1)}
                b.enemies=targets
                b.use(-1)
                let expected=[[0,6],[0,1,2,4,5,6,7],[0,1,2,4,6],[0,6]][j]
                precondition(b.queue.count==3 && b.invocations.first?.field?.span==600)
                let later=foe(250,450)
                b.enemies.append(later);b.x+=direction*350;b.cam+=direction*350;b.camY+=205
                b.face *= -1
                var hits=Array(repeating:0,count:targets.count)
                for _ in 0..<131 {
                    let h=targets.map{$0.hp}
                    b.tick(1.0/120)
                    for n in targets.indices where targets[n].hp<h[n] {hits[n]+=1}
                    if hits[0]<3 {precondition(b.shield==0)}
                }
                for n in targets.indices {precondition(hits[n]==(expected.contains(n) ? 3:0),"job \(j) index \(n) hits \(hits)")}
                precondition(later.hp==later.full)
                b.inv=0;let before=b.hp;b.hurt(99,800)
                precondition((j==0 && b.shield>4.55 && b.shield<=5 && b.hp==before) || (j != 0 && b.hp<before))
                if j==0 {
                    b.timers(b.shield);b.hurt(99,800)
                    precondition(b.hp<before)
                }
                b.swing=0;b.attack=0
                let previous=b.swingID
                b.use(-1)
                precondition(b.swingID==previous && b.attack==0 && b.swing==0)
                b.use(0)
                precondition(b.swingID == -1 && b.attack>0)
                b.shield=2;b.flinch=0.1;b.contactGrace=1;b.toggleHunt()
                b.load(1);precondition(b.shield==0 && b.flinch==0 && b.contactGrace==0 && !b.hunter.enabled)
                precondition(b.invocations.isEmpty && b.queue.isEmpty)
            }
        }
        print("3 pulses, both directions, edges, movement, invulnerability and dedicated basic slot passed")
        for j in 0...3 {
            let b=Battle(Profile(job:j),seed:42)
            let m=Foe(0,20,b.x+45,0,0);m.stun=10
            b.mp=0;b.enemies=[m];b.held=true
            for _ in 0..<240 {b.tick(1.0/120)}
            precondition(b.mp==0)
            if j==1 {b.buffs[3]=1;b.timers(0.5);precondition(b.mp>0 && b.mp<=b.p.maxMP)}
            let before=b.hp;b.inv=0;m.stun=0;m.x=b.x+10
            b.held=false;b.freeze=0;b.tick(1.0/120)
            precondition(b.hp<before && b.flinch>0 && b.vx<0)
            let after=b.hp
            for _ in 0..<15 {b.tick(1.0/120)}
            precondition(b.hp==after)
        }
        for id in 0..<30 {
            let b=Battle(Profile(job:0))
            let f=Foe(id,20,b.x+36,0,0)
            f.timer=1.2
            // At 120 Hz, a 1.2 s timer used to take 432 frames for normal foes.
            // At 85% frequency, round up to the first tick that starts the cast.
            let frames=f.boss ? 144:Int(ceil(432.0/0.85))
            for _ in 1..<frames {b.think(f,1.0/120)}
            precondition(f.cast<=0)
            b.think(f,1.0/120)
            precondition(f.cast>0)
        }
        print("MP, hit response and 30 attack clocks passed")
        let id="Supplies."+UUID().uuidString,d=UserDefaults(suiteName:id)!
        defer {d.removePersistentDomain(forName:id)}
        let saves=Saves(d)
        d.set(1.0,forKey:"shop.warp.guest") // Verify standard prices with an expired pass.
        var old=Profile(job:1)
        old.coins=142
        var json=try! JSONSerialization.jsonObject(with:JSONEncoder().encode(old)) as! [String:Any]
        json["stock"]=nil;json["potions"]=7
        d.set(try! JSONSerialization.data(withJSONObject:json),forKey:"slot.1")
        let back=saves.load(1)!
        precondition(back.supplies.counts==[0,0,7,0,0,0,0,0] && back.coins==142)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0)
        precondition(game.p.supplies.counts==[100,0,0,100,0,0,0,0])
        func tap(_ action:Action) {
            game.render()
            guard let pt=game.buttons.first(where:{$0.action==action})?.bounds else {
                fatalError("Missing \(action) on \(game.b.screen)")
            }
            game.touch(1,CGPoint(x:pt.midX,y:pt.midY),true);game.touch(1,nil)
        }
        game.b.p.coins=Supply.cost(6)+Supply.cost(7)
        tap(.menu(.shop));tap(.openOrder(6));tap(.purchase(6));tap(.diamonds(.acknowledge));tap(.openOrder(7));tap(.purchase(7));tap(.diamonds(.acknowledge))
        precondition(game.b.p.coins==0)
        tap(.resume)
        tap(.drink(2));tap(.drink(3))
        precondition(game.p.attackTime==600 && game.p.armorTime==600)
        game.b.p.coins=Supply.cost(5)+(0..<6).map(Supply.cost).reduce(0,+)*10
        tap(.menu(.bag));tap(.category(true));tap(.menu(.shop))
        for n in 0..<6 {
            tap(.openOrder(n));precondition(game.quantity==1)
            tap(.quantity(11));tap(.quantity(10));tap(.purchase(n))
            precondition(game.purchaseResult?.item == .potion(n) && game.purchaseResult?.count==10)
            tap(.diamonds(.acknowledge))
        }
        precondition(game.p.coins==Supply.cost(5) && !game.b.p.purchase(5,10))
        snapshot(game,"Shop")
        tap(.resume);tap(.bind(2));tap(.bind(4));snapshot(game,"Supplies");tap(.resume)
        precondition(game.b.screen == .field && game.b.camp?.zone==0)
        tap(.warp)
        precondition(game.b.camp==nil && game.b.stage.id==1)
        game.b.hp=1;game.b.mp=0
        tap(.drink(0));tap(.drink(1));tap(.drink(0))
        precondition(game.b.hp==1+ceil(game.p.maxHP/2) && game.b.mp==ceil(game.p.maxMP*0.35))
        let saved=saves.load(0)!
        precondition(saved.supplies.counts==[110,10,9,110,9,10,0,0] && saved.supplies.shortcuts==[2,4,6,7])
        precondition((0..<10000).compactMap(Supply.drop).count==2400)
        let loot=Battle(Profile(job:0),seed:181)
        for _ in 0..<200 {loot.reward(Foe(0,1,300,0,2))}
        for n in 0..<2 {precondition(loot.p.supplies.counts[(n*3)..<(n*3+3)].reduce(0,+)>100)}
        // On arrival the warp prompt takes priority over AUTO. Walk clear first.
        game.b.right=true
        for _ in 0..<72 {game.b.move(1.0/120)}
        game.b.right=false
        precondition(game.b.nearGate==nil && game.b.stage.id==1)
        tap(.toggleHunt);precondition(game.b.hunter.enabled)
        game.render()
        game.touch(1,game.stickCenter,true)
        game.touch(1,CGPoint(x:game.stickCenter.x+70,y:game.stickCenter.y))
        game.touch(1,nil)
        precondition(!game.b.hunter.enabled)
        print("Old and new saves, drops, purchase limits, shortcuts and menu touch targets passed")
        for j in 0..<4 {
            game.b=Battle(hero(j,35),seed:76)
            let b=game.b
            b.viewWidth=game.w;b.cam=0;b.x=321
            b.face=1;b.use(-1)
            for _ in 0..<55 {b.tick(1.0/120)}
            snapshot(game,"Master\(j)")
            if j==0 {
                for _ in 0..<87 {b.tick(1.0/120)}
                tap(.toggleHunt)
                precondition(b.shield>0)
                b.combo=16;b.window=1
                var labels=[String](),domes=0
                game.draw={ink,_,rect,_,alpha,_,plus in
                    if case .label(let text,_,_,_)=ink {labels.append(text)}
                    if case .swordDome=ink {
                        precondition(rect.height>HeroPose.height && alpha>0 && alpha<1 && !plus)
                        domes+=1
                    }
                    if case .flare("ring",0x92ffff)=ink {preconditionFailure("old cyan ring")}
                    if case .flare("ring",0x61faff)=ink {preconditionFailure("vertical shield ring")}
                    if case .flare("sigil",0x67afff)=ink {preconditionFailure("vertical shield sigil")}
                }
                game.render();game.draw=nil
                precondition(domes==1)
                precondition(labels.contains{$0.contains("COMBO")} && !labels.contains{$0.hasPrefix("อมตะ")})
                precondition(game.buttons.contains{$0.action == .inspectBuff(12)})
                snapshot(game,"Shield")
            }
        }
        // Render a single glass shell for the longer active timer, even after
        // the short Phoenix casting animation has ended or both skills overlap.
        for rank in [5,6] {
            var player=hero(0,35)
            player.mastery.ranks[10]=rank
            player.reduced=rank==5
            game.b=Battle(player,seed:76)
            let b=game.b
            b.x=321;b.enemies=[];b.cast(10)
            func domes(_ render:()->Void)->[CGRect] {
                var frames=[CGRect]()
                game.draw={ink,_,r,_,_,_,_ in if case .swordDome=ink {frames.append(r)}}
                render();game.draw=nil
                return frames
            }
            let first=domes{game.render()}
            precondition(first.count==1)
            func buffIcons()->[String] {
                var icons=[String]()
                game.draw={ink,_,_,_,_,_,_ in
                    if case .art(let name)=ink,name.hasPrefix("skill") {icons.append(name)}
                }
                game.buffStrip();game.draw=nil
                return icons
            }
            let oathIcon="skill\(player.skill(10).icon)"
            precondition(buffIcons()==[oathIcon,oathIcon])
            b.shield=5;b.timers(2);b.invocations=[];b.x+=33;b.y+=48
            precondition(buffIcons()==[oathIcon,oathIcon])
            let moved=domes{game.render()}
            precondition(moved.count==1 && moved[0].midX==first[0].midX+33 && moved[0].midY==first[0].midY+48)
            b.y=0
            snapshot(game,rank==5 ? "OathReduced":"Oath")
            b.timers(b.shieldTime-0.001)
            precondition(domes{game.render()}.count==1)
            b.timers(0.001)
            precondition(b.buffs[10]>0 && domes{game.render()}.isEmpty)
            precondition(buffIcons()==[oathIcon])
            b.shield=Skill.tempestProtection
            precondition(buffIcons()==[oathIcon,"skill\(player.skill(6).icon)"])
            b.shield=0
            precondition(domes{game.spellPreview(player.skill(10),0.7)}.count==1)
            precondition(domes{game.spellPreview(player.skill(6),0.4)}.isEmpty)
            precondition(domes{game.spellPreview(player.skill(6),0.9)}.count==1)
            precondition(domes{game.spellPreview(hero(1).skill(7),0.4)}.isEmpty)
        }
        print("PASS gold shield visibility, movement, reduced mode, overlaps, expiry and previews")
        // Exercise a real press on the large button and inspect the icons
        // drawn at its center, independently of any basic attack in slot 2.
        game.b=Battle(hero(0,35),seed:4)
        func primaryIcons()->[String] {
            var icons=[String]()
            game.render()
            let target=game.buttons.first{$0.action == .hit}!.bounds
            game.draw={ key,_,r,_,_,_,_ in
                if case let .art(name)=key,name.hasPrefix("skill"),
                   abs(r.midX-target.midX)<1,abs(r.midY-target.midY)<1 {icons.append(name)}
            }
            game.render();game.draw=nil
            return icons
        }
        precondition(primaryIcons()==["skill6"])
        tap(.hit)
        precondition(primaryIcons()==["skill6"])
        for _ in 0..<45 {game.b.tick(1.0/120)}
        let initial=game.b.swingID
        game.b.attack=0
        tap(.hit)
        precondition(game.b.swingID==initial && game.b.attack==0)
        tap(.skill(0))
        precondition(game.b.swingID == -1 && game.b.attack>0)
        game.b.timers(7.5)
        precondition(primaryIcons()==["skill6"])
        print("Single primary icon, ignored cooldown press and manual basic attack in slot 2 passed")
        let archer=Battle(hero(2),seed:9)
        let above=Foe(0,85,archer.x+30,158,20)
        archer.enemies=[above];archer.toggleHunt();archer.tick(1.0/120)
        precondition(archer.cooldowns[6]==0 && archer.mp==archer.p.maxMP && !archer.hunter.fire && archer.swing<=0)
        for j in 0...3 {
            let b=Battle(hero(j),seed:1)
            b.viewWidth=1200
            let far=Foe(0,85,b.x+900,0,20)
            b.enemies=[far];b.toggleHunt();b.tick(1.0/120)
            precondition(b.cooldowns[6]>0 && b.queue.count==3)
        }
        print("Auto attack checks master reach before spending MP")
        var failed=0
        for stage in 1...50 {
            let b=Battle(hero(0,stage),seed:7441)
            // Only ordinary melee can count towards the traversal check.
            b.p.mastery.slots=[0,-1,-1,-1,-1]
            let top=b.enemies.max{$0.base<$1.base}!
            precondition(top.base==b.stage.summit)
            b.enemies=[top];top.stun=400
            b.toggleHunt()
            // Budget one field crossing at actual walking speed plus the climb.
            let seconds=Int(ceil(b.worldWidth/b.p.walkSpeed))+22
            for _ in 0..<(120*seconds) {
                b.tick(1.0/120)
                if top.hp<top.full {break}
            }
            if top.hp==top.full || b.hunter.jumps==0 {
                failed+=1
                if failed<6 {print("SUMMIT FAIL",stage,b.x,b.y,top.x,top.base,b.hunter.jumps)}
            }
            b.enemies=[]
            let below=Foe(0,100,top.home,0,100)
            b.enemies=[below];below.stun=400
            for _ in 0..<2400 {
                b.tick(1.0/120)
                if below.hp<below.full {break}
            }
            if below.hp==below.full {failed+=1;if failed<6 {print("RETURN FAIL",stage,b.x,b.y)}}
        }
        print("Auto summit and return failures",failed)
        precondition(failed==0)
        for j in 0...3 {
            let b=Battle(Profile(job:j),seed:99)
            b.toggleHunt()
            for _ in 0..<3600 {b.tick(1.0/120)}
            print("Auto on field",j,b.killed,"kills",b.hunter.jumps,"jumps",Int(b.x),Int(b.y))
            precondition(b.killed>0)
        }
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
