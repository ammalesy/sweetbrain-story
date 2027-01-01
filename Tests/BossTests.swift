import Foundation
import CoreGraphics
import ImageIO

@main struct BossTests {
    static let dt=1.0/120
    static func character(_ job:Int,_ stage:Int=40)->Profile {
        var p=Profile(job:job)
        p.level=100;p.unlockedClass=3;p.mastery.level=120;p.highest=50;p.stage=stage;p.recommend()
        return p
    }
    static func clocks() {
        for i in Species.cycles.indices {
            let b=Battle(character(0,(i+1)*10),seed:9981)
            let f=b.enemies.first{$0.boss}!
            b.enemies=[f];b.x=f.x-110
            func attackTicks(_ fraction:Double)->Int {
                f.hp=f.full*fraction;f.timer=5.2;f.cast=0;f.seq=0;f.duration=0;b.inv=5
                var n=0
                while f.seq==0 && n<900 {n+=1;b.think(f,dt)}
                return n
            }
            let normal=attackTicks(0.5001),rage=attackTicks(0.5)
            precondition(normal==780 && rage==390)
            f.duration=0
            f.hp=f.full*0.10001
            f.cast=0.25;f.charge=1.3
            b.think(f,dt)
            precondition(f.flight==nil && abs(f.cast-0.25+2*dt)<0.0001)
            let first=f.x
            f.hp=f.full/10;f.duration=0.4;f.moveAge=0.1
            b.x=f.x;b.inv=0;b.bullets=[];b.tick(dt)
            precondition(f.flight != nil && f.cast==0 && f.duration==0 && b.hp==b.p.maxHP)
            let landing=f.flight!.destination
            precondition(abs(landing-first)>1200 && (310...b.stage.width-310).contains(landing))
            b.pauseForInterruption()
            b.tick(0.8);precondition(f.fleeWait==30 && f.flight!.elapsed==dt && f.recoveryClock==dt)
            b.screen = .field
            for t in 1...3599 {
                b.think(f,dt)
                if t==65 {precondition(f.y>215)}
                if t==118 {precondition(f.hp==f.full*0.1)}
                if t==119 {precondition(f.hp==f.full*0.1+f.full*0.02)}
                if t==240 {
                    precondition(f.hp==f.full*14/100 && f.recovering)
                    let hit=Strike(id:6,x:f.x,y:f.mid,direction:1,delay:0,factor:1,phase:0,targets:[f])
                    b.resolve(hit)
                    precondition(!f.recovering && f.hp<f.full*14/100)
                    f.hp=f.full*0.09
                }
                if t>240 {precondition(!f.recovering && f.hp==f.full*0.09)}
                if t>=135 {precondition(f.flight==nil && abs(f.x-landing)<48 && f.home==landing)}
            }
            b.think(f,dt)
            precondition(f.flight != nil && f.recovering && f.fleeWait==30 && abs(f.flight!.destination-landing)>1100)
            print(f.info.name,normal,rage,"frames, map relocation",Int(first),Int(landing),Int(f.flight!.destination),"exact 30 s repeat")
            // Auto must keep the boss as its target across the initial escape.
            var fighter=character(i%4,(i+1)*10)
            fighter.worn=(0...5).map{Gear(slot:$0,level:100,rarity:0,star:true)}
            for id in 0..<12 {
                for _ in 0..<10 {fighter.mastery.learn(id,base:100)}
            }
            fighter.mastery.slots=[0,3,6,9,-1]
            // Check the slower pursuit without speed bonuses first. The
            // final boss can now heal long enough to outlast this loadout.
            // Also exercise a full fight with the +100% movement card.
            if f.species==Species.axiom {
                fighter.supplies.counts[2]=1
                fighter.supplies.shortcuts[0]=2
                let pursuit=Battle(fighter,seed:341)
                let target=pursuit.enemies.first{$0.boss}!
                target.x=pursuit.worldWidth/2;target.home=target.x;target.hp=1
                pursuit.enemies=[target];pursuit.x=target.x-215
                pursuit.toggleHunt()
                for _ in 0..<1800 where pursuit.contacts==0 {pursuit.tick(dt)}
                precondition(pursuit.contacts>0 && !target.recovering && target.fleeWait>0)
                fighter.book.collect(Species.axiom,100)
                precondition(fighter.book.toggle(Species.axiom))
                precondition(fighter.walkSpeed==pursuit.p.walkSpeed*2)
            }
            precondition(fighter.valid)
            let hunt=Battle(fighter,seed:341)
            let runner=hunt.enemies.first{$0.boss}!
            // Hold the starting distance constant. Random map spawns can add
            // several seconds of travel and extra recovery ticks to this test.
            runner.x=hunt.worldWidth/2;runner.home=runner.x
            hunt.enemies=[runner];hunt.regularKills=25
            hunt.x=runner.x-215;runner.hp=1
            hunt.toggleHunt()
            // Verify reacquisition before the potion can affect survival.
            for frame in 1...3500 where !hunt.bossSlain {
                hunt.tick(dt)
                if frame==1200 {precondition(hunt.contacts>0 && !runner.recovering && runner.fleeWait>0)}
            }
            precondition(hunt.bossSlain && (hunt.stage.hasNext || hunt.p.finished) && runner.fleeWait>0 && !runner.recovering,
                         "boss \(runner.info.name) job \(fighter.job) HP \(runner.hp) wait \(runner.fleeWait) hits \(hunt.contacts)")
        }
        let b=Battle(character(1))
        let m=Foe(5,20,b.x+120,0,230)
        m.hp=1;b.think(m,1.5);precondition(m.hp==1 && !m.recovering)
        precondition(m.flight==nil && !m.fury && m.attackRate==0.85/3)
        print("Auto reacquired and defeated a fleeing boss with all four classes. Normal attacks use 85% of base frequency.")
    }
    static func screenEdges() {
        var cases=0
        for i in Species.cycles.indices {
            let p=character(0,(i+1)*10)
            for width in [1067.0,1300,1330] {
                for end in [false,true] {
                    for dir in [-1.0,1.0] {
                        for timer in [0.0,2.3] {
                            for inset in [1.0,-45] {
                                let b=Battle(p,seed:713)
                                let f=b.enemies.first{$0.boss}!
                                b.enemies=[f];b.viewWidth=width
                                b.x=end ? (dir>0 ? 38:b.stage.width-38):b.stage.width/2
                                b.cam=(b.x-width*0.42).clamped(0,b.stage.width-width)
                                f.x=b.cam+(dir>0 ? width-inset:inset);f.home=f.x
                                b.inv=0;f.timer=timer
                                let first=inset>0 ? 0:[2,0,2,1,0][i]
                                f.seq=first
                                b.tick(dt)
                                precondition(f.active && f.face == -dir)
                                let hp=b.hp
                                for _ in 0..<960 where b.hp==hp && b.inv<=0 {b.tick(dt)}
                                // An evaded attack also reaches the player and sets inv.
                                precondition(f.seq>first && (b.hp<hp || b.inv>0))
                                cases+=1
                            }
                        }
                    }
                }
            }
        }
        let b=Battle(character(3),seed:721),f=b.enemies.first{$0.boss}!
        b.viewWidth=1300;b.x=40;b.cam=0;f.x=1299;f.home=f.x
        b.buffs[2]=2;b.think(f,dt);precondition(!f.active)
        b.buffs[2]=0;b.p.book.collect(28,80);b.p.book.toggle(28);b.timers(dt)
        b.think(f,dt);precondition(!f.active)
        b.p.book.toggle(28)
        f.x=1600;b.think(f,dt);precondition(!f.active)
        let mob=Foe(0,1,1299,0,0)
        b.think(mob,dt);precondition(!mob.active)
        print(cases,"visible and clipped boss edge attacks at both map limits and mid-map, stealth and non-boss range passed")
    }
    static func recovery() {
        for fps in [30,60,120] {
            let b=Battle(character(0),seed:98),step=1.0/Double(fps)
            let f=b.enemies.first{$0.boss}!
            // A random landing can put the boss in range. Keep the recovery
            // clock running for all 47 s even when the dummy takes a hit.
            b.inv=50
            b.enemies=[f];f.hp=f.full*0.09
            for _ in 0..<fps*2 {b.tick(step)}
            precondition(f.flight==nil && f.hp==140_400 && f.recovering)
            b.cardDrops.enqueue(28,true)
            b.tick(2.6)
            precondition(f.hp==140_400 && f.recovering)
            b.cardDrops.skip()
            for _ in 0..<fps*43 {b.tick(step)}
            precondition(f.hp==1_069_200 && f.fleeWait==0 && !f.fury)
            for _ in 0..<fps*2 {b.tick(step)}
            precondition(!f.recovering && f.hp==f.full)
            f.hp=4;b.tick(step)
            precondition(f.recovering && f.flight != nil)
            f.hp=0;b.think(f,1.6)
            precondition(f.hp==0 && !f.recovering)
        }
        let b=Battle(character(0),seed:400)
        let f=b.enemies.first{$0.boss}!
        f.hp=f.full/10;b.think(f,dt)
        let hit=Strike(id:6,x:f.x,y:f.mid,direction:1,delay:0,factor:1,phase:0,targets:[f])
        b.p=Profile(job:0)
        b.resolve(hit)
        precondition(f.recovering && f.hp==f.full/10 && b.contacts==0)
        b.p=character(2)
        b.resolve(hit)
        let injured=f.hp
        precondition(!f.recovering && f.flight != nil && injured>0 && injured<f.full/10)
        for _ in 0..<300 {b.think(f,dt)}
        precondition(f.hp==injured && !f.recovering && f.flight==nil)
        print("2% of Max HP per field second at 30/60/120 Hz, pause, full cap, misses, interruption in flight and death passed")
    }
    static func automation() {
        for job in 0...3 {
            for slots in [[3,1,6,9],[9,2,7,10],[1,3,7,10]] {
                var p=character(job)
                for id in slots {p.mastery.learn(id,base:100)}
                p.mastery.slots=slots+[0]
                let b=Battle(p,seed:111)
                let target=Foe(28,80,b.x+(job==2 ? 330:85),0,1000)
                b.enemies=[target];target.stun=200
                b.toggleHunt()
                for _ in 0..<240 {b.tick(dt)}
                precondition(slots.allSatisfy{b.cooldowns[$0]>0},"\(job) \(slots) \(b.cooldowns)")
                precondition(b.attack>0 || b.swing>0)
                precondition(b.contacts>0 && target.hp<target.full)
            }
            let b=Battle(character(job),seed:2)
            b.enemies=[];b.p.supplies.counts=[4,0,2,0,3,0,0,0];b.p.supplies.shortcuts=[2,3,6,7]
            b.hp=b.p.maxHP*0.50;b.mp=b.p.maxMP*0.50
            b.tick(dt);precondition(b.drinkWait==[0,0])
            b.toggleHunt();b.tick(dt)
            precondition(b.hp==b.p.maxHP && b.mp>b.p.maxMP*0.70 && b.p.supplies.counts==[4,0,1,0,2,0,0,0])
            b.hp=1;b.mp=1
            for _ in 0..<355 {b.tick(dt)}
            precondition(b.hp==1 && b.mp==1)
            for _ in 0..<20 {b.tick(dt)}
            precondition(b.hp==1 && b.mp>1)
            for _ in 0..<235 {b.tick(dt)}
            precondition(b.hp>1 && b.p.supplies.counts==[4,0,0,0,1,0,0,0])
            b.p.supplies.counts=Array(repeating:0,count:8)
            b.drinkWait=[0,0];b.hp=1;b.mp=0
            for _ in 0..<20 {b.tick(dt)}
            precondition(b.hp==1 && b.mp==0 && b.messageTime<=0)
            b.stopHunt();b.p.supplies=Supplies()
            for _ in 0..<120 {b.tick(dt)}
            precondition(b.hp==1 && b.mp==0)
        }
        print("4 classes, 12 active loadouts, buff and attack rotation, fallback, potion thresholds, cooldown, empty and stopped states passed")
    }
    static func preferences() {
        for job in 0...3 {
            let player=character(job)
            let b=Battle(player,seed:131)
            precondition(b.p.autoOptions==AutoOptions(hp:50,mp:50,walk:true,skills:true))
            b.enemies=[];b.toggleHunt()
            for percent in 0...100 {
                b.configureAuto(AutoOptions(hp:percent,mp:100-percent))
                let hp=b.p.maxHP*Double(percent)/100,mp=b.p.maxMP*Double(100-percent)/100
                b.drinkWait=[0,0];b.p.supplies=Supplies()
                b.hp=min(hp+0.01,b.p.maxHP);b.mp=min(mp+0.01,b.p.maxMP)
                b.hunt(dt);precondition(b.drinkWait==[0,0])
                b.hp=max(hp,0.01);b.mp=mp
                b.hunt(0.1)
                precondition((b.drinkWait[0]>0)==(percent>0 && percent<100))
                precondition((b.drinkWait[1]>0)==(percent>0 && percent<100))
            }
            b.configureAuto(AutoOptions(hp:100,mp:100))
            b.hp=b.p.maxHP-1;b.mp=b.p.maxMP-1;b.hunt(dt)
            precondition(b.drinkWait==[5,3])
            for walk in [false,true] {
                for skills in [false,true] {
                    var hero=player;hero.mastery.learn(6,base:100)
                    hero.mastery.assign(6,slot:0)
                    let duel=Battle(hero,seed:8)
                    duel.configureAuto(AutoOptions(hp:0,mp:0,walk:walk,skills:skills))
                    let target=Foe(0,100,duel.x+97,0,0)
                    target.y=60-target.info.size*0.44;target.stun=5;duel.enemies=[target]
                    let start=duel.x;duel.toggleHunt();duel.tick(dt)
                    precondition((duel.cooldowns[6]>0)==skills,"primary j=\(job) walk=\(walk) skill=\(skills) slots=\(hero.mastery.slots) cooldown=\(duel.cooldowns[6]) swing=\(duel.swingID)")
                    if !skills {precondition(duel.swingID == -1 && duel.attack>0 && duel.mp==hero.maxMP)}
                    if !walk {precondition(duel.x==start && duel.hunter.axis==0)}
                    let distant=Battle(hero,seed:5)
                    distant.configureAuto(duel.p.autoOptions)
                    let foe=Foe(0,100,distant.x+840,0,100)
                    foe.stun=10;distant.enemies=[foe]
                    distant.toggleHunt();distant.tick(dt)
                    if !walk {precondition(distant.x==start && distant.hunter.jumps==0)}
                    else if !skills {precondition(distant.x>start)}
                    if skills {precondition(distant.cooldowns[6]>0)}
                    let low=Battle(hero,seed:42)
                    low.enemies=[Foe(0,100,low.x+87,0,20)]
                    low.mp=3;low.configureAuto(AutoOptions(mp:0,walk:walk,skills:skills))
                    low.toggleHunt();low.tick(dt)
                    precondition(low.mp==3 && low.drinkWait[1]==0 && low.swingID == -1)
                }
            }
        }
        print("All 101 HP/MP thresholds and 16 class/movement/skill combinations passed, including insufficient MP and AUTO basic attacks")
    }
    static func idle(_ game:Game) {
        let b=game.b
        let age=b.age,reduced=b.p.reduced
        defer {b.age=age;b.p.reduced=reduced;game.draw=nil}
        for id in Species.all.indices {
            let f=Foe(id,80,200,0,0)
            let head:Ink=f.boss && id != Species.axiom ? .bossFace(id,.head):.art("foe\(id)_0")
            let body=Ink.art("foe\(id)_1")
            func pose(_ t:Double)->[Ink:[Joint]] {
                var parts=[Ink:[Joint]]()
                b.age=t
                game.draw={ink,_,r,_,_,_,_ in parts[ink,default:[]].append(Joint(r.midX,r.midY))}
                game.creature(f,500,200,100);game.draw=nil
                return parts
            }
            b.p.reduced=false
            let first=pose(0)
            var headMoves=false,chestMoves=false
            for t in [0.4,0.8,1.2,1.6,2.0] {
                let current=pose(t)
                headMoves = headMoves || current[head] != first[head]
                chestMoves = chestMoves || current[body] != first[body]
                if Foe.strides[id] != nil {
                    let feet=Ink.art("foe\(id)_\(id==Species.axiom ? 6:3)")
                    precondition(first[feet] != nil && current[feet]==first[feet])
                }
            }
            precondition(headMoves && chestMoves && first==pose(0))
            precondition(f.x==200 && f.hp==f.full)
            b.p.reduced=true
            let still=pose(0.53)
            b.p.reduced=false;f.idleWeight=0
            precondition(still==pose(0.53))
            f.stun=1;f.idleWeight=1
            for _ in 0..<16 {b.think(f,dt)}
            precondition(f.idleWeight==0)
            f.stun=0;f.timer=10
            for _ in 0..<35 {b.think(f,dt)}
            precondition(f.idleWeight==1)
        }
        print("PASS idle head and chest motion, planted feet, reduced effects and transitions for all 30 creatures")
    }
    static func axiomArms(_ game:Game) {
        let f=Foe(Species.axiom,100,200,0,0)
        let originalAge=game.b.age
        defer {game.draw=nil;game.b.age=originalAge}
        // Recover the visible sockets and clenched fists from the final draws.
        // Matching image rectangles alone would miss the different insets.
        for face in [-1.0,1] {
            f.face=face
            for frame in 0..<120 {
                let t=Double(frame%30)/30
                game.b.age=t*3
                f.idleWeight=frame<30 ? 1:0
                f.gait=Gait(phase:t,weight:(30..<60).contains(frame) ? 1:0)
                f.charge=1.30
                f.cast=(60..<90).contains(frame) ? f.charge*(1-t):0
                f.strike=frame>=90 ? 0.28*(1-t):0
                var joints=[Ink:[(Double,Double)->Joint]]()
                game.draw={key,image,r,angle,_,flip,_ in
                    joints[key,default:[]].append {x,y in
                        let dx=(x/Double(image.width)-0.5)*r.width*(flip ? -1:1)
                        let dy=(0.5-y/Double(image.height))*r.height
                        return Joint(r.midX,r.midY)+Joint(dx,dy).rotated(angle)
                    }
                }
                game.creature(f,400,100,100)
                let shoulders=joints[.art("foe29_2")]!
                precondition(shoulders.count==2)
                let inner=shoulders[0],outer=shoulders[1]
                let back=joints[.art("foe29_3")]![0],palm=joints[.art("foe29_7")]![0]
                let a=outer(111,351),b=inner(111,351)
                // Each plate flares away from the torso even when facing right.
                for (plate,side) in [(outer,1.0),(inner,-1.0)] {
                    let elbow=plate(111,351)
                    let shaft=elbow-plate(130,163),tip=plate(9,264)-elbow
                    precondition(face*side*(shaft.x*tip.y-shaft.y*tip.x)<0)
                }
                precondition((a-back(119,40)).length<0.01 && (b-palm(103,39)).length<0.01)
                precondition(abs((a-outer(130,163)).length-(b-inner(130,163)).length)<0.01)
                precondition(abs((a-back(75,302)).length-(b-palm(69,317)).length)<0.01)
                let w1=(back(21,295)-back(133,295)).length
                let w2=(palm(4,295)-palm(141,295)).length
                precondition(abs(w1/w2-1)<0.04)
            }
        }
        print("PASS AXIOM shoulder, elbow, fist reach and width in 240 poses")
    }
    static func coreTests() {
        for dir in [-1.0,1] {
            let b=Battle(character(0,50),seed:173)
            let f=b.enemies.first{$0.boss}!
            f.x=b.worldWidth/2;f.face=dir;f.timer=0
            b.x=f.x+dir*460;b.cam=b.x-590;b.viewWidth=1200;b.inv=0
            b.think(f,dt)
            precondition(f.pattern == .beam && f.cast>0 && b.hp==b.p.maxHP)
            let ray=CoreBeam(f,b.worldWidth)
            precondition(ray.hits(Joint(b.x,44)) && !ray.hits(Joint(b.x,235)))
            precondition(!ray.hits(ray.start-ray.axis*150))
            precondition(!ray.hits(ray.start+ray.axis*(ray.length+1)))
            precondition(abs((ray.start+ray.axis*ray.length).x-(dir>0 ? b.worldWidth:0))<0.001)
            b.y=230
            b.think(f,f.cast)
            precondition(b.hp==b.p.maxHP && b.inv==0 && f.duration>0)
            b.y=0
            b.think(f,f.duration)
            precondition(b.hp==b.p.maxHP && b.inv==0 && f.duration==0)
            b.shield=1;b.fire(f,.beam)
            precondition(b.hp==b.p.maxHP && b.inv==0)
            b.shield=0;b.fire(f,.beam)
            precondition(b.inv>0)
            precondition(BasicLane(feet:Joint(f.x+dir*60,0),dir:-dir,reach:100).contains(f))
            for _ in 0..<3 {b.awardFashion(f,0)}
            precondition(b.p.looks.owned==[12,13,14] && f.unownedFashion(b.p.looks).isEmpty)
        }
        print("PASS AXIOM beam aim, bounds, dodge, single hit, shield, basic attacks and fashion")
    }
    static func floorWarnings(_ game:Game) {
        let b=game.b,ledges=b.ledges,oldX=b.x
        defer {game.draw=nil;b.ledges=ledges;b.x=oldX}
        b.ledges=[Ledge(x:450,y:90,w:116),Ledge(x:450,y:180,w:116)]
        b.x=40
        for id in Species.all.indices {
            let f=Foe(id,1,250,0,300)
            f.target=450;f.aimY=44+129
            for move in Pattern.allCases {
                f.pattern=move
                var rims=[CGRect]()
                var fills=0
                game.draw={key,_,r,turn,_,_,_ in
                    precondition(turn==0 && r.width>r.height)
                    if key == .danger(.boundary) {rims.append(r)}
                    else {precondition(key == .danger(.charge));fills+=1}
                }
                game.danger(f,20,60,0.43)
                if !Species.bosses.contains(id) && ![Pattern.mine,.rain,.quake].contains(move) {
                    precondition(rims.isEmpty && fills==0,"Unexpected warning for \(id) / \(move)")
                    continue
                }
                let spread=move == .rain ? f.rainSpread:move == .mine ? f.mineSpread:0
                precondition(rims.count==2*spread+1 && fills==rims.count)
                let atCaster=move == .quake || move == .ring || move == .wave
                precondition(abs(rims[spread].midX-(atCaster ? 230:430))<0.001)
                for (i,r) in rims.enumerated() {
                    let onLedge=i==spread && !atCaster && !move.closeRange && move != .wave
                    precondition(abs(r.midY-(onLedge ? 153:63))<0.001)
                }
            }
        }
        print("Ground and ledge warnings passed for all boss casts and only area casts by normal foes")
    }
    static func fieldAttacks() {
        let b=Battle(character(2,1),seed:816)
        for id in 0..<25 {
            let f=Foe(id,1,b.x+127,0,240)
            precondition(f.attackRate==0.85/3)
            let cycle=(0...2).map{f.nextPattern(offset:$0)}
            precondition(cycle.first==f.info.style.single && cycle.contains(where:{$0.closeRange}))
            precondition(cycle.contains(.bolt) || cycle.contains(.wave))
            precondition(cycle.contains(.mine) || cycle.contains(.rain))
            f.target=b.x;f.aimY=44
            for move in [Pattern.fan,.triple,.ring,.bolt,.rain,.mine,.wave] {
                b.bullets=[]
                b.fire(f,move)
                precondition(b.bullets.count==1)
                let shot=b.bullets[0]
                if shot.kind == .mine {precondition(shot.vx==0 && shot.vy==0);continue}
                let prev=(286+Double(f.level)*0.94)*(move == .rain ? 1.34:1)
                precondition(abs(hypot(shot.vx,shot.vy)-prev*0.80)<0.001 && abs(shot.life*0.8-3.1)<0.001)
            }
        }
        let boss=Foe(26,40,b.x+147,0,240)
        for (move,count) in [(Pattern.fan,9),(.rain,7),(.mine,3),(.triple,3),(.ring,18),(.wave,4)] {
            b.bullets=[];b.fire(boss,move)
            precondition(b.bullets.count==count && boss.attackRate==1)
        }
        precondition(boss.shotSpeed==385+Double(boss.level)*0.94)
        print("25 mixed normal rotations, single impacts, projectile speeds, range and boss volleys passed")
    }

