import Foundation

@main struct BossFieldTests {
    static func hero(_ map:Int,_ job:Int=0)->Profile {
        var p=Profile(job:job)
        p.stage=map;p.highest=map;p.level=100;p.recommend();p.secretPass=true
        p.lessons=LessonRecord(muted:true)
        return p
    }

    static func strike(_ f:Foe,_ amount:Int)->Strike {
        let roll=ImpactRoll(amount:amount,critical:false)
        return Strike(id:6,x:f.x,y:f.mid,direction:1,delay:0,factor:1,phase:0,
                      targets:[f],plan:[ObjectIdentifier(f):[roll]])
    }

    static func markers(_ g:Game)->[Double] {
        var crowns=[Double]()
        g.buttons.removeAll()
        g.draw={ink,_,r,_,_,_,_ in
            if ink == .glyph("crown.fill",0xff768b) {crowns.append(r.midX)}
        }
        g.hud();g.draw=nil
        return crowns
    }

    static func encounters(_ g:Game,_ saves:Saves) {
        var time=1000.0
        for map in [10,20,30,40,50] {
            var b=Battle(hero(map),seed:123,now:{time})
            g.b=b;b.save=saves.write
            let boss=b.enemies.first{$0.boss}!
            let spawn=boss.home
            precondition(b.p.valid && !boss.revealed && markers(g).isEmpty)
            b.x=boss.x-70;b.cam=FieldCamera.left(at:b.x,viewWidth:g.w,worldWidth:b.worldWidth)
            precondition(b.bossInView(boss) && markers(g).isEmpty)
            let trained=b.p
            b.p.level=1;b.p.attributes=[0,0,0,0]
            precondition(b.p.hitRate(boss.reference,level:boss.level)==0)
            b.resolve(strike(boss,100))
            precondition(!boss.revealed && boss.hp==boss.full && markers(g).isEmpty)
            b.p=trained
            b.resolve(strike(boss,177))
            precondition(boss.hp==boss.full-177 && boss.revealed && markers(g).count==1)
            let saved=Battle(saves.load(0)!,now:{time})
            precondition(saved.enemies.first{$0.boss}!.hp==boss.hp)
            boss.x+=37;boss.seq=3;boss.fleeWait=15;boss.cast=0.38;boss.charge=1.30
            b.load(map-1)
            time+=10000
            b.load(map)
            let resumed=b.enemies.first{$0.boss}!
            precondition(resumed.x==boss.x && resumed.hp==boss.hp && resumed.fleeWait==15)
            precondition(resumed.seq==3 && resumed.cast==0.38 && resumed.revealed)
            precondition(abs(markers(g)[0]-(g.mid-125+resumed.x/b.stage.width*250))<0.01)

            b.regularKills=13
            let hidden=b.secretEntrance!.foot
            precondition(b.revealedSecret==nil && !b.p.knowsSecret(map))
            precondition(b.gates.count==(map==50 ? 1:2) && b.gates.allSatisfy{$0.passage==nil})
            b.x=hidden.x+100;precondition(b.nearGate==nil)
            b.x=hidden.x;b.y=55;b.grounded=false;precondition(b.nearGate==nil)
            b.y=0;b.grounded=true
            precondition(b.nearGate?.passage == .entrance)
            let ordinary=Gear(slot:0,level:map,rarity:0)
            b.p.piles=[GearPile(x:100,y:0,items:[ordinary])]
            var sounds=[Cue]()
            b.audio={sounds.append($0)}
            g.act(.warp)
            precondition(sounds.filter{$0 == .event(.warp)}.count==1)
            precondition(b.inSecret && b.stage.id==map && b.stage.theme==Stage(map).theme)
            precondition(b.gates.count==1 && b.nearGate?.passage == .exit && b.secretEntrance==nil)
            precondition(b.ledges.isEmpty && b.enemies.count==11 && b.enemies.allSatisfy{$0.base==0})
            let extra=b.enemies.first{$0.boss}!
            precondition(extra.species==boss.species && extra.hp==extra.full && !extra.revealed)
            precondition(b.enemies.filter{!$0.boss}.count==10)
            for quarter in 0..<4 {
                precondition(b.enemies.contains{Int(4*$0.home/b.stage.width)==quarter})
            }
            precondition(b.nearbyQuestNPC==nil && b.p.piles.isEmpty && markers(g).isEmpty)
            let secret=Gear(slot:1,level:map,rarity:0)
            b.p.piles=[GearPile(x:200,y:0,items:[secret])]
            let mob=b.enemies.first!
            b.resolve(strike(mob,2000000))
            precondition(b.enemies.count==10 && b.regularKills==0 && !b.p.hasVisited(map+1))
            b.advanceSpawns(3.51)
            precondition(b.enemies.count==11 && Set(b.enemies.map(\.spawnID)).count==11 && b.p.valid)
            b.resolve(strike(extra,99))
            b=Battle(saves.load(0)!,now:{time});g.b=b;b.save=saves.write
            precondition(b.enemies.first{$0.boss}!.hp==extra.full-99)
            precondition(b.inSecret && b.p.piles[0].items[0].id==secret.id)
            b.screen = .defeat;g.act(.again)
            precondition(b.inSecret && b.ledges.isEmpty)
            g.act(.warp)
            precondition(saves.load(0)!.knowsSecret(map) && b.revealedSecret?.foot==hidden)
            precondition([10,20,30,40,50].filter{b.p.knowsSecret($0)}==[map])
            var glowing=false
            g.draw={key,_,_,_,_,_,_ in if key == .flare("sigil",0xffd32b){glowing=true}}
            g.world();g.draw=nil
            precondition(glowing)
            b.p.secretPass=false;precondition(b.revealedSecret==nil);b.p.secretPass=true
            precondition(!b.inSecret && b.x==hidden.x && !b.ledges.isEmpty && b.regularKills==13)
            precondition(!b.p.hasVisited(map+1) && saves.load(0)!.highest==map)
            precondition(b.p.piles[0].items[0].id==ordinary.id)
            let victim=b.enemies.first{$0.boss}!
            precondition(victim.hp==resumed.hp && victim.revealed && victim.x==resumed.x)
            let finish=strike(victim,Int(victim.full))
            b.resolve(finish);b.resolve(finish)
            precondition(b.bossDeadline==time+300 && b.killed==1 && b.waiting.isEmpty)
            precondition(markers(g).isEmpty && b.bossSlain)
            let dead=saves.load(0)!
            b.load(map-1);time+=299.99
            b=Battle(saves.load(0)!,now:{time});g.b=b;b.save=saves.write
            b.load(map);b.advanceSpawns(300)
            precondition(b.bossSlain && !b.enemies.contains{$0.boss})
            for _ in 0..<25 {b.recordKill(Foe(0,1,0,0,0))}
            precondition(!b.p.hasVisited(map+1) && b.p.finished==(map==50))
            time=b.bossDeadline!
            b.advanceSpawns(0);b.advanceSpawns(0)
            precondition(b.enemies.filter{$0.boss}.count==1 && b.bossDeadline==nil)
            let fresh=b.enemies.first{$0.boss}!
            precondition(fresh.home != spawn && fresh.hp==fresh.full && !fresh.revealed && markers(g).isEmpty)
            let reloaded=Battle(saves.load(0)!,now:{time})
            precondition(reloaded.enemies.first{$0.boss}!.home==fresh.home)
            let offline=Battle(dead,now:{time+400})
            precondition(offline.enemies.filter{$0.boss}.count==1 && offline.bossDeadline==nil)
        }
        print("PASS five bosses, hit vs MISS, markers, save/reload, 299.99/300 s, five hidden gates, flat respawns, return and separate gear piles")
    }

