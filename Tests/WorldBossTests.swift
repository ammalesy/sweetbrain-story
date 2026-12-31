import Foundation
import CoreGraphics
import ImageIO

@main struct WorldBossTests {
    static func testPreparation() {
        let key="RaidStart."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let store=Saves(defaults),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        var hero=Profile(job:0)
        hero.lessons=LessonRecord(muted:true);hero.nickname="Astra"
        store.write(hero);game.play(0)
        let original=game.b,m=game.raidMenu
        original.screen = .worldBoss
        var pending:((RaidReply?)->Void)?,calls=0
        let state=RaidReply(now:60000,next:61200,hp:800_000_000,remaining:3)
        m.clock.accept(state.now)
        m.state=RaidReply(now:60000,next:60124,hp:1,remaining:3,sweepScore:1)
        m.api={body,done in
            precondition(body["op"] as? String=="start" && body["damage"] as? Int==0)
            pending=done;calls+=1
        }
        precondition(!m.canEnter(0) && m.canSweep)
        m.state=state
        game.act(.raid(.enter));game.suspend()
        for _ in 0..<149 {game.simulate(1/30)}
        precondition(calls==0 && game.b.raid!.countdown!>0)
        game.simulate(1/30)
        let arena=game.b
        for _ in 0..<150 {game.act(.hit);game.simulate(1/30)}
        game.suspend()
        precondition(calls==1 && arena.age==0 && arena.raid!.countdown==0 && m.starting && !arena.held)
        var dead=state;dead.hp=0;dead.issue="dead"
        pending?(dead)
        precondition(game.b===original && m.state?.hp==0 && m.parked==nil && !m.starting && !m.failed)
        m.state=state
        game.act(.raid(.enter));game.simulate(5)
        precondition(calls==2 && m.starting)
        pending?(nil)
        precondition(game.b===original && m.failed && m.request==nil)
        m.failed=false
        let existing=UUID()
        m.state=RaidReply(now:60000,next:61200,hp:200,remaining:2,ticket:existing,deadline:60076,job:0,damage:400)
        game.act(.raid(.enter))
        precondition(game.b.raid?.ticket==existing && game.b.raid?.countdown==nil && game.b.raid?.total==400)
        precondition(m.timeLeft<=76 && m.timeLeft>74 && calls==2)
        let still=NineMotion(age:1,tell:0.26,delay:0,reduced:true)
        precondition(still.lid==0 && still.lift==0)
        let shut=NineMotion(age:1,tell:0.26,delay:0,reduced:false)
        let released=NineMotion(age:1,tell:0,delay:2.8,reduced:false)
        precondition(shut.open==0 && released.lift==0 && released.open==1)
        precondition(NineMotion(age:1,tell:0,delay:1,reduced:false).lift>0)
        print("PASS raid preparation, slow reply, dead boss, missing reply, resume, hover and blink")
    }

