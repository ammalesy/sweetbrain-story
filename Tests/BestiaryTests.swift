import Foundation
import CoreGraphics
import ImageIO

@main struct BestiaryTests {
    static func counts(_ entries:[Int:Int],legacy:Bool=false)->Bestiary {
        let values=Species.all.indices.map{entries[$0] ?? 0}
        let data=try! JSONEncoder().encode(["counts":values])
        var book=try! JSONDecoder().decode(Bestiary.self,from:data)
        if !legacy {_=book.updateCardTarget()}
        return book
    }
    static func rewards(_ saves:Saves) {
        var hero=Profile(job:0)
        hero.level=100;hero.highest=50;hero.mastery.level=120
        saves.write(hero)
        precondition(saves.load(0)?.bestiary==nil)
        precondition(!counts([4:-1]).valid)
        let power=hero.atk
        #if DEBUG
        hero.debugRates=Array(repeating:0,count:LootKind.allCases.count)
        #endif
        for id in Species.all.indices {
            let source=MonsterCard.sources[id].last!,limit=25_000
            let actor=Foe(id,source.level,440,0,0)
            let battle=Battle(hero,seed:578)
            battle.save=saves.write
            for (n,old,new) in [(1000,0,1),(4000,1,3),(limit,3,3)] {
                battle.p.bestiary=counts([id:n-1])
                precondition(battle.p.atk==power*(1+Double(old)/100))
                battle.reward(actor)
                let profile=saves.load(0)!
                precondition(profile.bestiary!.counts[id]==n && profile.bestiary!.attackPercent==new)
                precondition(abs(profile.atk-power*(1+Double(new)/100))<0.000001)
                if n==limit {
                    precondition(profile.book.ranks[id]==1 && profile.book.levels[id]==source.level)
                    precondition(battle.cardDrops.current!.milestone && battle.cardDrops.requiresClose==(id>=25))
                    let restarted=Battle(profile,seed:98)
                    restarted.reward(actor)
                    precondition(restarted.p.book.copies[id]==0 && restarted.p.bestiary!.counts[id]==limit+1)
                    precondition(restarted.cardDrops.queue.isEmpty)
                } else {precondition(profile.book.ranks[id]==0)}
            }
            if id>=25 {
                let before=Battle(hero,seed:321)
                before.p.bestiary=counts([id:24_998])
                before.reward(actor)
                precondition(before.p.book.ranks[id]==0 && before.cardDrops.queue.isEmpty)
            }
        }
        print("30 species: 1,000 / 4,000 ATK and 25,000 card milestones, no early boss awards, automatic save and reload without repeats passed")
        for job in 0...3 {
            var p=Profile(job:job);p.level=100
            let initial=p.atk
            p.bestiary=counts([0:999,1:4_000,28:1_000])
            let b=Battle(p,seed:17)
            b.reward(Foe(0,1,1,0,0));b.load(1);b.reward(Foe(0,20,1,0,0))
            precondition(b.p.bestiary!.counts[0]==1001 && b.p.bestiary!.attackPercent==5)
            precondition(abs(b.p.atk-initial*1.05)<0.001)
            b.p.bestiary=counts(Dictionary(uniqueKeysWithValues:Species.all.indices.map{($0,4_000)}))
            precondition(b.p.bestiary!.attackPercent==90 && abs(b.p.atk-initial*1.90)<0.0001)
        }
        precondition(saves.load(3)==nil)
        var mage=Profile(job:1)
        mage.level=100;mage.unlockedClass=3;mage.mastery.level=120;mage.mastery.learn(6,base:100)
        mage.bestiary=counts([0:24_999,1:999])
        #if DEBUG
        mage.debugRates=Array(repeating:0,count:LootKind.allCases.count)
        #endif
        let field=Battle(mage,seed:1145)
        field.enemies=[Foe(0,1,422,0,1),Foe(0,1,532,0,1),Foe(1,2,662,0,1)]
        var writes=0
        field.save={p in writes+=1;saves.write(p)}
        field.cast(6)
        for _ in 0..<180 {field.tick(1.0/120)}
        let stored=saves.load(1)!
        precondition(field.killed==3 && writes==1 && stored.bestiary!.counts[0]==25_001)
        precondition(stored.bestiary!.counts[1]==1_000 && stored.bestiary!.attackPercent==4)
        precondition(stored.book.ranks[0]==1 && stored.book.copies[0]==0)
        print("Meteor Storm multi-hit: three enemies, two milestones, one atomic profile save passed")
        #if DEBUG
        for id in [0,28] {
            hero.bestiary=counts([id:24_999])
            hero.debugRates![MonsterCard(id:id).dropKind.rawValue]=10000
            hero.book.collect(id,100)
            let b=Battle(hero,seed:12)
            b.reward(Foe(id,id==0 ? 1:80,0,0,0))
            precondition(b.p.book.copies[id]==2 && b.p.book.levels[id]==100)
            precondition(b.cardDrops.queue.count==1 && b.cardDrops.current!.count==2 && b.cardDrops.current!.milestone)
        }
        #endif
        print("Character separation, cross-map counts, additive 90% maximum and independent double-card awards passed")
    }