    static func main() {
        fieldAttacks()
        coreTests()
        preferences()
        setbuf(stdout,nil)
        let key="BossTests."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(d))
        let b=Battle(character(0),seed:2025)
        game.b=b
        floorWarnings(game)
        idle(game)
        axiomArms(game)
        snapshot(game,"BossMotion",1285) { ctx in
            let titles=["ตั้งท่า","เตรียมโจมตี","โจมตี","บินหนี"]
            for i in Species.cycles.indices {
                let f=Foe(i+25,20+i*20,0,0,0)
                ctx.saveGState()
                ctx.translateBy(x:0,y:Double(4-i)*245)
                game.fill(game.mid,i==0 ? 152:122.5,game.w,i==0 ? 305:245,0x10132a)
                let col=f.info.color
                game.label(f.info.name,123,128,21,col,false,205)
                game.label("MAP \((i+1)*10)",123,96,16,game.pale)
                for n in 0...3 {
                    let x=Double(n)*258+367-(i==1 && n==3 ? 12:0)
                    if i==0 {game.label(titles[n],x,270,25,game.gold)}
                    game.box(x,121,248,237,22,0x283555,0x151a35,0x444771)
                    game.light("haze",col,x,113,230,0.34)
                    game.light("haze",0x090c21,x,34,181,0.95,0,0.19,false,false)
                    f.charge=1.30;f.cast=n==1 ? 0.11:0;f.strike=n==2 ? 0.19:0
                    f.flight=n==3 ? BossFlight(origin:.zero,destination:500,elapsed:0.45):nil
                    b.age=Double(n)*0.32
                    let h=[162.0,128,168,136,172][i]
                    game.creature(f,x+(i==3 ? 1:4),n==3 ? 48:39,h)
                }
                ctx.restoreGState()
            }
        }
        let f=b.enemies.first{$0.boss}!
        b.x=4350;b.cam=3860;b.age=32;b.regularKills=25
        b.enemies=[f];f.x=4860;f.hp=f.full*0.10
        for _ in 0..<16 {b.think(f,dt)}
        snapshot(game,"Flight")
        for _ in 0..<240 {b.think(f,dt)}
        snapshot(game,"BossRecovery")
        b.load(50)
        let finalBoss=b.enemies.first{$0.boss}!
        b.cam=FieldCamera.left(at:finalBoss.x-200,viewWidth:game.w,worldWidth:b.worldWidth)
        b.x=finalBoss.x-390;finalBoss.revealed=true
        snapshot(game,"AxiomField")
        finalBoss.x=b.worldWidth/2;b.x=finalBoss.x-390;b.cam=b.x-game.w*0.32
        finalBoss.hp=finalBoss.full/2;finalBoss.face=1
        precondition(finalBoss.fury && finalBoss.attackRate==2)
        var bodyVisible=false,starburst=false
        game.draw={key,_,_,_,_,_,_ in
            if key == .art("foe\(Species.axiom)_1") {bodyVisible=true}
            if key == .flare("sun",finalBoss.info.color) {starburst=true}
        }
        game.render();game.draw=nil
        precondition(bodyVisible && !starburst)
        snapshot(game,"AxiomFury")
        finalBoss.face = -1;finalBoss.target=b.x;finalBoss.aimY=44;finalBoss.pattern = .beam
        finalBoss.cast=0.29;finalBoss.charge=1.30
        var locked=false
        game.draw={key,_,r,_,_,_,_ in
            if key == .danger(.boundary) && abs(r.midX-(finalBoss.target-b.cam))<0.01 {locked=true}
            precondition(key != .panel(4,4,0,0xff1b39,0xff1b39,-1))
        }
        game.world();game.draw=nil
        precondition(locked)
        snapshot(game,"AxiomWarning")
        finalBoss.cast=0;b.fire(finalBoss,.beam)
        snapshot(game,"AxiomBeam")
        for dir in [-1.0,1] {
            for distance in [80.0,390,1020] {
                finalBoss.face=dir;finalBoss.target=finalBoss.x+distance*dir
                b.cam=finalBoss.x-(dir>0 ? 200:game.w-200)
                var beamVisible=false
                game.draw={key,_,r,_,_,_,_ in
                    if key == .panel(4,4,0,0xff1737,0xff1737,-1) && r.width>180 && r.height>=100 {beamVisible=true}
                }
                game.render();game.draw=nil
                precondition(beamVisible)
            }
        }
        finalBoss.face=1;finalBoss.duration=0
        b.cam=finalBoss.x-game.mid
        finalBoss.gait.phase=0.27;finalBoss.gait.weight=1
        snapshot(game,"AxiomStride")
        screenEdges()
        recovery()
        automation()
        clocks()
    }
    static func snapshot(_ game:Game,_ name:String,_ height:Double=600,_ custom:((CGContext)->Void)?=nil) {
        let image=canvas(game.w,height,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            if let custom {custom(ctx)} else {game.render()}
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