    static func main() throws {
        testPreparation()
        let key="NineTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let store=Saves(defaults),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        var hero=Profile(job:0)
        hero.level=35;hero.recommend()
        hero.worn=(0...5).map{Gear(slot:$0,level:30,rarity:0)}
        var bag=hero.walkBag;bag.wallet.gearBoxes=1;hero.eventItems=bag
        hero.lessons=LessonRecord(muted:true);hero.nickname="Astra"
        store.write(hero);game.play(0)
        let original=game.b
        let sample=Data(#"{"now":60000.2,"next":61200,"hp":800000000,"maxHP":800000000,"remaining":3,"ticket":null,"deadline":null,"job":null,"damage":0,"gold":null,"gems":null,"issue":null,"best":0,"paidGold":0,"paidGems":0}"#.utf8)
        let parsed=try JSONDecoder().decode(RaidReply.self,from:sample)
        precondition(parsed.hp==WorldFight.maxHP && parsed.maxHP==WorldFight.maxHP && !parsed.active && parsed.paidBoxes==nil)
        func render(_ name:String) {
            guard let dir=ProcessInfo.processInfo.environment["RAID_PREVIEW"] else {game.render();return}
            let im=canvas(game.w,game.h,1){c,_ in
                game.draw={_,im,r,z,a,flip,plus in
                    c.saveGState();c.setAlpha(a);c.translateBy(x:r.midX,y:r.midY)
                    c.rotate(by:z);if flip {c.scaleBy(x:-1,y:1)}
                    if plus {c.setBlendMode(.plusLighter)}
                    c.draw(im,in:rect(0,0,r.width,r.height));c.restoreGState()
                }
                game.render();game.draw=nil
            }
            let file=URL(fileURLWithPath:dir).appendingPathComponent(name+".png")
            let dest=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
            CGImageDestinationAddImage(dest,im,nil);precondition(CGImageDestinationFinalize(dest))
        }
        var keyID=UUID()
        var reply=RaidReply(now:60000,next:61200,hp:731_234_091,remaining:3,best:412365)
        var operations=[String]()
        game.raidMenu.api={body,done in
            let op=body["op"] as! String
            operations.append(op)
            if op=="start" {
                precondition(UUID(uuidString:body["ticket"] as! String) != nil)
                keyID=UUID(uuidString:body["ticket"] as! String)!
                reply.ticket=keyID;reply.remaining=2;reply.deadline=60120;reply.job=0
            }
            if op=="finish" {
                reply.damage=body["damage"] as! Int
                reply.gold=70000;reply.paidGold=70000;reply.gems=25;reply.paidGems=25
                reply.boxes=2;reply.paidBoxes=2
            }
            done(reply)
        }
        game.language = .th
        game.resize(GameViewport(size:CGSize(width:1180,height:820),bottom:20,tablet:true))
        render("field")
        game.act(.menu(.more));game.act(.menu(.pause));game.act(.tutorial(.open))
        render("library")
        game.act(.tutorial(.replay(.worldBoss)));render("lesson")
        precondition(game.lesson?.topic == .worldBoss && operations.isEmpty)
        game.act(.tutorial(.skip))
        game.act(.menu(.more));game.act(.menu(.bestiary));game.act(.guide(.page(5)))
        game.act(.guide(.worldBoss));render("notes")
        precondition(game.guide.showWorldBoss && operations.isEmpty)
        game.act(.guide(.entry(29)));precondition(!game.guide.showWorldBoss)
        game.act(.resume)
        var terrain=Set<Int>()
        game.draw={ink,_,r,_,_,_,_ in
            if case .art(let key)=ink,key.hasPrefix("path"){terrain.insert(Int(r.height))}
            if ink == .glyph("exclamationmark.triangle.fill",0xffcb58){fatalError("warning badge")}
        }
        game.render();game.draw=nil
        precondition(terrain.contains(188))
        let m=game.raidMenu
        func flame()->Double? {
            var angle:Double?
            game.draw={ink,_,_,turn,_,_,_ in if ink == .raidFire {angle=turn}}
            game.render();game.draw=nil
            return angle
        }
        precondition(flame()==nil)
        // Reading availability must not spend an attempt or redeem pending rewards.
        reply.paidGold=50000
        game.simulate(1/60)
        precondition(operations==["state"] && flame() != nil && game.p.coins==hero.coins && m.receipt==nil)
        let first=flame()!
        for _ in 0..<60 {game.simulate(1/60)}
        precondition(operations.count==1 && flame() != first)
        render("ready")
        game.b.p.reduced=true
        precondition(flame()==0)
        game.b.p.reduced=false
        reply.paidGold=0;reply.hp=0;m.shortcutCheck = .now
        game.simulate(1/60)
        precondition(flame()==nil && m.shortcutCheck > ContinuousClock.now.advanced(by:.seconds(1100)))
        render("sleep")
        reply.hp=731_234_091;reply.remaining=0;m.shortcutCheck = .now
        game.simulate(1/60);precondition(flame()==nil)
        reply.ticket=keyID;reply.job=0;reply.deadline=60120;m.shortcutCheck = .now
        game.simulate(1/60);precondition(flame() != nil)
        reply.job=1;m.shortcutCheck = .now
        game.simulate(1/60);precondition(flame()==nil)
        reply.ticket=nil;reply.deadline=nil;reply.job=nil;reply.remaining=3
        let service=m.api
        var pending:((RaidReply?)->Void)?
        m.api={body,done in operations.append(body["op"] as! String);pending=done}
        m.shortcutCheck = .now;operations=[]
        game.simulate(1/60);game.simulate(1/60)
        game.act(.menu(.worldBoss))
        precondition(operations==["state"] && pending != nil)
        m.api=service;pending?(reply);render("menu")
        precondition(game.buttons.contains{$0.action == .raid(.enter)})
        let previousMusic=game.musicTrack
        game.act(.raid(.enter))
        let countdownFight=game.b.raid!
        func expectTextOnly(_ time:Double,_ text:String) {
            var draws=[Ink]()
            game.draw={ink,_,_,_,_,_,_ in draws.append(ink)}
            game.countdown(time)
            game.draw=nil
            precondition(draws == [.label(text,time<0 ? 105:50,0xffedab,true)])
        }
        for digit in (1...5).reversed() {
            precondition(Int(ceil(countdownFight.countdown!))==digit)
            expectTextOnly(-countdownFight.countdown!,String(digit))
            render("count-\(digit)")
            precondition(game.buttons.isEmpty)
            game.act(.hit);game.act(.toggleHunt);game.act(.jump)
            for _ in 0..<59 {game.simulate(1/60)}
            precondition(operations==["state"] && game.b.age==0 && game.b.y==0 && !game.b.held)
            precondition(countdownFight.total==0 && countdownFight.delay==2.2 && game.b.bullets.isEmpty)
            game.simulate(1/60)
        }
        precondition(countdownFight.countdown==nil && m.timeLeft>119 && game.b.age==0)
        expectTextOnly(0,"FIGHT!")
        render("fight")
        let b=game.b,raid=b.raid!,foe=b.enemies[0]
        precondition(operations==["state","start"] && b !== original && raid.ticket==keyID)
        precondition(foe.full==800_000_000 && foe.hp==Double(reply.hp))
        precondition(b.ledges.count==3 && Set(b.ledges.map(\.y)).count==1 && b.gates.isEmpty)
        precondition(b.worldWidth*3==Stage(1).width && b.enemies.count==1 && foe.boss)
        precondition(b.stage.id==original.stage.id && b.p.stage==original.p.stage)
        precondition(game.musicTrack=="Beneath_the_Crumbled_Sky")
        b.buffs[3]=15
        b.p.watch=EngineerWatch(day:1)
        precondition(b.p.useWatch())
        var deck=Set<Int>()
        game.draw={ink,_,r,_,_,_,_ in
            if ink == .art("path11"){deck.insert(Int(r.height))}
        }
        game.render();game.draw=nil
        precondition(deck==[48,188])
        let savedLanguage=game.language
        for language in [Language.th,.en] {
            game.language=language
            var strings=[String]()
            game.draw={ink,_,_,_,_,_,_ in if case .label(let text,_,_,_)=ink {strings.append(text)}}
            game.raidHUD(raid);game.draw=nil
            precondition(strings.contains("HP  "+reply.hp.formatted()) && strings.contains(raid.total.formatted()))
            precondition(!strings.contains{$0.contains("ลดไป") || $0.contains("Lost")})
        }
        game.language=savedLanguage
        let buff=game.buttons.first{$0.action == .inspectBuff(3)}!.bounds
        let watch=game.sidebarFrame(.watch),hunt=game.sidebarFrame(.hunt)
        precondition(!hunt.intersects(watch) && !hunt.intersects(buff) && !watch.intersects(buff))
        game.touch(18,CGPoint(x:buff.midX,y:buff.midY),true);game.touch(18,nil)
        precondition(game.inspectID==3)
        game.act(.inspectBuff(3))
        b.buffs[3]=0
        b.x=foe.x-184;b.cam=b.worldWidth-game.w;b.held=true
        for _ in 0..<171 {game.simulate(1/60)}
        precondition(raid.total>0 && Int(foe.hp)+raid.total==reply.hp)
        precondition(raid.tell>0 && raid.pattern == .beam && foe.x==WorldFight.center)
        render("warning")
        for _ in 0..<52 {game.simulate(1/60)}
        precondition(raid.beam>0)
        render("beam")
        func raidLayers()->Set<NineFX> {
            var layers=Set<NineFX>()
            game.draw={key,_,_,_,_,_,_ in if case .nine(let layer)=key {layers.insert(layer)}}
            game.render();game.draw=nil
            return layers
        }
        precondition(raidLayers().contains(.spectrum))
        precondition(!game.buttons.contains{$0.action == .menu(.atlas)})
        let auto=game.buttons.first{$0.action == .toggleHunt}!.bounds
        precondition(!b.hunter.enabled && auto.midY>game.h/2)
        let tap=CGPoint(x:auto.midX,y:auto.midY)
        game.touch(19,tap,true);game.touch(19,nil)
        precondition(b.hunter.enabled)
        game.render();game.touch(19,tap,true);game.touch(19,nil)
        precondition(!b.hunter.enabled)
        b.inv=20
        while raid.pattern != .rain && b.age<10 {game.simulate(1/60)}
        precondition(raid.tell>0 && raid.pattern == .rain)
        render("meteorTell")
        var lines=0,rims=0
        game.draw={key,_,r,_,_,_,_ in
            if key == .raidImpact {rims+=1}
            if key == .panel(4,4,0,0xff1734,0xff1734,-1),r.width==8 {lines+=1}
        }
        game.render();game.draw=nil
        precondition(lines==0 && rims==raid.targets.count)
        for pattern in [Pattern.rain,.fan] {
            for _ in 0..<(pattern == .rain ? 92:165) {game.simulate(1/60)}
            precondition(raid.pattern==pattern && b.bullets.contains{$0.kind==pattern})
            render(pattern == .rain ? "rain":"fan")
            if pattern == .rain {
                for _ in 0..<32 {game.simulate(1/60)}
                precondition(raidLayers().isSuperset(of:[.warhead,.exhaust]) && raid.blasts.isEmpty)
                render("warheads")
                for _ in 0..<53 {game.simulate(1/60)}
                precondition(raid.blasts.count==raid.targets.count && raidLayers().contains(.cloud))
                render("blasts")
            } else {precondition(raid.blasts.isEmpty && !raidLayers().contains(.cloud))}
        }
        game.resize(GameViewport(size:CGSize(width:844,height:390),side:47,bottom:21))
        render("phone")
        raid.total=1_000_001
        let oldXP=b.p.baseXP
        b.inv=0;b.hurt(b.p.maxHP*10,foe.x)
        precondition(b.p.baseXP==oldXP && b.hp==0 && b.screen == .field)
        game.simulate(0.02)
        precondition(game.musicTrack==previousMusic)
        precondition(game.b===original && game.b.screen == .worldBoss && game.raidMenu.receipt?.gold==70000)
        precondition(game.p.coins==hero.coins+70000 && game.p.walkBag.diamonds==hero.walkBag.diamonds+25)
        precondition(game.p.walkBag.count(.gearBox)==3 && store.load(0)?.worldBoxes==2)
        render("receipt")
        guard case .gear?=game.b.p.useReward(.gearBox,draw:{_ in 0}) else {fatalError("box not usable")}
        store.write(game.b.p)
        game.act(.raid(.acknowledge))
        precondition(game.p.walkBag.count(.gearBox)==2 && store.load(0)?.walkBag.count(.gearBox)==2)
        precondition(game.raidMenu.receipt==nil && !game.creditRaid(reply))
        precondition(store.load(0)?.worldGold==70000)
        // A best displayed by a legacy server or an ongoing fight isn't enough.
        game.render()
        precondition(!game.buttons.contains{$0.action == .raid(.sweep)})
        game.act(.raid(.sweep));game.act(.raid(.confirmSweep))
        precondition(!m.confirmingSweep)
        reply.sweepScore=1_000_001;reply.best=1_000_001
        game.act(.raid(.refresh))
        func tapRaid(_ action:RaidAction) {
            game.render()
            guard let target=game.buttons.first(where:{$0.action == .raid(action)})?.bounds else {fatalError("Missing button \\(action)")}
            game.touch(2,CGPoint(x:target.midX,y:target.midY),true);game.touch(2,nil)
        }
        func checkBounds(){
            for (i,button) in game.buttons.enumerated() {
                let r=button.bounds
                precondition(r.minX>=0 && r.maxX<=game.w && r.minY>=0 && r.maxY<=game.h)
                for other in game.buttons.dropFirst(i+1) {precondition(!r.intersects(other.bounds))}
            }
        }
        let originalCount=operations.count,originalP=game.p
        for tablet in [true,false] {
            game.resize(tablet ? GameViewport(size:CGSize(width:1180,height:820),bottom:20,tablet:true):
                          GameViewport(size:CGSize(width:844,height:390),side:47,bottom:21))
            for th in [true,false] {
                game.language=th ? .th:.en
                let name=(tablet ? "ipad":"phone")+(th ? "-th":"-en")
                render(name+"-menu");checkBounds();tapRaid(.sweep)
                render(name+"-confirm");checkBounds()
                precondition(m.confirmingSweep && game.buttons.count==2)
                game.act(.raid(.enter));game.act(.raid(.refresh))
                tapRaid(.cancelSweep)
                precondition(!m.confirmingSweep && operations.count==originalCount)
            }
        }
        game.language = .th
        m.state?.remaining=0
        precondition(!m.canSweep)
        m.state?.remaining=2;m.state?.gold=nil;m.state?.deadline=60050
        precondition(!m.canSweep)
        m.state=reply
        var sweepCalls=0
        var settle:((RaidReply?)->Void)?
        m.api={body,done in
            if body["op"] as? String=="state" {done(reply);return}
            precondition(body["op"] as? String=="sweep" && body["job"] as? Int==0)
            precondition(body["damage"]==nil && body["next"] as? Double==reply.next)
            sweepCalls+=1
            reply.ticket=UUID(uuidString:body["ticket"] as! String)!
            reply.swept=true;reply.hp-=reply.best;reply.remaining-=1
            reply.paidGold+=70000;reply.paidGems+=25;reply.paidBoxes!+=2
            settle=done
        }
        tapRaid(.sweep);tapRaid(.confirmSweep);game.act(.raid(.confirmSweep));game.act(.resume)
        precondition(m.starting && sweepCalls==1 && game.b===original && game.b.raid==nil)
        settle?(reply);settle?(reply)
        precondition(m.receipt?.swept==true && game.b===original && game.b.raid==nil)
        precondition(game.p.coins==originalP.coins+70000 && game.p.walkBag.diamonds==originalP.walkBag.diamonds+25)
        precondition(game.p.walkBag.count(.gearBox)==4 && store.load(0)?.worldBoxes==4)
        render("swept");tapRaid(.acknowledge)
        precondition(m.receipt==nil && m.state?.remaining==1 && !game.creditRaid(reply))
        reply=RaidReply(now:61191,next:61200,hp:5000000,remaining:1,ticket:reply.ticket,job:0,damage:reply.damage,
                        gold:70000,gems:25,best:reply.best,paidGold:140000,paidGems:50,boxes:2,paidBoxes:4,sweepScore:reply.best,swept:true)
        game.act(.raid(.refresh))
        precondition(!m.canEnter(0) && m.canSweep && m.lit(0))
        tapRaid(.sweep);tapRaid(.confirmSweep);settle?(nil)
        precondition(m.failed && sweepCalls==2 && store.load(0)?.worldBoxes==4)
        game.act(.raid(.refresh))
        precondition(!m.failed && m.receipt?.swept==true && store.load(0)?.worldBoxes==6)
        tapRaid(.acknowledge);game.act(.raid(.sweep));game.act(.raid(.confirmSweep))
        precondition(!m.canSweep && !m.confirmingSweep && sweepCalls==2 && !game.creditRaid(reply))
        m.api=service
        print("Sweep unlock, layout, cancellation, account score, duplicate taps, lost reply and recovery passed")
        reply.hp=0
        game.act(.raid(.refresh));render("dead")
        precondition(!game.buttons.contains{$0.action == .raid(.enter)})
        game.act(.raid(.ranks))
        precondition(game.ranking.order == .worldBoss)
        game.act(.resume)
        game.raidMenu.api={_,done in done(nil)}
        game.act(.menu(.worldBoss));game.render()
        precondition(game.raidMenu.failed && game.buttons.contains{$0.action == .raid(.refresh)})
        game.act(.resume)
        game.buttons=[Button(action:.resume,bounds:.zero)]
        game.appleWaitPanel()
        precondition(game.buttons.isEmpty)
        for job in 0...3 {
            for level in [20,35,100] {
                var h=Profile(job:job)
                h.level=level;h.recommend()
                h.worn=(0...5).map{Gear(slot:$0,level:Gear.equipmentLevel(level),rarity:0)}
                let beam=WorldFight.damage(.beam,h),meteor=WorldFight.damage(.rain,h),fan=WorldFight.damage(.fan,h)
                precondition(beam>meteor && meteor>fan)
                precondition(level==20 ? beam>=h.maxHP:beam<h.maxHP)
                if level==35 {precondition(beam>h.maxHP*0.7)}
                if level==100 {precondition(beam>h.maxHP*0.22 && meteor>h.maxHP*0.14 && fan>h.maxHP*0.12)}
            }
            let a=Battle(Profile(job:job)),r=WorldFight(UUID(),0)
            r.setup(a,WorldFight.maxHP)
            let start=a.x
            a.inv=10;a.toggleHunt()
            for _ in 0..<240 {a.tick(1/60)}
            precondition(a.hunter.enabled && a.hunter.target===a.enemies.first)
            precondition(r.total>0 && a.enemies.count==1 && a.p.bossFields==nil,"AUTO failed for job \(job)")
            print("AUTO job",job,"walked",Int(a.x-start),"damage",r.total)
            a.toggleHunt();precondition(!a.hunter.enabled)
            var p=Profile(job:job);p.level=100;p.unlockedClass=3;p.mastery.level=120;p.recommend()
            for id in [1,2,6,9] {p.mastery.ranks[id]=10}
            p.mastery.slots=[0,1,2,6,9]
            p.supplies=Supplies(counts:[0,0,100,0,0,100],shortcuts:[2,5])
            p.autoOptions=AutoOptions(hp:85,mp:50)
            let test=Battle(p,seed:123),fight=WorldFight(UUID(),0)
            fight.setup(test,WorldFight.maxHP)
            test.hp=p.maxHP*0.35;test.mp=p.maxMP*0.35
            test.toggleHunt()
            var last=0
            for n in 1...7200 {
                test.tick(1/60)
                if n%1200==0 {
                    precondition(fight.total>last && test.hp>0,"Stopped attacking job \(job) at \(n)")
                    last=fight.total
                }
            }
            precondition(test.p.supplies.counts[2]<99 && test.p.supplies.counts[5]<100)
            precondition(test.cooldowns[9]>0 || test.cooldowns[6]>0)
            print("AUTO full duration with boss attacks",job,fight.total)
            let still=Battle(p,seed:321),manual=WorldFight(UUID(),0)
            manual.setup(still,WorldFight.maxHP)
            still.configureAuto(AutoOptions(hp:0,mp:0,walk:false,skills:false))
            still.x=WorldFight.center-160;let x=still.x
            still.hp=p.maxHP/4;still.mp=p.maxMP/4
            still.toggleHunt()
            for _ in 0..<150 {still.tick(1/60)}
            precondition(still.x==x && still.p.supplies.counts==p.supplies.counts && manual.total>0)
            precondition(still.cooldowns[6]<=0 && still.cooldowns[9]<=0)
        }
        print("World Boss OK: 4 jobs, 3 patterns, HP, reward replay, ranking and original field")
    }
}
