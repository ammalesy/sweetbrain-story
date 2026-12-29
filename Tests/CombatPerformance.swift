import Foundation
import CoreGraphics

@main struct CombatPerformance {
    static func main() {
        let key="SBS.Test.Performance."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        for job in 0...3 {
            for stage in [10,20,30,40] {
                var hero=Profile(job:job)
                hero.level=100;hero.unlockedClass=3;hero.mastery.level=120;hero.highest=50;hero.stage=stage;hero.recommend()
                for skill in [6,9] {
                    hero.mastery.learn(skill,base:100)
                    let b=Battle(hero,seed:1717)
                    b.x=460;b.cam=0;b.viewWidth=1300
                    // Keep elevated bosses inside the hunter's triangular field.
                    let boss=Foe(24+stage/10,stage*2,job==2 ? 780:554,0,810)
                    precondition(b.masterField(1).covers(boss,job))
                    b.enemies=[boss];boss.hp=boss.full*0.46
                    b.inv=12;b.cast(skill)
                    for _ in 0..<180 {
                        let age=b.age
                        b.tick(1/120)
                        precondition(b.age>age && b.freeze==0)
                    }
                    precondition(boss.hp<boss.full*0.46 && b.cooldowns[skill]>0)
                }
            }
        }
        print("32 job/boss/skill combinations at enrage advanced on every tick")
        for warm in [false,true] {
            let store=Saves(defaults)
            var hero=Profile(job:1)
            hero.level=100;hero.unlockedClass=3;hero.mastery.level=120;hero.highest=50;hero.stage=40;hero.recommend()
            for skill in [6,9] {hero.mastery.learn(skill,base:100)}
            for i in 0..<50 {hero.bag.append(Gear(slot:i%6,level:i+1,rarity:i%4))}
            store.write(hero)
            let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
            game.play(1)
            let b=Battle(hero,seed:832)
            game.b=b
            let dragon=Foe(28,80,590,0,60)
            b.enemies=[dragon]
            for i in 0..<20 {
                let f=Foe(1,1,310+Double(i)*34,0,Double(i))
                f.stun=20;b.enemies.append(f)
            }
            b.inv=21
            var saves=0
            b.save={p in store.write(p);saves+=1}
            // Simulate many different permanent keys accumulated over maps.
            if warm {for j in 0..<730 {_=game.paint.fetch(.panel(4,4,0,j,j,-1))}}
            game.draw={_,_,_,_,_,_,_ in}
            game.render()
            var samples=[Double](),paused=0
            for frame in 0..<160 {
                let start=ProcessInfo.processInfo.systemUptime
                if frame==0 {b.cast(6)}
                if frame==75 {b.cast(9)}
                for _ in 0...1 {
                    if b.freeze>0 {paused+=1}
                    b.tick(1/120)
                }
                game.render()
                samples.append((ProcessInfo.processInfo.systemUptime-start)*1000)
            }
            samples.sort()
            precondition(dragon.hp<dragon.full && b.killed==20 && store.load(1)?.coins==b.p.coins)
            precondition(saves==1 && paused==0)
            print("static keys +\(warm ? 730:0), 20 kills, \(saves) save, \(paused) paused ticks, Mac CPU tick+render ms median / p95 / worst",String(format:"%.2f / %.2f / %.2f",samples[80],samples[152],samples.last!))
        }
    }
}
