import Foundation
import CoreGraphics
import ImageIO

@main struct BestiaryTests {
    static func counts(_ entries:[Int:Int],legacy:Bool=false)->Bestiary {
        let values=Species.all.indices.map{entries[$0] ?? 0}
        if !legacy {return Bestiary(party:values)}
        let data=try! JSONEncoder().encode(["counts":values])
        return try! JSONDecoder().decode(Bestiary.self,from:data)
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
            let source=MonsterCard.sources[id].last!,boss=id>=25
            let (first,second,limit)=boss ? (100,200,10_000):(1_000,50_000,150_000)
            precondition(Bestiary.Prize.allCases.map{$0.target(id)}==[first,second,limit])
            let actor=Foe(id,source.level,440,0,0)
            let battle=Battle(hero,seed:578)
            battle.save=saves.write
            for (n,old,new) in [(first,0,1),(second,1,3),(limit,3,3)] {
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
                before.p.bestiary=counts([id:9_998])
                before.reward(actor)
                precondition(before.p.book.ranks[id]==0 && before.cardDrops.queue.isEmpty)
            }
        }
        print("25 regular species and 5 bosses: separate ATK and guaranteed card milestones, automatic save and reload without repeats passed")
        for job in 0...3 {
            var p=Profile(job:job);p.level=100
            let initial=p.atk
            p.bestiary=counts([0:999,1:50_000,28:100])
            let b=Battle(p,seed:17)
            b.reward(Foe(0,1,1,0,0));b.load(1);b.reward(Foe(0,20,1,0,0))
            precondition(b.p.bestiary!.counts[0]==1001 && b.p.bestiary!.attackPercent==5)
            precondition(abs(b.p.atk-initial*1.05)<0.001)
            b.p.bestiary=counts(Dictionary(uniqueKeysWithValues:Species.all.indices.map{($0,50_000)}))
            precondition(b.p.bestiary!.attackPercent==90 && abs(b.p.atk-initial*1.90)<0.0001)
        }
        precondition(saves.load(3)==nil)
        var mage=Profile(job:1)
        mage.level=100;mage.unlockedClass=3;mage.mastery.level=120;mage.mastery.learn(6,base:100)
        mage.bestiary=counts([0:149_999,1:999])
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
        precondition(field.killed==3 && writes==1 && stored.bestiary!.counts[0]==150_001)
        precondition(stored.bestiary!.counts[1]==1_000 && stored.bestiary!.attackPercent==4)
        precondition(stored.book.ranks[0]==1 && stored.book.copies[0]==0)
        print("Meteor Storm multi-hit: three enemies, two milestones, one atomic profile save passed")
        #if DEBUG
        for id in [0,28] {
            hero.bestiary=counts([id:id==0 ? 149_999:9_999])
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
        old.bestiary=counts([0:25_000,1:99_999,2:100_000,3:24_999,4:10_000,5:50_000,
                             25:25_000,26:109_999,27:110_000,28:100_000],legacy:true)
        for id in [1,2,26,27] {old.book.collect(id,100)}
        saves.write(old)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        precondition(saves.load(3)?.book==old.book)
        game.play(3)
        let result=saves.load(3)!
        precondition(result.bestiary?.counts==old.bestiary?.counts)
        precondition(result.bestiary?.attack(4)==1 && result.bestiary?.attack(5)==3)
        precondition(game.b.cardDrops.queue.map(\.id)==[25,26,28])
        precondition(game.b.cardDrops.queue.allSatisfy(\.milestone))
        precondition(result.book.copies[26]==old.book.copies[26]+1 && result.book.copies[27]==old.book.copies[27])
        var legacy=result.bestiary!
        for id in [2,25,26,27,28] {
            precondition(legacy.hasEarned(.card,id) && legacy.record(id,kills:50_000).isEmpty)
        }
        game.play(3)
        precondition(game.b.cardDrops.queue.isEmpty && game.p.book==result.book)
        precondition(saves.load(3)?.book==result.book)
        var early=Profile(job:2)
        early.cardBook=result.book
        let prior=Species.all.indices.map{[0:25_000,1:99_999,2:24_999,28:99_999][$0] ?? 0}
        let data=try! JSONSerialization.data(withJSONObject:["cardTarget":25_000,"counts":prior])
        early.bestiary=try! JSONDecoder().decode(Bestiary.self,from:data)
        for id in [0,1,2,28] {early.book.collect(id,90)}
        let original=early.book
        saves.write(early)
        game.play(2)
        var migrated=saves.load(2)!
        precondition(migrated.book==original && migrated.bestiary!.counts==prior)
        precondition(migrated.migrateBestiary().queue.isEmpty)
        var log=migrated.bestiary!
        precondition(!log.hasEarned(.card,2))
        for id in [0,1,28] {
            precondition(log.hasEarned(.card,id))
            let prizes=log.record(id,kills:150_001-log.counts[id])
            precondition(prizes == (id==0 ? [.second]:[]))
        }
        precondition(log.record(2,kills:125_000)==[.second])
        precondition(log.record(2) == .card && log.record(2)==nil)
        precondition(counts([0:4_000]).attack(0)==1)

        // Build 204 stored a 100k target and may also carry an earlier 25k grant.
        let previous=Species.all.indices.map{[0:25_000,1:99_999,2:100_000,25:100_000,29:149_999][$0] ?? 0}
        let saved=try! JSONSerialization.data(withJSONObject:["cardTarget":100_000,"earlyCards":[0],"counts":previous])
        var updated=try! JSONDecoder().decode(Bestiary.self,from:saved)
        precondition(updated.updateCardTarget().isEmpty && updated.counts==previous)
        updated=try! JSONDecoder().decode(Bestiary.self,from:JSONEncoder().encode(updated))
        for id in [0,2,25,29] {
            precondition(updated.hasEarned(.card,id))
            precondition(!updated.record(id,kills:150_000-previous[id]).contains(.card))
        }
        precondition(updated.record(1,kills:50_000).isEmpty && updated.record(1) == .card)
        // Build 207, including a paid guarantee, a random drop and a boss just below the new target.
        let mixed=Species.all.indices.map{[0:3_000,25:9_999,26:10_000,27:149_999,28:150_000,29:14_000][$0] ?? 0}
        let archived=try! JSONSerialization.data(withJSONObject:["counts":mixed,"cardTarget":150_000,"earlyCards":[29]])
        var currentSave=Profile(job:1)
        currentSave.bestiary=try! JSONDecoder().decode(Bestiary.self,from:archived)
        currentSave.book.collect(26,40)
        precondition(currentSave.migrateBestiary().queue.map{$0.id}==[26,27])
        precondition(currentSave.book.copies[26]==1 && currentSave.book.ranks[27]==1)
        precondition(currentSave.bestiary?.counts==mixed && currentSave.bestiary?.attackPercent==16)
        precondition(currentSave.bestiary?.record(25) == .card)
        let encoded=try! JSONEncoder().encode(currentSave.bestiary!)
        var reloaded=try! JSONDecoder().decode(Bestiary.self,from:encoded)
        precondition(reloaded.updateCardTarget().isEmpty)
        var oldClient=try! JSONSerialization.jsonObject(with:encoded) as! [String:Any]
        oldClient.removeValue(forKey:"bossCardTarget")
        reloaded=try! JSONDecoder().decode(Bestiary.self,from:JSONSerialization.data(withJSONObject:oldClient))
        precondition(reloaded.updateCardTarget().isEmpty)
        // Build 208 paid at 3,000. Even without earlyCards, keep the old
        // reward and never grant it again on crossing the raised threshold.
        let priorBoss=Species.all.indices.map{[25:2_999,26:3_000,27:9_999,28:10_000,29:12_000][$0] ?? 0}
        let paid=try! JSONSerialization.data(withJSONObject:["counts":priorBoss,"cardTarget":150_000,"bossCardTarget":3_000])
        var existing=try! JSONDecoder().decode(Bestiary.self,from:paid)
        precondition(existing.updateCardTarget().isEmpty && existing.counts==priorBoss)
        existing=try! JSONDecoder().decode(Bestiary.self,from:JSONEncoder().encode(existing))
        for id in 26...29 {
            precondition(existing.hasEarned(.card,id))
            precondition(existing.record(id,kills:8_000).isEmpty)
        }
        precondition(existing.record(25)==nil && !existing.hasEarned(.card,25))
        precondition(existing.record(25,kills:6_999).isEmpty && existing.record(25) == .card)
        var current=Bestiary()
        for i in 1...10_001 {
            let prize=current.record(28)
            switch i {
            case 100:precondition(prize == .first)
            case 200:precondition(prize == .second)
            case 10_000:precondition(prize == .card)
            default:precondition(prize==nil)
            }
        }
        precondition(current.updateCardTarget().isEmpty)
        print("Old counts, legacy normal and boss rewards, no duplicate grants at old targets or after replay, and current milestones passed")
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
        battle.p.bestiary=counts([0:6_420,1:101_230,2:347,3:13_907,4:64,25:99,28:214])
        let data=battle.p.bestiary,seed=battle.seed
        game.w=1120;game.inset=16
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let before=try! encoder.encode(battle.p)
        tap(.menu(.more));tap(.menu(.equipmentBook))
        precondition(battle.screen == .equipmentBook && game.equipmentBook.job==2)
        let startAge=battle.age;battle.tick(1.0/60);precondition(battle.age>startAge)
        precondition(EquipmentBook.regular.map(\.level)==[1,10,20,30,40,50,60,70,80,90,100])
        precondition(EquipmentBook.bosses.compactMap(\.boss)==Array(Species.bosses))
        var pieces=0,habitats=0
        for boss in [false,true] {
            if boss {tap(.equipment(.group(true)))}
            for page in 0..<game.equipmentBook.pages {
                if page>0 {tap(.equipment(.page(page)))}
                for index in game.equipmentBook.visible {
                    tap(.equipment(.entry(index)))
                    let book=game.equipmentBook,entry=book.entry
                    precondition(book.index==index && book.boss==boss)
                    for site in book.sources {
                        let matches=MonsterCard.sources[site.id].filter {
                            let foe=Foe(site.id,$0.level,0,0,0,map:$0.map)
                            return foe.boss==boss && Gear.equipmentLevel(foe.gearLevel)==entry.level
                        }
                        precondition(!matches.isEmpty && matches.map{String(format:"%02d",$0.map)}.sorted().joined(separator:", ")==site.maps)
                        habitats+=matches.count
                    }
                    if book.sources.count>1 {
                        tap(.equipment(.source(1)));precondition(game.equipmentBook.source==1)
                    }
                    for slot in Gear.slots.indices {
                        tap(.equipment(.slot(slot)))
                        precondition(game.equipmentBook.slot==slot)
                        if slot==0 {
                            for job in Job.all.indices {
                                tap(.equipment(.weapon(job)));precondition(game.equipmentBook.job==job)
                            }
                        }
                        for (star,preview) in entry.pieces[slot].enumerated() {
                            let item=preview.item
                            precondition(item.slot==slot && item.level==entry.level && item.bossID==entry.boss)
                            precondition(item.starred==(star==1) && item.hasRoyalAP==(boss && slot==0 && star==1))
                            let high=Gear.loot(level:entry.level,slot:slot,starred:item.starred,bossID:entry.boss){$0-1}
                            precondition(preview.values.map(\.stat)==high.detailRows.map(\.name))
                            precondition(preview.values.map(\.range)==zip(item.detailRows,high.detailRows).map{statText($0.base)+"–"+statText($1.base)})
                            pieces+=1
                        }
                    }
                }
            }
        }
        precondition(pieces==192 && habitats==105)
        tap(.equipment(.slot(0)));tap(.equipment(.weapon(0)))
        capture(game,"AstraWorld-BossEquipment-152")
        tap(.equipment(.group(false)));tap(.equipment(.slot(4)));tap(.equipment(.entry(4)))
        capture(game,"AstraWorld-Equipment-152")
        tap(.equipment(.slot(0)));tap(.equipment(.weapon(2)))
        capture(game,"EquipmentBow")
        tap(.resume)
        precondition(battle.screen == .field && battle.seed==seed && (try! encoder.encode(battle.p))==before)
        game.act(.equipment(.group(true)));precondition(!game.equipmentBook.boss)
        tap(.menu(.bag));capture(game,"EquipmentBag")
        precondition(!game.buttons.contains{$0.action == .menu(.equipmentBook)})
        tap(.category(true));game.render()
        precondition(!game.buttons.contains{$0.action == .menu(.equipmentBook)})
        game.act(.menu(.equipmentBook));precondition(battle.screen == .bag && game.consumables)
        tap(.resume);precondition(battle.screen == .field && battle.seed==seed)
        print("Equipment book: 192 previews, 105 habitats, four weapon looks, field and both bag tabs passed")
        for (w,inset) in [(1067.0,16.0),(1067.0,80.0),(1300.0,80.0),(1330.0,103.0)] {
            game.w=w;game.inset=inset
            tap(.menu(.more));game.render()
            let hit=game.buttons.first{$0.action == .menu(.equipmentBook)}!.bounds
            precondition(hit.minX>=game.inset && hit.maxX<=w-inset)
            precondition(!game.buttons.contains{$0.action != .menu(.equipmentBook) && $0.bounds.intersects(hit)})
            tap(.menu(.equipmentBook));precondition(battle.screen == .equipmentBook)
            tap(.resume)
        }
        // Panels use the viewport's scaled safe width, unlike the HUD stress case above.
        for (w,inset) in [(1067.0,16.0),(1300.0,80.0),(1330.0,103.0)] {
            game.w=w;game.inset=inset
            tap(.menu(.more));tap(.menu(.equipmentBook))
            for boss in [false,true] {
                if boss {tap(.equipment(.group(true)))}
                game.render()
                for button in game.buttons {
                    let r=button.bounds
                    precondition(r.minX>=inset && r.maxX<=w-inset && r.minY>=0 && r.maxY<=600,"Outside: \(button)")
                    precondition(!game.buttons.contains{$0.action != button.action && $0.bounds.intersects(r.insetBy(dx:0.01,dy:0.01))},"Overlap: \(button)")
                }
            }
            tap(.resume)
            tap(.menu(.more));tap(.menu(.bestiary))
            precondition(battle.screen == .bestiary && game.guide.foe.species==0)
            let age=battle.age;battle.tick(1.0/60)
            precondition(battle.age>age)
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
        tap(.menu(.more));tap(.menu(.bestiary));capture(game,"Bestiary")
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
        tap(.resume);tap(.menu(.more));tap(.menu(.pause));tap(.language(.en));tap(.resume)
        tap(.menu(.bag));capture(game,"EquipmentBagEN");tap(.resume)
        tap(.menu(.more));tap(.menu(.equipmentBook));tap(.equipment(.group(true)));tap(.equipment(.entry(3)))
        tap(.equipment(.slot(5)));capture(game,"EquipmentEN")
        tap(.resume)
        tap(.menu(.more));tap(.menu(.bestiary));tap(.guide(.page(5)));tap(.guide(.entry(28)))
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
        battle.p.bestiary=counts([28:9_999])
        battle.reward(Foe(28,80,400,0,0));battle.tick(1)
        capture(game,"BestiaryPrize")
        precondition(battle.cardDrops.requiresClose);tap(.skipDrop)
        #endif
        print("105 map/level entries, all 6 pages and both tabs, live menus, safe bounds, atlas, TH/EN, custom rates and boss card close passed")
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
