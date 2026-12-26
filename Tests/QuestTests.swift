import Foundation
import CoreGraphics

@main struct QuestTests {
    static func main() throws {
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
        precondition(jobs.count==29 && jobs.filter{$0.giver.map != nil}.count==4)
        for z in 0..<5 {
            let local=jobs.filter{$0.giver.zone==z && $0.giver.map==nil}
            precondition(local.count==5 && local.filter{$0.target==nil}.count==2)
            precondition(local.allSatisfy{!$0.giver.sprite.animal})
        }
        for lang in Language.allCases {
            game.words=lang.resources(game.paint.root)
            for q in jobs {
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
        for q in jobs {
            visit(q.giver)
            if let map=q.giver.map {precondition(Stage(map).boss==q.target && q.required==1)}
            checkButtons()
            let before=b.p.journal
            tap(.quest(.meet(q.id)))
            let age=b.age;b.tick(2);precondition(b.age==age && b.screen == .quests)
            tap(.resume)
            precondition(b.p.journal==before)
            tap(.quest(.meet(q.id)));tap(.quest(.commit(q.id)))
            game.act(.quest(.commit(q.id)))
            precondition(b.p.journal.latest?.id==q.id && b.p.journal.progress(q)==0)
            precondition(store.load(0)?.journal==b.p.journal)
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
                precondition(b.p.journal.interaction(b.nearbyQuestNPC!)==nil)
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
            var expected=snap.supplies,coins=snap.coins,boxes=snap.journal.unopened
            switch q.prize {
            case .potion(let id,let n):expected.counts[id]+=n
            case .gold(let n):coins+=n
            case .box:boxes.append(q.id)
            }
            precondition(b.p.coins==coins && b.p.supplies==expected && b.p.journal.unopened==boxes)
            precondition(!b.p.transact(q,at:q.giver) && !b.p.transact(q,at:q.recipient))
            precondition(store.load(0)?.journal==b.p.journal && b.p.valid)
        }
        print("29 NPC routes, named kills, 4 field bounties, delivery addresses, full potions, cancel, duplicate taps, TH/EN and 4 HUD sizes passed")
        let done=b.p.journal
        precondition(done.active.isEmpty && done.finished==jobs.map(\.id) && done.unopened.count==14)
        precondition(store.loadOrCreate(1).journal.finished.isEmpty)
        tap(.menu(.quests));tap(.quest(.tab(true)))
        for i in stride(from:4,to:jobs.count,by:4) {
            tap(.quest(.select(jobs[jobs.count-1-i].id)))
        }
        tap(.quest(.read(false)));tap(.quest(.read(true)))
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
                precondition(g.level==level && g.royal==(roll>=92 && level<100))
                if let boss=g.bossID {precondition(MonsterCard(id:boss).minimum==level)}
                precondition(g.starred==(level==100 || roll<92 || roll>=97))
                precondition(p.openQuestBox(box)==nil && p.walkBag==b.p.walkBag)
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
        precondition(store.loadOrCreate(1).book.ranks[card]>0 && b.p.journal.count(.card)==8)
        precondition(store.load(0)?.journal==b.p.journal && b.p.walkBag==hero.walkBag)
        print("All 8 history pages, replay, 500 level-locked gear rolls, full bag, quest stacks, shared card album and independent event inventory passed")
        game.play(1);game.b.p.highest=50
        for job in jobs.reversed() {precondition(game.b.p.transact(job,at:job.giver))}
        let all=game.p.journal
        precondition(all.latest?.id==0 && all.active.count==29)
        tap(.menu(.quests));tap(.quest(.select(jobs[4].id)));tap(.quest(.read(false)))
        game.act(.quest(.read(true)))
        precondition(game.questView.page == .story(false))
        tap(.quest(.back));tap(.resume)
        precondition(game.p.journal.latest?.id==0 && store.load(1)?.journal==all)
        print("29 simultaneous quests, latest tracking, independent saves and no story spoilers passed")
    }
}
