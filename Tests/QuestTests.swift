import Foundation
import CoreGraphics
import ImageIO

@main struct QuestTests {
    static func rewards() {
        for level in [1,20,45,59,60,90,99,100] {
            var sample=Profile(job:0)
            sample.level=level
            for q in Quest.all {
                let percent=q.target==nil ? 5:q.giver.map==nil ? 10:25
                precondition(q.expPercent==percent)
                precondition(q.baseEXP(for:sample)==(sample.need*percent+50)/100)
            }
            for trial in ClassTrial.all {precondition(trial.quest.baseEXP(for:sample)==0)}
        }
        var visitor=Profile(job:0)
        visitor.highest=43;visitor.stage=41;visitor.coins=3000
        for count in 0..<3 {
            precondition(visitor.buyWatch(on:2,accountDay:2,accountCount:count,pass:true))
        }
        precondition(visitor.useWatch(3,pass:true) && visitor.expMultiplier==6)
        for id in [505,40,42] {
            let q=Quest.byID[id]!
            precondition(visitor.transact(q,at:q.giver))
            visitor.stage=q.recipient.map ?? 41
            precondition(visitor.transact(q,at:q.recipient))
        }
        precondition(visitor.level==1 && visitor.baseXP==3 && visitor.valid)
        let delivery=Quest.byID[0]!
        precondition(visitor.transact(delivery,at:delivery.giver))
        visitor.level=60;visitor.baseXP=visitor.need-1
        let expected=(visitor.need+10)/20
        precondition(visitor.transact(delivery,at:delivery.recipient))
        precondition(visitor.level==61 && visitor.baseXP==expected-1)
        var hero=Profile(job:0)
        hero.highest=50
        func earned()->Int {Experience.base[..<hero.level].reduce(0,+)+hero.baseXP}
        for q in Quest.all {
            let start=earned(),reward=q.baseEXP(for:hero)
            precondition(hero.transact(q,at:q.giver) && earned()==start)
            if let species=q.target {
                let stage=Stage(MonsterCard.sources[species].first!.map)
                for _ in 0..<q.required {hero.quests?.record(species,on:stage)}
            }
            if case .potion(let i,_)=q.prize {
                let prior=hero.supplies.counts[i]
                hero.supplies.counts[i]=Supplies.limit
                precondition(!hero.transact(q,at:q.recipient) && earned()==start)
                hero.supplies.counts[i]=prior
            }
            precondition(hero.transact(q,at:q.recipient))
            precondition(!hero.transact(q,at:q.recipient) && earned()==start+reward)
            precondition(hero.mastery.level==1 && hero.mastery.xp==0 && hero.valid)
        }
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

    static func classTrials() throws {
        let key="Astra.Trial."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let store=Saves(db)
        // Old clients derived class from level, including at the old 70/100 gates.
        for (n,tier,offer) in [(19,0,0),(20,0,601),(29,0,601),(30,1,0),(44,1,0),(45,1,602),
                               (60,1,602),(69,1,602),(70,2,0),(80,2,603),(99,2,603),(100,3,0)] {
            var old=Profile(job:3)
            old.level=n;old.unlockedClass=nil;old.mastery.level=120
            old.mastery.learn(tier*3,base:n)
            db.set(try JSONEncoder().encode(old),forKey:"slot.3")
            let restored=store.load(3)!
            precondition(restored.unlockedClass==tier && restored.mastery.ranks==old.mastery.ranks)
            precondition((restored.classQuest?.id ?? 0)==offer)
        }
        var starter=Profile(job:0)
        starter.lessons=LessonRecord(muted:true);starter.highest=50;starter.mastery.level=120
        store.write(starter)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        game.play(0)
        let b=game.b,role=CityCamp.engineerIndex
        precondition(ClassTrial.all.map(\.level)==[20,45,80])
        precondition(ClassTrial.all.map(\.map)==[10,20,40])
        precondition(ClassTrial.all.map(\.count)==[5,10,30])
        precondition(ClassTrial.all.map(\.fee)==[100_000,1_000_000,5_000_000])
        for lang in Language.allCases {
            game.words=lang.resources(game.paint.root)
            for trial in ClassTrial.all {
                let q=trial.quest,boss=Species.all[q.target!].name
                for end in [false,true] {
                    let message=game.questDialogueText(q,end:end)
                    precondition(message.components(separatedBy:"\n").count==3 && message.contains(boss))
                    precondition(message.contains(trial.fee.formatted()+" G") && message.contains(String(trial.count)))
                    precondition(end || message.contains(String(trial.map)))
                }
            }
        }
        for trial in ClassTrial.all {
            let q=trial.quest,first=trial.zone*10+1,skill=trial.tier*3
            game.words=(trial.tier==2 ? Language.en:Language.th).resources(game.paint.root)
            b.p.level=trial.level-1
            b.load(first,visit:CampVisit(origin:first,viaGate:true))
            precondition(b.camp?.people.count==role+1 && b.p.classOffer==nil && !b.p.transact(q,at:q.giver))
            let engineer=b.camp!.people[role]
            precondition(engineer.sprite.engineer)
            let entry=b.x
            b.x=engineer.foot.x;game.act(.speak(role));game.render()
            precondition(b.camp?.speaking==role && b.screen == .field && b.p.contact(q.giver)==nil)
            precondition(!game.buttons.contains{$0.action == .quest(.notice)})
            precondition(game.engineerDialogue(in:trial.zone).contains(String(trial.level)))
            b.x=entry;b.tick(1.0/60)
            var early=b.p
            early.unlockedClass=trial.tier
            precondition(!early.valid)
            b.p.gain(b.p.need);b.tick(1.0/60)
            precondition(b.camp?.people.count==role+1 && b.p.classIndex==trial.tier-1)
            b.p.mastery.learn(skill,base:b.p.trainingLevel)
            precondition(b.p.mastery.ranks[skill]==0 && b.p.classOffer?.id==q.id)
            let other=QuestNPC(trial.zone==0 ? 2:0,role)
            precondition(b.p.contact(other)==nil && !b.p.transact(q,at:other))
            precondition(game.engineerDialogue(in:other.zone).contains(game.advanceCamp(trial.zone)))
            game.render()
            precondition(game.buttons.contains{$0.action == .quest(.notice)})
            game.act(.quest(.notice))
            precondition(game.questView.selected==q.id && b.destination(q) == .person(q.giver))
            capture(game,"TrialList\(trial.tier+1)")
            game.act(.quest(.guide(q.id)))
            precondition(b.route?.destination == .person(q.giver))
            for _ in 0..<1200 where b.route != nil {b.tick(1.0/60)}
            precondition(b.route==nil && b.nearbyQuestNPC==q.giver)
            capture(game,"EngineerTown\(trial.tier+1)")
            game.act(.speak(role))
            precondition(game.questView.page == .contact)
            capture(game,"TrialOffer\(trial.tier+1)")
            game.act(.quest(.commit(q.id)))
            precondition(b.p.classOffer==nil && b.p.journal.active==[q.id])
            game.act(.speak(role))
            precondition(b.screen == .field && b.camp?.speaking==role && b.p.contact(q.giver)==nil)
            let reminder=game.engineerDialogue(in:trial.zone)
            precondition(reminder.contains(Species.all[q.target!].name) && reminder.contains("0/\(trial.count)"))
            precondition(b.destination(q) == .monster(q.target!,map:trial.map))
            let wrong=Stage(trial.tier==1 ? 20:trial.tier==2 ? 30:10)
            b.p.quests?.record(wrong.boss!,on:wrong)
            b.p.quests?.record(q.target!,on:wrong)
            b.p.quests?.record(wrong.boss!,on:Stage(trial.map))
            precondition(b.p.journal.progress(q)==0 && !b.p.transact(q,at:q.giver))
            for i in 1...trial.count {
                b.p.quests?.record(q.target!,on:Stage(trial.map))
                if i==2 {store.write(b.p);b.p=store.load(0)!}
                precondition(b.p.journal.progress(q)==i)
            }
            precondition(b.destination(q) == .person(q.giver))
            b.p.coins=trial.fee-1
            game.act(.speak(role));game.act(.quest(.commit(q.id)))
            precondition(b.p.classIndex==trial.tier-1 && b.p.coins==trial.fee-1)
            capture(game,"TrialPay\(trial.tier+1)")
            var exact=b.p
            exact.coins=trial.fee
            precondition(exact.transact(q,at:q.giver) && exact.coins==0 && exact.classIndex==trial.tier)
            b.p.coins=trial.fee+12
            precondition(!b.p.transact(q,at:other))
            game.act(.quest(.commit(q.id)));game.act(.quest(.commit(q.id)))
            precondition(game.questView.page == .result && b.p.coins==12)
            precondition(b.p.classIndex==trial.tier && store.load(0)?.classIndex==trial.tier)
            precondition(b.p.level==trial.level && b.p.valid && DuelHero(b.p).valid)
            precondition(b.p.journal.campCount(trial.zone)==0 && b.p.journal.finished.contains(q.id))
            precondition(b.camp?.people.count==role+1 && b.camp?.people[role].sprite.engineer==true)
            b.clock+=0.9;capture(game,"ClassResult\(trial.tier+1)")
            game.act(.resume)
            b.p.mastery.learn(skill,base:b.p.trainingLevel)
            precondition(b.p.mastery.ranks[skill]==1 && b.p.valid)
        }
        for first in [1,21] {
            b.load(first,visit:CampVisit(origin:first,viaGate:true))
            precondition(b.camp?.people.count==role+1 && b.p.classQuest==nil)
            b.x=b.camp!.people[role].foot.x;game.act(.speak(role))
            precondition(b.camp?.speaking==role && b.screen == .field)
            precondition(game.engineerDialogue(in:b.stage.zone)==game.tr("advance.retired"))
        }
        print("PASS legacy skills, Engineer routes, 3 trials, fees, class gates, persistence and permanent NPC")
    }
    static func questWarps() {
        let key="Astra.Warp."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let saves=Saves(db),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        var player=Profile(job:0)
        player.nickname="Guide";player.lessons=LessonRecord(muted:true)
        player.campVisit=CampVisit(origin:1,viaGate:true)
        saves.write(player);game.play(0)
        let b=game.b,q=Quest.byID[1]!,parcel=Quest.byID[2]!
        let warp=Action.quest(.warp(q.id))
        func pressWarp() {
            game.render()
            let hit=game.buttons.first{$0.action==warp}!
            precondition(game.buttons.filter{$0.bounds.intersects(hit.bounds)}.count==1)
            game.touch(1,CGPoint(x:hit.bounds.midX,y:hit.bounds.midY),true);game.touch(1,nil)
        }
        precondition(b.p.transact(q,at:q.giver))
        game.act(.menu(.quests));game.render()
        precondition(!game.buttons.contains{$0.action==warp} && b.questWarpDestination(q)==nil)
        game.act(warp);precondition(b.screen == .quests && b.camp != nil)
        game.act(.resume)
        // The nearest field (1) has not been entered. A visited alternate
        // (4) is eligible, even though map 1 shares its number with the camp.
        b.load(4);b.load(1,visit:CampVisit(origin:1,viaGate:true))
        precondition(!b.p.hasVisited(1) && b.questWarpDestination(q) == .monster(q.target!,map:4))
        game.act(.menu(.quests))
        precondition(!b.warpAllowed())
        let prior=b.warpAllowed
        capture(game,"QuestWarpLocked")
        precondition(game.buttons.contains{$0.action == .quest(.guide(q.id))})
        precondition(!game.buttons.contains{$0.action==warp} && !b.warpToQuest(q))
        game.act(warp);precondition(b.screen == .quests && b.camp != nil)
        game.act(.diamonds(.offerWarp));game.act(.diamonds(.cancel));game.act(.resume)
        precondition(b.screen == .quests && game.questView.selected==q.id)
        db.set(saves.warpNow!+Saves.warpPeriod,forKey:"shop.warp.guest")
        precondition(b.warpAllowed())
        for language in Language.allCases {
            game.words=language.resources(game.paint.root)
            game.w=1067;game.inset=20
            capture(game,"QuestWarp_\(language)")
        }
        pressWarp()
        precondition(b.stage.id==4 && b.camp==nil && b.screen == .field && b.route?.id==q.id)
        precondition(saves.load(0)?.stage==4 && b.p.journal.progress(q)==0)
        b.x=1100;game.act(.menu(.quests));game.render()
        precondition(!game.buttons.contains{$0.action==warp})
        game.act(warp);precondition(b.screen == .quests && b.x==1100)
        game.act(.quest(.guide(q.id)));precondition(b.route?.id==q.id && b.x==1100)
        for _ in 0..<q.required {b.p.quests?.record(q.target!,on:b.stage)}
        game.act(.menu(.quests));capture(game,"QuestReturn")
        b.warpAllowed={false}
        game.act(warp);precondition(b.camp==nil && !b.warpToQuest(q))
        b.warpAllowed=prior
        pressWarp()
        precondition(b.nearbyQuestNPC==q.recipient && b.focusedHandIn==q.id && b.p.journal.ready(q))
        precondition(b.camp != nil && !b.p.hasVisited(1) && !b.warpToQuest(q))
        precondition(saves.load(0)?.campVisit != nil)
        precondition(b.p.transact(q,at:q.recipient) && !b.warpToQuest(q))
        let first=Quest.byID[0]!
        precondition(b.p.transact(first,at:first.giver) && b.p.transact(first,at:first.recipient))
        precondition(b.p.transact(parcel,at:parcel.giver) && !b.warpToQuest(parcel))
        b.load(3);b.load(4)
        precondition(b.warpToQuest(parcel) && b.nearbyQuestNPC==parcel.recipient && b.focusedHandIn==parcel.id)
        precondition(b.y==0 || b.ledges.contains{$0.y==b.y && $0.supports(b.x)})
        precondition(!b.warpToQuest(parcel) && b.p.journal.ready(parcel))
        print("PASS visited-only warp, same-field walking, camp return, parcel landing and explicit hand-in")
    }
    static func main() throws {
        questWarps()
        try classTrials()
        rewards()
        let key="Astra.Quest."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let store=Saves(db),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        var hero=Profile(job:0)
        hero.nickname="Roux";hero.highest=50;hero.level=100;hero.recommend()
        let legacy=try JSONEncoder().encode(hero)
        precondition(!String(decoding:legacy,as:UTF8.self).contains("quests"))
        db.set(legacy,forKey:"slot.0")
        game.play(0)
        let b=game.b
        precondition(b.p.quests==nil && b.p.level==100)
        let jobs=Quest.all
        precondition(jobs.count==155 && jobs.filter{$0.giver.map != nil}.count==5)
        for z in 0..<5 {
            let local=jobs.filter{$0.giver.zone==z && $0.giver.map==nil}
            let chains=Dictionary(grouping:local,by:{$0.giver})
            precondition(local.count==30 && chains.count==7 && chains.values.allSatisfy{(4...5).contains($0.count)})
            for chain in chains.values {
                var fresh=Profile(job:0)
                precondition(!fresh.transact(chain[1],at:chain[1].giver))
                precondition(fresh.transact(chain[0],at:chain[0].giver))
                precondition(!fresh.transact(chain[1],at:chain[1].giver))
                precondition(!fresh.journal.available(chain[1]))
            }
        }
        for lang in Language.allCases {
            game.words=lang.resources(game.paint.root)
            var titles=Set<String>()
            for q in jobs {
                precondition(titles.insert(game.tr("quest.\(q.id).title")).inserted)
                for part in ["title","start","end"]+(q.target==nil ? ["item"]:[]) {
                    let key="quest.\(q.id)."+part,localized=game.tr(key)
                    precondition(localized != key && !localized.isEmpty)
                    if part=="start" || part=="end" {precondition(localized.components(separatedBy:"\n").count==3)}
                }
            }
        }
        game.words=Language.th.resources(game.paint.root)
        func tap(_ action:Action) {
            game.render()
            guard let hit=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action)")}
            let point=CGPoint(x:hit.bounds.midX,y:hit.bounds.midY)
            precondition(game.buttons.filter{$0.bounds.contains(point)}.count==1,"Overlapping \(action)")
            game.touch(1,point,true);game.touch(1,nil)
        }
        func visit(_ npc:QuestNPC) {
            let pos:Joint
            if let map=npc.map {
                b.load(map);pos=b.traveler.foot
            } else {
                let first=npc.zone*10+1
                b.load(first)
                let gate=b.gates.first{$0.campMap==first}!
                b.x=gate.foot.x;b.y=gate.foot.y;b.warp()
                pos=b.camp!.people[npc.role].foot
            }
            b.x=pos.x;b.y=pos.y;b.camY=max(0,b.y-71)
            b.cam=FieldCamera.left(at:b.x,viewWidth:game.w,worldWidth:b.worldWidth)
            precondition(b.nearbyQuestNPC==npc)
        }
        func checkButtons() {
            for (w,inset,bottom) in [(1067.0,80.0,29.0),(1067,16,12),(1440,94,34),(1300,80,25)] {
                game.w=w;game.inset=inset;game.bottom=bottom;game.render()
                for button in game.buttons {
                    switch button.action {
                    case .menu(.quests),.quest:break
                    default:continue
                    }
                    let r=button.bounds
                    precondition(r.minX>=0 && r.minY>=0 && r.maxX<=w && r.maxY<=600)
                    for other in game.buttons where other.action != button.action {
                        precondition(!other.bounds.intersects(r),"Overlap \(button.action) and \(other.action)")
                    }
                }
            }
        }
        tap(.menu(.quests));tap(.quest(.tab(true)));tap(.resume)
        game.act(.quest(.meet(0)))
        precondition(b.screen == .field)
        visit(QuestNPC(field:1))
        precondition(b.p.journal.interaction(b.nearbyQuestNPC!)==nil)
        var wins=0
        game.cues={if $0 == .win {wins+=1}}
        for (number,q) in jobs.enumerated() {
            visit(q.giver)
            if let map=q.giver.map {precondition(Stage(map).boss==q.target && q.required==1)}
            checkButtons()
            let before=b.p.journal
            tap(.quest(.meet(q.id)))
            let age=b.age;b.tick(1.0/60);precondition(b.age>age && b.screen == .quests)
            tap(.resume)
            precondition(b.p.journal==before)
            tap(.quest(.meet(q.id)));tap(.quest(.commit(q.id)))
            game.act(.quest(.commit(q.id)))
            precondition(b.p.journal.latest?.id==q.id && b.p.journal.progress(q)==0)
            precondition(store.load(0)?.journal==b.p.journal)
            if number==0 {
                tap(.menu(.quests));tap(.quest(.guide(q.id)))
                precondition(b.route?.id==q.id && b.screen == .field)
                tap(.quest(.stop));precondition(b.route==nil)
            }
            if let id=q.target {
                let src=MonsterCard.sources[id].first!
                b.load(src.map)
                b.p.quests?.record(id,on:Stage(src.map<=10 ? 11:1))
                b.p.quests?.record((id+1)%25,on:b.stage)
                precondition(b.p.journal.progress(q)==0)
                for _ in 1..<q.required {b.p.quests?.record(id,on:b.stage)}
                precondition(!b.p.journal.ready(q))
                b.reward(b.enemies.first{$0.species==id}!)
                b.cardDrops=CardDrops()
                precondition(store.load(0)?.journal.ready(q)==true)
                b.p.quests?.record(id,on:b.stage)
                precondition(b.p.journal.progress(q)==q.required)
            }
            if q.recipient.map != nil {
                visit(QuestNPC(field:q.giver.zone*10+2))
                precondition(b.p.journal.interaction(b.nearbyQuestNPC!)?.id != q.id)
            }
            visit(q.recipient)
            let snap=b.p
            tap(.quest(.meet(q.id)));checkButtons()
            if case .potion(let id,let count)=q.prize {
                b.p.supplies.counts[id]=Supplies.limit-count+1
                game.render()
                precondition(!game.buttons.contains{$0.action == .quest(.commit(q.id))})
                game.act(.quest(.commit(q.id)))
                precondition(b.p.journal==snap.journal && b.screen == .quests)
                b.p.supplies=snap.supplies
            }
            tap(.quest(.commit(q.id)));game.act(.quest(.commit(q.id)))
            precondition(b.screen == .quests && game.questView.page == .result && wins==number+1)
            game.render();game.render()
            precondition(game.buttons.map(\.action)==[.resume] && wins==number+1)
            tap(.resume)
            var expected=snap.supplies,coins=snap.coins,boxes=snap.journal.unopened
            switch q.prize {
            case .potion(let id,let n):expected.counts[id]+=n
            case .gold(let n):coins+=n
            case .box:boxes.append(q.id)
            case .advance:preconditionFailure("Class trials must be separate from town quests")
            }
            precondition(b.p.coins==coins && b.p.supplies==expected && b.p.journal.unopened==boxes)
            precondition(b.p.level==100 && b.p.baseXP==0 && game.questView.earnedEXP==0)
            precondition(!b.p.transact(q,at:q.giver) && !b.p.transact(q,at:q.recipient))
            precondition(store.load(0)?.journal==b.p.journal && b.p.valid)
        }
        print("155 NPC jobs, sequential unlocks, named kills, 5 field bounties, delivery addresses, full potions, duplicate taps, one victory sound per quest, TH/EN and 4 HUD sizes passed")
        let done=b.p.journal
        precondition(done.active.isEmpty && done.finished==jobs.map(\.id) && done.unopened==jobs.filter{$0.box != nil}.map(\.id))
        precondition(store.loadOrCreate(1).journal.finished.isEmpty)
        tap(.menu(.quests));tap(.quest(.tab(true)))
        for i in stride(from:4,to:jobs.count,by:4) {
            tap(.quest(.select(jobs[jobs.count-1-i].id)))
        }
        tap(.quest(.read));game.render()
        precondition(game.buttons.map(\.action)==[.quest(.back)])
        game.act(.quest(.commit(jobs[0].id)))
        tap(.quest(.back));tap(.resume)
        precondition(b.p.journal==done)
        for level in stride(from:20,through:100,by:20) {
            let box=QuestBox.gear(level)
            var trial=b.p
            trial.bag=(0..<150).map{_ in Gear(slot:0,level:1,rarity:0)}
            precondition(trial.openQuestBox(box,draw:{_ in fatalError()})==nil && trial.journal==done)
            for roll in 0..<100 {
                var p=b.p
                guard case .gear(let g)=p.openQuestBox(box,draw:{$0==100 ? roll:0}) else {fatalError()}
                precondition(g.level==level && g.royal==(roll>=92))
                if let boss=g.bossID {precondition(MonsterCard(id:boss).minimum==level)}
                precondition(g.starred==(roll<92 || roll>=97))
                precondition(p.journal.count(box)==done.count(box)-1 && p.walkBag==b.p.walkBag)
            }
        }
        tap(.menu(.bag));tap(.category(true))
        precondition(game.stockedItems.filter{if case .quest=$0 {return true};return false}.count==6)
        tap(.activity(.selectQuest(.gear(20))));tap(.activity(.cancel))
        precondition(b.p.journal==done)
        tap(.activity(.selectQuest(.gear(20))));tap(.activity(.openQuest(.gear(20))))
        precondition(game.walking.resultGear?.level==20)
        tap(.activity(.cancel))
        tap(.activity(.selectQuest(.card)));tap(.activity(.openQuest(.card)))
        let card=game.walking.resultCard!
        tap(.closeCard);tap(.resume)
        precondition(store.loadOrCreate(1).book.ranks[card]>0 && b.p.journal.count(.card)==done.count(.card)-1)
        precondition(store.load(0)?.journal==b.p.journal && b.p.walkBag==hero.walkBag)
        print("39 history pages, dialogue popup, 500 zone rolls, full bag, quest stacks, shared album and independent event inventory passed")
        game.play(1);game.b.p.highest=50
        let first=jobs.filter{$0.sequence==1}
        // Start other jobs before the deliveries that go to their givers.
        let deliveries=first.filter{$0.target==nil}.sorted{$0.recipient.role>$1.recipient.role}
        for job in first.filter({$0.target != nil})+deliveries {
            precondition(game.b.p.transact(job,at:job.giver))
        }
        let all=game.p.journal
        precondition(all.latest?.id==deliveries.last?.id && all.active.count==40)
        tap(.menu(.quests));tap(.quest(.select(all.active[all.active.count-2])));tap(.quest(.read))
        precondition(game.questView.page == .story)
        tap(.quest(.back));tap(.resume)
        precondition(game.p.journal.latest?.id==deliveries.last?.id && store.load(1)?.journal==all)
        print("40 independent quest chains, latest tracking, separate saves and no story spoilers passed")
        // Turn in right at a class threshold and at the cap. Acknowledge the
        // result only after verifying that the level was already saved.
        for (slot,level) in [(2,19),(3,99)] {
            var newcomer=Profile(job:slot)
            newcomer.level=level;newcomer.baseXP=newcomer.need-1
            newcomer.lessons=LessonRecord(muted:true)
            store.write(newcomer);game.play(slot)
            let field=game.b,q=jobs[0]
            field.load(1,visit:CampVisit(origin:1,viaGate:true))
            precondition(field.p.transact(q,at:q.giver))
            let foot=field.camp!.people[q.recipient.role].foot
            field.x=foot.x;field.y=foot.y;field.hp=1;field.mp=0
            game.act(.quest(.meet(q.id)));game.act(.quest(.commit(q.id)))
            let actual=level==99 ? 1:(newcomer.need+10)/20
            precondition(game.questView.page == .result && game.questView.earnedEXP==actual)
            precondition(store.load(slot)?.level==level+1 && store.load(slot)?.baseXP==actual-1)
            precondition(field.promotion==nil)
            game.act(.resume)
            precondition(field.hp==game.p.maxHP && field.mp==game.p.maxMP)
            precondition(field.promotion?.base==true && game.p.classIndex==0 && game.p.classOffer?.id==601)
        }
    }
}
