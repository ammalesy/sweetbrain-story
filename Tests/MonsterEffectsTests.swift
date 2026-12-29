import Foundation
import CoreGraphics

@main struct MonsterEffectsTests {
    static func main() {
        let key="Astra.MonsterFX."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(db))
        var hero=Profile(job:0)
        hero.highest=50;hero.level=100;hero.unlockedClass=3;hero.lessons=LessonRecord(muted:true)
        let b=Battle(hero,seed:999)
        game.b=b
        var motifs=Set<MonsterArt>(),ids=Set<Int>(),wakes=0
        game.draw={key,_,r,turn,alpha,_,_ in
            precondition(r.midX.isFinite && r.midY.isFinite && r.width>0 && r.height>0)
            precondition(turn.isFinite && alpha>0 && alpha<=1)
            if case .monster(let motif)=key {motifs.insert(motif)}
            if case .wake(let motif)=key {wakes+=1;motifs.insert(motif)}
        }
        for stage in 1...50 {
            b.load(stage)
            for id in b.stage.pair {
                let art=MonsterArt(rawValue:id)!
                ids.insert(id)
                let texture=game.paint.fetch(.monster(art))
                precondition(texture===game.paint.fetch(.monster(art)))
                let wake=game.paint.fetch(.wake(art))
                precondition(wake===game.paint.fetch(.wake(art)))
            }
        }
        precondition(ids==Set(0..<25) && MonsterArt.allCases.count==ids.count)
        b.load(1);b.x=615;b.cam=0;b.inv=20;b.ledges=[]
        for id in Species.all.indices {
            let f=Foe(id,20,405,0,350)
            b.enemies=[f]
            for reduced in [false,true] {
                b.p.reduced=reduced
                let moves=f.boss ? Species.cycles[id-25]:[.bolt,.wave,.leap,.rush,.mine,.rain,.quake]
                for move in moves {
                    motifs.removeAll();wakes=0;b.effects=[];b.bullets=[]
                    f.pattern=move;f.duration=0;f.face=1;f.x=405;f.y=0
                    f.aimY=44;f.target=615;f.charge=1;f.cast=0.4
                    let original=b.seed
                    game.world()
                    precondition(motifs==(f.boss ? []:[MonsterArt(rawValue:id)!]))
                    motifs.removeAll();f.cast=0
                    b.fire(f,move)
                    if move == .leap || move == .rush {
                        let half=f.duration*0.5/(f.boss ? f.attackRate:1)
                        b.think(f,half)
                        precondition(f.duration>0)
                        game.world()
                        b.think(f,half)
                    }
                    if !f.boss && !move.closeRange {precondition(b.bullets.count==1)}
                    for i in b.bullets.indices {
                        precondition(b.bullets[i].motif==f.motif)
                        let elapsed=0.40
                        b.bullets[i].began=b.age-elapsed
                        let shot=b.bullets[i]
                        b.bullets[i].x+=shot.vx*elapsed
                        b.bullets[i].y+=shot.vy*elapsed
                    }
                    if !b.bullets.isEmpty {b.enemies=[]}
                    for i in b.effects.indices {b.effects[i].age=b.effects[i].life*0.4}
                    game.world()
                    precondition(motifs==(f.boss ? []:[MonsterArt(rawValue:id)!]),"Unexpected FX \(id) / \(move)")
                    if f.boss || reduced {precondition(wakes==0)}
                    else if move != .quake {precondition(wakes>0,"No trail for \(id) \(move)")}
                    precondition(b.seed==original)
                    b.enemies=[f]
                }
            }
        }
        print("PASS 50 maps, 25 distinct IDs, 7 field attacks, reduced effects, 5 original boss cycles and shots outliving casters")
        for blocked in [true,false] {
            b.load(1);b.p.reduced=false;b.enemies=[];b.inv=blocked ? 1:0
            let f=Foe(11,100,b.x,0,100)
            f.aimY=b.y+44;f.target=b.x
            b.fire(f,.mine)
            let hp=b.hp
            b.tick(1/120)
            let hits=b.effects.filter{$0.kind == .monsterImpact(.mame)}
            precondition(b.bullets.isEmpty && hits.count==(blocked ? 0:1) && (b.hp==hp)==blocked)
            for _ in 0..<45 {b.tick(1/120)}
            precondition(!b.effects.contains{$0.kind == .monsterImpact(.mame)})
        }
        b.load(1);b.inv=0
        let cat=Foe(0,1,b.x,0,0)
        b.enemies=[cat]
        b.tick(1/120)
        precondition(b.effects.contains{$0.kind == .monsterImpact(.mali)})
        b.load(1)
        precondition(b.effects.isEmpty)
        b.contactArt(Foe(25,20,b.x,0,0),b.x,b.y)
        precondition(b.effects.isEmpty)
        print("PASS invulnerable vs damaging contact, single impact and cleanup")
    }
}
