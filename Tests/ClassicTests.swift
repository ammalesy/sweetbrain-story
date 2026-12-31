import Foundation
import CoreGraphics

@main struct ClassicTests {
    static func close(_ x:Double,_ y:Double) {precondition(abs(x-y)<0.000001,"\(x) != \(y)")}
    static func main() {
        let suite="Classic."+UUID().uuidString
        let d=UserDefaults(suiteName:suite)!
        defer {d.removePersistentDomain(forName:suite)}
        let store=Saves(d)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        func tap(_ action:Action) {
            game.render()
            guard let box=game.buttons.first(where:{$0.action==action})?.bounds else {fatalError("Missing \(action)")}
            let center=CGPoint(x:box.midX,y:box.midY)
            precondition(game.buttons.last(where:{$0.bounds.contains(center)})?.action==action)
            game.touch(5,center,true);game.touch(5,nil)
        }
        let plain=ClassicEnemy.lookup(1,boss:false)
        let boss=ClassicEnemy.lookup(80,boss:true)
        precondition(plain.hp==8 && plain.exp==3 && boss.hp==1_080_000 && boss.exp==25_500)
        precondition(ClassicEnemy.encounters.enumerated().filter{$0.offset+1 != $0.element.sourceLevel}.map{$0.offset+1}==[13,14,16,26,81])
        let bossHealth=[14_000,80_000,240_000,1_080_000]
        // Independent highest-level mob fixtures: HP, MP, ATK, MATK, DEF, MDEF, ACC.
        let mobs=[[350,30,90,0,10,60,55],[2000,50,130,0,80,80,70],
                  [6000,120,200,220,190,220,150],[27000,300,400,450,650,520,140]]
        for i in 0..<4 {
            let map=(i+1)*10,lv=map*2,id=25+i
            var hero=Profile(job:0)
            hero.highest=map;hero.stage=map
            var now=1000.0
            let battle=Battle(hero,seed:137,now:{now})
            let boss=battle.enemies.first{$0.boss}!
            let guide=GuideSelection(id,map).foe
            let normal=battle.enemies.first{!$0.boss && $0.level==lv}!
            let ref=normal.reference
            precondition(lv==battle.stage.levels.max() && boss.level==lv)
            precondition([ref.hp,ref.mp,ref.physical,ref.magic,ref.armor,ref.resistance,ref.accuracy]==mobs[i])
            precondition(boss.full==normal.full*40)
            precondition(guide.full==boss.full && boss.full==Double(bossHealth[i]))
            precondition(Foe.maxHealth(species:id,level:lv)==bossHealth[i])
            let row=boss.reference
            precondition([row.mp,row.physical,row.magic,row.armor,row.resistance,row.accuracy]==mobs[i].dropFirst().map{$0*3})
            precondition(row.avoid==[8,10,27,30][i] && boss.pace==[72,96,126,84][i])
            precondition(boss.damage==Double(row.physical))
            precondition(boss.projectile==Double(row.magic==0 ? row.physical:row.magic))
            let reward=Experience.reward(lv,boss:true)
            let baseline=Experience.reward(lv,boss:false)
            precondition(reward.base==baseline.base*30 && reward.job==baseline.job*30)
            let coins=hero.coins
            battle.reward(boss,persist:false)
            precondition(battle.exp==reward.base && battle.jobExp==reward.job)
            precondition(battle.p.coins==coins+(6+lv*2)*12)
            // Include XP consumed on level-ups, not only what's left on each bar.
            precondition(Experience.base[1..<battle.p.level].reduce(0,+)+battle.p.baseXP==reward.base)
            precondition(Experience.job[1..<battle.p.mastery.level].reduce(0,+)+battle.p.mastery.xp==reward.job)
            battle.enemies.removeAll{$0.boss}
            // A real finishing blow must pay once even when several hits
            // reference the same enemy. Keep this separate from the Lv.1 rollover.
            hero.level=lv
            hero.raise(1,by:hero.points)
            let duel=Battle(hero,seed:137)
            let last=duel.enemies.first{$0.boss}!
            last.hp=1
            let impact=Strike(id:6,x:last.x,y:last.mid,direction:1,delay:0,factor:1,phase:0,targets:[last])
            duel.resolve(impact);duel.resolve(impact)
            precondition(duel.killed==1 && duel.bossSlain && duel.exp==reward.base && duel.jobExp==reward.job)
            precondition(duel.waiting.isEmpty && duel.bossDeadline != nil)
            now+=299;battle.advanceSpawns(299)
            precondition(!battle.enemies.contains{$0.boss})
            now+=1;battle.advanceSpawns(1)
            precondition(battle.enemies.first{$0.boss}?.hp==boss.full)
            battle.load(map)
            precondition(battle.enemies.first{$0.boss}?.hp==boss.full)
        }
        var evasive=Profile(job:2)
        evasive.level=100;evasive.raise(3,by:evasive.points)
        close(evasive.dodgeRate(level:20,boss:true),Double(evasive.avoid)/(165*4.5))
        close(evasive.dodgeRate(level:80,boss:true),Double(evasive.avoid)/(420*4.5))
        print("Four boss stat and reward totals, unchanged movement, avoid and gold, field guide, map, same-level mobs, 5-minute respawns and re-entry passed.")
        for job in 0..<4 {
            let main=[0,2,1,3][job]
            var trained=Profile(job:job)
            trained.level=100;trained.unlockedClass=3;trained.mastery.level=120
            trained.worn=(0...5).map{Gear(slot:$0,level:100,rarity:0)}
            for _ in 0..<10 {trained.mastery.learn(4,base:100)}
            let initialHP=trained.maxHP
            trained.worn[0].upgrade=Upgrade(socket:Affix(main,15))
            precondition(trained.stat(main)==28 && trained.maxHP==initialHP && trained.mainAPHealth==0)
            for spent in 1...495 {
                trained.raise(main)
                precondition(trained.maxHP==initialHP+Double(100*spent))
            }
            trained.raise(main,by:5)
            precondition(trained.maxHP==initialHP+49_500 && trained.valid)
            store.write(trained)
            precondition(store.load(job)?.maxHP==trained.maxHP)
            var p=Profile(job:job)
            precondition(p.maxHP==50 && p.maxMP==5 && p.points==0 && p.stat(p.mainIndex)==13)
            precondition(p.atk==16 && p.hitRate(plain,level:1)==1 && p.hitRate(boss,level:80)==0)
            let peak=[(13*4.6+4)*0.16,(pow(29*0.058,2)+29*3.3+6.5)*0.55,(13*3.4+4)*0.16,(13*3.6+8)*0.16]
            close(p.strikePower,peak[job])
            close(p.outgoing(plain,level:1,skill:1000000,critical:false,power:1,roll:1,armorRoll:1),199999)
            close(p.outgoing(boss,level:80,skill:1,critical:false,power:1,roll:1,armorRoll:0),1)
            precondition(!p.gain(14) && p.gain(1) && p.level==2 && p.points==5)
            for n in 2...100 {
                p.recommend()
                precondition(p.level==n && p.points==0 && p.totalAP==(n-1)*5 && p.valid)
                let target=ClassicEnemy.lookup(n,boss:false)
                precondition(p.hitRate(target,level:n)>0.5 && target.exp>0 && target.hp>0)
                if n<100 {precondition(p.gain(p.need))}
            }
            precondition(p.level==100 && !p.gain(9) && p.baseXP==0 && p.totalAP==495)
            store.write(p)
            precondition(store.load(job)?.vitality==p.vitality)
            let before=p.growth
            p.attributes=[0,0,0,0];p.raise(2,by:9999)
            precondition(p.int>=499 && p.points==0 && p.growth==before && p.valid)
            p.attributes[3]+=1;precondition(!p.valid)
            for lv in [1,9,10,29,30,59,60,70,99,100] {
                var v=Profile(job:job);v.version=3;v.level=lv;v.attributes=[2*(lv-1),0,0,0]
                v.baseXP=lv==100 ? 0:Experience.v3Base[lv]/2
                v.coins=421;v.highest=50;v.stage=40;v.looks.owned=[2,3];v.looks.toggle(2)
                v.mastery.level=55;v.mastery.xp=150;v.mastery.learn(1,base:lv)
                v.autoOptions=AutoOptions(hp:20,mp:30,walk:false,skills:true)
                v.bag=[Gear(slot:1,level:80,rarity:0,star:true,bossID:28)]
                v.bestiary=Bestiary();v.bestiary?.record(4);v.book.collect(1,5)
                let data=try! JSONEncoder().encode(v);d.set(data,forKey:"slot.\(job)")
                let q=store.load(job)!
                precondition(q.version==4 && q.level==lv && q.points==q.totalAP && q.attributes==[0,0,0,0])
                precondition(q.baseXP==(lv==100 ? 0:v.baseXP*q.need/Experience.v3Base[lv]) && q.bag==v.bag && q.worn==v.worn)
                precondition(q.mastery.xp==150 && q.mastery.level==55 && q.mastery.ranks==v.mastery.ranks && q.mastery.slots==v.mastery.slots)
                precondition(q.coins==421 && q.stage==40 && q.book==v.book && q.looks==v.looks && q.bestiary==v.bestiary && q.autoOptions==v.autoOptions)
                store.write(q)
                precondition(store.load(job)?.baseXP==q.baseXP && d.data(forKey:"backup.\(job)")==data)
            }
            game.play(job)
            game.act(.menu(.stats))
            for lang in Language.allCases {
                game.language=lang;game.words=lang.resources(game.paint.root)
                for (width,inset) in [(1067.0,16.0),(1300.0,80.0),(1330.0,103.0)] {
                    game.w=width;game.inset=inset
                    let originalHP=game.p.maxHP
                    game.b.hp=originalHP*0.4
                    for index in 0..<4 {
                        let before=game.p.maxHP
                        tap(.attribute(index,1))
                        precondition(game.p.maxHP==before+(main==index ? 100:0))
                        if main==index {precondition(game.apFeedback?.contains("Max HP +100")==true)}
                        tap(.attribute(index,5))
                        precondition(game.p.maxHP==before+(main==index ? 600:0))
                    }
                    precondition(game.p.attributes==[6,6,6,6])
                    tap(.recommend)
                    precondition(game.p.points==0 && store.load(job)!.attributes==game.p.attributes)
                    precondition(game.p.maxHP==originalHP+Double(game.p.attributes[main]*100))
                    close(game.b.hp/game.p.maxHP,0.4)
                    tap(.reset);precondition(game.p.points==495 && game.p.maxHP==originalHP)
                    close(game.b.hp,originalHP*0.4)
                    precondition(store.load(job)!.maxHP==originalHP)
                }
            }
        }
        var w=Profile(job:0);w.level=50;w.recommend()
        w.worn=[Gear(slot:0,level:50,rarity:0)]
        let b=ClassicEnemy.lookup(60,boss:true)
        let classic=ClassicEnemy.lookup(60,boss:false)
        precondition(classic.armor==190)
        close(w.outgoing(classic,level:60,skill:2.25,critical:true,power:1,roll:1,armorRoll:0.5),
              floor(((160*4.6+102)*58/100*0.90-190*0.55)*(2.25+0.74)))
        precondition(b.armor==570)
        close(w.outgoing(b,level:60,skill:2.25,critical:true,power:1,roll:1,armorRoll:0.5),
              floor(((160*4.6+102)*58/100*0.90-570*0.55)*(2.25+0.74)))
        let m=Profile(job:1)
        close(m.incoming(100,level:1,spell:true,roll:0),75-(13.0/4+4.0/28+4.0/24+4.0/20)*1.2)
        close(m.outgoing(plain,level:75,skill:1,critical:false,power:1,roll:1,armorRoll:0),floor(m.strikePower))
        let duel=Battle(Profile(job:0),seed:1)
        let miss=Foe(28,80,duel.x+50,0,200)
        duel.enemies=[miss];duel.cast(0)
        for _ in 0..<42 {duel.tick(1/120)}
        precondition(miss.hp==miss.full && duel.contacts==0 && duel.effects.contains{$0.text=="MISS"})
        print("Classic damage bounds, weapon and magic vectors, flat DEF, level gap, MISS, 400 class/level cases and 40 v3 migrations passed")
        print("All 495 main AP steps per class, gear exclusions, set bonus, save load and wounded HP ratio passed")
        print("Manual +1/+5, recommended allocation, refund and persistence passed for four jobs in TH/EN on three viewport widths")
    }
}
