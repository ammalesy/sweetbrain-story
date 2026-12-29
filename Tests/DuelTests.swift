import Foundation
import CoreGraphics
import ImageIO
import Network

@main struct DuelTests {
    static let dt=1.0/120
    static func hero(_ job:Int)->Profile {
        var p=Profile(job:job)
        p.level=100;p.unlockedClass=3;p.mastery.level=100;p.recommend()
        for id in [2,3,6,9] {p.mastery.learn(id,base:p.level)}
        p.worn=[Gear(slot:0,level:100,rarity:4)]
        return p
    }
    static func prediction() throws {
        let p=hero(0),h=DuelHero(p)
        // 67 ms each way, 30 Hz states delivered in pairs. The reference has
        // the same inputs locally with no network. Test both display rates.
        for stride in [1,2] {
            let host=DuelMatch(h,h),reference=DuelMatch(h,h),copy=DuelMatch(h,h)
            for match in [host,reference] {
                match.frame.time=6
                match.frame.players[1].scroll=DuelMatch.viewLeft(at:match.frame.players[1].x)
            }
            var stream=DuelStream(),commands=[(Int,DuelPacket)](),states=[(Int,DuelFrame)]()
            var n=0
            let guest=DuelRoom(p){commands.append((n+8,$0))}
            guest.page = .playing;guest.side=1;guest.match=copy;guest.receive(.state(host.snapshot))
            let moves:[Int:DuelMove]=[0:.controls(-1,false),12:.jump,40:.jump,68:.dash,
                                     94:.controls(1,false),124:.controls(0,false)]
            while n<300 {
                if let move=moves[n] {guest.control(move);reference.input(1,move)}
                while let command=commands.first,command.0<=n {
                    let decoded=try stream.read(DuelStream.encode(commands.removeFirst().1))
                    guard case let .input(number,move)=decoded[0] else {fatalError()}
                    precondition(number==host.snapshot.guest!.sequence+1)
                    host.accept(number,move)
                }
                for _ in 0..<stride {host.tick(dt);reference.tick(dt)}
                guest.tick(dt*Double(stride));n+=stride
                if n%4==0 {states.append((n+8+n%8,host.snapshot))}
                while let state=states.first,state.0<=n {guest.receive(.state(states.removeFirst().1))}
                if n==4 {precondition(copy.frame.players[1].x==1780 && guest.position(1).x<1780)}
                let target=reference.frame.players[1],shown=guest.display(copy).players[1]
                precondition(abs(guest.position(1).x-target.x)<1e-5 && abs(shown.y-target.y)<1e-5,"pose \(n) \(shown.x) \(target.x) \(shown.y) \(target.y)")
                precondition(abs(guest.viewLeft-target.viewLeft)<1e-5,"camera \(n)")
                precondition(guest.page == .playing && shown.hp==copy.frame.players[1].hp)
            }
            precondition(host.snapshot.guest?.sequence==moves.count && host.snapshot.guest?.axis==0)
        }

        var sent=[DuelPacket]()
        let room=DuelRoom(p){sent.append($0)}
        func start(_ host:DuelMatch,legacy:Bool=false)->DuelMatch {
            room.reset(.playing);sent.removeAll()
            let match=DuelMatch(host.heroes[0],host.heroes[1])
            host.frame.time=6;room.side=1;room.match=match
            room.receive(.state(legacy ? host.frame:host.snapshot))
            return match
        }
        let h1=DuelMatch(h,h),m=start(h1)
        room.control(.controls(-1,true))
        let attack=room.display(m).effects
        precondition(attack.count==1 && attack[0].id==0 && m.frame.effects.isEmpty)
        h1.accept(1,.controls(-1,true));h1.accept(1,.dash);h1.accept(3,.jump)
        precondition(h1.snapshot.guest?.sequence==1 && h1.frame.players[1].dash==0)
        room.control(.controls(0,false))
        for _ in 0..<2 {room.receive(.state(h1.snapshot))}
        let confirmed=room.display(m)
        precondition(confirmed.effects.count==1 && confirmed.effects[0].alternate==attack[0].alternate)
        precondition(confirmed.players[1].swings==1 && confirmed.players[0].hp==h.maxHP)
        h1.accept(2,.controls(0,false));room.receive(.state(h1.snapshot))
        var malformed=h1.snapshot;malformed.guest?.axis=2;precondition(!malformed.valid)
        malformed=h1.snapshot;malformed.guest?.at=7;precondition(!malformed.valid)

        // A rejected skill and dash still consume their sequence numbers.
        let h2=DuelMatch(h,h),m2=start(h2)
        room.control(.cast(2));room.control(.dash)
        let cast=room.display(m2)
        precondition(cast.effects.count==1 && cast.players[1].dash>0)
        precondition(cast.players[1].mp==h.mana && cast.players[1].cooldown[2]==0)
        h2.frame.players[1].mp=0;h2.frame.players[1].root=1
        h2.accept(1,.cast(2));h2.accept(2,.dash);room.receive(.state(h2.snapshot))
        let cancelled=room.display(m2)
        precondition(cancelled.effects.isEmpty && cancelled.players[1].dash==0 && cancelled.players[1].mp==0)
        precondition(cancelled.players[1].root==1 && h2.snapshot.guest?.sequence==2)
        // A stale or impossible acknowledgement must not touch the real HUD.
        for invalid in [1,3] {
            var frame=h2.snapshot
            frame.guest?.sequence=invalid;frame.players[1].mp=1
            room.receive(.state(frame));precondition(m2.frame.players[1].mp==0)
        }
        let h3=DuelMatch(h,h),ledge=DuelMatch.ledges[0]
        h3.frame.players[1].x=ledge.x;h3.frame.players[1].y=ledge.y
        _=start(h3);room.control(.down);room.tick(dt)
        precondition(room.position(1).y<ledge.y)
        var traveler=h;traveler.slots[4]=Skill.teleport;traveler.ranks[Skill.teleport]=1
        let h4=DuelMatch(h,traveler)
        _=start(h4);room.control(.cast(Skill.teleport))
        let destination=room.position(1).x
        precondition(destination<1780-700)
        h4.accept(1,.cast(Skill.teleport));room.receive(.state(h4.snapshot))
        precondition(room.position(1).x==destination && destination==h4.frame.players[1].x)

        // Small corrections settle, teleports snap and silence bounds travel.
        let h5=DuelMatch(h,h)
        _=start(h5);let x=room.position(1).x
        h5.frame.players[1].x+=10;room.receive(.state(h5.snapshot))
        precondition(room.position(1).x==x)
        for _ in 0..<6 {room.tick(dt)}
        precondition(room.position(1).x>x && room.position(1).x<x+10)
        for _ in 0..<10 {room.tick(dt)}
        precondition(abs(room.position(1).x-x-10)<1e-5)
        h5.frame.players[1].x+=110;room.receive(.state(h5.snapshot))
        precondition(room.position(1).x==x+120)
        room.control(.controls(-1,false))
        for _ in 0..<32 {room.tick(dt)}
        let stalled=room.position(1).x
        for _ in 0..<120 {room.tick(dt)}
        precondition(stalled<x+120 && room.position(1).x==stalled)
        h5.frame.players[1].hp=0;room.receive(.state(h5.snapshot))
        precondition(room.position(1).x==x+120 && room.result == .loss)
        _=start(DuelMatch(h,h),legacy:true);room.control(.jump);room.tick(dt)
        guard case .move(.jump)=sent.first else {fatalError()}
        precondition(room.position(1).y==0)
        print("PASS 60/120 Hz prediction, 133+ ms RTT and paired states, corrections, rejection, casts, legacy host")
    }
    static func swordProtection() throws {
        for side in 0...1 {
            for rank in [1,5,6,10] {
                var p=hero(0);p.mastery.ranks[10]=rank;p.mastery.slots=[0,6,10,-1,-1]
                let h=DuelHero(p),m=DuelMatch(h,h)
                let seconds=rank<=5 ? 10:20
                m.frame.time=6;m.frame.players[1].x=m.frame.players[0].x+90
                m.input(side,.cast(10));m.input(1-side,.cast(0));m.input(side,.cast(6))
                precondition(m.snapshot.valid && m.frame.players[side].shieldTime==Double(seconds))
                var wire=DuelStream()
                let packets=try wire.read(DuelStream.encode(.state(m.snapshot)))
                guard case .state(let copy)=packets.first else {preconditionFailure()}
                precondition(copy.valid && copy.players[side].shield<=4 && copy.players[side].shieldTime==Double(seconds))
                var invalid=copy;invalid.players[side].shieldTime=21;precondition(!invalid.valid)
                for _ in 1..<(seconds*120) {m.tick(dt)}
                let player=m.frame.players[side]
                precondition(player.hp==h.maxHP && player.immune && m.snapshot.valid)
                m.tick(dt);precondition(!m.frame.players[side].immune && m.frame.players[side].buff[10]>0)
            }
            let h=DuelHero(hero(0)),m=DuelMatch(h,h)
            m.frame.time=6;m.input(side,.cast(6))
            for _ in 0..<120 where !m.frame.players[side].immune {m.tick(dt)}
            precondition(m.frame.players[side].shieldTime==5 && m.snapshot.valid)
            for _ in 0..<600 {m.tick(dt)}
            precondition(!m.frame.players[side].immune)
        }
        print("PASS sword immunity: both PvP sides, wire, 5/10/20s protection, overlap and expiry")
    }
    static func vanish() {
        let blade=DuelHero(hero(0)),knife=DuelHero(hero(3))
        for side in [0,1] {
            let m=side==0 ? DuelMatch(knife,blade):DuelMatch(blade,knife)
            m.frame.time=6
            m.frame.players[1].x=m.frame.players[0].x+94
            m.input(side,.cast(2))
            precondition(m.frame.players[side].hidden && !m.frame.players[side].immune)
            precondition(m.frame.players[side].opacity(protection:1)==0.70)
            // No turning or locking onto the invisible player behind us.
            m.frame.players[1-side].face *= -1
            m.input(1-side,.cast(0))
            for _ in 0..<60 {m.tick(dt)}
            precondition(m.frame.players[side].hidden && m.frame.players[side].hp==knife.maxHP)
            m.frame.players[1-side].face *= -1
            m.input(1-side,.cast(0))
            for _ in 0..<60 {m.tick(dt)}
            let hit=m.frame.players[side]
            precondition(hit.hp<knife.maxHP && !hit.hidden && hit.cooldown[2]>0)
        }
        for attack in [0,6,9] {
            let m=DuelMatch(blade,knife)
            m.frame.time=6;m.input(1,.cast(2));m.input(1,.cast(3))
            let mana=m.frame.players[1].mp
            m.frame.players[1].mp=0;m.input(1,.cast(6))
            precondition(m.frame.players[1].hidden && m.frame.players[1].buff[3]>0)
            m.frame.players[1].mp=mana
            m.input(1,attack==0 ? .controls(0,true):.cast(attack))
            precondition(!m.frame.players[1].hidden && m.frame.players[1].cooldown[2]==15)
            precondition(m.frame.players[1].swings==1 && m.frame.players[1].buff[3]>0)
        }
        let room=DuelRoom(hero(3)){_ in},copy=DuelMatch(blade,knife),host=DuelMatch(blade,knife)
        room.side=1;room.match=copy;room.page = .playing;host.frame.time=6
        room.receive(.state(host.snapshot));room.control(.cast(2))
        precondition(room.display(copy).players[1].hidden && !copy.frame.players[1].hidden)
        host.accept(1,.cast(2));room.control(.controls(0,true))
        room.receive(.state(host.snapshot))
        precondition(!room.display(copy).players[1].hidden && copy.frame.players[1].hidden)
        host.accept(2,.controls(0,true));room.receive(.state(host.snapshot))
        precondition(!room.display(copy).players[1].hidden && !copy.frame.players[1].hidden)
        print("PASS PvP Vanish on both sides, misses, hits, skill rejection and predicted reveal")
    }
    static func playback() {
        let player=DuelHero(hero(0))
        for fps in [60,120] {
            let room=DuelRoom(hero(0)),match=DuelMatch(player,player)
            room.page = .playing;room.side=1;room.match=match
            var prior:DuelFrame?,pending=[DuelFrame]()
            let dt=1.0/Double(fps)
            for tick in 0...fps*3 {
                let t=Double(tick)*dt
                if tick%(fps/30)==0 {
                    var frame=match.frame
                    frame.time=t
                    frame.players[1].x=900+240*t;frame.players[1].y=50+80*t
                    frame.players[1].scroll=300+180*t
                    frame.players[0].x=1800-120*t
                    frame.players[1].swing=max(0,0.39-t)
                    frame.effects=[DuelEffect(side:1,id:1,x:900,y:50,targetX:1020,targetY:50,dir:1,age:t.truncatingRemainder(dividingBy:1))]
                    pending.append(frame)
                    // Delay alternate packets and then deliver a pair together.
                    if (tick/(fps/30))%3 != 1 {
                        for frame in pending {room.receive(.state(frame))}
                        pending.removeAll()
                    }
                }
                room.tick(dt)
                let value=room.display(match)
                if t>0.20,let prior {
                    let step=value.time-prior.time
                    precondition((0.94*dt...1.06*dt).contains(step))
                    precondition(abs(room.position(1).x-900-240*value.time)<1e-6)
                    precondition(abs(room.position(1).y-50-80*value.time)<1e-6)
                    precondition(abs(room.position(0).x-1800+120*value.time)<1e-6)
                    precondition(abs(room.viewLeft-300-180*value.time)<1e-6)
                    precondition(abs(value.players[1].swing-max(0,0.39-value.time))<1e-6)
                    if value.time.truncatingRemainder(dividingBy:1)>0.05 {
                        precondition(abs(value.effects[0].age-value.time.truncatingRemainder(dividingBy:1))<1e-6)
                    }
                    precondition(value.time<=match.frame.time && t-value.time<0.15)
                }
                prior=value
            }
            var jump=match.frame
            let start=jump.players[1].x
            jump.players[1].x+=756;jump.time+=1.0/30
            room.receive(.state(jump))
            for _ in 0..<fps/4 {
                room.tick(dt)
                let x=room.position(1).x
                precondition(x<=start+1e-6 || x==start+756)
            }
            precondition(room.position(1).x==start+756)
            jump.time+=1;jump.players[1].x+=10;room.receive(.state(jump))
            room.tick(dt);precondition(room.position(1).x==jump.players[1].x)
            jump.time+=dt;jump.players[1].hp=0;room.receive(.state(jump))
            precondition(room.display(match).winner==0)
            room.reset();precondition(room.position(1).x==0)
        }
        print("PASS paired 30 Hz snapshots, smooth 60/120 Hz guest, camera, teleport, resync, results")
    }
    static func artwork() {
        for job in 0...3 {
            let model=hero(job),player=DuelHero(model)
            for id in [0,1,2,3,6,7,9,10,Skill.teleport,Skill.seeker] {
                let skill=player.skill(id)
                var event=DuelEffect(side:0,id:id,x:80,y:0,targetX:220,targetY:0,dir:1)
                if !skill.buff && !Skill.card(id) {
                    for progress in [0.21,0.45,0.65,0.90] {
                        event.age=progress*skill.swingTime
                        var motion=HeroMotion()
                        event.motion(player,1,&motion)
                        let double=job==3 && id==1
                        let phase=double ? (2*progress).truncatingRemainder(dividingBy:1):progress
                        precondition(abs(motion.attack!-phase)<1e-6)
                        precondition((motion.doubleCutProgress != nil)==double)
                        if job==2 {precondition(motion.style == .shoot)}
                        if double {precondition(motion.style==(progress>=0.5 ? .farCut:.nearCut))}
                    }
                }
                if skill.spell != nil {continue}
                let effects=Effect.castEffects(model,skill,event.style(skill),Joint(80,0),1,target:Joint(220,50))
                if id==0 && (job==1 || job==2) {
                    let shot=ShotArt(model,HeroMotion(attack:AttackStyle.contact,style:event.style(skill)),
                                     Joint(80,0),1,-1,Joint(220,50)).projectile(0)
                    let fx=effects.first!
                    precondition(fx.kind==shot.kind && fx.size==shot.size && fx.life==shot.life)
                    precondition(fx.x==shot.x && fx.y==shot.y && fx.vx==shot.vx && fx.vy==shot.vy)
                }
                if id==1 && job==3 {precondition(effects.filter{$0.kind == .wave}.count==2)}
                if id==1 && job==2 {precondition(effects.filter{$0.kind == .arrow}.count==3)}
                if id==Skill.seeker {precondition(effects.map{$0.kind}==[.seal,.scan])}
            }
        }
        print("PASS all four jobs, strike phases, dagger hands, three-arrow spread and field projectiles")
    }
    static func cadence() {
        let p=hero(0),rival=hero(3)
        for width in [1067.0,1300,1440] {
            let room=DuelRoom(p),m=DuelMatch(DuelHero(p),DuelHero(rival))
            room.page = .playing;room.match=m
            room.tick(dt,width:width)
            m.frame.time=0
            m.input(0,.controls(1,false));m.input(1,.controls(-1,false))
            for _ in 0..<120 {room.tick(dt,width:width)}
            for (model,gait) in zip([p,rival],room.gaits) {
                let distance=model.speed*0.56*1.4*width/DuelMatch.viewWidth
                let cycles=min(distance/(DuelRoom.heroHeight*Gait.heroStride),Gait.maxCyclesPerSecond)
                precondition(abs(gait.phase-cycles.truncatingRemainder(dividingBy:1))<1e-6)
                precondition(abs(cycles*gait.cycle*DuelRoom.heroHeight-distance)<1e-6)
            }
            let phases=room.gaits.map(\.phase)
            m.input(0,.dash);m.input(1,.jump)
            for _ in 0..<6 {room.tick(dt,width:width)}
            precondition(room.gaits.map(\.phase)==phases)
        }
        print("Duel footfalls track visible distance on three viewport widths and pause in jumps and dashes.")
    }
    static func rules() {
        for job in 0...3 {
            let p=hero(job),player=DuelHero(p)
            precondition(player.valid && player.maxHP==p.maxHP*10)
            let walk=DuelMatch(player,player)
            walk.frame.time=6
            let origin=walk.frame.players[0].x
            walk.input(0,.controls(1,false))
            for _ in 0..<120 {walk.tick(dt)}
            precondition(player.speed==p.speed && abs(walk.frame.players[0].x-origin-p.walkSpeed)<0.001)
            for (id,cost) in [(1,3.0),(2,6.0),(3,6.0)] {
                var caster=player
                caster.ranks[id]=1;caster.slots=[0,id,-1,-1,-1]
                let m=DuelMatch(caster,player)
                m.frame.time=6
                m.frame.players[0].mp=cost-1
                m.input(0,.cast(id));precondition(m.frame.players[0].cooldown[id]==0)
                m.frame.players[0].mp=cost
                m.input(0,.cast(id));precondition(m.frame.players[0].mp==0 && m.frame.players[0].cooldown[id]>0)
            }
            var equipped=p
            equipped.worn=[Gear(slot:0,level:100,rarity:0,star:true,bossID:28,
                                upgrade:Upgrade(rank:20,star10:Affix(0,2),star20:Affix(1,10)))]
            let wire=try! JSONEncoder().encode(DuelHero(equipped))
            var remote=try! JSONDecoder().decode(DuelHero.self,from:wire)
            let visual=remote.model.worn[0]
            precondition(remote.valid && visual.bossID==28 && visual.starred && visual.weaponGlow == .crimsonFull)
            remote.weaponRank=21;precondition(!remote.valid)
            remote.weaponRank=nil;remote.weaponBoss=29;precondition(remote.valid)
            remote.weaponBoss=30;precondition(!remote.valid)
            for level in DuelDifficulty.allCases {
                let bot=DuelHero.bot(job,against:player)
                precondition(bot.valid && bot.level==p.level && bot.job==job)
                let m=DuelMatch(player,bot,bot:level)
                let spawn=m.frame.players.map(\.x)
                for n in 0..<600 {
                    m.input(0,.controls(1,true));m.input(1,.cast(9));m.input(0,.jump)
                    precondition(!m.fighting && !m.frame.protected && m.frame.time<0 && m.frame.players.map(\.x)==spawn)
                    precondition(m.frame.players[0].hp==player.maxHP && m.frame.players[1].hp==bot.health*10)
                    if n%120==0 {precondition(Int(ceil(-m.frame.time-1e-7))==5-n/120)}
                    m.tick(dt)
                }
                precondition(m.frame.time==0 && m.fighting && m.frame.players[0].y==0 && m.frame.effects.isEmpty)
                for tick in 0..<120*160 {
                    if tick<600 {
                        precondition(m.frame.protected && m.frame.players[0].hp==player.maxHP && m.frame.players[1].hp==bot.maxHP)
                    } else {precondition(!m.frame.protected)}
                    m.tick(dt)
                    if tick%120==0 {precondition(m.frame.valid)}
                    if m.frame.winner != nil {break}
                }
                precondition(m.frame.winner==1,"inactive player should lose to \(job) \(level)")
                let end=m.frame.time
                m.input(0,.cast(9));m.tick(dt);precondition(end==m.frame.time)
            }
            let m=DuelMatch(player,DuelHero(hero(3)))
            m.frame.time=0;m.frame.players[1].x=m.frame.players[0].x+105
            m.input(0,.cast(3))
            precondition(m.frame.players[0].buff[3]==120 && m.frame.players[0].cooldown[3]==60)
            m.input(1,.cast(2))
            precondition(m.frame.players[1].buff[2]==10 && m.frame.players[1].cooldown[2]==15)
            m.input(0,.cast(9))
            for _ in 0..<1200 {m.tick(dt)}
            precondition(m.frame.players[1].hp==m.heroes[1].maxHP && !m.frame.players[1].hidden)
            m.input(0,.controls(0,true))
            for _ in 0..<120 {m.tick(dt)}
            precondition(m.frame.players[1].hp<m.heroes[1].maxHP)
            m.input(0,.controls(0,false));m.input(0,.jump)
            for _ in 0..<24 {m.tick(dt)}
            precondition(m.frame.players[0].y>0)
            m.input(0,.dash);precondition(m.frame.players[0].immune)
        }
        print("PASS all classes, bot tiers, 5s gate, HP x10, buffs, movement, knockout")
    }
    static func arena() {
        let archer=DuelHero(hero(2)),warrior=DuelHero(hero(0))
        precondition(DuelMatch.width==3240 && DuelMatch.viewWidth==1080)
        let end=DuelMatch.width-DuelMatch.viewWidth
        for x in stride(from:0.0,through:DuelMatch.width,by:1) {
            let left=DuelMatch.viewLeft(at:x)
            precondition((0...end).contains(left) && (left...left+DuelMatch.viewWidth).contains(x))
            if x<=350 {precondition(left==0)}
            if x>=DuelMatch.width-350 {precondition(left==end)}
        }
        let walkSpeed=warrior.speed*Gait.walkScale
        let spawn=DuelMatch(warrior,warrior).frame.players
        let secondsToWall=ceil((DuelMatch.width-56-spawn[0].x)/walkSpeed)
        for fps in [30,60,120] {
            let walk=DuelMatch(warrior,warrior)
            walk.frame.time=6
            walk.input(0,.controls(-1,false));walk.input(1,.controls(1,false))
            for _ in 0..<(fps*Int(secondsToWall)) {
                walk.tick(1/Double(fps))
                for s in walk.frame.players {
                    precondition((0...end).contains(s.viewLeft) && DuelMatch.inView(s.x,left:s.viewLeft))
                    if s.x<180 {precondition(s.viewLeft<0.5)}
                    if s.x>DuelMatch.width-180 {precondition(s.viewLeft>end-0.5)}
                }
            }
        }
        let m=DuelMatch(archer,archer)
        m.tick(5)
        precondition(m.frame.time==0 && m.fighting && m.frame.protected)
        let alpha=m.frame.protectionOpacity(reduced:false)
        m.input(0,.cast(2));m.input(1,.cast(2))
        for _ in 0..<30 {m.tick(dt)}
        precondition(m.frame.protectionOpacity(reduced:false)<alpha)
        precondition(m.frame.protectionOpacity(reduced:true)==0.72)
        for side in 0...1 {m.input(side,.controls(0,true))}
        for _ in 30..<599 {m.tick(dt)}
        precondition(m.frame.protected && m.frame.players.allSatisfy{
            $0.hp==archer.maxHP && $0.swings>1 && $0.root==0 && $0.flinch==0
        })
        m.tick(dt)
        precondition(!m.frame.protected && m.frame.protectionOpacity(reduced:false)==1)
        for _ in 0..<90 {m.tick(dt)}
        precondition(m.frame.players.allSatisfy{$0.hp<archer.maxHP})

        // A normal walk must never move the other player, even against a wall.
        for side in 0...1 {
            let walk=DuelMatch(warrior,warrior)
            walk.frame.time=6
            let dir=side==0 ? 1:-1
            let stationary=walk.frame.players[1-side].x
            walk.input(side,.controls(dir,false))
            for _ in 0..<Int(secondsToWall/dt) {
                walk.tick(dt)
                precondition(walk.frame.players[1-side].x==stationary && walk.frame.valid)
            }
            let wall=side==0 ? DuelMatch.width-56:56
            precondition(walk.frame.players[side].x==wall)
            walk.input(1-side,.controls(dir,false))
            for _ in 0..<Int(secondsToWall/dt) {walk.tick(dt)}
            precondition(walk.frame.players.allSatisfy{$0.x==wall})
            walk.input(side,.controls(-dir,false))
            for _ in 0..<100 {walk.tick(dt)}
            precondition(walk.frame.players[1-side].x==wall && walk.frame.players[side].x != wall)
        }
        let cross=DuelMatch(warrior,warrior)
        cross.frame.time=0
        cross.input(0,.controls(1,false));cross.input(1,.controls(-1,false))
        let gap=cross.frame.players[1].x-cross.frame.players[0].x
        for _ in 0...Int(gap/(2*walkSpeed*dt)) {cross.tick(dt)}
        precondition(cross.frame.players[0].x>cross.frame.players[1].x)

        // No map-wide ultimate or triple teleport when only the map grows.
        for job in 0...3 {
            for id in [6,9] {
                let fight=DuelMatch(DuelHero(hero(job)),warrior)
                fight.frame.time=6
                fight.frame.players[0].x=56;fight.frame.players[1].x=DuelMatch.width-56
                fight.input(0,.cast(id))
                precondition(fight.frame.players[0].cooldown[id]>0)
                for _ in 0..<160 {fight.tick(dt)}
                precondition(fight.frame.players[1].hp==warrior.maxHP)
            }
        }
        var tele=archer
        tele.ranks[Skill.teleport]=1;tele.slots[4]=Skill.teleport
        let move=DuelMatch(tele,warrior)
        move.frame.time=6
        let origin=move.frame.players[0].x
        move.input(0,.cast(Skill.teleport))
        precondition(move.frame.players[0].x==origin+756)
        move.frame.players[0].x=DuelMatch.width-56
        move.input(0,.controls(1,true))
        precondition(move.frame.effects.last!.targetX>DuelMatch.width && move.frame.valid)
        var invalid=move.frame
        invalid.players[0].x=DuelMatch.width+1
        precondition(!invalid.valid)
        print("PASS 3-screen arena, both blink and resist damage and root for 5s, crossing and walls, cast bounds")
    }
    static func platforms() {
        let warrior=DuelHero(hero(0))
        let tier=DuelMatch.tier
        precondition(DuelMatch.ledges.count==13)
        for ledge in DuelMatch.ledges {
            let m=DuelMatch(warrior,warrior)
            m.frame.time=0
            let base=DuelMatch.ledges.filter{$0.y<ledge.y && abs($0.x-ledge.x)<($0.w+ledge.w)/2}
                .max{$0.y<$1.y}
            let x=base.map{($0.x+ledge.x)/2} ?? ledge.x
            let y=base?.y ?? 0
            precondition(ledge.y-y==tier)
            m.frame.players[0].x=x;m.frame.players[0].y=y
            m.input(0,.jump)
            for _ in 0..<120 {m.tick(dt);precondition(m.frame.valid)}
            precondition(m.frame.players[0].y==ledge.y && m.frame.players[0].canDescend)
            m.input(0,.controls(1,false));m.input(0,.down)
            for _ in 0..<130 {
                m.tick(dt)
                precondition(m.frame.players[0].x==x)
                if m.frame.players[0].motion.grounded {break}
            }
            precondition(m.frame.players[0].y==y && m.frame.players[0].motion.grounded)
        }
        for side in 0...1 {
            let m=DuelMatch(warrior,warrior)
            m.tick(5)
            m.input(side,.jump)
            for _ in 0..<48 {m.tick(dt)}
            m.input(side,.jump)
            for _ in 0..<20 {m.tick(dt)}
            let velocity=m.frame.players[side].vy
            precondition(m.frame.players[side].y>210 && velocity>0 && m.frame.players[side].motion.jumps==0)
            m.input(side,.jump);m.tick(dt)
            precondition(m.frame.players[side].vy<velocity)
            for _ in 0..<110 {m.tick(dt);precondition(m.frame.valid)}
            precondition(m.frame.players[side].y==2*tier && m.frame.players[side].canDescend)
            m.input(side,.down)
            for _ in 0..<80 {m.tick(dt)}
            precondition(m.frame.players[side].y==tier && m.frame.players[side].canDescend)
            m.input(side,.jump);m.tick(dt)
            precondition(m.frame.players[side].vy>800)
        }
        // Walking and teleporting beyond a ledge both resume gravity. A
        // melee swing at ground level must not hit the fighter above it.
        var traveler=warrior
        traveler.ranks[Skill.teleport]=1;traveler.slots[4]=Skill.teleport
        for teleport in [false,true] {
            let m=DuelMatch(traveler,warrior)
            m.frame.time=6
            m.frame.players[0].x=1460;m.frame.players[0].y=tier
            m.frame.players[1].x=1550
            m.input(1,.cast(0))
            for _ in 0..<40 {m.tick(dt)}
            precondition(m.frame.players[0].hp==traveler.maxHP)
            if teleport {m.input(0,.cast(Skill.teleport))}
            else {m.input(0,.controls(1,false))}
            // Allow enough time to walk off the edge, then test gravity
            // while the fighter is still in the air.
            let ledge=DuelMatch.ledges.first{$0.y==tier && $0.supports(1460)}!
            let edge=ledge.x+ledge.w/2
            let walkSpeed=traveler.speed*Gait.walkScale
            let frames=teleport ? 42:Int(ceil((edge-1460)/(walkSpeed*dt)))+2
            for _ in 0..<frames {m.tick(dt)}
            precondition(!m.frame.players[0].motion.grounded && m.frame.players[0].y<tier)
            for _ in 0..<80 {m.tick(dt)}
            precondition(m.frame.players[0].motion.grounded && m.frame.players[0].y==0)
        }
        for level in DuelDifficulty.allCases {
            let m=DuelMatch(warrior,warrior,bot:level)
            m.frame.time=0
            m.frame.players[0].x=810;m.frame.players[0].y=tier*3
            for _ in 0..<120*14 {
                m.tick(dt)
                if m.frame.players[1].motion.grounded && m.frame.players[1].y==tier*3 {break}
            }
            precondition(m.frame.players[1].motion.grounded && m.frame.players[1].y==tier*3,"bot ascent \(level)")
            m.frame.players[0].y=0
            for _ in 0..<120*7 {
                m.tick(dt)
                if m.frame.players[1].y==0 {break}
            }
            precondition(m.frame.players[1].y==0,"bot descent \(level)")
        }
        print("PASS all 13 ledges, vertical drops, double jumps, attempted third jump and all bot tiers climbing and dropping")
    }
    static func wire() throws {
        var p=hero(2)
        p.appearance.photo=UUID()
        let player=DuelHero(p)
        var stream=DuelStream()
        let data=try DuelStream.encode(.join(player))
        precondition(!String(decoding:data,as:UTF8.self).contains(p.appearance.photo!.uuidString))
        let empty=try stream.read(data.prefix(12))
        precondition(empty.isEmpty)
        let pair=try stream.read(data.dropFirst(12)+data)
        precondition(pair.count==2)
        guard case let .join(decoded)=pair[0] else {fatalError()}
        precondition(decoded.valid && decoded.model.appearance.photo==nil)
        do {_=try stream.read(Data(repeating:1,count:DuelStream.limit));fatalError()} catch DuelStream.Failure.oversized {}
        var bad=player;bad.slots[1]=Int.max;precondition(!bad.valid)
        // The real room state machine on both sides, including the actual wire
        // encoder, fragmented reads, ready gate, heartbeats and final result.
        var toHost=Data(),toGuest=Data()
        let host=DuelRoom(hero(0)){toGuest.append(try! DuelStream.encode($0))}
        let guest=DuelRoom(hero(2)){toHost.append(try! DuelStream.encode($0))}
        var hostResults=[PvPResult](),guestResults=[PvPResult]()
        host.finished={hostResults.append($0)}
        guest.finished={guestResults.append($0)}
        var hostSounds=[CombatSound](),guestSounds=[CombatSound]()
        var hostMoves=0,guestMoves=0
        host.cue={if case .combat(let sound)=$0 {hostSounds.append(sound)} else if $0 == .jump {hostMoves+=1}}
        guest.cue={if case .combat(let sound)=$0 {guestSounds.append(sound)} else if $0 == .jump {guestMoves+=1}}
        var clientStream=DuelStream(),serverStream=DuelStream()
        func flush() throws {
            if !toHost.isEmpty {
                let data=toHost;toHost.removeAll()
                for packet in try serverStream.read(data) {host.link.packet?(packet)}
            }
            if !toGuest.isEmpty {
                let data=toGuest;toGuest.removeAll()
                for fragment in [data.prefix(5),data.dropFirst(5)] {
                    for packet in try clientStream.read(fragment) {guest.link.packet?(packet)}
                }
            }
        }
        host.page = .host;guest.page = .connecting;guest.side=1
        host.link.connected?();guest.link.connected?();try flush()
        precondition(host.page == .approve && guest.page == .waiting && host.match==nil)
        host.command(.accept);try flush();try flush()
        precondition(host.page == .playing && guest.page == .playing)
        var edge=host.match!.frame
        edge.players[1].x=DuelMatch.width-56
        edge.effects=[DuelEffect(side:1,id:0,x:edge.players[1].x,y:0,targetX:edge.players[1].x+580,targetY:0,dir:1)]
        toGuest.append(try DuelStream.encode(.state(edge)))
        try flush()
        precondition(guest.match?.frame.players[1].x==DuelMatch.width-56)
        toGuest.append(try DuelStream.encode(.state(host.match!.frame)))
        try flush()
        guest.control(.controls(-1,true))
        precondition(toHost.isEmpty)
        for step in 0..<120*110 {
            if step==610 || step==658 {guest.control(.jump)}
            if step==820 {
                precondition(guest.match!.frame.players[1].y==2*DuelMatch.tier)
                guest.control(.down)
            }
            if step==885 {
                precondition(guest.match!.frame.players[1].y==DuelMatch.tier)
                guest.control(.down)
            }
            // Walk both players toward each other so they cross before
            // spawn protection ends at the new, slower walking speed.
            if step==950 {host.control(.controls(1,false));guest.control(.controls(-1,true))}
            if step==1120 {host.control(.controls(0,false));guest.control(.controls(0,true))}
            host.tick(dt);guest.tick(dt);try flush()
            if step==1150 {
                precondition(host.match!.frame.protected && guest.match!.frame.protected)
                precondition(guest.match!.frame.players[1].x<guest.match!.frame.players[0].x)
                precondition(guest.match!.frame.players[0].hp==host.local.maxHP)
            }
            if host.match?.frame.winner != nil {break}
        }
        guard let h=host.match,let g=guest.match else {fatalError("Disconnected during duel")}
        precondition(h.frame.winner==1 && g.frame.winner==1)
        guest.receive(.state(h.frame));host.tick(dt)
        precondition(hostResults==[.loss] && guestResults==[.win])
        precondition(hostSounds.contains(.miss) && hostSounds.contains(.impact))
        precondition(guestSounds==hostSounds && hostMoves==2 && guestMoves==hostMoves)
        for i in 0...1 {
            precondition(g.frame.players[i].hp==h.frame.players[i].hp && g.frame.players[i].x==h.frame.players[i].x)
        }
        host.link.failed?();precondition(host.match?.frame.winner==1)
        host.reset(.host);host.receive(.state(g.frame));precondition(host.page == .lost)
        guest.reset(.connecting);guest.tick(11);precondition(guest.page == .lost)
        print("PASS host/guest handshake, guest controls, frame sync, disconnection and validation")
    }
    static func network(camp:Bool=false) throws {
        // Exercise actual TCP framing and input delivery without a second device.
        let listener=try NWListener(using:DuelLink.parameters)
        let host=DuelRoom(hero(0)),guest=DuelRoom(hero(2))
        if camp {
            let id=UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:"")
            host.pair(CampTicket(id:id,name:guest.local.name,job:guest.local.job),hosting:true,network:false)
            guest.pair(CampTicket(id:id,name:host.local.name,job:host.local.job),hosting:false,network:false)
        } else {host.page = .host;guest.page = .connecting;guest.side=1}
        defer {listener.cancel();host.reset();guest.reset()}
        listener.newConnectionHandler={host.link.connect($0)}
        listener.stateUpdateHandler={state in
            if case .ready=state,let port=listener.port {
                guest.link.connect(NWConnection(host:"127.0.0.1",port:port,using:DuelLink.parameters))
            }
            if case .failed(let error)=state {print("Loopback failed \(error)")}
        }
        listener.start(queue:.main)
        func waitFor(_ condition:()->Bool) {
            let until=Date().addingTimeInterval(4)
            while !condition() && Date()<until {RunLoop.main.run(until:Date().addingTimeInterval(0.01))}
            precondition(condition(),"Network step failed \(host.page) / \(guest.page)")
        }
        if !camp {
            waitFor{host.page == .approve}
            host.command(.accept)
        }
        waitFor{host.page == .playing && guest.page == .playing}
        for _ in 0..<600 {host.tick(dt)}
        waitFor{guest.match!.fighting}
        let startX=host.match!.frame.players[1].x
        guest.control(.controls(-1,true))
        waitFor{host.tick(dt);return host.match!.frame.players[1].x<startX}
        guest.control(.controls(0,true))
        // Give the network run loop a chance to deliver the stop command
        // before advancing several seconds of virtual time in a tight loop.
        let walkingX=host.match!.frame.players[1].x
        waitFor{
            let last=host.match!.frame.players[1].x
            host.tick(dt)
            return host.match!.frame.players[1].x==last
        }
        precondition(abs(host.match!.frame.players[1].x-walkingX)<100)
        for _ in 0..<500 {host.tick(dt)}
        waitFor{guest.match!.frame.time>3}
        precondition(guest.match!.frame.protected && guest.match!.frame.players[0].hp==host.local.maxHP)
        for _ in 0..<200 {host.tick(dt)}
        waitFor{guest.match!.frame.players[0].hp<host.local.maxHP}
        host.reset()
        waitFor{guest.page == .lost}
        print("PASS physical TCP loopback, two endpoints and disconnect, camp=\(camp)")
    }
    static func presentation(_ game:Game) throws {
        let previous=game.duel,profile=game.b.p
        defer {game.duel=previous;game.b.p=profile;game.draw=nil}
        var lumi=hero(1);lumi.nickname="Lumi"
        lumi.looks=Wardrobe(owned:[0,1,2],wearing:[0,1,2])
        let room=DuelRoom(lumi)
        game.b.p=lumi
        game.duel=room;room.page = .playing
        for (job,id) in [(0,0),(3,0),(1,0),(2,0),(0,2)] {
            var rival=hero(job);rival.nickname="Cleo"
            let m=DuelMatch(DuelHero(lumi),DuelHero(rival))
            room.models=[lumi,rival];room.match=m
            m.frame.time=6;m.frame.players[0].x=230;m.frame.players[1].x=340
            for side in 0...1 {m.frame.players[side].scroll=nil}
            m.input(1,.cast(id))
            for _ in 0..<90 {
                m.tick(dt)
                if m.frame.effects.contains(where:{$0.id<0}) {break}
            }
            var stream=DuelStream()
            guard case .state(let frame)=try stream.read(DuelStream.encode(.state(m.frame))).first,
                  let hit=frame.effects.last,hit.id<0,hit.amount>0 else {fatalError("No damage")}
            precondition(frame.valid && frame.players[1].swing>0 && frame.players[0].flinch>0)
            m.frame=frame
            var burst=false,number=false,projectile=false,seal=false,columns=false
            game.draw={ink,_,r,_,_,_,_ in
                switch ink {
                case .flare("haze",let color) where color==rival.hero.hue &&
                    abs(r.width-(hit.critical ? 157.0:101.0)*1.18)<0.001:burst=true
                case .flare("sigil",let color) where color==rival.hero.hue:seal=true
                case .flare("sigil",0xffd045):columns=true
                case .flare("sun",let color) where color==rival.hero.hue && r.width==70:projectile=true
                case .shaft where abs(r.width-Bow.arrow*HeroPose.height/100)<0.001:projectile=true
                case .label(let text,_,_,_) where text==String(hit.amount)+(hit.critical ? "!":""):number=true
                default:break
                }
            }
            game.render()
            if job==1 || job==2 {
                let skill=rival.skill(id)
                let impact=skill.contactTime()+ShotArt.flight(skill.strikeID)
                precondition((impact...impact+dt).contains(m.frame.effects[0].age))
                // Inspect the actual mid-flight art before the projectile expires.
                m.frame.effects[0].age=skill.contactTime()+0.055
                game.render()
            }
            game.draw=nil
            precondition(number && burst && seal==(id>0) && columns==(id==2))
            precondition(projectile==(job==1 || job==2))
            if job==0 && id==0 {snapshot(game,"DuelBasic")}
        }
        let match=DuelMatch(DuelHero(lumi),DuelHero(room.models[1]))
        match.frame.time=6;room.match=match
        for side in 0...1 {match.frame.players[side].scroll=nil}
        for side in 0...1 {
            room.side=side
            game.b.p=room.models[side]
            var lastSky:CGRect?
            for distance in [320.0,190,56] {
                let x=side==0 ? distance:DuelMatch.width-distance
                match.frame.players[side].x=x
                match.frame.players[1-side].x=x+(side==0 ? 288:-288)
                var skies=[CGRect](),localX=0.0
                game.draw={ink,_,r,_,_,_,_ in
                    if ink == .art("colosseum") {skies.append(r)}
                    if ink == .flare("ring",side==0 ? 0xff7772:0x66e5ff) && r.width==148 {localX=r.midX}
                    precondition(!(r.width==3 && r.height==600))
                    precondition(ink != .panel(4,4,0,0x140f2d,0x140f2d,-1))
                }
                game.render();game.draw=nil
                precondition(skies.count==1 && skies[0].minX<=0 && skies[0].maxX>=game.w)
                if let lastSky {precondition(skies[0]==lastSky)}
                lastSky=skies[0]
                let margin=distance*game.w/DuelMatch.viewWidth
                precondition(abs(localX-(side==0 ? margin:game.w-margin))<0.001)
                if distance==56 {snapshot(game,side==0 ? "DuelLeft":"DuelRight")}
            }
        }
        print("PASS bounded views, continuous backdrop on both sides, basic attacks, projectiles and skill flashes")
    }
    static func vanishArt(_ game:Game) {
        let previous=game.duel,profile=game.b.p
        defer {game.duel=previous;game.b.p=profile;game.draw=nil}
        let knife=hero(3),blade=hero(0)
        let room=DuelRoom(knife),m=DuelMatch(DuelHero(blade),DuelHero(knife))
        room.models=[blade,knife];room.page = .playing;room.match=m
        game.duel=room;m.frame.time=6;m.input(1,.cast(2))
        for side in 0...1 {
            game.b.p=room.models[side];room.side=side
            var alpha=[Double]()
            game.draw={ink,_,_,_,value,_,_ in
                if ink == .art(Regalia(knife).torso) {alpha.append(value)}
            }
            game.render();game.draw=nil
            precondition(side==0 ? alpha.isEmpty:alpha==[0.70])
        }
        print("PASS hidden rival has no rig or buff echo and owner renders at 70%")
    }
    static func ui() throws {
        let key="DuelTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var p=hero(0);p.nickname="Roux"
        p.looks=Wardrobe(owned:[0,1,2],wearing:[0,1,2])
        saves.write(p)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        snapshot(game,"AstraWorld")
        game.play(0)
        try presentation(game)
        vanishArt(game)
        let field=game.b
        field.hp-=12
        let hp=field.hp,age=field.age,coins=field.p.coins
        func press(_ a:Action) {
            game.render()
            guard let button=game.buttons.first(where:{$0.action==a}) else {fatalError("Missing \(a)")}
            game.touch(91,CGPoint(x:button.bounds.midX,y:button.bounds.midY),true)
        }
        func tap(_ a:Action) {press(a);game.touch(91,nil)}
        let controls:[Action]=[.joystick,.jump,.evade,.hit,.skill(0),.skill(1),.skill(2),.skill(3)]
        func bounds()->[CGRect] {
            controls.map{ action in game.buttons.first{$0.action==action}!.bounds }
        }
        func shortcut(_ action:Action)->CGRect {
            let hits=game.buttons.filter{$0.action==action}
            precondition(hits.count==1)
            let target=hits[0].bounds
            for button in game.buttons where button.action != action {
                precondition(!target.intersects(button.bounds),"\(action) overlaps \(button.action)")
            }
            return target
        }
        for (width,inset,bottom) in [(1067.0,16.0,12.0),(1067,80,29),(1440,94,25),(1300,80,25)] {
            game.w=width;game.inset=inset;game.bottom=bottom
            game.draw={ink,_,_,_,_,_,_ in
                if case .label(let text,_,_,_)=ink {precondition(text.lowercased() != "pvp")}
            }
            game.render()
            game.draw=nil
            precondition(!game.buttons.contains{$0.action == .duel(.open)})
            tap(.menu(.more));game.render()
            let pvp=shortcut(.duel(.open)),guide=shortcut(.menu(.bestiary))
            let rank=shortcut(.menu(.ranking))
            precondition(rank.midY==pvp.midY && rank.maxX<pvp.minX)
            precondition(pvp.size==guide.size && pvp.midY==guide.midY && (0...10).contains(guide.minX-pvp.maxX))
            tap(.resume);game.render()
            let auto=shortcut(.toggleHunt),stick=shortcut(.joystick)
            precondition(auto.minY>stick.maxY && auto.maxY<shortcut(.menu(.quests)).minY)
            precondition(auto.minX>=game.inset && stick.maxX<game.mid && stick.width==stick.height)
            let hit=shortcut(.hit),jump=shortcut(.jump),evade=shortcut(.evade)
            precondition(hit.size==jump.size && hit.midY==jump.midY && hit.width==110)
            precondition((0...16).contains(jump.minX-hit.maxX) && jump.maxX<=game.right)
            precondition(hit.minY>=bottom && hit.minY<bottom+20)
            precondition(jump.midX==game.right-62 && hit.midX==jump.midX-120)
            precondition(evade.midY==hit.midY && evade.maxX<hit.minX && evade.minX>game.mid+104)
            let hp=shortcut(.drink(0)),mp=shortcut(.drink(1))
            let skills=(0..<4).map{shortcut(.skill($0))}
            precondition(hp.maxX<mp.minX && hp.midY==mp.midY && mp.maxX<=game.right)
            precondition(hp.midX==skills[2].midX && mp.midX==skills[3].midX && mp.midX>jump.midX)
            precondition(skills[0].midX==evade.midX && skills[0].minY>hit.maxY && skills[0].maxY<hp.minY)
            let spacing=skills[1].midX-skills[0].midX
            precondition(spacing>skills[0].width)
            for (i,skill) in skills.enumerated() {
                precondition(skill.midY==skills[0].midY && skill.width==72 && skill.height==72)
                precondition(skill.midX==skills[0].midX+Double(i)*spacing)
            }
        }
        tap(.toggleHunt);precondition(field.hunter.enabled)
        tap(.toggleHunt);precondition(!field.hunter.enabled)
        snapshot(game,"DuelMain")
        let normal=bounds()
        game.w=1067;game.inset=16;game.bottom=12
        game.render()
        let narrow=bounds()
        game.w=1300;game.inset=80;game.bottom=25
        tap(.menu(.more));tap(.duel(.open))
        snapshot(game,"DuelLobby")
        tap(.duel(.bots));tap(.duel(.choose(1)));tap(.duel(.difficulty(.hard)))
        snapshot(game,"DuelBot")
        tap(.duel(.fight))
        let room=game.duel!,m=room.match!
        precondition(m.heroes[1].job==1 && m.bot == .hard)
        for _ in 0..<265 {game.simulate(dt)}
        snapshot(game,"DuelCount")
        precondition(!game.buttons.contains{controls.contains($0.action)})
        for _ in 0..<335 {game.simulate(dt)}
        let x=m.frame.players[0].x
        press(.skill(0));for _ in 0..<60 {game.simulate(dt)}
        precondition(game.heldSkill==2)
        game.touch(91,nil)
        precondition(m.frame.players[0].cooldown[2]==0)
        for _ in 0..<60 {game.simulate(dt)}
        snapshot(game,"DuelPlay")
        precondition(!game.buttons.contains{$0.action == .toggleHunt || $0.action == .duel(.open)})
        precondition(bounds()==normal && !game.buttons.contains{$0.action == .drink(0) || $0.action == .drink(1)})
        tap(.jump);for _ in 0..<48 {game.simulate(dt)}
        tap(.jump);for _ in 0..<120 {game.simulate(dt)}
        precondition(m.frame.players[0].y==2*DuelMatch.tier)
        snapshot(game,"DuelHigh")
        precondition(bounds()==normal)
        for expected in [DuelMatch.tier,0] {
            press(.joystick)
            game.touch(91,CGPoint(x:game.stickCenter.x,y:game.stickCenter.y-70))
            for _ in 0..<58 {game.simulate(dt)}
            game.touch(91,CGPoint(x:game.stickCenter.x+1,y:game.stickCenter.y-85))
            game.touch(91,nil)
            precondition(m.frame.players[0].motion.grounded && m.frame.players[0].y==expected)
        }
        press(.hit)
        precondition(m.frame.players[0].swings==1)
        for _ in 0..<66 {game.simulate(dt)}
        game.touch(91,nil)
        precondition(m.frame.players[0].swings>=2)
        press(.joystick)
        game.touch(91,CGPoint(x:game.stickCenter.x+130,y:game.stickCenter.y))
        for _ in 0..<37 {game.simulate(dt)}
        game.touch(91,nil)
        precondition(m.frame.players[0].x>x)
        for (n,id) in [2,3,6,9].enumerated() {
            tap(.skill(n))
            precondition(m.frame.players[0].cooldown[id]>0)
            for _ in 0..<45 {game.simulate(dt)}
        }
        snapshot(game,"DuelSpells")
        game.w=1067;game.inset=16;game.bottom=12
        snapshot(game,"DuelNarrow")
        precondition(bounds()==narrow)
        m.frame.players[0].x=56;m.frame.players[1].x=DuelMatch.width-56
        m.frame.players[0].scroll=nil
        m.frame.time=6;m.frame.effects.removeAll()
        snapshot(game,"DuelEdge")
        precondition(bounds()==narrow)
        tap(.duel(.exit));tap(.duel(.cancel))
        m.frame.players[1].hp=0
        snapshot(game,"DuelWon")
        tap(.duel(.fight));precondition(room.match!.frame.time == -5)
        tap(.duel(.exit));tap(.duel(.back));tap(.duel(.back))
        precondition(game.duel==nil && field===game.b && field.age==age && field.hp==hp && field.p.coins==coins)
        print("PASS lobby, class selection, controls, replay, snapshots, preserved campaign")
    }
    static func campAndClock() throws {
        let a=hero(0),b=hero(2),ha=DuelHero(a),hb=DuelHero(b)
        let id="123456781234567890abcdef12345678"
        let hostTicket=CampTicket(id:id,name:hb.name,job:hb.job)
        let guestTicket=CampTicket(id:id,name:ha.name,job:ha.job)
        precondition(DuelLink.campParameters.requiredInterfaceType == .wifi && !DuelLink.campParameters.includePeerToPeer)
        let fight=DuelMatch(ha,hb)
        for _ in 0..<600 {fight.tick(dt)}
        precondition(fight.frame.time==0 && fight.frame.timerText=="2:00")
        for _ in 0..<14399 {fight.tick(dt)}
        precondition(fight.frame.timerText=="0:01" && fight.frame.winner==nil)
        fight.frame.players[0].hp=81;fight.frame.players[1].hp=82
        fight.tick(dt);fight.tick(0.2)
        precondition(fight.frame.timerText=="0:00" && fight.frame.time==120 && fight.frame.winner==1)
        for tied in [true,false] {
            var toHost=[DuelPacket](),toGuest=[DuelPacket]()
            let host=DuelRoom(a){toGuest.append($0)},guest=DuelRoom(b){toHost.append($0)}
            host.pair(hostTicket,hosting:true,network:false);guest.pair(guestTicket,hosting:false,network:false)
            var stream=DuelStream()
            func pump() throws {
                while !toHost.isEmpty || !toGuest.isEmpty {
                    while !toHost.isEmpty {for packet in try stream.read(DuelStream.encode(toHost.removeFirst())) {host.receive(packet)}}
                    while !toGuest.isEmpty {for packet in try stream.read(DuelStream.encode(toGuest.removeFirst())) {guest.receive(packet)}}
                }
            }
            host.link.connected?();guest.link.connected?();try pump()
            precondition(host.page == .playing && guest.page == .playing)
            var results=[PvPResult]()
            host.finished={results.append($0)};guest.finished={results.append($0)}
            let match=host.match!
            match.frame.time=119.999
            match.frame.players[0].hp=10.3;match.frame.players[1].hp=tied ? 10.3:10.1
            host.tick(dt);try pump();host.tick(dt);try pump()
            precondition(match.frame.winner==(tied ? 2:0) && match.frame.winner==guest.match!.frame.winner)
            precondition(tied ? results.isEmpty:results == [.win,.loss])
            host.reset();guest.reset()
        }
        let reject=DuelRoom(a)
        for packet:DuelPacket in [.join(hb),.campJoin("wrong",hb),.campJoin(hostTicket.guestProof,ha)] {
            reject.pair(hostTicket,hosting:true,network:false);reject.receive(packet)
            precondition(reject.page == .lost && reject.match==nil)
        }
        print("PASS private camp pairing, ticket and hero validation, 120s HP decision, unscored timeout draw")
    }
    static func main() throws {
        setbuf(stdout,nil)
        if CommandLine.arguments.contains("--network") {try network();try network(camp:true);return}
        try swordProtection();try campAndClock();try prediction();vanish();playback();artwork();cadence();rules();arena();platforms();try wire();try ui()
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
