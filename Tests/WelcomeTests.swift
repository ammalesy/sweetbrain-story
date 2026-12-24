import Foundation
import ImageIO
import CoreGraphics

@main struct WelcomeTests {
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.45) {ctx,_ in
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
    static func main() {
        setbuf(stdout,nil)
        let key="WelcomeTest."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults),art=URL(fileURLWithPath:"Art",isDirectory:true)
        var game=Game(art,saves)
        func tap(_ action:Action) {
            game.render()
            guard let target=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action) on \(game.b.screen) \(game.lesson?.step.key ?? "-")")}
            game.touch(9,CGPoint(x:target.bounds.midX,y:target.bounds.midY),true);game.touch(9,nil)
        }
        func check() {
            game.render()
            for (i,button) in game.buttons.enumerated() {
                let r=button.bounds
                precondition(r.minX>=0 && r.minY>=0 && r.maxX<=game.w && r.maxY<=600)
                for other in game.buttons.dropFirst(i+1) {
                    let overlap=r.intersection(other.bounds)
                    precondition(overlap.width<1 || overlap.height<1,"\(button.action) vs \(other.action) \(String(describing:game.lesson?.step.key))")
                }
            }
        }
        tap(.job(1));tap(.start);precondition(saves.load(1)==nil)
        tap(.closeName);precondition(saves.load(1)==nil && game.entry==nil)
        tap(.start)
        for invalid in ["","    ","\u{200b}","\u{202E}test",String(repeating:"A",count:15),"A\nB"] {
            game.entry?.text=invalid;game.act(.saveName)
            precondition(game.entry != nil && saves.load(1)==nil)
        }
        game.entry?.text="น้องสมองหวาน"
        for w in [1067.0,1300,1440] {
            game.w=w
            for edge in [0.0,242,344,475] {game.keyboardEdge=edge;check();precondition(game.nameRect.minY>edge)}
        }
        game.keyboardEdge=0;game.w=1300;snapshot(game,"NameHero")
        game.entry?.text="  น้องสมองหวาน  ";tap(.saveName)
        check();precondition(game.p.displayName=="น้องสมองหวาน" && game.lesson?.topic == .basics)
        snapshot(game,"GuideMovement")
        let battle=game.b,oldAge=battle.age
        game.touch(4,CGPoint(x:10,y:5),true);game.touch(4,nil)
        for _ in 0..<180 {battle.tick(1.0/60)}
        precondition(battle.age==oldAge && battle.lessonPaused && game.lesson?.index==0)
        tap(.tutorial(.advance));tap(.tutorial(.advance));snapshot(game,"GuideAttack")
        tap(.tutorial(.skip));precondition(battle.screen == .field && !battle.lessonPaused)
        battle.tick(3);game.render();precondition(game.lesson==nil)
        tap(.menu(.stats));snapshot(game,"NameStats");tap(.changeName)
        game.entry?.text="discard";tap(.closeName);precondition(game.p.displayName=="น้องสมองหวาน")
        tap(.changeName);game.entry?.text="  Light ๙  ";tap(.saveName);tap(.resume)
        precondition(saves.load(1)?.displayName=="Light ๙")
        game=Game(art,saves);tap(.start);game.render()
        precondition(game.entry==nil && game.lesson==nil && game.p.displayName=="Light ๙")
        precondition(saves.load(0)==nil)
        print("First entry, cancel, Unicode validation, Thai name, keyboard bounds, rename, restart and per-slot storage passed")
        let b=game.b
        b.p.level=12;b.p.mastery.level=4;b.hp=b.p.maxHP;b.mp=b.p.maxMP;b.inv=200
        b.p.bag=[Gear(slot:1,level:10,rarity:0)]
        b.p.stones.add(2);b.p.stones.add(1,option:Affix(2,9))
        b.p.book.collect(28,80);b.p.highest=12;b.p.looks.owned=[1]
        b.cardDrops.enqueue(28,true)
        b.tick(4);game.render()
        precondition(game.lesson==nil && b.cardDrops.requiresClose)
        tap(.skipDrop)
        let ordered:[Lesson]=[.attributes,.skills,.gear,.forge,.infuse,.cards,.journey,.tools,.style]
        let before=b.p
        for topic in ordered {
            b.tick(3);game.render()
            precondition(game.lesson?.topic==topic,"\(topic) != \(String(describing:game.lesson?.topic))")
            while let run=game.lesson {
                let age=b.age
                b.tick(0.25);check();precondition(age==b.age)
                if run.step.key=="main" {snapshot(game,"GuideAP")}
                if run.step.key=="bind" {snapshot(game,"GuideInfusion")}
                if run.step.key=="strike" {snapshot(game,"GuideForge")}
                if run.step.key=="equip" {snapshot(game,"GuideGear")}
                if run.step.key=="upgrade" {snapshot(game,"GuideSkill")}
                precondition(game.lesson != nil,"lost step \(run.step.key)")
                tap(.tutorial(.advance))
            }
            precondition(game.p.lessons!.seen.contains(topic.rawValue))
            while b.screen != .field {
                if game.workshop != nil {tap(.smith(.back))}
                else if game.detailOpen {tap(.detailsClose)}
                else {tap(.resume)}
            }
        }
        precondition(before.stones==b.p.stones && before.worn==b.p.worn && before.bag==b.p.bag && before.attributes==b.p.attributes && before.mastery.ranks==b.p.mastery.ranks && before.book==b.p.book)
        print("Concurrent progression events, card priority, no tutorial spending, all real gear and skill panels passed")
        b.hp=1;b.tick(3);game.render()
        precondition(game.lesson?.topic == .potions)
        tap(.tutorial(.skipAll));b.load(10);b.tick(3);game.render()
        precondition(game.lesson==nil && saves.load(1)!.lessons!.muted)
        tap(.menu(.pause));tap(.tutorial(.open));snapshot(game,"HowToPlay")
        tap(.tutorial(.toggle));tap(.tutorial(.close));tap(.resume)
        b.tick(3);game.render()
        precondition(game.lesson?.topic == .boss)
        tap(.tutorial(.skip))
        for locale in [Language.th,.en] {
            game.language=locale;game.words=locale.resources(game.paint.root)
            for (w,inset) in [(1067.0,16.0),(1300,81),(1440,99)] {
                game.w=w;game.inset=inset
                for topic in Lesson.allCases {
                    tap(.menu(.pause));tap(.tutorial(.open));check()
                    tap(.tutorial(.replay(topic)))
                    let count=game.lesson!.steps.count
                    for i in 0..<count {
                        check()
                        guard let lesson=game.lesson else {fatalError("no step for \(topic) \(i)")}
                        let key="tip."+lesson.step.key
                        precondition(game.tr(key+".title") != key+".title" && game.tr(key+".body") != key+".body")
                        tap(.tutorial(i==count-1 ? .skip:.advance))
                    }
                    precondition(b.screen == .field && game.workshop==nil && !game.detailOpen)
                }
            }
        }
        print("12 topics on 3 landscape widths in Thai and English, skip, skip all, resume, replay and touch bounds passed")
        var legacy=Profile(job:2)
        legacy.level=44;legacy.coins=819;legacy.bag=before.bag
        saves.write(legacy)
        game=Game(art,saves);tap(.job(2));tap(.start);game.entry?.text="Fern 9";tap(.saveName)
        precondition(game.p.level==44 && game.p.coins==819 && game.p.bag==legacy.bag && saves.load(1)?.displayName=="Light ๙")
        print("Legacy character naming retains progression, gear, currency and other character names")
        game.render()
        precondition(game.lesson?.topic == .basics)
        tap(.tutorial(.skip))
        let fight=game.b
        fight.inv=200
        fight.tick(2.5)
        game.skillPress[19]=SkillPress(action:.hit,skill:0,began:fight.clock,immediate:true)
        game.sync()
        for _ in 0..<8 {
            fight.swing=0.35
            game.render()
            if game.lesson != nil {break}
            fight.tick(0.26)
        }
        precondition(game.lesson?.topic == .attributes && fight.lessonPaused && !fight.held && game.skillPress.isEmpty)
        tap(.tutorial(.skipAll))
        game=Game(art,saves);tap(.start);game.b.tick(3);game.render()
        precondition(game.entry==nil && game.lesson==nil && game.p.lessons?.muted==true)
        precondition(saves.load(1)?.lessons?.muted==false)
        print("Continuous attacks defer lessons briefly, release controls, and keep Skip All isolated across relaunches")
    }
}