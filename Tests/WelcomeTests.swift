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
    static func namePadding(_ game:Game) {
        defer {game.draw=nil}
        for (size,scale) in [(CGSize(width:1180,height:820),2.0),(CGSize(width:852,height:393),3.0)] {
            let viewport=GameViewport(size:size,tablet:scale==2,displayScale:scale)
            game.resize(viewport)
            let pixels=viewport.scale*scale
            for (text,size,outline,width) in [("I",16,true,184.0),("Nuizoro",16,true,184),
                                             ("กุ้งเกี๊ยว",17,true,189),("Quality Assurance",15,false,162),
                                             ("วังน้ำผึ้ง",15,false,86),("WWWWWWWWWWWW",16,true,98)] {
                var plate:CGRect?,checked=false
                game.draw={key,image,r,_,alpha,_,_ in
                    if case .nameplate=key {
                        precondition(alpha==0.60 && r.width<=width*WorldPlate.scale+0.001)
                        plate=r
                    }
                    guard case .label=key,let plate else {return}
                    // Use rasterized glyphs so transparent texture margins cannot mask an error.
                    let data=image.dataProvider!.data!,bytes=CFDataGetBytePtr(data)!
                    var x0=image.width,y0=image.height,x1=0,y1=0
                    for y in 0..<image.height {
                        for x in 0..<image.width where bytes[y*image.bytesPerRow+4*x+3]>100 {
                            x0=min(x0,x);x1=max(x1,x+1);y0=min(y0,y);y1=max(y1,y+1)
                        }
                    }
                    let dx=r.width/Double(image.width),dy=r.height/Double(image.height)
                    let margins=[r.minX+Double(x0)*dx-plate.minX,plate.maxX-r.minX-Double(x1)*dx,
                                 plate.maxY-r.maxY+Double(y0)*dy,r.maxY-Double(y1)*dy-plate.minY]
                    for m in margins {
                        precondition(abs(m*pixels-8)<1,"\(text) measured padding \(m*pixels)")
                    }
                    checked=true
                }
                game.worldName(text,500,300,size,0xffffff,outline,width)
                precondition(checked)
            }
        }
        print("Eight physical pixels around Thai and Latin names on tablet and phone")
    }
    static func nameplatePositions(_ game:Game) {
        let b=game.b
        let initial=(b.x,b.y,b.cam,b.camY,b.gates,b.traveler)
        defer {(b.x,b.y,b.cam,b.camY,b.gates,b.traveler)=initial;game.draw=nil}
        // Isolate HUD placement from NPC overlaps covered by CampTests.
        b.traveler=Traveler(b.stage,at:Joint(b.stage.width-100,0))
        let title=game.tr("title."+game.p.equippedTitle.rawValue)
        b.cam=250
        b.gates=[Gate(to:2,foot:Joint(b.cam+game.mid,0))]
        for x in [game.inset+46,game.inset+155,game.inset+289,game.inset+291,game.mid,game.right-69] {
            b.x=b.cam+x
            for height in [0.0,210.0] {
                b.y=height;b.camY=height/2
                var nameFrame:CGRect?,titleFrame:CGRect?,banner:CGRect?,plates=[CGRect]()
                game.draw={ink,image,frame,_,alpha,_,_ in
                    if case .nameplate=ink {
                        precondition(alpha==0.60)
                        let data=image.dataProvider!.data!,pixels=CFDataGetBytePtr(data)!
                        let row=image.height/2*image.bytesPerRow
                        for x in 0..<image.width {
                            let i=row+x*4
                            precondition(pixels[i]==0 && pixels[i+1]==0 && pixels[i+2]==0 && pixels[i+3]==255)
                        }
                        plates.append(frame)
                    }
                    if case .panel(151,25,_,_,_,let edge)=ink,edge==game.p.equippedTitle.colors.1 {
                        banner=frame
                    }
                    guard case .label(let text,_,_,_)=ink else {return}
                    if text==game.p.displayName {nameFrame=frame}
                    if text==title {titleFrame=frame}
                }
                game.render()
                let feet=145+b.y-b.camY
                guard let name=nameFrame,let badge=titleFrame else {fatalError("Missing player labels")}
                precondition(abs(name.midX-x)<0.01 && abs(name.midY-feet+16*0.7)<0.01)
                precondition(abs(badge.midX-x)<0.01 && abs(badge.midY-feet+43.5*0.7)<0.01)
                // Transparent padding in a label texture can extend beyond the plate.
                guard let upper=plates.first(where:{abs($0.midY-name.midY)<0.01}),let lower=banner
                else {fatalError("Missing player plates")}
                precondition(abs(lower.width-151*0.7)<0.01 && abs(lower.height-25*0.7)<0.01)
                precondition(upper.minY>lower.maxY && lower.width>badge.width)
            }
        }
        print("Name and title stay below the feet across movement, warp and combat controls")
    }
    static func titles() {
        let suite="HeroTitles."+UUID().uuidString,d=UserDefaults(suiteName:suite)!
        defer {d.removePersistentDomain(forName:suite)}
        let saves=Saves(d),art=URL(fileURLWithPath:"Art",isDirectory:true)
        let game=Game(art,saves)
        namePadding(game)
        game.resize(GameViewport(size:CGSize(width:1200,height:600)))
        var hero=Profile(job:1)
        hero.nickname="Lumi";hero.lessons=LessonRecord(muted:true)
        let titles=HeroTitle.allCases
        precondition(titles.count==15 && titles.filter{$0.unlocked(hero)} == [.rookie])
        hero.titleID="gone";precondition(hero.equippedTitle == .rookie)
        hero.titleID=nil
        var kills=Bestiary()
        for _ in 1..<100 {kills.record(0)}
        hero.bestiary=kills;precondition(!HeroTitle.hunter.unlocked(hero))
        kills.record(0);hero.bestiary=kills;precondition(HeroTitle.hunter.unlocked(hero))
        hero.level=30;hero.highest=10
        saves.write(hero);game.play(1)
        game.w=1200;game.inset=45;game.bottom=12
        func tap(_ action:Action) {
            game.render()
            guard let button=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing title action \(action)")}
            game.touch(1,CGPoint(x:button.bounds.midX,y:button.bounds.midY),true)
            game.touch(1,nil)
        }
        game.b.enemies=[];game.b.inv=0
        nameplatePositions(game)
        snapshot(game,"SpawnTitle")
        game.b.x=420
        snapshot(game,"HeadAndTitle")
        tap(.menu(.stats));snapshot(game,"TitleButton");tap(.titles)
        game.act(.equipTitle(.chosen));precondition(game.p.equippedTitle == .rookie)
        for lang in Language.allCases {
            game.language=lang;game.words=lang.resources(art)
            for title in titles {
                // World titles must use the same colored frame and rare trim as previews.
                var frames=[CGRect](),panels=[Ink]()
                game.draw={ink,_,r,_,_,_,_ in
                    if case .nameplate=ink {fatalError("Title rendered as a name")}
                    if case .panel=ink {panels.append(ink)}
                    frames.append(r)
                }
                game.titlePlate(title,500,300,151,25)
                let full=frames,preview=panels
                precondition(preview.contains(.panel(151,25,9,title.colors.0,0x171632,title.colors.1)))
                frames=[];panels=[]
                game.worldTitle(title,500,300+44*0.7)
                game.draw=nil
                precondition(panels==preview && !full.isEmpty && full.count==frames.count)
                for (index,pair) in zip(full,frames).enumerated() {
                    let (original,small)=pair
                    if index==frames.count-1 {
                        // Only text with unusually tall marks may need an additional fit.
                        precondition(small.width<=original.width*0.7+0.01 && small.width>original.width*0.45)
                        precondition(abs(small.width/original.width-small.height/original.height)<0.001)
                    } else {
                        precondition(abs(small.width-original.width*0.7)<0.01 && abs(small.height-original.height*0.7)<0.01)
                    }
                    precondition(abs(small.midX-500-(original.midX-500)*0.7)<0.01)
                    precondition(abs(small.midY-300-(original.midY-300)*0.7)<0.01)
                }
            }
            for width in [1067.0,1200,1440] {
                game.w=width;game.render()
                let live=game.buttons.filter{if case .equipTitle=$0.action {return true};return false}
                precondition(live.count==3 && !live.contains{$0.action == .equipTitle(.chosen)})
                for title in titles {
                    for prefix in ["title.","goal."] {
                        let key=prefix+title.rawValue
                        precondition(game.tr(key) != key)
                    }
                }
            }
        }
        game.language = .th;game.words=game.language.resources(art);game.w=1200
        precondition(game.tr("title.rookie")=="มือใหม่หัดหวาน")
        tap(.equipTitle(.hunter));snapshot(game,"Titles")
        precondition(Saves(d).load(1)?.equippedTitle == .hunter)
        tap(.resume);precondition(game.b.screen == .stats && !game.showingTitles)
        tap(.resume);precondition(game.b.screen == .field)
        game.act(.heroes);game.play(0)
        precondition(game.p.equippedTitle == .rookie && !HeroTitle.hunter.unlocked(game.p))
        game.b.p.book.collect(25,20)
        game.act(.heroes);game.play(1)
        precondition(game.p.equippedTitle == .hunter && HeroTitle.chosen.unlocked(game.p))
        precondition(!HeroTitle.sovereign.unlocked(game.p) && !HeroTitle.slayer.unlocked(game.p))
        tap(.menu(.stats));tap(.titles);tap(.equipTitle(.chosen))
        tap(.resume);tap(.resume)
        precondition(Saves(d).load(1)?.equippedTitle == .chosen && saves.load(0)?.equippedTitle == .rookie)
        game.b.x=420;game.b.enemies=[];game.b.inv=0
        snapshot(game,"BossTitle")
        for id in 1..<29 {kills.record(id)}
        for _ in kills.total..<10000 {kills.record(1)}
        game.b.p.bestiary=kills;game.b.p.mastery.level=60;game.b.p.looks.owned=[0,1,2]
        game.b.p.finished=true;game.b.p.highest=50
        for id in [26,27,28,0] {game.b.p.book.collect(id,100)}
        for _ in 0..<4 {game.b.p.book.collect(25,20);precondition(game.b.p.book.upgrade(25))}
        precondition(titles.allSatisfy{$0.unlocked(game.p)})
        tap(.menu(.stats));tap(.titles)
        for title in titles {tap(.equipTitle(title));precondition(game.p.equippedTitle==title)}
        snapshot(game,"TitlesAll")
        tap(.resume);tap(.resume)
        for hair in Appearance.styles.indices {
            for hat in [nil,0,3,6,9] as [Int?] {
                var model=Profile(job:hair%4)
                model.appearance=Appearance(hair:hair,tone:5)
                if let hat {model.looks.owned.insert(hat);model.looks.toggle(hat)}
                var heads=0
                game.draw={ink,_,frame,_,_,_,_ in
                    precondition(CGRect(x:62,y:61,width:76,height:78).contains(frame))
                    switch ink {
                    case .head(let look):heads+=1;precondition(look==model.appearance)
                    case .mouth:break
                    case .art(let file):precondition(file.hasPrefix("look"))
                    default:preconditionFailure("Unexpected body part in HUD")
                    }
                }
                game.hudHead(model,100,100);game.draw=nil
                precondition(heads==1)
            }
        }
        print("15 titles, old progress, locked choices, shared boss card, per-hero selection, and 120 head/hat combinations passed")
    }
    static func main() {
        setbuf(stdout,nil);titles()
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
        func checkEntryLabel() {
            let original=game.language
            defer {game.language=original;game.words=original.resources(art)}
            for (lang,expected) in [(Language.th,"เข้าเกมส์"),(.en,"Enter Game")] {
                game.language=lang;game.words=lang.resources(art)
                var labels=[(String,CGPoint)]()
                game.draw={key,_,r,_,_,_,_ in
                    if case .label(let text,_,_,_)=key {labels.append((text,CGPoint(x:r.midX,y:r.midY)))}
                }
                game.render();game.draw=nil
                let button=game.buttons.first{$0.action == .start}!.bounds
                precondition(labels.filter{button.contains($0.1)}.map{$0.0}==[expected])
            }
        }
        checkEntryLabel()
        tap(.job(1));tap(.start);precondition(saves.load(1)==nil)
        tap(.closeName);precondition(saves.load(1)==nil && game.entry==nil)
        tap(.start)
        for invalid in ["","    ","\u{200b}","\u{202E}test",String(repeating:"A",count:13),String(repeating:"A",count:14),String(repeating:"A",count:15),"A\nB"] {
            game.entry?.text=invalid;game.act(.saveName)
            precondition(game.entry != nil && saves.load(1)==nil)
        }
        // The server also has an independent 128-byte payload limit.
        precondition(NameEntry(hero:1,creating:true,text:String(repeating:"👩‍💻",count:12)).clean==nil)
        for twelve in [String(repeating:"A",count:12),String(repeating:"กิ้",count:12),"👩‍💻12345678901"] {
            precondition(twelve.count==12)
            for creating in [true,false] {
                precondition(NameEntry(hero:1,creating:creating,text:twelve).clean==twelve)
                precondition(NameEntry(hero:1,creating:creating,text:twelve+"x").clean==nil)
            }
        }
        game.entry?.text="น้องสมองหวาน"
        for w in [1067.0,1300,1440] {
            game.w=w
            for edge in [0.0,242,344,475] {game.keyboardEdge=edge;check();precondition(game.nameRect.minY>edge)}
        }
        game.keyboardEdge=0;game.w=1300;snapshot(game,"NameHero")
        game.entry?.text="  น้องสมองหวาน  ";tap(.saveName)
        check()
        precondition(game.b.camp?.zone==0 && game.b.stage.id==1 && game.b.enemies.isEmpty)
        precondition(game.lesson==nil && game.b.nearGate?.to==1 && saves.load(1)?.campVisit != nil)
        snapshot(game,"FirstCamp")
        game=Game(art,saves);checkEntryLabel();snapshot(game,"CampSelection");tap(.start);check()
        precondition(game.b.camp?.zone==0 && game.b.nearGate?.to==1 && game.lesson==nil)
        tap(.warp)
        precondition(game.b.camp==nil && game.b.stage.id==1 && saves.load(1)?.campVisit==nil)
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
        tap(.changeName);game.entry?.text="1234567890123";game.act(.saveName)
        precondition(game.entry != nil && game.p.displayName=="น้องสมองหวาน")
        game.entry?.text="  Light ๙  ";tap(.saveName);tap(.resume)
        precondition(saves.load(1)?.displayName=="Light ๙")
        game=Game(art,saves);checkEntryLabel();tap(.start);game.render()
        precondition(game.entry==nil && game.lesson==nil && game.p.displayName=="Light ๙" && game.b.camp==nil)
        precondition(saves.load(0)==nil)
        print("First entry, cancel, Unicode validation, Thai name, keyboard bounds, rename, restart and per-slot storage passed")
        let b=game.b
        b.p.level=12;b.p.mastery.level=4;b.hp=b.p.maxHP;b.mp=b.p.maxMP;b.inv=200
        b.p.bag=[Gear(slot:1,level:10,rarity:0)]
        b.p.stones.add(2);b.p.stones.add(1,option:Affix(2,9))
        b.p.book.collect(28,80);b.p.highest=12;b.p.looks.owned=[1]
        let next=b.gates.first{$0.to==2}!
        b.x=next.foot.x;b.y=next.foot.y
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
        tap(.tutorial(.skipAll));b.load(10)
        // Loading a boss map resets invulnerability. Keep the tutorial
        // fixture alive through both three-second menu checks.
        b.inv=10;b.tick(3);game.render()
        precondition(game.lesson==nil && saves.load(1)!.lessons!.muted)
        tap(.menu(.more));tap(.menu(.pause));tap(.tutorial(.open));snapshot(game,"HowToPlay")
        tap(.tutorial(.toggle));tap(.tutorial(.close));tap(.resume)
        b.tick(3);game.render()
        precondition(game.lesson?.topic == .boss)
        tap(.tutorial(.skip))
        for locale in [Language.th,.en] {
            game.language=locale;game.words=locale.resources(game.paint.root)
            for (w,inset) in [(1067.0,16.0),(1300,81),(1440,99)] {
                game.w=w;game.inset=inset
                for topic in Lesson.allCases {
                    tap(.menu(.more));tap(.menu(.pause));tap(.tutorial(.open));check()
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
        print("13 topics on 3 landscape widths in Thai and English, skip, skip all, resume, replay and touch bounds passed")
        var legacy=Profile(job:2)
        legacy.level=44;legacy.coins=819;legacy.bag=before.bag
        saves.write(legacy)
        game=Game(art,saves);tap(.job(2));tap(.start)
        precondition(game.entry==nil && game.p.displayName=="Light ๙")
        precondition(game.p.level==44 && game.p.coins==819 && game.p.bag==legacy.bag && saves.load(1)?.displayName=="Light ๙")
        print("Shared naming retains legacy progression, gear and currency")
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
        for slot in [0,3] {
            game=Game(art,saves);tap(.job(slot));checkEntryLabel();tap(.start)
            precondition(game.entry==nil && game.b.camp?.zone==0 && game.b.enemies.isEmpty)
            precondition(game.p.displayName=="Light ๙" && game.b.nearGate?.to==1)
            tap(.warp);precondition(game.b.camp==nil && game.b.stage.id==1)
        }
        print("First hero and new classes enter Thailand camp, resume at the gate, and start lessons in field 01")
    }
}
