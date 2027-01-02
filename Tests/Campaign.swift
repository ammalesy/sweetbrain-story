import Foundation

// Isolated map and progression fixtures. We seed same-level heroes to avoid
// skipping cutoffs by grinding in one zone. These are not live play times.
@main struct Campaign {
    static func main() {
        verifyProgression()
        verifyGear()
        verifyCombat()
        verifyRoutes()
    }
    static func verifyProgression() {
        precondition(Experience.base.count==100 && Experience.base.reduce(0,+)==2429652476)
        precondition(Experience.job.count==120 && Experience.job.reduce(0,+)==244589299)
        precondition(Experience.savedBase[59]==917625 && Experience.savedBase[60]==967995)
        precondition(Experience.job[1]==10 && zip(Experience.job,Experience.job.dropFirst()).allSatisfy{$0<$1})
        for i in [15,40,80,88,120] {
            precondition(Experience.build199Job[..<i].reduce(0,+)==Experience.savedJob[..<i].reduce(0,+))
        }
        precondition(zip(Experience.base,Experience.base.dropFirst()).allSatisfy{$0<$1})
        verifyBaseSaves()
        verifyJobSaves()
        let health=(1...100).map{Experience.health($0,boss:false)}
        precondition(health.reduce(0,+)==1294068 && health.enumerated().reduce(0){$0+($1.offset+1)*$1.element}==107839303)
        let solo=(1...100).map {Experience.reward($0,boss:false)}
        precondition(solo.map{$0.base}.reduce(0,+)==50892 && solo.map{$0.job}.reduce(0,+)==15767)
        precondition(Experience.reward(1,boss:false)==(3,32))
        precondition(Experience.reward(40,boss:false)==(85,41))
        precondition(Experience.reward(20,boss:true)==(960,2100))
        precondition(Experience.reward(40,boss:true)==(2550,1230))
        precondition(Experience.reward(60,boss:true)==(6600,2850))
        precondition(Experience.reward(80,boss:true)==(25500,6990))
        precondition(Experience.reward(100,boss:false)==(3000,968))
        var hero=Profile(job:0)
        for n in 1...119 {
            let before=hero.mastery.points
            hero.mastery.gain(hero.mastery.need)
            precondition(hero.mastery.level==n+1 && hero.mastery.points==before+1)
        }
        hero.mastery.gain(1_000_000)
        precondition(hero.mastery.level==120 && hero.mastery.xp==0)
        for n in 1...100 {
            precondition(hero.level==n && hero.classIndex==0 && (hero.classOffer != nil)==(n>=20))
            hero.mastery.learn(3,base:hero.trainingLevel)
            precondition(hero.mastery.ranks[3]==0)
            hero.gain(hero.need)
        }
        hero.unlockedClass=3
        for id in 0...11 {
            for _ in 0...11 {hero.mastery.learn(id,base:100)}
            let slots=hero.mastery.slots
            hero.mastery.assign(id,slot:0)
            precondition(Skill.active(id) ? hero.mastery.slots[0]==id:hero.mastery.slots==slots)
        }
        precondition(hero.mastery.points==0 && hero.mastery.ranks.allSatisfy{$0==10} && hero.valid)
        let suite="Campaign."+UUID().uuidString,defaults=UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let saves=Saves(defaults)
        hero.appearance=Appearance(hair:13,tone:4)
        saves.write(hero)
        let loaded=saves.load(0)!
        precondition(loaded.mastery.slots==hero.mastery.slots && loaded.appearance==hero.appearance)
        var old=Profile(job:1);old.version=1;old.level=20;old.baseXP=120;old.highest=9
        old.looks.owned=[1,2,3];old.bag=[Gear(slot:3,level:10,rarity:4)]
        defaults.set(try! JSONEncoder().encode(old),forKey:"slot.1")
        let moved=saves.load(1)!
        precondition(moved.version==4 && moved.baseXP==moved.need/2 && moved.bag==old.bag && moved.looks==old.looks && moved.valid)
        old.style=Appearance(hair:3,tone:8);old.version=2;old.baseXP=LegacyExperience.base[20]/2
        old.mastery.xp=15
        defaults.set(try! JSONEncoder().encode(old),forKey:"slot.1")
        let v3=saves.load(1)!
        precondition(v3.baseXP==v3.need/2 && v3.mastery.xp==5 && v3.valid && v3.version==4)
        precondition(v3.style==Appearance(hair:1))
        saves.write(v3)
        precondition(saves.load(1)!.mastery.xp==5)
        for boss in [nil,25,26,27,28,29] {
            let drops=(0..<10000).compactMap {Gear.drop(level:1,bossID:boss,roll:$0,slot:0)}
            precondition(drops.filter{$0.starred}.count==25 && drops.filter{!$0.starred}.count==200)
            for level in 1...100 {
                for slot in 0...5 {
                    let midpoint:(Int)->Int={$0/2}
                    let a=Gear.drop(level:level,bossID:boss,roll:25,slot:slot,draw:midpoint)!
                    let b=Gear.drop(level:level,bossID:boss,roll:0,slot:slot,draw:midpoint)!
                    precondition("Rare "+a.name==b.name && a.set==b.set && a.royal==(boss != nil))
                    precondition([a.atk,a.hp,a.def,a.crit,a.speed].map{$0*1.25}==[b.atk,b.hp,b.def,b.crit,b.speed])
                }
            }
        }
        print("Base 1–100, Job 1–120, 12 max ranks, slots, migration, 50,000 loot outcomes and 3,000 stat pairs passed.")
    }
    static func verifyBaseSaves() {
        let codec=JSONEncoder(),decoder=JSONDecoder()
        for index in 1..<100 {
            let old=Experience.savedBase[index],now=Experience.base[index]
            var p=Profile(job:0)
            p.level=index
            for amount in [0,1,now/2,now-1] {
                p.baseXP=amount
                let data=try! codec.encode(p)
                var raw=try! JSONSerialization.jsonObject(with:data) as! [String:Any]
                precondition(raw["xp"] as! Int==amount*old/now)
                let round=try! decoder.decode(Profile.self,from:data)
                precondition(round.valid && round.level==index && round.baseXP==amount)
                raw.removeValue(forKey:"baseProgress")
                raw["xp"]=old-1
                let prior=try! decoder.decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
                precondition(prior.valid && prior.level==index && prior.baseXP==(old-1)*now/old)
            }
            p.gain(1)
            precondition(p.level==index+1 && p.baseXP==0 && p.valid)
        }
    }
    static func verifyJobSaves() {
        let codec=JSONEncoder(),decoder=JSONDecoder()
        for index in 1..<120 {
            let old=Experience.savedJob[index],now=Experience.job[index]
            var p=Profile(job:0)
            p.mastery.level=index
            for amount in [0,1,now/2,now-1] {
                p.mastery.xp=amount
                let data=try! codec.encode(p)
                var raw=try! JSONSerialization.jsonObject(with:data) as! [String:Any]
                let t=raw["training"] as! [String:Any]
                precondition(t["xp"] as! Int==amount*old/now)
                let round=try! decoder.decode(Profile.self,from:data)
                precondition(round.valid && round.mastery.level==index && round.mastery.xp==amount)
                let previous=Experience.build199Job[index],balance=previous/2
                var legacy=t
                legacy["xp"]=balance*old/previous
                raw["training"]=legacy
                raw["jobProgress"]=["level":index,"xp":balance]
                let migrated=try! decoder.decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
                precondition(migrated.valid && migrated.mastery.xp==balance*now/previous)
                raw.removeValue(forKey:"jobProgress")
                var encoded=t
                encoded["xp"]=old-1
                raw["training"]=encoded
                let prior=try! decoder.decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
                precondition(prior.valid && prior.mastery.level==index && prior.mastery.xp==(old-1)*now/old)
                precondition(prior.mastery.ranks==p.mastery.ranks && prior.mastery.slots==p.mastery.slots)
            }
            p.mastery.gain(1)
            precondition(p.mastery.level==index+1 && p.mastery.xp==0 && p.valid)
            p.mastery.level=index
            p.mastery.xp=now
            precondition(!p.valid)
        }
        // An admin can replace the old level and XP without touching the precise snapshot.
        var p=Profile(job:0)
        p.mastery.level=59;p.mastery.xp=1
        var raw=try! JSONSerialization.jsonObject(with:codec.encode(p)) as! [String:Any]
        var training=raw["training"] as! [String:Any]
        training["level"]=108;training["xp"]=0;raw["training"]=training
        let edited=try! decoder.decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
        precondition(edited.valid && edited.mastery.level==108 && edited.mastery.xp==0)
        training["xp"]=Experience.savedJob[108];raw["training"]=training
        let invalid=try! decoder.decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
        precondition(!invalid.valid)
    }
    static func verifyGear() {
        let encoder=JSONEncoder(),decoder=JSONDecoder()
        let levels=[1,10,20,30,40,50,60,70,80,90,100]
        let fields=[["ATK"],["DEF","HP"],["DEF","HP"],["ATK","CRIT%"],["DEF","HP","SPD"],["ATK","HP","CRIT%"]]
        for level in 1...100 {
            let tier=levels.last{$0<=level}!
            for boss in [nil,28] {
                for slot in Gear.slots.indices {
                    for star in [false,true] {
                        func item(_ draw:(Int)->Int)->Gear {
                            Gear.drop(level:level,bossID:boss,roll:star ? 0:25,slot:slot,draw:draw)!
                        }
                        let low=item{_ in 0},high=item{$0-1},middle=item{$0/2}
                        precondition([low,high,middle].allSatisfy{$0.level==tier && $0.statRows.map(\.name)==fields[slot]})
                        if slot==0 && !star {
                            let step=boss==nil ? 18:54
                            precondition(low.atk==Double(tier==1 ? step*2/3:step*(tier/10)))
                            precondition(high.atk==Double(step*(tier/10+1)) && high.atk-low.atk<=Double(step))
                        }
                        for (index,row) in middle.statRows.enumerated() {
                            let a=low.statRows[index].base,b=high.statRows[index].base
                            precondition(a<b && (a...b).contains(row.base))
                            if row.name=="ATK" || row.name=="DEF" || row.name=="HP" {
                                precondition(low.nextPreview.statRows[index].base==a.rounded(.up))
                                if level%10==9 {
                                    let next=Gear.loot(level:level+1,slot:slot,starred:star,bossID:boss){_ in 0}
                                    precondition(b==next.statRows[index].base)
                                }
                            }
                        }
                        let copy=try! decoder.decode(Gear.self,from:encoder.encode(middle))
                        precondition(copy==middle && copy.bonuses==middle.bonuses && copy.score==middle.score)
                    }
                }
            }
        }
        let bossRolls=(0...54).map {n in Gear.loot(level:20,slot:0,starred:false,bossID:25){_ in n}.atk}
        precondition(bossRolls==(108...162).map{Double($0)})
        // An original 48 roll must be converted exactly once, even on a shared boundary.
        let previous=Data(#"{"id":"D2A8070D-9FD1-4C61-B7FF-228EB2D1DF83","slot":0,"level":10,"rarity":0,"bossID":25,"baseRoll":{"main":54,"hp":0,"utility":0}}"#.utf8)
        let migrated=try! decoder.decode(Gear.self,from:previous)
        precondition(migrated.atk==108 && migrated.royal && migrated.level==10)
        let reloaded=try! decoder.decode(Gear.self,from:encoder.encode(migrated))
        precondition(reloaded==migrated && reloaded.atk==108)
        let oldBoots=Data(#"{"id":"A2A8070D-9FD1-4C61-B7FF-228EB2D1DF13","slot":4,"level":50,"rarity":0,"bossID":28,"star":true,"baseRoll":{"main":23,"hp":99,"utility":11},"upgrade":{"rank":3,"locked":true,"socket":{"stat":2,"value":4}}}"#.utf8)
        let boots=try! decoder.decode(Gear.self,from:oldBoots)
        precondition(boots.statRows.map(\.base)==[57,248,14] && boots.locked && boots.upgrade?.socket==Affix(2,4))
        precondition((try! decoder.decode(Gear.self,from:encoder.encode(boots)))==boots)
        let rolled=(0...18).map {n in Gear.loot(level:19,slot:0,starred:false,bossID:nil){_ in n}.atk}
        precondition(rolled==(18...36).map{Double($0)})
        var draws=[0,15,0]
        let ring=Gear.loot(level:50,slot:5,starred:false,bossID:nil){_ in draws.removeFirst()}
        precondition(draws.isEmpty && ring.atk==20 && ring.hp==90 && ring.crit==2)
        let old=Data(#"{"id":"A2A8070D-9FD1-4C61-B7FF-228EB2D1DF83","slot":0,"level":57,"rarity":0,"star":true,"bossID":26,"upgrade":{"rank":5,"locked":true,"socket":{"stat":1,"value":7}}}"#.utf8)
        let fixed=try! decoder.decode(Gear.self,from:old)
        precondition(fixed.level==50 && fixed.set==5 && fixed.sale==3300 && fixed.atk==142)
        precondition(fixed.locked && fixed.plus==5 && fixed.upgrade?.socket==Affix(1,7))
        precondition(fixed.matches(Gear.loot(level:50,slot:0,starred:false,bossID:nil){_ in 0}))
        var profile=Profile(job:0)
        profile.level=50;profile.worn=[fixed];profile.bag=[ring];profile.stones.add(1)
        let result=profile.smith(ring,.strike){_ in 0}!
        precondition(result.after.id==ring.id && result.after.atk==22 && result.after.hp==93)
        let restored=try! decoder.decode(Profile.self,from:encoder.encode(profile))
        precondition(restored.valid && restored.worn==profile.worn && restored.bag==profile.bag)
        print("All 11 tiers, 2,400 slot/quality cases, inclusive bounds, independent stats, migration, repairs and forge persistence passed.")
    }
    static func trained(_ job:Int,_ level:Int)->Profile {
        var hero=Profile(job:job)
        hero.highest=50;hero.level=level;hero.unlockedClass=Skill.tierLimit(level)
        hero.recommend()
        hero.mastery.level=min(120,level+level/5)
        hero.worn=(0...5).map{Gear.loot(level:level,slot:$0,starred:false,bossID:nil,draw:{$0/2})}
        for id in 0...11 {
            for _ in 0..<10 {hero.mastery.learn(id,base:level)}
        }
        return hero
    }
    static func verifyCombat() {
        precondition(Job.all[2].delay==Job.all[3].delay*2)
        // Compare class HP on equal main AP, since auto-allocation uses
        // different portions of the 495 AP budget for secondary attributes.
        var blade=trained(0,100),assassin=trained(3,100)
        blade.attributes=[340,155,0,0];assassin.attributes=[0,155,0,340]
        precondition(blade.maxHP>assassin.maxHP && trained(1,100).maxMP>trained(2,100).maxMP)
        for job in 0...3 {
            let hero=trained(job,100)
            precondition(hero.valid)
            for id in 0...11 {
                let b=Battle(hero,seed:633)
                let f=Foe(25,100,b.x+94,0,200)
                f.stun=100;b.enemies=[f]
                let skill=hero.skill(id)
                let expected=[0,3,6,6,0,0,24,23,0,36,29,0][id]
                precondition(skill.mp==expected)
                let mana=b.mp
                b.cast(id)
                precondition(b.mp==mana-Double(expected))
                if skill.active && id>=3 {
                    precondition(b.invocations.count==1 && b.invocations[0].skill.spell==skill.spell)
                } else {precondition(b.invocations.isEmpty)}
                if !skill.active {
                    precondition(b.queue.isEmpty && b.buffs[id]==0)
                    if skill.auto {
                        b.contacts=(id==8 ? 4:8)
                        b.resolve(Strike(id:-1,x:f.x,y:f.mid,direction:1,delay:0,factor:1,phase:0))
                        precondition(b.queue.contains{$0.id==20+id})
                    }
                } else if skill.buff {
                    precondition(b.buffs[id]>0)
                    if job==3 && id==2 {
                        precondition(b.concealed && b.heroOpacity==0.70)
                        b.inv=0;b.hurt(20,0)
                        precondition(!b.concealed && b.hp<hero.maxHP && b.remaining(2)==skill.cooldown)
                    }
                } else {
                    for _ in 0...150 {b.tick(1.0/120)}
                    precondition(f.hp<f.full,"failed skill \(job) \(id)")
                }
            }
            let b=Battle(hero,seed:225)
            let boss=Foe(28,80,b.x+88,0,300)
            let mob=Foe(0,80,b.x+90,0,300)
            precondition(boss.damage==1_200 && boss.full==1_080_000 && mob.full==27000)
            boss.stun=2;mob.stun=2;b.enemies=[boss,mob];b.cast(0)
            for _ in 0..<55 {b.tick(1.0/120)}
            let hits=[boss,mob].filter{$0.hp<$0.full}.count
            precondition(hits==(job==0 || job==3 ? 1:2))
            var damage=0.0
            for seed in 1...24 {
                let duel=Battle(hero,seed:UInt64(seed*311))
                duel.held=true
                for _ in 0..<1200 {
                    if duel.enemies.count != 1 {
                        let dummy=Foe(25,100,duel.x+90,0,180);dummy.stun=100;duel.enemies=[dummy]
                    }
                    let d=duel.enemies[0];d.hp=1000000;let start=d.hp
                    duel.tick(1.0/120);damage+=start-d.hp
                }
            }
            print(hero.hero.hero,"10 s basic single-target DPS",Int(damage/240))
        }
        for job in [2,3] {
            let fight=Battle(trained(job,100),seed:122)
            let dummy=Foe(25,100,fight.x+92,0,300)
            fight.enemies=[dummy];fight.held=true;dummy.stun=100
            var swings=0
            for _ in 0..<360 {
                dummy.hp=1000000
                let last=fight.attack
                fight.tick(1.0/120)
                if fight.attack>last {swings+=1}
            }
            print(job,"basic attacks in 3s",swings)
            precondition(swings==(job==2 ? 10:20))
        }
        print("All skills, stealth, target counts, cooldowns and Classic boss stats passed.")
    }
    static func verifyRoutes() {
        var platforms=0,jumps=0
        for n in 1...50 {
            let stage=Stage(n)
            var p=trained(n%4,n*2)
            p.highest=n;p.stage=n
            var now=1000.0
            let b=Battle(p,seed:41,now:{now})
            let original=stage.boss != nil && n != 50 ? 1770.0:1910+Double((n*73)%6)*88+Double(stage.zone)*50
            precondition(stage.originalWidth==original && Stage.ceiling==1496)
            precondition(stage.width==(stage.zone==3 ? Stage(n-10).width:3*original))
            let summit=b.ledges.max{$0.y<$1.y}!
            precondition(summit.y==stage.summit)
            platforms+=b.ledges.count
            let normals=b.enemies.filter{!$0.boss}
            precondition(b.enemies.count==40 && normals.count==stage.count)
            let ground=normals.filter{$0.base==0}
            for quarter in 0..<4 {
                precondition(ground.contains{Int(4*$0.home/stage.width)==quarter})
            }
            for f in normals where f.base>0 {
                precondition(b.ledges.contains{$0.y==f.base && $0.supports(f.home-f.range) && $0.supports(f.home+f.range)})
            }
            let initial=normals.map(\.home)
            b.load(n)
            precondition(b.enemies.filter{!$0.boss}.map(\.home) != initial && b.seed==41)
            let group=b.enemies
            let mobs=group.filter{!$0.boss}
            precondition(b.p.hasVisited(n) && !b.p.hasVisited(n+1))
            if n<50 {
                let walk=Battle(b.p,seed:41,now:{now})
                let gate=walk.gates.first{$0.to==n+1}!
                walk.x=gate.foot.x;walk.y=gate.foot.y;walk.warp()
                if n%10==0 {
                    precondition(walk.camp != nil && !walk.p.hasVisited(n+1) && walk.p.valid)
                    let exit=walk.gates.first{$0.to==n+1}!
                    walk.x=exit.foot.x;walk.y=exit.foot.y;walk.warp()
                }
                precondition(walk.camp==nil && walk.stage.id==n+1 && walk.p.highest==n+1)
                precondition(walk.p.hasVisited(n+1) && !walk.p.hasVisited(n+2) && walk.p.valid)
                precondition(walk.p.supplies.counts[0]==b.p.supplies.counts[0]+1)
                let restored=Battle(walk.p,seed:41,now:{now})
                precondition(restored.p.visitedFields==walk.p.visitedFields)
            }
            var wins=0
            b.audio={if $0 == .win {wins+=1}}
            b.reward(mobs[0])
            precondition(b.regularKills==1 && !b.bossSlain && !b.p.hasVisited(n+1))
            precondition(b.p.highest==n && !b.p.finished && wins==0)
            for f in mobs.dropFirst() {b.reward(f)}
            b.enemies.removeAll{!$0.boss}
            if let boss=b.enemies.first {
                precondition(!b.p.hasVisited(n+1) && !b.p.finished)
                b.reward(boss);b.enemies=[]
                let first=Battle(p,seed:41,now:{now})
                first.reward(first.enemies.first{$0.boss}!)
                precondition(!first.p.hasVisited(n+1) && !first.p.finished)
            }
            precondition(!b.p.hasVisited(n+1) && wins==(n==50 ? 1:0) && b.p.finished==(n==50))
            b.advanceSpawns(3.6)
            precondition(b.enemies.count==stage.count && Set(b.enemies.map(\.spawnID)).count==stage.count)
            for f in b.enemies {precondition(group[f.spawnID].species==f.species)}
            precondition(b.enemies.contains{group[$0.spawnID].home != $0.home})
            now+=600;b.advanceSpawns(600)
            precondition(b.enemies.count==group.count)
            // Real riverside roofs may need the player's midair jump.
            // Every other map still has a single-jump path to each landing.
            for ledge in b.ledges {
                let lower=b.ledges.filter{$0.y<ledge.y && abs($0.x-ledge.x)<($0.w+ledge.w)*0.5}.max{$0.y<$1.y}
                // Jump over the actual common span, even on narrow, off-centre
                // landings such as Zeus's outstretched hand.
                b.x=lower.map{
                    let west=max($0.x-$0.w/2,ledge.x-ledge.w/2)
                    let east=min($0.x+$0.w/2,ledge.x+ledge.w/2)
                    return (west+east)/2
                } ?? ledge.x
                b.y=lower?.y ?? 0;b.grounded=true;b.vx=0;b.vy=0
                let high=stage.street != nil && ledge.y-b.y>PlatformMotion.singleRise
                b.jump()
                for frame in 0..<(high ? 210:129) {
                    if high && frame==24 {b.jump()}
                    b.move(1.0/120)
                    if b.grounded {break}
                }
                precondition(abs(b.y-ledge.y)<0.01 && b.grounded && b.y-b.camY<185,"Stage \(n), expected \(ledge), landed \(b.y)")
                jumps+=1
            }
            for gate in b.gates {
                b.load(n);b.x=gate.foot.x;b.y=gate.foot.y;b.warp()
                if Stage(n).zone != Stage(gate.to).zone || (n==1 && gate.to==1) {
                    precondition(b.camp?.zone==Stage(max(n,gate.to)).zone && b.enemies.isEmpty && b.nearGate?.to==n)
                    let exit=b.gates.first{$0.to==gate.to}!
                    b.x=exit.foot.x;b.y=exit.foot.y;b.warp()
                }
                precondition(b.camp==nil && b.stage.id==gate.to && b.nearGate?.to==n)
                precondition(b.nearGate?.foot==Joint(b.x,b.y) && b.grounded && b.vx==0 && b.vy==0)
            }
        }
        print("49 zero-kill crossings, visit history, final objective, 99 portals, \(platforms) platforms, \(jumps) physics landings and respawns passed.")
    }
}