    static func targeting() {
        for job in 0..<4 {
            let b=Battle(hero(10,job))
            b.p.autoOptions.skills=false
            let far=b.enemies.first{$0.boss}!
            far.x=b.x+1200
            let a=Foe(0,10,b.x-62,0,0),c=Foe(0,10,b.x+29,0,0)
            a.spawnID=1;c.spawnID=2
            b.enemies=[far,a,c]
            b.toggleHunt();b.hunt(0.01);b.autoAttack()
            precondition(b.hunter.target===c && b.face==1 && b.queue.first?.x==c.x)
            c.hp=0;b.hunt(0.07)
            precondition(b.hunter.target===a)
            let fresh=Foe(0,10,b.x+24,0,0)
            fresh.spawnID=2;b.enemies.append(fresh)
            b.hunt(0.07)
            precondition(b.hunter.target===fresh)
            let above=Foe(0,10,b.x+10,150,0)
            b.enemies=[above,a,far]
            b.hunt(0.07)
            precondition(b.hunter.target===a)
            b.p.autoOptions.walk=false
            b.enemies.append(fresh);b.hunt(0.07)
            precondition(b.hunter.target===fresh && b.hunter.axis==0)
        }
        print("PASS AUTO nearest-first, respawned slots, elevation, all classes and manual walking")
    }

