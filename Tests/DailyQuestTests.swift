import Foundation
import CoreGraphics
import ImageIO

@main struct DailyQuestTests {
    static func main() throws {
        let day=20000
        checkNames()
        checkQA()
        checkRewards(day)
        let key="Astra.Daily."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var hero=Profile(job:0)
        hero.nickname="Nuizoro";hero.lessons=LessonRecord(muted:true)
        hero.coins=25000;hero.level=45;hero.highest=50
        saves.write(hero)
        var elapsed=0.0
        let clock=BossClock(signedIn:true,elapsed:{elapsed})
        saves.bossClock=clock
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.words=Language.th.resources(game.paint.root)
        game.w=1120;game.inset=16;game.bottom=20
        game.play(0)
        let b=game.b
        func visit(_ z:Int) {
            let first=z*10+1
            b.load(first,visit:CampVisit(origin:first,viaGate:true))
            precondition(b.camp?.zone==z)
            b.x=b.camp!.qa.x+(z==0 ? 93:0);b.y=0
            b.cam=FieldCamera.left(at:b.x,viewWidth:game.w,worldWidth:b.worldWidth)
            b.camY=0
        }
        func tap(_ a:Action) {
            game.render()
            guard let r=game.buttons.last(where:{$0.action==a})?.bounds else {
                fatalError("Missing \(a) in \(b.screen) zone \(String(describing:b.camp?.zone)) \(game.buttons.map{$0.action})")
            }
            let pt=CGPoint(x:r.midX,y:r.midY)
            precondition(game.buttons.last(where:{$0.bounds.contains(pt)})?.action==a)
            game.touch(1,pt,true);game.touch(1,nil)
        }
        visit(0)
        let npcX=b.camp!.qa.x
        b.camp!.people[0].foot=Joint(npcX,0)
        game.render()
        precondition(game.buttons.contains{$0.action == .speak(0)})
        tap(.daily(.meetQA))
        game.dailyAction(.accept(.boss,day))
        precondition(b.dailyDay==nil && b.p.daily==nil)
        clock.accept(Double(day*86400-25200+43200),revision:1,times:[:])
        precondition(b.dailyDay==day)
        tap(.daily(.accept(.engineer,day)))
        tap(.daily(.collect(.engineer,day)))
        tap(.daily(.back))
        precondition(b.p.coins==25000 && b.p.dailyBoxes==nil)
        tap(.daily(.collect(.engineer,day)))
        elapsed=43200
        game.dailyAction(.confirm(day))
        game.render()
        precondition(b.dailyDay==day+1 && game.dailyView.page == .list && b.p.coins==25000)
        precondition(b.p.dailyLog(on:day+1)==DailyLog(day:day+1))
        tap(.resume)
        let today=day+1
        elapsed+=43200
        for z in 0..<5 {
            visit(z)
            let city=b.camp!
            city.tick(1.0/60,0,Joint(b.x,b.y),false)
            if z==0 {capture(game,"AstraWorld-QualityAssurance-154")}
            game.render()
            let prompt=game.buttons.last{$0.action == .daily(.meetQA)}!.bounds
            precondition(prompt.minY>145+TownSprite.humanHeight && abs(prompt.midX-city.qa.x+b.cam)<1)
            precondition(prompt.width<=164 && prompt.height<=48)
            tap(.daily(.meetQA))
            if z==0 {capture(game,"DailyNew")}
            precondition(b.p.dailyLog(on:today)?.accepted==0)
            tap(.resume)
        }
        b.load(1)
        tap(.menu(.quests))
        tap(.daily(.journal))
        capture(game,"AstraWorld-DailyMenu-154")
        game.dailyAction(.accept(.engineer,day))
        precondition(b.p.dailyLog(on:today)?.accepted==0)
        for task in DailyTask.allCases {
            tap(.daily(.accept(task,today)))
            precondition(b.p.daily?.started(task)==true && saves.load(0)?.daily==b.p.daily)
        }
        game.render()
        precondition(!game.buttons.contains{$0.action == .daily(.collect(.engineer,today))})
        game.dailyAction(.collect(.engineer,today))
        precondition(game.dailyView.page == .list)
        tap(.resume)
        precondition(b.screen == .quests)
        tap(.resume)
        #if DEBUG
        b.p.debugRates=Array(repeating:0,count:LootKind.allCases.count)
        #endif
        b.reward(Foe(0,1,440,0,0),persist:false)
        precondition(b.p.daily?.monsters==1 && b.p.daily?.boss==0)
        b.load(10)
        b.reward(Foe(25,20,440,0,0,map:10),persist:false)
        precondition(b.p.daily?.boss==1 && b.p.daily?.monsters==1)
        #if DEBUG
        b.p.debugRates=nil
        #endif
        for _ in 0..<16 {b.p.daily?.record(boss:false,on:today)}
        game.dailyAction(.meetQA)
        precondition(b.screen == .field)
        visit(0)
        tap(.daily(.meetQA))
        let xp=b.p.baseXP,amount=(b.p.need+5)/10
        tap(.daily(.collect(.boss,today)))
        precondition(b.p.baseXP==xp && b.p.daily?.completed==1 && b.p.dailyBottles==1)
        precondition(game.dailyView.page == .receipt(DailyReceipt(prize:.bottle,bonus:false)))
        capture(game,"AstraWorld-EXP-Reward-154")
        tap(.daily(.back))
        capture(game,"AstraWorld-DailyQuest-154")
        for _ in 0..<20 {b.p.daily?.record(boss:false,on:today)}
        precondition(b.p.daily?.monsters==30)
        tap(.daily(.collect(.monsters,today)))
        precondition(b.p.baseXP==xp && b.p.dailyBottles==2 && saves.load(0)?.dailyBottles==2)
        tap(.daily(.back))
        let gems=b.p.walkBag.diamonds,gold=b.p.coins
        tap(.daily(.collect(.engineer,today)))
        capture(game,"DailyPayment")
        tap(.daily(.confirm(today)))
        game.dailyAction(.confirm(today))
        capture(game,"AstraWorld-DailyResult-154")
        precondition(b.p.walkBag.diamonds==gems+3 && b.p.coins==gold-5000 && b.p.dailyBoxes==2)
        precondition(saves.load(0)?.daily?.finished==true && saves.load(0)?.dailyBoxes==2)
        _=try CloudSave(saves).encode()
        tap(.daily(.back))
        tap(.resume)
        elapsed+=86400
        tap(.menu(.bag))
        tap(.category(true))
        precondition(game.stockedItems.first == .dailyBottle)
        capture(game,"AstraWorld-EXP-Bag-154")
        game.dailyAction(.drink)
        precondition(b.p.dailyBottles==2 && b.p.baseXP==xp)
        tap(.daily(.bottle));tap(.daily(.back))
        precondition(b.screen == .bag && b.p.dailyBottles==2 && b.p.baseXP==xp)
        tap(.daily(.bottle))
        capture(game,"AstraWorld-EXP-Prompt-154")
        tap(.daily(.drink));game.dailyAction(.drink)
        precondition(b.p.dailyBottles==1 && b.p.baseXP==xp+amount && saves.load(0)?.dailyBottles==1)
        precondition(game.dailyView.page == .receipt(DailyReceipt(prize:.exp(amount),bonus:false)))
        capture(game,"AstraWorld-EXP-Result-154")
        tap(.daily(.back))
        tap(.daily(.box))
        tap(.daily(.openBox))
        game.dailyAction(.openBox)
        precondition(saves.load(0)?.dailyBoxes==1 && DailyLog.gold.contains(b.p.coins-gold+5000))
        tap(.daily(.back))
        precondition(b.screen == .bag && b.p.dailyLog(on:today+1)?.accepted==0)
        b.p.level=99;b.p.baseXP=b.p.need-3;b.hp=1;b.mp=0
        tap(.daily(.bottle));tap(.daily(.drink))
        precondition(game.dailyView.page == .receipt(DailyReceipt(prize:.exp(3),bonus:false)))
        precondition(b.hp==b.p.maxHP && b.mp==b.p.maxMP && b.p.level==100 && b.p.dailyBottles==nil)
        tap(.daily(.back))
        precondition(!game.stockedItems.contains(.dailyBottle))
        tap(.resume)
        visit(0)
        tap(.daily(.meetQA))
        for task in [DailyTask.boss,.monsters] {
            tap(.daily(.accept(task,today+1)))
            for _ in 0..<task.goal {b.p.daily?.record(boss:task == .boss,on:today+1)}
            tap(.daily(.collect(task,today+1)))
            tap(.daily(.back))
        }
        tap(.resume)
        precondition(saves.load(0)?.dailyBottles==2)
        tap(.menu(.bag));tap(.category(true));tap(.daily(.bottle))
        capture(game,"AstraWorld-EXP-Max-154")
        precondition(!game.buttons.contains{$0.action == .daily(.drink)})
        game.dailyAction(.drink)
        precondition(b.p.level==100 && b.p.dailyBottles==2 && b.p.baseXP==0)
        tap(.daily(.back))
        precondition(b.screen == .bag && saves.load(0)?.dailyBottles==2)
        print("Daily quests passed • 5 camps, server midnight, accept, kills, saved EXP potions, level cap, boxes, diamonds, 288 names")
    }

