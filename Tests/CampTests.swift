import Foundation
import CoreGraphics
import ImageIO

@main struct CampTests {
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

    static func checkRoutes(_ game:Game) {
        let b=game.b
        func tap(_ action:Action) {
            game.render()
            guard let hit=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action)")}
            game.touch(1,CGPoint(x:hit.bounds.midX,y:hit.bounds.midY),true);game.touch(1,nil)
        }
        b.travel(to:11,visitCamp:true)
        precondition(b.camp==nil && b.stage.id==1)
        tap(.menu(.atlas));tap(.zone(1));game.render()
        precondition(!game.buttons.contains{$0.action == .visitCamp || $0.action == .travel})
        tap(.resume)
        b.p.highest=50
        for n in [10,20,30,40] {
            for (origin,target) in [(n,n+1),(n+1,n)] {
                b.load(origin)
                let gate=b.gates.first{$0.to==target}!
                b.x=gate.foot.x;b.y=gate.foot.y;b.warp()
                precondition(b.camp?.zone==Stage(target).zone && b.enemies.isEmpty)
                let resume=Battle(game.saves.load(b.p.job)!)
                precondition(resume.camp?.visit==CampVisit(origin:origin,viaGate:true))
                let back=resume.gates.first{$0.to==origin}!
                resume.x=back.foot.x;resume.warp()
                precondition(resume.camp==nil && resume.stage.id==origin && resume.nearGate?.to==target)
                b.leaveCamp(to:origin+3)
                precondition(b.camp != nil)
                tap(.departCamp)
                precondition(b.camp==nil && b.nearGate?.to==origin && b.enemies.count>=60)
                precondition(game.saves.load(b.p.job)?.campVisit==nil)
            }
        }
        b.load(10);b.screen = .clear;game.act(.next)
        precondition(b.camp?.zone==1 && b.stage.id==11)
        tap(.departCamp)
        tap(.menu(.atlas));tap(.map(17));tap(.travel)
        precondition(b.camp==nil && b.stage.id==17)
        tap(.menu(.atlas));tap(.visitCamp)
        precondition(b.camp?.zone==1 && b.gates.count==1)
        tap(.menu(.atlas));tap(.zone(3));tap(.map(38));tap(.travel)
        precondition(b.camp?.zone==3 && b.stage.id==38)
        tap(.menu(.bag));tap(.resume)
        precondition(b.camp?.zone==3 && b.screen == .field)
        tap(.speak(0));precondition(b.camp?.speaking==0)
        tap(.speak(0));precondition(b.camp?.line==1)
        tap(.departCamp)
        precondition(b.camp==nil && b.stage.id==38 && b.p.highest==50)
        print("Locked routes, eight zone crossings, return after reload, map selection, next, replay, chat and exit passed")
    }

    static func checkTown(_ game:Game,_ city:CityCamp) {
        let b=game.b,step=city.ledges.map(\.y).min()!,z=city.zone
        let seed=b.seed,foot=city.people.map(\.foot)
        precondition(step-52>=TownSprite.height && step<185)
        precondition(city.people.filter{$0.sprite.animal}.count==2)
        precondition(city.people.count==7 && Set(city.ledges.map(\.y)).count==3)
        b.toggleHunt();b.cast(0);b.cast(Skill.teleport)
        let item=Gear(slot:0,level:1,rarity:0)
        b.p.piles=[GearPile(x:b.x,y:0,items:[item])]
        for _ in 0..<240 {b.tick(1.0/60)}
        precondition(b.enemies.isEmpty && b.invocations.isEmpty && b.queue.isEmpty && !b.hunter.enabled)
        precondition(b.hp==b.p.maxHP && b.seed==seed && b.p.piles.count==1)
        b.p.piles=[]
        precondition(city.people.indices.contains{abs(city.people[$0].foot.x-foot[$0].x)>10})
        for (i,npc) in city.people.enumerated() {
            precondition(npc.foot.y==0 || city.ledges.contains{$0.y==npc.foot.y && $0.supports(npc.foot.x)})
            b.x=npc.foot.x;b.y=npc.foot.y;game.act(.speak(i))
            precondition(city.speaking==i && city.line==0)
            game.act(.speak(i));precondition(city.line==1)
        }
        b.x=430;b.y=0;b.tick(0.02)
        precondition(city.speaking==nil)
        for l in city.ledges {
            let y=l.y-step
            let lower=city.ledges.first{$0.y==y && abs($0.x-l.x)<(l.w+$0.w)*0.5}
            precondition(y==0 || lower != nil,"No approach to \(z) at \(l.x)")
            if let start=lower {
                b.x=(max(start.x-start.w/2,l.x-l.w/2)+min(start.x+start.w/2,l.x+l.w/2))/2
            } else {b.x=l.x}
            b.y=y;b.vx=0;b.vy=0;b.grounded=true;b.jump()
            for _ in 0..<140 {b.tick(1.0/120);if b.grounded {break}}
            precondition(b.grounded && b.y==l.y && b.y-b.camY<180)
            b.descend()
            for _ in 0..<120 {b.tick(1.0/120);if b.grounded {break}}
            precondition(b.grounded && b.y==y)
        }
        b.x=430;b.y=0;b.grounded=true;b.jump()
        for _ in 0..<40 {b.tick(1.0/120)}
        b.jump();b.tick(1.0/120)
        precondition(b.vy>800)
        for _ in 0..<240 {b.tick(1.0/120)}
        b.right=true
        for _ in 0..<2200 {b.tick(1.0/120);if b.nearGate != nil {break}}
        precondition(b.nearGate?.to==b.stage.id && b.y==0)
        b.release();b.vx=0
        b.p.reduced=true
        let still=city.people.map{$0.foot.x}
        for _ in 0..<120 {b.tick(1.0/60)}
        precondition(still==city.people.map{$0.foot.x})
        b.p.reduced=false
        for language in Language.allCases {
            game.act(.menu(.pause));game.act(.language(language));game.act(.resume)
            precondition(game.language==language && b.screen == .field)
            for role in 0...7 {
                let key=TownSprite(zone:z,role:role).nameKey
                precondition(!game.tr(key).isEmpty && game.tr(key) != key)
            }
            for key in ["camp.name.\(z)"]+city.people.indices.flatMap({["camp.chat.\(z).\($0)","camp.tip.\($0)"]}) {
                precondition(game.tr(key) != key)
            }
            for width in [1067.0,1300,1440] {
                game.w=width;game.render()
                for (i,button) in game.buttons.enumerated() {
                    let r=button.bounds
                    precondition(r.minX>=0 && r.minY>=0 && r.maxX<=width && r.maxY<=600)
                    for other in game.buttons.dropFirst(i+1) {
                        let overlap=r.intersection(other.bounds)
                        precondition(overlap.width<1 || overlap.height<1,"\(button.action) vs \(other.action)")
                    }
                }
                precondition(!game.buttons.contains{$0.action == .hit || $0.action == .toggleHunt})
            }
        }
        game.act(.menu(.pause));game.act(.language(.th));game.act(.resume);game.w=1300
        print("Zone \(z): \(city.ledges.count) ascents and descents, double jump, street to gate, safe area, walking, reduced motion and bilingual HUD passed")
    }

    static func checkSprites(_ game:Game) {
        var files=Set<String>()
        // Check both mirrored directions, the seam at each ankle and the
        // standing height against the visible player, including hair.
        for z in 0..<5 {
            for i in 0..<8 {
                let npc=TownSprite(zone:z,role:i)
                precondition(files.insert(npc.asset).inserted)
                let raw=game.paint.fetch(.art(npc.asset))
                precondition(raw.width>170 && raw.height>299)
                if !npc.winged {
                    let trunk=game.paint.fetch(.resident(npc,.body))
                    let rear=game.paint.fetch(.resident(npc,.rear))
                    let front=game.paint.fetch(.resident(npc,.front))
                    precondition(trunk.height+rear.height==raw.height+4 && front.width+rear.width==raw.width)
                }
                for dir in [-1.0,1] {
                    for frame in 0..<16 {
                        var bounds=CGRect.null
                        game.draw={_,_,r,_,_,flip,_ in
                            precondition(flip==(dir<0))
                            bounds=bounds.union(r)
                        }
                        let phase=Double(frame)/16
                        game.residentArt(npc,505,200,dir,phase*6,Gait(phase:phase,weight:1),speaking:true)
                        game.draw=nil
                        precondition((117...126).contains(bounds.height) && abs(bounds.midX-505)<8)
                        precondition(abs(bounds.minY-200)<(npc.winged ? 9:1))
                    }
                }
            }
        }
        precondition(files.count==40)
        game.paint.purge()
        print("40 original residents and travellers, 1,280 mirrored poses with ground contact and consistent height passed")
    }

    static func main() {
        let suite="SBS.Camp."+UUID().uuidString,root=URL(fileURLWithPath:"Art",isDirectory:true)
        let db=UserDefaults(suiteName:suite)!
        defer {db.removePersistentDomain(forName:suite)}
        let saves=Saves(db),game=Game(root,saves)
        game.w=1300;game.play(0)
        let b=game.b
        b.p.nickname="Roux"
        checkSprites(game)
        checkRoutes(game)
        for z in 0..<5 {
            let target=z*10+1
            b.load(z==0 ? 11:target-1);b.travel(to:target)
            checkTown(game,b.camp!)
            b.load(z==0 ? 1:target-1);b.travel(to:target,visitCamp:z==0)
            for _ in 0..<144 {b.tick(1.0/60)}
            capture(game,"Camp\(z)")
            let summit=b.ledges.max{$0.y<$1.y}!
            b.x=summit.x-94;b.y=summit.y;b.camY=b.y-71;b.cam=min(CityCamp.width-game.w,b.x-game.mid)
            for _ in 0..<50 {b.tick(1.0/60)}
            game.act(.speak(4));precondition(b.camp?.speaking==4)
            capture(game,"Camp\(z)High")
            b.x=b.gates[0].foot.x;b.y=0;b.camY=0;b.cam=CityCamp.width-game.w;b.tick(1.0/60)
            capture(game,"Camp\(z)Exit")
            b.x=415;b.y=0;b.cam=0;b.tick(1.0/60)
            game.w=1067;game.inset=16;game.bottom=12
            game.act(.menu(.pause));game.act(.language(.en));game.act(.resume)
            if z==3 {capture(game,"CompactEnglish")}
            game.act(.menu(.pause));game.act(.language(.th));game.act(.resume)
            game.w=1300;game.inset=80;game.bottom=25
            precondition(game.paint.cache.keys.filter{if case .art(let name)=$0 {return name.hasPrefix("camp")};return false}.count==7)
        }
        game.act(.departCamp);game.render()
        precondition(!game.paint.cache.keys.contains{if case .art(let name)=$0 {return name.hasPrefix("camp")};return false})
        print("All camps captured, old town art released on zone changes and field entry")
    }
}
