import Foundation
import CoreGraphics
import ImageIO

@main struct CardTests {
    static func hero(_ job:Int)->Profile {
        var p=Profile(job:job)
        p.level=100;p.unlockedClass=3;p.mastery.level=60;p.highest=50;p.stage=35;p.recommend()
        for id in [3,9,6] {p.mastery.learn(id,base:p.level)}
        return p
    }
    static func fight() {
        for job in 0...3 {
            for d in [-1.0,1] {
                func arena()->Battle {
                    let b=Battle(hero(job),seed:20)
                    b.x=1000;b.cam=400;b.camY=0;b.viewWidth=1200;b.face=d;b.enemies=[]
                    return b
                }
                func foe(_ dx:Double,_ ground:Double=0)->Foe {
                    let f=Foe(2,100,1000+dx*d,ground,0)
                    f.stun=30;return f
                }
                let basic=arena()
                let near=foe(62),behind=foe(-4),above=foe(60,125),outside=foe(800)
                basic.enemies=[behind,above,near,outside];basic.cast(0)
                precondition(basic.face==d)
                for _ in 0..<70 {basic.tick(1/120)}
                precondition(near.hp<near.full && [above,behind,outside].allSatisfy{$0.hp==$0.full})
                let empty=arena()
                empty.enemies=[foe(-28),foe(60,120)]
                empty.cast(0)
                for _ in 0..<24 {empty.tick(1/120)}
                precondition(empty.face==d && empty.enemies.allSatisfy{$0.hp==$0.full})
                if job==1 || job==2 {
                    let shot=empty.effects.filter{$0.kind == (job==1 ? .star:.arrow)}
                    precondition(!shot.isEmpty && shot.allSatisfy{$0.vy==0 && $0.vx*d>0})
                }
                for _ in 0..<46 {empty.tick(1/120)}
                precondition(empty.enemies.allSatisfy{$0.hp==$0.full})
                let area=arena()
                let crowd=(1...16).map{foe(Double($0*34),($0%2==1 ? 291:0))}
                let rear=foe(-600),edge=foe(600),off=foe(601),high=foe(210,490)
                area.enemies=[off,high,rear,edge]+crowd
                area.hp=area.p.maxHP/2;let hp=area.hp
                area.cast(9)
                let added=foe(18);area.enemies.append(added);area.cam+=290*d;area.face *= -1
                var hits=0
                for _ in 0..<112 {
                    let old=crowd[0].hp
                    area.tick(1/120)
                    if crowd[0].hp<old {hits+=1}
                }
                precondition(hits==[1,3,1,4][job] && area.shield==0)
                precondition(edge.hp<edge.full && crowd.allSatisfy{$0.hp<$0.full})
                precondition([off,high,added].allSatisfy{$0.hp==$0.full})
                precondition((rear.hp<rear.full)==(job==1 || job==2))
                if job==0 {precondition(abs(area.hp-hp-area.p.maxHP*0.08)<0.01)}
            }
        }
        print("All four classes face left/right and honor floor, splash and class 4 edges with 16+ targets")
    }
    static func halfScreen() {
        for width in [1067.0,1200,1300,1440] {
            for sign in [-1.0,1] {
                for job in 0...3 {
                    func arena()->Battle {
                        let b=Battle(hero(job),seed:20)
                        b.cam=300;b.camY=145;b.viewWidth=width;b.face=sign;b.y=120
                        b.x=b.cam+width*(sign>0 ? 0.20:0.80)
                        return b
                    }
                    func at(_ x:Double,_ mid:Double)->Foe {
                        let f=Foe(0,1,x,0,0)
                        f.y=mid-f.info.size*0.44;f.hp=5000000
                        return f
                    }
                    let b=arena(),melee=job==0 || job==3
                    let limit=b.x+width*0.5*sign
                    let near=at(b.x+sign,42),edge=at(limit,548),beyond=at(limit+sign*0.01,42)
                    let back=at(b.x-sign,42),off=at(b.x+sign*2,601)
                    b.enemies=[near,edge,beyond,back,off]
                    let field=b.masterField(sign),sweep=field.supremeSweep(job)
                    precondition(abs(abs(sweep.end-sweep.start)-width*(melee ? 0.5:1))<0.000001)
                    b.cast(9)
                    let event=b.invocations[0]
                    precondition(abs(event.target.x-(sweep.start+sweep.end)*0.5)<0.0001)
                    let strikes=b.queue
                    b.queue=[];b.face = -sign;b.cam+=100;b.x+=sign*175
                    let added=at(limit,100);b.enemies.append(added)
                    precondition(strikes.count==[1,3,1,4][job])
                    for s in strikes {
                        precondition(s.targets?.count==(melee ? 2:4))
                        b.resolve(s)
                    }
                    precondition(near.hp<5000000 && edge.hp<5000000)
                    precondition((beyond.hp==5000000)==melee && (back.hp==5000000)==melee)
                    precondition(added.hp==5000000 && off.hp==5000000)
                    if !melee {continue}
                    let clipped=arena()
                    clipped.x=field.edge-sign*35
                    let visible=clipped.masterField(sign)
                    precondition(visible.supremeSweep(job).end==field.edge)
                    precondition(visible.supreme(at(field.edge,10),job))
                    precondition(!visible.supreme(at(field.edge+sign,10),job))
                    for inside in [true,false] {
                        let auto=arena()
                        auto.p.mastery.slots=[0,9,-1,-1,-1]
                        auto.configureAuto(AutoOptions(hp:0,mp:0,walk:false,skills:true))
                        auto.enemies=[at(limit+(inside ? 0:sign*0.01),548)]
                        auto.toggleHunt();auto.hunt(1.0/120)
                        precondition((auto.cooldowns[9]>0)==inside)
                    }
                }
            }
        }
        print("Off-centre class 4: half-width melee and full-screen ranged passed in both directions across 4 widths, with edge clipping, frozen targets and AUTO")
    }
    static func compareTiers() {
        var pairs=0
        for job in 0...3 {
            var p=hero(job)
            for rank in 1...10 {
                if rank>1 {for id in [6,9] {p.mastery.learn(id,base:100)}}
                precondition(p.skill(6).rank==rank && p.skill(9).rank==rank)
                precondition(p.skill(9).multiplier==2*p.skill(6).multiplier)
                for seed in 1...10 {
                    var profile=p
                    if seed%2==0 {
                        profile.book.collect(28,80);profile.book.toggle(28)
                        profile.book.veilTime=4;profile.book.veilWait=100
                        precondition(profile.veiled)
                    }
                    func totals(_ id:Int)->[Double] {
                        let b=Battle(profile,seed:UInt64(seed))
                        b.x=420;b.cam=0;b.viewWidth=1200;b.face=1
                        let targets=[Foe(19,80,720,0,0),Foe(28,80,920,0,0)]
                        b.enemies=targets
                        for f in targets {
                            f.hp=5000000
                            precondition(b.p.hitRate(f.reference,level:f.level)==1)
                        }
                        b.cast(id)
                        let strikes=b.queue
                        b.queue=[]
                        let count=id==6 ? 3:[1,3,1,4][job]
                        precondition(strikes.count==count)
                        precondition(abs(strikes.reduce(0){$0+$1.factor}-b.p.skill(id).multiplier)<0.000001)
                        if job==1 {
                            let times=id==6 ? [0.60,0.80,1.00]:[0.32,0.54,0.76]
                            for (s,t) in zip(strikes,times) {precondition(abs(s.delay-t)<0.00001)}
                            b.x+=280;b.cam+=360
                            let cast=b.invocations[0]
                            if id==9 {
                                precondition(cast.target.x==600 && cast.target.y==165)
                                precondition(cast.beams.count==2 && cast.beams[1] === targets[1])
                            } else {precondition(cast.beams.isEmpty && cast.skill.meteor)}
                        }
                        for strike in strikes {
                            precondition(strike.plan?.count==2)
                            b.resolve(strike)
                        }
                        precondition(b.contacts==count)
                        return targets.map{5000000-$0.hp}
                    }
                    let master=totals(6),supreme=totals(9)
                    precondition(master.min()!>0 && supreme==master.map{$0*2})
                    pairs+=master.count
                }
            }
        }
        print(pairs,"matched class 3/4 totals exactly 2x across 4 jobs, 10 ranks, ordinary and boss armor, standard/guaranteed crit rolls; mage timings and fixed centre passed")
    }
    static func collect(_ id:Int,_ rank:Int,_ book:inout CardBook) {
        let card=MonsterCard(id:id),lv=card.minimum
        book.collect(id,lv)
        if rank==1 {return}
        for star in 2...rank {
            let count=card.cost(star)
            for _ in 0..<count {
                precondition(!book.upgrade(id))
                book.collect(id,lv)
            }
            precondition(book.upgrade(id) && book.ranks[id]==star && book.copies[id]==0)
        }
    }
    static func sharedAlbum() {
        let minimum:[CardStat:Double]=[.hp:1000,.attack:50,.armor:50,.mana:10,.critical:3,.speed:5]
        var stats=Profile(job:0)
        let base=stats
        for (type,value) in minimum {
            let cards=(0..<25).map{MonsterCard(id:$0)}.filter{$0.stat==type}
            let first=cards.min{$0.minimum<$1.minimum}!
            for card in cards {
                precondition(type.value(card.minimum,1)>=value)
                precondition(type.value(card.minimum,5)>type.value(card.minimum,1))
            }
            collect(first.id,1,&stats.book)
            precondition(stats.book.toggle(first.id) && stats.bonus(type)==value)
        }
        precondition(stats.atk-base.atk==50 && stats.defense-base.defense==50 && stats.mdef-base.mdef==50)
        precondition(stats.maxHP-base.maxHP==1000 && stats.maxMP-base.maxMP==10)
        precondition(stats.speed-base.speed==5 && stats.crit-base.crit==3)

        let key="SharedCards."+UUID().uuidString
        let d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        var a=hero(0),b=hero(1)
        for id in [0,25] {
            collect(id,5,&a.book);collect(id,5,&b.book)
            a.book.collect(id,92);b.book.collect(id,95)
            precondition(a.book.upgrade(id) && b.book.upgrade(id))
        }
        collect(4,2,&a.book);collect(4,3,&b.book);a.book.collect(4,99)
        for id in [0,1,2,3,4,5,6,7,8,9] {
            if a.book.ranks[id]==0 {collect(id,1,&a.book)}
            a.book.toggle(id)
        }
        for id in [25,12,4] {
            if b.book.ranks[id]==0 {collect(id,1,&b.book)}
            b.book.toggle(id)
        }
        b.book.teleportWait=5;b.book.healing=CardHealing(duration:9)
        b.bindSkill(Skill.teleport,to:1)
        precondition(a.valid && b.valid)
        let raw=try! JSONEncoder().encode(a)
        d.set(raw,forKey:"slot.0");d.set(raw,forKey:"backup.0")
        d.set(Data([1]),forKey:"slot.1");d.set(try! JSONEncoder().encode(b),forKey:"backup.1")
        d.set(1,forKey:"lastHero")
        let saved=Saves(d)
        let book=saved.load(0)!.book
        precondition(saved.load(1)!.book==book && saved.load(2)==nil && book.valid)
        precondition(book.active==[25,12,4,0,1,2,3,5,6,7] && book.teleportWait==5 && book.healing?.duration==9)
        precondition(book.extraHP==200 && book.extraAll==30 && book.copies[25]==5 && book.copies[0]==15)
        precondition(book.levels[4]==99 && book.copies[4]==4 && book.ranks[4]==3)
        let game=Game(URL(fileURLWithPath:"Art"),saved)
        game.play(2);precondition(game.p.book==book && game.p.level==1)
        let stale=saved.load(0)!
        precondition(game.b.p.book.upgrade(4) && game.b.p.book.toggle(12))
        game.b.awardCard(Foe(11,44,100,0,0),0)
        var bag=WalkBag();bag.delivered[WalkPrize.box.rawValue]=1;game.b.p.eventItems=bag
        precondition(game.b.p.useReward(.box,draw:{_ in 0}) == .card(25))
        let updated=game.p.book
        precondition(updated.copies[4]==0 && updated.ranks[4]==4 && updated.ranks[11]==1 && updated.copies[25]==6)
        game.act(.heroes);saved.write(stale)
        precondition(saved.load(1)!.teleportRank==0 && !saved.load(1)!.mastery.slots.contains(Skill.teleport))
        game.play(3);precondition(game.p.book==updated && game.p.eventItems==nil)
        #if DEBUG
        var trial=game.p;trial.book.collect(27,60);saved.beginTrial(trial)
        precondition(Saves(d).load(3)?.book.ranks[27]==1 && Saves(d).load(1)?.book==updated)
        precondition(saved.switchTrial(3))
        #endif
        d.set(Data([1]),forKey:"cards.shared.v1")
        for job in 0...3 {
            let reboot=Saves(d),p=reboot.load(job)!
            precondition(p.book==updated && p.valid)
            reboot.write(p)
        }
        print("Exact card floors, two legacy books, duplicate refunds, stale save, new heroes, drop, box, trial and recovery passed")
    }
    static func permanentCards() {
        var legacy=CardBook()
        for id in 0..<30 {
            collect(id,5,&legacy)
            for _ in 0..<3 {legacy.collect(id,100)}
        }
        // A save from before bonusSteps exists already has unspent copies.
        let old=try! JSONEncoder().encode(legacy)
        precondition(!String(decoding:old,as:UTF8.self).contains("bonusSteps"))
        var book=try! JSONDecoder().decode(CardBook.self,from:old)
        precondition(book.valid && book.extraHP==0 && book.extraAll==0)
        for id in 0..<30 {
            for k in 1...3 {
                let hp=book.extraHP,ap=book.extraAll
                precondition(book.upgrade(id) && book.ranks[id]==5 && book.copies[id]==3-k)
                precondition(book.extra(id)==k && book.extraHP==hp+(id<25 ? 100:0))
                precondition(book.extraAll==ap+(id<25 ? 0:15) && book.active.isEmpty)
            }
            precondition(!book.upgrade(id) && book.extra(id)==3 && book.valid)
            precondition(book.toggle(id) && book.toggle(id) && book.extra(id)==3)
        }
        precondition(book.extraHP==7500 && book.extraAll==225)
        let key="PermanentCards."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!,saves=Saves(defaults)
        defer {defaults.removePersistentDomain(forName:key)}
        for job in 0..<4 {
            var p=hero(job)
            p.mastery.learn(4,base:100)
            let before=p
            p.book=book
            precondition(p.points==before.points && p.mainAPHealth==before.mainAPHealth)
            precondition(p.maxHP==before.maxHP+7500)
            for i in 0...3 {precondition(p.stat(i)==before.stat(i)+225)}
            p.attributes=[0,0,0,0]
            saves.write(p)
            let reloaded=saves.load(job)!
            precondition(reloaded.book==book && reloaded.permanentCardHP==7500 && reloaded.permanentCardAP==225)
            let battle=Battle(reloaded,seed:23)
            battle.awardCard(Foe(25,20,100,0,0),0)
            precondition(battle.p.book.copies[25]==1 && battle.p.book.extra(25)==3)
            precondition(battle.p.book.upgrade(25) && battle.p.permanentCardAP==240)
            precondition(saves.load(job)!.permanentCardAP==225)
        }
        let data=try! JSONEncoder().encode(book)
        var raw=try! JSONSerialization.jsonObject(with:data) as! [String:Any]
        raw["bonusSteps"]=[3]
        let invalid=try! JSONDecoder().decode(CardBook.self,from:JSONSerialization.data(withJSONObject:raw))
        precondition(!invalid.valid)
        print("30 five-star cards, 90 manual copies, permanent HP and four stats, no AP duplication, toggles, drops, old saves, four hero reloads and invalid data passed")
    }
    static func verifyCards() {
        for job in 0..<4 {
            let original=hero(job)
            for star in 1...5 {
                var p=original
                collect(29,star,&p.book)
                precondition(p.speed==original.speed && p.book.toggle(29))
                precondition(p.speed==original.speed*2)
                for i in 0..<4 {precondition(p.stat(i)==original.stat(i)+(star-1)*20)}
                precondition(p.book.toggle(29) && p.speed==original.speed && p.stat(0)==original.stat(0))
            }
            var p=original
            p.worn=(0..<6).map{Gear.loot(level:100,slot:$0,starred:true,bossID:29){$0-1}}
            precondition(p.valid && p.maxSet==6 && p.worn[0].allAP==10)
            p.worn[1]=Gear(slot:1,level:100,rarity:0)
            precondition(p.maxSet==5)
        }
        // Pre-90 archives have exactly 29 species, including spent five-star copies.
        var old=CardBook()
        collect(28,5,&old);old.collect(28,80)
        precondition(old.upgrade(28) && old.toggle(28))
        var json=try! JSONSerialization.jsonObject(with:JSONEncoder().encode(old)) as! [String:Any]
        for key in ["ranks","levels","copies","bonusSteps"] {
            json[key]=Array((json[key] as! [Int]).prefix(29))
        }
        let migrated=try! JSONDecoder().decode(CardBook.self,from:JSONSerialization.data(withJSONObject:json))
        precondition(migrated==old && migrated.valid && migrated.extraAll==15)
        let log=try! JSONDecoder().decode(Bestiary.self,from:JSONEncoder().encode(["counts":Array(0..<29)]))
        precondition(log.valid && log.counts==Array(0..<29)+[0])
        print("AXIOM-Ω active speed, star AP, inactive bonuses, separate set and pre-90 book migration passed")
        let base=hero(0)
        var book=CardBook()
        for id in 0..<30 {
            let card=MonsterCard(id:id),f=Foe(id,card.minimum,230,0,0)
            let b=Battle(base,seed:8)
            for i in 0..<10000 {b.awardCard(f,i)}
            precondition(b.p.book.ranks[id]==1 && b.p.book.copies[id]==0)
            precondition(b.dropLabel(card.dropKind)=="0.01%")
            precondition(!book.toggle(id))
            collect(id,5,&book)
            precondition(book.valid && !book.upgrade(id))
            book.collect(id,100);book.collect(id,1)
            precondition(book.levels[id]==100)
            var copy=book
            copy.toggle(id)
            if let stat=card.stat {
                precondition(copy.total(stat)==stat.value(100,5) && stat.value(100,5)>stat.value(1,5))
            }
        }
        precondition(book.collected==30 && book.valid)
        for id in 0..<10 {precondition(book.toggle(id))}
        precondition(!book.toggle(10) && book.active.count==10)
        precondition(book.toggle(5) && book.toggle(10) && book.valid)
        let saved=try! JSONEncoder().encode(book)
        let back=try! JSONDecoder().decode(CardBook.self,from:saved)
        precondition(book==back)
        print("30 drop tables, stats, exact costs for 150 star ranks, copy tracking and 10 active slots passed")
        for k in 1...5 {
            var deck=CardBook()
            for id in 25...28 {collect(id,k,&deck);deck.toggle(id)}
            let b=Battle(base,seed:2)
            b.p.book=deck
            b.hp=100;b.inv=0;b.timers(0.01)
            precondition(b.p.veiled && b.p.crit==100 && b.p.speed==base.speed)
            precondition(b.p.book.veilTime==Double(15+5*k))
            b.p.book.collect(29,100)
            precondition(b.p.book.toggle(29) && b.p.speed==2*base.speed)
            precondition(b.p.book.toggle(29) && b.p.speed==base.speed && b.p.veiled)
            b.timers(0.98);precondition(b.hp==100)
            b.timers(0.01)
            precondition(abs(b.hp-100-b.p.maxHP*0.1)<0.00001)
            precondition(abs(b.p.critFactor-1.74-Double(k)*0.1)<0.00001)
            for id in 0..<12 where Skill.active(id) {
                precondition(b.p.skill(id).cooldown==max(0,base.skill(id).cooldown-Double(k+1)/2))
            }
            let before=b.hp
            b.hurt(12,b.x-25)
            b.cast(0)
            precondition(b.hp<before && b.p.veiled && b.swing>0)
            let f=Foe(0,95,b.x+10,0,40)
            b.think(f,0.1);precondition(!f.active)
            b.timers(b.p.book.veilTime)
            precondition(!b.p.veiled && b.p.speed==base.speed && b.p.crit==base.crit)
            b.timers(b.p.book.veilWait-0.01);precondition(!b.p.veiled)
            b.timers(0.01);precondition(b.p.veiled)
            precondition(b.p.book.veilWait==180 && b.p.valid)
            b.p.book.toggle(28);b.p.book.toggle(28);b.timers(1)
            precondition(!b.p.veiled && b.p.book.veilWait==179)
            b.load(1);precondition(b.p.book.veilWait==179 && b.p.valid)
        }
        print("All boss ranks: timed HP, critical damage, skill cooldowns, concealment, duration and re-equip passed")
    }
    static func healing() {
        // Decode the old 30-second clock, keeping its elapsed time until expiry.
        var book=CardBook()
        collect(25,1,&book)
        precondition(book.toggle(25))
        var legacy=try! JSONSerialization.jsonObject(with:JSONEncoder().encode(book)) as! [String:Any]
        for elapsed in [0.75,14.5,15.0,29.99,30.0] {
            legacy["healing"]=["duration":5,"elapsed":elapsed] as [String:Any]
            let restored=try! JSONDecoder().decode(CardBook.self,from:JSONSerialization.data(withJSONObject:legacy))
            if elapsed<15 {precondition(restored.valid && restored.healing?.wait==15-elapsed)}
            else if elapsed<30 {precondition(restored.valid && restored.healing==nil)}
            else {precondition(!restored.valid)}
        }
        for k in 1...5 {
            var player=hero(2)
            collect(25,k,&player.book)
            let cap=player.maxHP
            let b=Battle(player,seed:412)
            b.enemies=[]
            b.hp=cap*0.1;b.timers(6)
            precondition(b.hp==cap*0.1 && b.p.book.healing==nil)
            b.p.book.toggle(25)
            b.hp=cap*0.5+0.01;b.timers(8)
            precondition(b.p.book.healing==nil)
            b.hp=cap*0.5+1;b.inv=0;b.hurt(1,0,contact:true)
            precondition(b.hp==cap*0.5 && b.p.book.healing?.wait==15)
            b.pauseForInterruption();b.tick(2.75)
            precondition(b.p.book.healing?.wait==15)
            b.screen = .field
            b.timers(0.99);precondition(b.hp==cap*0.5)
            b.timers(0.01);precondition(abs(b.hp-cap*0.6)<1e-7)
            // Enough missing HP to observe all pulses, including the ninth.
            b.hp=cap*0.1
            for t in 2...(4+k) {
                for _ in 0..<120 {b.timers(1.0/120)}
                precondition(abs(b.hp-cap*Double(t)/10)<1e-6)
            }
            let after=b.hp
            b.timers(1.01);precondition(b.hp==after)
            b.hp=cap*0.5
            b.timers(b.p.book.healing!.wait-0.01)
            precondition(b.hp==cap*0.5 && b.p.book.healing!.wait<0.02)
            b.timers(0.01)
            precondition(b.p.book.healing?.wait==15 && b.p.book.healing?.duration==4+k)
            b.timers(0.4)
            let data=try! JSONEncoder().encode(b.p)
            let restored=try! JSONDecoder().decode(Profile.self,from:data)
            precondition(restored.valid && restored.book==b.p.book)
            let resumed=Battle(restored)
            resumed.hp=cap*0.5;resumed.timers(0.6)
            precondition(abs(resumed.hp-cap*0.6)<1e-6)
            resumed.timers(9)
            precondition(abs(resumed.hp-cap)<1e-6 && resumed.hp<=cap)
            b.p.book.toggle(25);b.p.book.toggle(25);b.timers(1)
            precondition(b.hp==cap*0.5 && b.p.book.healing?.remaining==0 && b.p.valid)
            b.load(1)
            precondition(abs(b.p.book.healing!.wait-13.6)<1e-6)
            b.timers(15)
            precondition(b.p.book.healing==nil && b.hp==cap)
            b.hp=cap*0.49;b.timers(0.1)
            b.inv=0;b.hurt(cap,0)
            precondition(b.hp==0 && b.screen == .defeat && b.p.book.healing?.remaining==0)
            b.timers(1);precondition(b.hp==0)
        }
        print("Phaya Sawet 1–5 stars: HP <= 50%, 10% each second for 5–9s, 15s cooldown, pause, death, load, cap and re-equip passed")
    }
    static func menus() {
        let key="AlbumTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var p=hero(0)
        p.coins=100_000
        saves.write(p)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0);let b=game.b
        func down(_ a:Action) {
            game.render()
            guard let target=game.buttons.first(where:{$0.action==a}) else {fatalError("Missing \(a)")}
            let pt=target.bounds
            game.touch(1,CGPoint(x:pt.midX,y:pt.midY),true)
        }
        func tap(_ a:Action) {down(a);game.touch(1,nil)}
        precondition(b.p.book.collected==0)
        let dragon=Foe(28,80,b.x+400,0,800),small=Foe(0,1,b.x+220,0,100)
        b.awardCard(dragon,0);b.awardCard(small,0);b.awardCard(small,0)
        b.cardDrops.advance(0.7)
        precondition(b.cardDrops.queue.count==2 && b.cardDrops.queue[1].count==2)
        func drag(_ isDrop:Bool) {
            let start=CGPoint(x:game.mid,y:300)
            let before=b.cardDrops.age,world=b.age
            game.touch(12,start,true)
            precondition(game.cardGesture.finger==12)
            game.touch(13,start,true);game.touch(13,nil)
            precondition(game.cardGesture.finger==12)
            game.touch(12,CGPoint(x:game.mid-200,y:160))
            precondition(game.cardGesture.displacement(b.clock)==Joint(-36,-10))
            game.touch(12,CGPoint(x:game.mid+200,y:375))
            precondition(game.cardGesture.displacement(b.clock)==Joint(36,10))
            b.tick(isDrop ? 5:1.0/60)
            precondition(b.cardDrops.age==before && (isDrop ? b.age==world:b.age>world))
            snapshot(game,isDrop ? "TiltDrop":"CardTilt")
            game.touch(12,nil)
            precondition(game.cardGesture.finger==nil && !b.cardDrops.held)
            precondition(isDrop ? b.cardDrops.current?.id==28:game.enlargedCard==28)
            b.clock+=0.65
            precondition(game.cardGesture.displacement(b.clock).length<0.01)
            game.touch(12,start,true);game.cancelTouch(12)
            precondition(!b.cardDrops.held && game.cardGesture.finger==nil)
        }
        let worldAge=b.age
        b.toggleHunt()
        b.tick(120)
        precondition(b.age==worldAge && b.hunter.enabled && b.cardDrops.lifetime==nil)
        snapshot(game,"CardDrop");drag(true)
        precondition(game.buttons.count==2 && game.buttons.allSatisfy{$0.action == .skipDrop})
        for pt in [CGPoint(x:game.mid,y:300),CGPoint(x:game.mid-350,y:188)] {
            game.touch(12,pt,true);game.touch(12,nil)
            precondition(b.cardDrops.current?.id==28)
        }
        game.suspend();b.tick(1)
        precondition(b.screen == .field && b.cardDrops.current?.id==28 && b.age==worldAge)
        tap(.skipDrop);precondition(b.cardDrops.current?.id==0)
        b.tick(1/120)
        precondition(b.age>worldAge && b.hunter.enabled)
        b.toggleHunt()
        b.cardDrops.advance(0.52);snapshot(game,"CardStack")
        b.cardDrops.advance(4.01);precondition(b.cardDrops.current==nil && b.p.book.copies[0]==1)
        for id in Species.bosses {
            b.cardDrops.enqueue(2,true)
            b.cardDrops.enqueue(id,true)
            b.cardDrops.enqueue(id,false)
            b.cardDrops.enqueue(3,false)
            b.cardDrops.advance(2.81)
            precondition(b.cardDrops.current?.id==id && b.cardDrops.current?.count==2)
            b.cardDrops.advance(3600)
            precondition(b.cardDrops.current?.id==id && b.cardDrops.lifetime==nil)
            game.render()
            let close=game.buttons.last!.bounds
            game.touch(31,CGPoint(x:close.midX,y:close.midY),true);game.touch(31,nil)
            precondition(b.cardDrops.current?.id==3 && b.cardDrops.lifetime==4)
            b.cardDrops.advance(4.01);precondition(b.cardDrops.current==nil)
        }
        print("All five boss drops pinned through a simulated hour, manual close, AUTO resume, touch and queue tests passed")
        b.p.book=CardBook();b.effects=[]
        tap(.menu(.more));tap(.menu(.album));snapshot(game,"AlbumEmpty")
        tap(.viewCard(0));precondition(game.enlargedCard==0)
        tap(.viewCard(1));precondition(game.enlargedCard==1)
        tap(.closeCard);precondition(game.enlargedCard==nil)
        tap(.cardPage(1));tap(.cardPage(2));tap(.pickCard(28))
        tap(.resume)
        var book=CardBook()
        for id in 0..<30 where id != 8 && id != 9 {
            collect(id,id==0 ? 2:(id%5+1),&book)
            if [0,1,3,6,8,12,25,26,27,28].contains(id) {book.toggle(id)}
        }
        for _ in 0..<3 {book.collect(0,20)}
        b.p.book=book
        tap(.menu(.more));tap(.menu(.album));snapshot(game,"Album")
        tap(.starCard(0));precondition(b.p.book.ranks[0]==3 && b.p.book.copies[0]==0)
        tap(.toggleCard(0));tap(.toggleCard(0))
        tap(.pickCard(2));tap(.toggleCard(2));precondition(b.p.book.active.count==10)
        tap(.albumTab(1));snapshot(game,"SawetDetail");tap(.pickCard(28));snapshot(game,"BossCards")
        tap(.pickCard(29));snapshot(game,"AxiomBook");tap(.viewCard(29));snapshot(game,"AxiomCard")
        tap(.closeCard);tap(.pickCard(28))
        // Check both layouts, including the permanent bonus row on 5 stars.
        let savedBook=b.p.book,savedWords=game.words
        for language in Language.allCases {
            game.words=language.resources(game.paint.root)
            for rank in [4,5] {
                var sample=CardBook();collect(28,rank,&sample)
                b.p.book=sample
                for enlarged in [false,true] {
                    var found=false
                    game.draw={ink,_,_,_,_,_,_ in
                        if case .label(let text,_,_,_)=ink,text.contains("Seeker") {found=true}
                    }
                    if enlarged {game.fullCard(28)} else {game.album()}
                    game.draw=nil;precondition(found)
                }
            }
        }
        game.words=savedWords;b.p.book=savedBook
        tap(.viewCard(28));snapshot(game,"CardFull");drag(false)
        tap(.viewCard(29));tap(.viewCard(25));snapshot(game,"CardKing")
        tap(.closeCard);precondition(game.albumTab==1 && game.cardPick==28)
        tap(.albumTab(2));snapshot(game,"ActiveCards")
        tap(.viewCard(0));snapshot(game,"CardMonster");tap(.closeCard)
        precondition(game.albumTab==2 && game.enlargedCard==nil)
        print("Card drops, queue, duplicate grouping, full artwork and return to 3 album tabs passed")
        // A live album advances the equipped boss card even while inspecting artwork.
        precondition(saves.load(0)!.book==savedBook)
        precondition(b.p.book.veilWait>0 && b.p.book.veilTime>0)
        saves.write(b.p)
        precondition(saves.load(0)!.book==b.p.book)
        tap(.toggleCard(2));tap(.pickCard(26));precondition(game.albumTab==1 && game.cardPick==26)
        // Spend copies through the real UI, with the normal card inactive.
        tap(.albumTab(0));tap(.pickCard(4))
        for _ in 0..<3 {b.p.book.collect(4,20)}
        let oldHP=b.p.maxHP
        b.hp=oldHP/2
        tap(.starCard(4));tap(.starCard(4))
        precondition(b.p.maxHP==oldHP+200 && abs(b.hp-b.p.maxHP/2)<0.001)
        precondition(!b.p.book.active.contains(4) && b.p.book.copies[4]==1)
        snapshot(game,"CardBonusHP")
        tap(.starCard(4));game.render()
        precondition(!game.buttons.contains{$0.action == .starCard(4)})
        tap(.albumTab(1));tap(.pickCard(25))
        for _ in 0..<7 {b.p.book.collect(25,20)}
        for _ in 0..<4 {tap(.starCard(25))}
        precondition(b.p.permanentCardAP==0 && b.p.book.ranks[25]==5)
        tap(.starCard(25));tap(.starCard(25));snapshot(game,"CardBonusBoss")
        tap(.viewCard(25));snapshot(game,"CardBonusFull");tap(.closeCard)
        precondition(b.p.permanentCardAP==30 && saves.load(0)!.book==b.p.book)
        tap(.toggleCard(25));precondition(b.p.permanentCardAP==30);tap(.toggleCard(25))
        tap(.resume);tap(.menu(.stats));snapshot(game,"CardBonusStats");tap(.resume)
        b.hp=b.p.maxHP
        tap(.menu(.shop))
        let coins=b.p.coins
        precondition(!b.warpAllowed())
        let total=2*8_000
        tap(.openOrder(2));tap(.quantity(11))
        precondition(game.quantity==11 && b.p.coins==coins)
        snapshot(game,"Order");tap(.cancelOrder)
        precondition(game.ordering==nil && b.p.coins==coins)
        tap(.openOrder(2));precondition(game.quantity==1)
        tap(.quantity(2));tap(.purchase(2))
        precondition(b.p.coins==coins-total && b.p.supplies.counts[2]==2 && game.ordering==nil)
        game.act(.purchase(2));precondition(b.p.coins==coins-total)
        precondition(game.purchaseResult?.cost==total && game.purchaseResult?.balance==b.p.coins)
        snapshot(game,"PotionReceipt");tap(.diamonds(.acknowledge))
        tap(.openOrder(0));precondition(game.quantity==1);tap(.cancelOrder);tap(.resume)
        print("Card and shop UI, old save, activation, star costs, cancel, confirmation, save and re-entry passed")
        let mp=b.mp
        down(.skill(1));b.tick(0.41);snapshot(game,"SkillHold")
        precondition(game.heldSkill==9 && b.mp==mp)
        game.touch(1,nil);precondition(b.mp==mp && b.cooldowns[9]==0)
        // AUTO may already have cast Iron Oath before Oni Kagan was equipped.
        // Exercise a fresh manual cast with the current cooldown reduction.
        b.timers(b.remaining(3))
        tap(.skill(0))
        precondition(b.buffs[3]==120 && b.cooldowns[3]==58)
        tap(.inspectBuff(3));snapshot(game,"BuffInfo")
        precondition(game.inspectID==3)
        tap(.inspectBuff(28));snapshot(game,"Veil")
        b.hp=b.p.maxHP/2;b.timers(0.1)
        tap(.inspectBuff(25));snapshot(game,"SawetHealing")
        precondition(game.inspectID==25)
        tap(.inspectBuff(25))
        tap(.skill(1));precondition(b.cooldowns[9]>0)
        b.p.mastery.assign(6,slot:0)
        down(.hit);b.tick(0.42);game.touch(1,nil);precondition(b.cooldowns[6]==0)
        down(.hit);game.cancelTouch(1);precondition(b.cooldowns[6]==0)
        tap(.hit);precondition(b.cooldowns[6]>0)
        for j in 0...3 {
            game.b=Battle(hero(j),seed:32)
            game.b.x=465;game.b.face=1;game.b.viewWidth=game.w
            game.b.cast(9)
            for _ in 0..<32 {game.b.tick(1/120)}
            snapshot(game,"Supreme\(j)")
        }
        print("Skill hold, primary hold, cancellation, tap, buff strip and veil popup passed")
    }
    static func main() {
        setbuf(stdout,nil);fight();halfScreen();compareTiers();verifyCards();sharedAlbum();permanentCards();healing();menus()
    }
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render();game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