    static func separateMaps() throws {
        var time=2000.0
        let b=Battle(hero(50),now:{time})
        for map in [10,20,30,40,50] {
            b.load(map)
            let f=b.enemies.first{$0.boss}!
            b.resolve(strike(f,Int(f.full)))
            time+=45
        }
        let data=try JSONEncoder().encode(b.p)
        let restored=Battle(try JSONDecoder().decode(Profile.self,from:data),now:{time})
        for map in [50,40,30,20,10] {
            restored.load(map)
            precondition(restored.bossDeadline==2300+Double(map/10-1)*45)
        }
        let other=Battle(hero(10,1),now:{time})
        precondition(other.bossDeadline==nil)
        restored.x=restored.secretEntrance!.foot.x;restored.warp()
        time=2300;restored.advanceSpawns(0)
        precondition(restored.inSecret && restored.enemies.filter{$0.boss}.count==1)
        restored.warp()
        let survivor=restored.enemies.first{$0.boss}!
        survivor.hp=survivor.full/12;restored.tick(0.1)
        let destination=survivor.flight!.destination
        restored.load(20);precondition(restored.bossDeadline==2345)
        restored.load(10)
        let escaping=restored.enemies.first{$0.boss}!
        precondition(escaping.flight?.destination==destination && escaping.x==survivor.x)
        precondition(escaping.recoveryClock==survivor.recoveryClock && escaping.fleeWait==survivor.fleeWait)
        let q=Quest.byID[5]!
        precondition(restored.p.transact(q,at:q.giver))
        restored.x=restored.secretEntrance!.foot.x;restored.warp()
        precondition(restored.startRoute(q))
        restored.followQuest(restored.route!)
        precondition(!restored.inSecret && restored.route?.id==q.id)
        print("PASS independent deadlines, flight resume, off-map respawn, quest navigation through the normal exit")
    }

    static func previews(_ g:Game) {
        for id in 0..<30 {
            var text=[String]()
            g.draw={key,_,_,_,_,_,_ in
                if case .label(let s,_,_,_)=key {text.append(s)}
            }
            g.fullCard(id)
            let card=MonsterCard(id:id)
            precondition(text.contains(card.name) && text.contains(card.boss ? "BOSS":"MONSTER"))
            precondition(!text.contains{$0.hasPrefix("№") || $0.hasPrefix("MAP ") || ($0.contains("Lv.") && !$0.contains("Teleport") && !$0.contains("Seeker")) ||
                ["ยังไม่พบ","ใช้งานอยู่","สะสมแล้ว"].contains($0)})
            text=[]
            g.b.cardDrops=CardDrops();g.b.cardDrops.enqueue(id,true);g.dropShowcase()
            precondition(text.contains("ได้การ์ดใหม่"))
            g.draw=nil
        }
        print("PASS all 30 clean previews, preserved drop notices")
    }