    static func migration(_ saves:Saves) {
        var old=Profile(job:3)
        old.highest=50
        old.bestiary=counts([0:25_000,1:99_999,2:100_000,3:24_999,4:3_999,5:4_000,
                             25:25_000,26:109_999,27:110_000,28:100_000],legacy:true)
        for id in [1,2,26,27] {old.book.collect(id,100)}
        saves.write(old)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        precondition(saves.load(3)?.book==old.book)
        game.play(3)
        let result=saves.load(3)!
        precondition(result.bestiary?.counts==old.bestiary?.counts)
        precondition(result.bestiary?.attack(4)==1 && result.bestiary?.attack(5)==3)
        precondition(game.b.cardDrops.queue.map{$0.id}==[0,1,25,26,28])
        precondition(game.b.cardDrops.queue.allSatisfy{$0.milestone && $0.count==1})
        precondition(result.book.ranks[0]==1 && result.book.levels[0]==20 && result.book.ranks[3]==0)
        precondition(result.book.ranks[25]==1 && result.book.levels[28]==80)
        precondition(result.book.copies[1]==1 && result.book.levels[1]==100 && result.book.copies[26]==1)
        precondition(result.book.copies[2]==0 && result.book.copies[27]==0)
        game.play(3)
        precondition(game.b.cardDrops.queue.isEmpty && game.p.book==result.book)
        precondition(saves.load(3)?.book==result.book)
        var early=Profile(job:2)
        early.bestiary=counts([0:25_000],legacy:true)
        precondition(early.migrateBestiary().queue.count==1 && early.book.levels[0]==1)
        var current=Bestiary()
        for i in 1...25_001 {
            let prize=current.record(28)
            switch i {
            case 1_000:precondition(prize == .first)
            case 4_000:precondition(prize == .second)
            case 25_000:precondition(prize == .card)
            default:precondition(prize==nil)
            }
        }
        precondition(current.updateCardTarget().isEmpty)
        print("Old counts, retroactive normal and boss rewards, no duplicate grants at old targets or after replay, and current milestones passed")
    }

