import Foundation

// Independent loadouts, fixed seeds, no player defaults or live saves.
// Freeze targets for damage measurements, then measure incoming strikes
// against the same builds separately (no active buffs or evasion).
@main struct Balance {
    static func fighter(_ job:Int,_ level:Int)->Profile {
        var hero=Profile(job:job)
        hero.level=level;hero.stage=(level+1)/2;hero.highest=hero.stage
        if level>1 {
            hero.recommend()
            hero.mastery.level=min(120,level+level/5)
            hero.worn=(0...5).map{Gear.loot(level:level,slot:$0,starred:false,bossID:nil,draw:{$0/2})}
            for id in 0..<12 {
                for _ in 0..<10 {hero.mastery.learn(id,base:level)}
            }
        }
        precondition(hero.valid)
        return hero
    }
    static func fight(_ hero:Profile,_ level:Int,_ species:Int,_ seed:UInt64)->Double {
        let duel=Battle(hero,seed:seed)
        let target=Foe(species,level,duel.x+88,0,0)
        target.stun=1000;duel.enemies=[target]
        duel.held=true
        var ticks=0
        while target.hp>0 && ticks<120*600 {
            duel.tick(1.0/120);ticks+=1
        }
        precondition(target.hp<=0 && duel.killed==1)
        let reward=Experience.reward(level,boss:target.boss)
        precondition(duel.exp==reward.base && duel.jobExp==reward.job)
        return Double(ticks)/120
    }
    static func main() {
        let bossHP=[14_000,80_000,240_000,1_080_000]
        for stage in 1...50 {
            let duel=Battle(fighter(0,stage*2))
            for f in duel.enemies {
                precondition(f.hp==f.full)
                if f.boss {
                    precondition(Int(f.full)==bossHP[f.species-25])
                } else {
                    precondition(Int(f.full)==Experience.health(f.level,boss:false))
                }
            }
        }
        for job in 0...3 {
            // Even without upgrading gear or spending a point, levelling up
            // must never lower actual attack damage against a fixed target.
            var sameGear=Profile(job:job)
            for level in 2...100 {
                let previous=sameGear.strikePower
                sameGear.level=level
                precondition(sameGear.strikePower>=previous)
            }
            var times=[Double](),bossTimes=[Double](),losses=[Double](),rage=[Double]()
            for level in 1...100 {
                let hero=fighter(job,level)
                let stage=Stage(hero.stage)
                let mob=stage.pair[(level-1)%2]
                var sum=0.0
                for seed in 1...3 {sum+=fight(hero,level,mob,UInt64(401*seed+job*23+level))}
                times.append(sum/3)
                guard let boss=stage.boss,level%2==0 else {continue}
                let target=Foe(boss,level,0,0,0)
                bossTimes.append(fight(hero,level,boss,UInt64(12_345+level)))
                let duel=Battle(hero,seed:931)
                duel.inv=0;duel.hurt(target.damage,0,contact:true,sourceLevel:level,fromBoss:true)
                let first=100*(1-duel.hp/hero.maxHP)
                target.hp=target.full*0.49
                duel.hp=hero.maxHP;duel.inv=0;duel.hurt(target.damage,0,contact:true,sourceLevel:level,fromBoss:true)
                let second=100*(1-duel.hp/hero.maxHP)
                precondition(second==first && target.fury && target.attackRate==2)
                losses.append(first);rage.append(second)
                // Replay each real attack cycle against a stationary character.
                // This checks projectiles, telegraphs and hits, not only raw ATK.
                let live=Battle(hero,seed:420)
                let real=live.enemies.first{$0.boss}!
                live.enemies=[real];live.x=real.x-88
                for _ in 0..<(120*60) where live.screen == .field {live.tick(1.0/120)}
                precondition(live.hp<hero.maxHP,"No pressure from boss \(real.species) on class \(job)")
            }
            precondition(bossTimes.count==4 && bossTimes.allSatisfy{(0.01...600).contains($0)})
            precondition(losses.allSatisfy{$0>0 && $0<100} && rage==losses)
            let sorted=times.sorted()
            precondition(sorted[0]>0 && sorted[99]<600)
            func format(_ values:[Double])->String {values.map{String(format:"%.1f",$0)}.joined(separator:" ")}
            print(Job.all[job].hero,"Lv1/2/10/20/30/40/50/60/70/80/90/100",format([1,2,10,20,30,40,50,60,70,80,90,100].map{times[$0-1]}))
            print("min/p50/max",format([sorted.first!,sorted[49],sorted.last!]),"at",times.firstIndex(of:sorted.first!)!+1,times.firstIndex(of:sorted.last!)!+1)
            print("Boss seconds",format(bossTimes),"damage %",format(losses),"fury doubles attack rate")
        }
    }
}