    static func trustedTime() throws {
        var tick=0.0,requests=0
        let server=BossClock(signedIn:true,elapsed:{tick})
        server.request={requests+=1}
        server.accept(10_000,revision:1)
        let b=Battle(hero(10),server:server)
        let victim=b.enemies.first{$0.boss}!
        b.resolve(strike(victim,Int(victim.full)))
        guard case .defeated(_,let home,let id)=b.p.bossFields?[10],let id else {preconditionFailure()}
        // A forged client deadline and a local jump cannot skip server confirmation.
        b.p.bossFields?[10] = .defeated(until:1,previousHome:home,id:id)
        tick=5000
        for _ in 0..<100 {b.advanceSpawns(10)}
        precondition(requests==1 && b.bossDeadline==nil && !b.enemies.contains{$0.boss})
        let times=["0:10":BossTime(until:10601,id:id)]
        server.accept(10001,revision:2,times:times)
        b.load(9);b.load(10)
        tick+=6600
        b.advanceSpawns(1)
        precondition(b.bossDeadline==10601 && !b.enemies.contains{$0.boss})
        server.accept(99999,revision:1,times:times)
        server.accept(10600.99,revision:2,times:times)
        b.advanceSpawns(1)
        precondition(!b.enemies.contains{$0.boss})
        let saved=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(b.p))
        let again=Battle(saved,server:server)
        precondition(!again.enemies.contains{$0.boss})
        server.accept(10601,revision:2,times:times)
        again.advanceSpawns(0);again.advanceSpawns(0)
        precondition(again.enemies.filter{$0.boss}.count==1)
        let guest=BossClock(signedIn:false,elapsed:{tick})
        let offline=Battle(hero(20),server:guest)
        offline.resolve(strike(offline.enemies.first{$0.boss}!,2000000))
        offline.advanceSpawns(3600)
        precondition(!offline.enemies.contains{$0.boss})
        guest.accept(20000)
        offline.advanceSpawns(0)
        precondition(offline.bossDeadline==20300)
        guest.accept(20300);offline.advanceSpawns(0)
        precondition(offline.enemies.filter{$0.boss}.count==1)
        print("PASS trusted boss times, local clock jump, stale response, offline, guest and reload")
    }

    static func twoClocks() throws {
        let server=BossClock(signedIn:true,elapsed:{0})
        server.accept(1000,revision:1)
        let b=Battle(hero(50),server:server)
        let secret=SecretVisit(map:50,regularKills:25,bossSlain:false)
        func kill()->UUID {
            let f=b.enemies.first{$0.boss}!
            b.resolve(strike(f,Int(f.full)))
            guard case .defeated(_,_,let id)=b.fieldBoss,let id else {fatalError()}
            return id
        }
        b.load(50,secret:secret)
        let hidden=kill()
        precondition(!b.p.finished && b.bossDeadline==nil && b.enemies.count==10)
        var times=["secret:0:50":BossTime(until:1300,id:hidden)]
        server.accept(1050,revision:2,times:times)
        precondition(b.bossDeadline==1300)
        b.warp()
        precondition(!b.bossSlain && b.regularKills==25 && b.enemies.count==40)
        let normal=kill()
        precondition(b.p.finished && normal != hidden)
        times["0:50"]=BossTime(until:1350,id:normal)
        server.accept(1299.99,revision:3,times:times)
        b.load(50,secret:secret)
        let restored=Battle(try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(b.p)),server:server)
        precondition(restored.bossDeadline==1300 && restored.enemies.count==10)
        server.accept(1300,revision:3,times:times)
        restored.advanceSpawns(0);restored.advanceSpawns(0)
        precondition(restored.enemies.count==11 && restored.enemies.filter{$0.boss}.count==1)
        restored.load(50)
        precondition(restored.bossDeadline==1350 && !restored.enemies.contains{$0.boss})
        server.accept(1350,revision:4,times:times)
        restored.advanceSpawns(0)
        precondition(restored.enemies.count==40 && restored.enemies.filter{$0.boss}.count==1)
        print("PASS secret and ordinary bosses use independent server times, HP and map-50 objectives")
    }

    static func main() throws {
        try twoClocks()
        try trustedTime()
        setbuf(stdout,nil)
        let key="BossFieldTests."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let saves=Saves(db)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        targeting()
        encounters(game,saves)
        try separateMaps()
        previews(game)
    }
}