    static func checkQA() {
        for zone in 0..<5 {
            for rate in [30,60,120] {
                var npc=QualityAssurance(zone:zone)
                let dt=1/Double(rate)
                var left=false,right=false,blink=false
                for frame in 1...rate*32 {
                    let before=npc.x
                    npc.tick(dt,Double(frame)*dt,.zero,false)
                    precondition(abs(npc.x-npc.home)<=36 && abs(npc.x-before)<=36*dt+1e-8)
                    left = left || npc.x==npc.home-36
                    right = right || npc.x==npc.home+36
                    blink = blink || npc.blinking
                }
                precondition(left && right && blink)
                let stop=npc.x
                for frame in 1...rate*3 {
                    npc.tick(dt,32+Double(frame)*dt,Joint(stop+100,0),false)
                    precondition(npc.x==stop && npc.direction==1)
                }
                precondition(npc.gait.weight==0 && !npc.isNear(Joint(stop,90)))
                npc.tick(dt,36,Joint(stop-70,0),false)
                precondition(npc.direction == -1 && npc.x==stop)
                for _ in 0..<rate*4 {npc.tick(dt,37,.zero,true)}
                precondition(npc.x==stop && npc.gait.weight==0 && !npc.blinking)
            }
        }
    }

    static func checkRewards(_ day:Int) {
        var a=Profile(job:1),other=Profile(job:2)
        a.level=45;a.coins=4999
        precondition(a.acceptDaily(.engineer,on:day))
        precondition(!a.acceptDaily(.engineer,on:day))
        a.daily?.record(boss:true,on:day);a.daily?.record(boss:false,on:day)
        precondition(a.daily?.boss==0 && a.daily?.monsters==0)
        precondition(a.collectDaily(.engineer,on:day)==nil && a.coins==4999)
        a.coins=5000
        precondition(a.collectDaily(.engineer,on:day)?.prize == .boxes)
        precondition(a.openDailyBox(draw:{$0.lowerBound})?.prize == .gold(20000))
        precondition(a.openDailyBox(draw:{$0.upperBound})?.prize == .gold(100000))
        precondition(a.coins==120000 && a.openDailyBox()==nil)
        for t in [DailyTask.boss,.monsters] {
            precondition(a.acceptDaily(t,on:day))
            a.daily?.record(boss:t == .boss,on:day+1)
            precondition(a.collectDaily(t,on:day)==nil)
            for _ in 0..<t.goal {a.daily?.record(boss:t == .boss,on:day)}
        }
        a.baseXP=a.need-1
        let amount=a.dailyEXP,job=a.mastery.xp
        let prior=a.walkBag.diamonds
        precondition(a.collectDaily(.boss,on:day)?.prize == .bottle)
        precondition(a.collectDaily(.boss,on:day)==nil && a.dailyBottles==1)
        precondition(a.collectDaily(.monsters,on:day)==DailyReceipt(prize:.bottle,bonus:true))
        precondition(a.walkBag.diamonds==prior+3 && a.collectDaily(.monsters,on:day)==nil)
        precondition(a.dailyBottles==2 && a.level==45 && a.baseXP==a.need-1 && other.dailyBottles==nil)
        // Older saves already paid out the EXP. Never backfill their completed jobs.
        var legacy=a
        legacy.dailyBottles=nil
        let data=try! JSONEncoder().encode(legacy)
        var restored=try! JSONDecoder().decode(Profile.self,from:data)
        precondition(restored.valid && restored.dailyBottles==nil && restored.collectDaily(.boss,on:day)==nil)
        a.coins=EngineerWatch.price
        precondition(a.buyWatch(on:day,accountDay:day-1) && a.useWatch())
        precondition(a.drinkDailyBottle()?.prize == .exp(amount))
        precondition(a.level==46 && a.baseXP==amount-1 && a.mastery.xp==job)
        let next=(a.need+5)/10
        precondition(next != amount && a.dailyBottles==1)
        a.baseXP=0;a.expDebt=10
        precondition(a.drinkDailyBottle()?.prize == .exp(next) && a.baseXP==next-10 && a.expDebt==nil)
        precondition(a.drinkDailyBottle()==nil && a.dailyBottles==nil && a.mastery.xp==job)
        precondition(a.dailyLog(on:day-1)==nil && other.daily==nil && other.walkBag.diamonds==0)
        other.level=100
        precondition(other.acceptDaily(.boss,on:day))
        other.daily?.record(boss:true,on:day)
        other.dailyBottles=WalkLedger.upperBound
        precondition(other.collectDaily(.boss,on:day)==nil && other.daily?.completed==0)
        other.dailyBottles=nil
        precondition(other.collectDaily(.boss,on:day)?.prize == .bottle)
        precondition(other.drinkDailyBottle()==nil && other.dailyBottles==1)
        other.dailyBottles = -1
        precondition(!other.valid)
    }

    static func checkNames() {
        var names=Set<String>()
        for entry in EquipmentBook.regular+EquipmentBook.bosses {
            for (slot,pair) in entry.pieces.enumerated() {
                for job in 0..<(slot==0 ? 4:1) {
                    let base=pair[0].item.name(for:job),rare=pair[1].item.name(for:job)
                    precondition(rare=="Rare "+base && names.insert(base).inserted && names.insert(rare).inserted)
                }
            }
        }
        precondition(names.count==288 && names.contains("Berry"))
    }

    static func capture(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render()
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