    static func guide(_ game:Game) {
        func tap(_ a:Action) {
            game.render()
            guard let r=game.buttons.first(where:{$0.action==a})?.bounds else {fatalError("Missing \(a)")}
            let point=CGPoint(x:r.midX,y:r.midY)
            precondition(game.buttons.last(where:{$0.bounds.contains(point)})!.action==a)
            game.touch(1,point,true);game.touch(1,nil)
        }
        game.play(2)
        let battle=game.b
        battle.p.highest=50
        battle.p.bestiary=counts([0:6_420,1:101_230,2:347,3:13_907,4:64,25:1_025,28:16_424])
        let data=battle.p.bestiary,seed=battle.seed
        for (w,inset) in [(1067.0,16.0),(1300.0,80.0),(1330.0,103.0)] {
            game.w=w;game.inset=inset
            tap(.menu(.bestiary))
            precondition(battle.screen == .bestiary && game.guide.foe.species==0)
            let age=battle.age;battle.tick(5)
            precondition(age==battle.age)
            game.render()
            for b in game.buttons {
                precondition(b.bounds.minX>=inset && b.bounds.maxX<=w-inset && b.bounds.minY>=0 && b.bounds.maxY<=600)
            }
            tap(.guide(.drops(true)))
            for slot in Gear.slots.indices {
                tap(.guide(.gearSlot(slot)))
                precondition(game.guide.gearSlot==slot)
            }
            tap(.resume);precondition(battle.screen == .field)
        }
        game.w=1300;game.inset=80
        capture(game,"BestiaryHUD")
        tap(.menu(.bestiary));capture(game,"Bestiary")
        tap(.guide(.habitat(10)));precondition(game.guide.foe.level==20)
        tap(.guide(.drops(true)));capture(game,"BestiaryDrops")
        precondition(game.guide.gear[0][0].values.first?.range=="36–54")
        tap(.guide(.gearSlot(5)));tap(.guide(.habitat(9)))
        precondition(game.guide.gearSlot==5 && game.guide.gear[5][0].item.level==10)
        tap(.guide(.page(5)));tap(.guide(.entry(28)))
        capture(game,"BestiaryBossRing")
        tap(.guide(.gearSlot(0)));capture(game,"BestiaryBossDrops")
        precondition(game.guide.gear[0][0].values.first?.range=="432–486")
        precondition(game.guide.gear[0][1].values.first?.range=="540–607.5")
        precondition(game.guide.gear[0][1].values.last?.stat=="ALL AP")
        precondition(game.guide.gear[0][1].values.last?.range=="2–10")
        tap(.guide(.drops(false)));capture(game,"BestiaryBoss")
        tap(.guide(.entry(29)));tap(.guide(.drops(true)))
        precondition(game.guide.gear[0][0].values.first?.range=="540–594")
        precondition(game.guide.gear[0][1].values.first?.range=="675–742.5")
        capture(game,"AxiomDrops")
        tap(.guide(.drops(false)));capture(game,"AxiomHunt")
        var visits=0
        for page in 0...5 {
            tap(.guide(.page(page)))
            for id in (page*5)..<min(page*5+5,30) {
                tap(.guide(.entry(id)))
                for source in MonsterCard.sources[id] {
                    if id<25 {tap(.guide(.habitat(source.map)))}
                    let foe=game.guide.foe
                    precondition(foe.species==id && foe.level==source.level && game.guide.stage.id==source.map)
                    precondition(foe.full==Double(Foe.maxHealth(species:id,level:source.level)))
                    tap(.guide(.drops(true)))
                    for slot in Gear.slots.indices {
                        tap(.guide(.gearSlot(slot)))
                        let pair=game.guide.gear[slot]
                        for i in 0...1 {
                            let group=pair[i]
                            func drop(_ draw:(Int)->Int)->Gear {
                                Gear.drop(level:foe.level,bossID:foe.boss ? id:nil,roll:i==1 ? 0:25,slot:slot,draw:draw)!
                            }
                            let low=drop{_ in 0},high=drop{$0-1}
                            precondition(group.item.level==low.level && group.item.bonuses==low.bonuses)
                            precondition(group.values.map(\.range)==zip(low.detailRows,high.detailRows).map{statText($0.base)+"–"+statText($1.base)})
                        }
                    }
                    tap(.guide(.drops(false)));visits+=1
                }
            }
        }
        precondition(visits==105 && battle.seed==seed && battle.p.bestiary==data)
        tap(.resume);tap(.menu(.atlas));tap(.map(10));tap(.guide(.entry(25)))
        precondition(game.guide.foe.species==25 && game.guide.foe.level==20)
        tap(.resume);precondition(battle.screen == .atlas && game.location==10)
        tap(.resume);tap(.menu(.pause));tap(.language(.en));tap(.resume)
        tap(.menu(.bestiary));tap(.guide(.page(5)));tap(.guide(.entry(28)))
        capture(game,"BestiaryEN")
        tap(.guide(.drops(true)));capture(game,"BestiaryDropsEN");tap(.guide(.gearSlot(4)));capture(game,"BestiaryBootsEN");tap(.guide(.drops(false)))
        #if DEBUG
        battle.p.debugRates=LootKind.allCases.map(\.base)
        battle.p.debugRates![LootKind.bossCard.rawValue]=1234
        battle.p.looks.owned=[9,10,11]
        tap(.guide(.drops(true)));game.render()
        precondition(game.paint.cache.keys.contains(where:{if case .label("12.34%",_,_,_)=$0 {return true};return false}))
        precondition(game.paint.cache.keys.contains(where:{if case .label("Fashion set complete",_,_,_)=$0 {return true};return false}))
        battle.p.debugRates![LootKind.bossCard.rawValue]=0
        tap(.resume)
        battle.p.bestiary=counts([28:24_999])
        battle.reward(Foe(28,80,400,0,0));battle.tick(1)
        capture(game,"BestiaryPrize")
        precondition(battle.cardDrops.requiresClose);tap(.skipDrop)
        #endif
        print("105 map/level entries, all 6 pages and both tabs, pause, safe bounds, atlas, TH/EN, custom rates and boss card close passed")
    }
    static func main() {
        setbuf(stdout,nil)
        let key="BestiaryTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let store=Saves(defaults)
        rewards(store)
        migration(store)
        guide(Game(URL(fileURLWithPath:"Art",isDirectory:true),store))
    }

    static func capture(_ game:Game,_ name:String,_ height:Double=600,_ body:(()->Void)?=nil) {
        let image=canvas(game.w,height,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            if let body=body {body()} else {game.render()}
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
