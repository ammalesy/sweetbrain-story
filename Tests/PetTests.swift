import Foundation
import CoreGraphics
import ImageIO

@main struct PetTests {
    static func main() throws {
        precondition((0...9).map(Supply.cost)==[15,100,1000,15,100,1000,20000,20000,1500000,1500000])
        precondition(PetKind.allCases.map{k in (0..<60).filter{PetKind.hatch($0)==k}.count}==[19,19,19,3])
        var hero=Profile(job:0)
        let plain=hero
        var bag=WalkBag();bag.wallet.purchased=100_000;hero.eventItems=bag
        precondition(hero.buyWithDiamonds(.petBox,quantity:40) && hero.walkBag.diamonds==0)
        for k in PetKind.allCases {
            for rank in 0...6 {
                let before=hero.walkBag.diamonds
                precondition(hero.hatchPet(k.rawValue*19)==k && hero.walkBag.diamonds==before)
                if rank==0 {hero.kennel.toggle(k)}
                precondition(hero.kennel.stars(k)==rank && hero.activePet==k)
                precondition((0..<4).allSatisfy{hero.stat($0)==plain.stat($0)+5+rank})
                precondition(abs(hero.speed-plain.speed*(k == .dragon ? 1.1+Double(rank)/100:1))<0.001)
                precondition(hero.points==plain.points)
            }
            let balance=hero.walkBag.diamonds
            precondition(hero.hatchPet(k.rawValue*19)==k && hero.walkBag.diamonds==balance+1000)
        }
        precondition(hero.kennel.boxes==8 && hero.kennel.refunds==4)
        var run=BagRun(source:.petBox,requested:8,before:hero)
        run.advance(&hero,draw:{_ in 59});run.advance(&hero)
        precondition(hero.walkBag.diamonds==12000 && hero.kennel.boxes==0 && hero.kennel.refunds==12)
        precondition(hero.valid && hero.hatchPet(0)==nil)
        hero.level=100;hero.highest=50;hero.recommend();hero.worn=[Gear(slot:0,level:100,rarity:4)]
        let clock=BossClock(signedIn:true,elapsed:{0})
        precondition(!hero.dispatchPet(.husky,map:1,server:clock,pass:true))
        clock.accept(100)
        let normal=LiveRules.current
        LiveRules.current.drops=[10000,0,10000,0,1,10000,0,0,0,0,0,0,0,1,10000,0,10000]
        for (i,k) in PetKind.allCases.enumerated() {
            let map=(i+1)*10
            let plan=PetHunt.plan(hero,Stage(map))
            precondition(plan.count==2 && plan.allSatisfy{!$0.foe.boss})
            precondition(hero.dispatchPet(k,map:map,server:clock,pass:false,draw:{n in n==30000 ? 0:n-1}),"map \(map) counts \(hero.kennel.counts) plan \(plan.map{[$0.seconds,Double($0.kills),Double($0.foe.species)]})")
            precondition(!hero.dispatchPet(k,map:map+1,server:clock,pass:false))
            let trip=hero.kennel.trip(k)!
            precondition(trip.loot.ore==trip.kills && trip.loot.cards.values.reduce(0,+)==trip.kills)
            precondition(trip.loot.cards.keys.allSatisfy{$0<25} && trip.loot.options.isEmpty)
            precondition(trip.loot.gold==plan.reduce(0){$0+$1.kills*$1.foe.goldReward})
            if i==0 {precondition(!hero.dispatchPet(.hawk,map:map,server:clock,pass:true))}
        }
        if ProcessInfo.processInfo.environment["SNAP"] != nil {
            try JSONEncoder().encode(hero).write(to:URL(fileURLWithPath:"Preview/pets-fixture.json"))
        }
        var full=hero,extra=PetLoot()
        full.supplies.counts[0]=Supplies.limit
        extra.potions[0]=12_000;extra.gold=6
        precondition(extra.deliver(&full) && full.valid && full.coins==hero.coins+6)
        full.useBottle(0)
        precondition(full.kennel.sparePotions?[0]==11_999 && full.supplies.counts[0]==Supplies.limit)
        let back=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(hero))
        precondition(back.valid && back.pets==hero.pets && back.activePet == .dragon)
        precondition(PetKind(rawValue:2) == .hawk && back.kennel.stars(.hawk)==6)
        precondition(back.kennel.trip(.hawk)?.map==30)
        let trip=back.kennel.trips[0],before=hero.coins
        var times=[String:BossTime]()
        times["pet:0:10"]=BossTime(until:18110,id:trip.id)
        clock.accept(18109,revision:1,times:times)
        precondition(hero.claimPet(trip.id,server:clock)==nil)
        clock.accept(18110,revision:1,times:times)
        precondition(hero.claimPet(trip.id,server:clock)==trip)
        precondition(hero.claimPet(trip.id,server:clock)==nil && hero.coins==before+trip.loot.gold)
        precondition(hero.bag.isEmpty && hero.xp==0 && hero.stones.stones==trip.kills)
        precondition(hero.dispatchPet(.husky,map:10,server:clock,pass:true,draw:{n in n==30000 ? 1:n-1}))
        precondition(hero.kennel.trip(.husky)!.loot.ore==0 && hero.kennel.trip(.husky)!.loot.cards.isEmpty)
        precondition(hero.kennel.trip(.husky)!.loot.gold==trip.loot.gold*3)
        LiveRules.current=normal
        for job in 0...3 {
            var model=Profile(job:job);model.level=100;model.recommend()
            for n in 1...50 {
                let plan=PetHunt.plan(model,Stage(n))
                precondition(plan.map{$0.foe.species}==Stage(n).pair && plan.allSatisfy{$0.seconds>0 && $0.kills>=0 && $0.kills<=30000})
            }
        }
        print("PASS rates, all four classes and 50 fields, six stars, refunds, no bosses, unique dispatch and server deadlines")
        try interface()
    }
    static func interface() throws {
        let key="PetTests."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let saves=Saves(d)
        var hero=Profile(job:0)
        hero.nickname="Tester";hero.level=100;hero.highest=50;hero.recommend();hero.lessons=LessonRecord(muted:true)
        var bag=WalkBag();bag.wallet.purchased=100_000;hero.eventItems=bag
        saves.write(hero)
        saves.bossClock=BossClock(signedIn:false,elapsed:{0})
        saves.bossClock.accept(1800000000)
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        g.play(0)
        precondition(PetKind.dragon.fieldHeight==146 && PetKind.hawk.fieldHeight==64)
        for k in [PetKind.husky,.siamese] {
            let hip=k == .husky ? Joint(185,-354):Joint(527,-578)
            for j in 0..<120 {
                let face=j<60 ? 1.0 : -1.0
                var points=[PetPart:Joint]()
                g.draw={ink,_,r,z,_,flip,_ in
                    guard case let .pet(_,a)=ink else {return}
                    let source=PetArt.frame(k,a)
                    let delta=hip-Joint(source.midX,-source.midY)
                    points[a]=Joint(r.midX,r.midY)+Joint(flip ? -delta.x:delta.x,delta.y).rotated(z)
                }
                var gait=Gait()
                gait.phase=Double(j%60)/60;gait.weight=1
                g.drawPet(k,540,40,k.artHeight,face,Double(j)/24,gait:gait)
                precondition((points[.body]!-points[.back]!).length<0.001)
                precondition(points[.hock] != nil && points[.paw] != nil)
            }
        }
        g.draw=nil
        let runner=Battle(hero)
        for k in PetKind.allCases {
            runner.p.kennel.counts=[1,1,1,1];runner.p.kennel.active=k
            runner.x=300;runner.y=0;runner.face=1
            var trail=PetTrail()
            trail.advance(runner,1.0/60)
            precondition(trail.kind==k && trail.point.x==runner.x-k.trailingDistance)
            if !k.airborne {precondition(k.trailingDistance>73 && k.altitude==0)}
            for _ in 0..<30 {runner.x+=3;trail.advance(runner,1.0/60)}
            precondition(trail.gait.weight==1 && trail.point.x<runner.x)
            runner.y=170;trail.advance(runner,1.0/60)
            if k == .dragon {
                precondition(trail.point.y==runner.y && k.altitude>HeroPose.height)
                precondition(runner.x-trail.point.x<=k.trailingDistance+12)
                // The dragon follows the rider down immediately, even while turning.
                runner.y=0;runner.face = -1
                trail.advance(runner,1.0/60)
                precondition(trail.point.y==runner.y && trail.face==runner.face)
            }
            runner.face = -1
            for _ in 0..<110 {trail.advance(runner,1.0/60)}
            precondition(trail.face == -1 && trail.gait.weight==0 && trail.point.x>runner.x)
            var pieces=[PetPart:Double]()
            g.draw={ink,_,_,rotation,_,_,_ in
                if case let .pet(_,part)=ink {pieces[part]=rotation}
            }
            g.drawPet(k,400,200,100,1,0)
            precondition(pieces[.body] != nil && pieces[.eyes]==nil)
            let joint:PetPart = k == .hawk ? .wing:.tail
            let rest=pieces[joint]
            g.drawPet(k,400,200,100,1,2.67-0.76*Double(k.rawValue))
            precondition(pieces[.eyes] != nil && pieces[joint] != rest)
            g.draw=nil
        }
        print("PASS companion spacing, jumps, facing, gait, wing or tail motion and blink for all four pets")
        func tap(_ a:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==a})?.bounds else {fatalError("missing \(a) \(g.b.screen) \(g.buttons.map(\.action))")}
            g.touch(1,CGPoint(x:r.midX,y:r.midY),true);g.touch(1,nil)
        }
        func preview(_ name:String) {
            for (size,tablet) in [(CGSize(width:844,height:390),false),(CGSize(width:1180,height:820),true)] {
                let v=GameViewport(size:size,side:tablet ? 0:47,bottom:20,tablet:tablet)
                g.resize(v)
                let pic=canvas(g.w,g.h,0.78){c,_ in
                    g.draw={ink,img,r,z,a,flip,plus in
                        c.saveGState();c.setAlpha(a);c.translateBy(x:r.midX,y:r.midY);c.rotate(by:z)
                        if flip {c.scaleBy(x:-1,y:1)}
                        if plus {c.setBlendMode(.plusLighter)}
                        c.draw(img,in:rect(0,0,r.width,r.height));c.restoreGState()
                    }
                    g.render();g.draw=nil
                }
                for (i,button) in g.buttons.enumerated() where g.b.screen != .field {
                    let r=v.viewRect(button.bounds)
                    precondition(r.minX>=0 && r.maxX<=size.width && r.minY>=0 && r.maxY<=size.height)
                    for other in g.buttons.dropFirst(i+1) {precondition(!button.bounds.intersects(other.bounds),"\(button.action) overlaps \(other.action)")}
                }
                if ProcessInfo.processInfo.environment["SNAP"] != nil {
                    let file=URL(fileURLWithPath:"Preview/pets-\(name)-\(Int(size.width)).png")
                    let out=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
                    CGImageDestinationAddImage(out,pic,nil);precondition(CGImageDestinationFinalize(out))
                }
            }
        }
        tap(.menu(.more));preview("more");tap(.menu(.pets));preview("empty")
        tap(.pet(.shop));preview("purchase");tap(.diamonds(.quantity(.petBox,11)))
        tap(.diamonds(.confirm(.item(.petBox))));tap(.diamonds(.acknowledge));preview("shop")
        tap(.resume);tap(.pet(.bag));tap(.pet(.inspect));tap(.bagCount(11));tap(.bagCount(10));tap(.pet(.open));preview("result")
        precondition(g.p.kennel.boxes==1 && g.bagRun?.used==10)
        tap(.activity(.cancel));tap(.pet(.inspect));tap(.pet(.open))
        precondition(g.p.kennel.boxes==0 && g.bagRun?.used==1)
        tap(.activity(.cancel));tap(.resume)
        g.b.p.kennel.counts=[7,3,2,4];saves.write(g.p)
        tap(.menu(.more));tap(.menu(.pets));tap(.pet(.fight(.dragon)));preview("team")
        tap(.pet(.choose(.dragon)));tap(.pet(.zone(0)));tap(.pet(.map(10)));preview("map")
        tap(.pet(.send(.dragon,10)))
        precondition(g.p.activePet == .dragon && g.p.kennel.trips.count==1 && !g.petsDue)
        tap(.pet(.choose(.husky)));tap(.pet(.zone(0)));tap(.pet(.map(10)));g.render()
        precondition(!g.buttons.contains{$0.action == .pet(.send(.husky,10))})
        tap(.pet(.map(1)));tap(.pet(.send(.husky,1)));preview("away")
        tap(.resume);g.simulate(0.02);preview("field")
        saves.bossClock.accept(1800018001)
        precondition(g.petsDue)
        tap(.menu(.more));preview("badge");tap(.menu(.pets));preview("ready")
        for trip in g.p.kennel.trips {
            tap(.pet(.collect(trip.id)));preview("receipt")
            precondition(g.petView.receipt==trip)
            tap(.resume)
        }
        precondition(!g.petsDue && saves.load(0)?.pets==g.p.pets)
        g.language = .en;g.words=Language.en.resources(g.paint.root);preview("english")
        print("PASS shop, bag single/multi-open, deploy, travel, red dots, claim and iPhone/iPad geometry")
    }
}
