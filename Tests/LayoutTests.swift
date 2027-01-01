import Foundation
import CoreGraphics
import ImageIO

@main struct LayoutTests {
    static func main() {
        let key="LayoutTests."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var hero=Profile(job:0)
        hero.lessons=LessonRecord(muted:true)
        hero.nickname="Astra";saves.write(hero)
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        g.play(0)
        let b=g.b
        saves.bossClock.accept(1_800_000_000)
        let fixtures:[(Int,Int,Double,Double,Double,Bool)]=[
            (1180,820,0,0,20,true),(1024,768,0,0,0,true),(1133,744,0,0,20,true),
            (1194,834,0,24,20,true),(1366,1024,0,0,20,true),(1376,1032,0,0,20,true),
            (844,390,47,0,21,false),(667,375,0,0,0,false),(932,430,59,0,21,false)]
        var checks=0
        for (width,height,side,top,bottom,pad) in fixtures {
            let v=GameViewport(size:CGSize(width:width,height:height),side:side,top:top,bottom:bottom,tablet:pad)
            g.resize(v)
            let screen=CGRect(x:0,y:0,width:g.w,height:g.h).insetBy(dx:-0.1,dy:-0.1)
            let safe=CGRect(x:side,y:top,width:Double(width)-side*2,height:Double(height)-top-bottom).insetBy(dx:-0.1,dy:-0.1)
            func render(_ name:String,shot:Bool=false) {
                checks+=1
                let label="\(width)x\(height) \(name)"
                var fills=false
                let capture=shot && (width==1180 || width==1366 || width==844) && ProcessInfo.processInfo.environment["SNAP"] != nil
                func paint(_ ctx:CGContext?) {
                    g.draw={ink,im,r,z,a,flip,plus in
                        if r.width>=g.w-0.01 && r.height>=g.h-0.01 && r.insetBy(dx:-0.1,dy:-0.1).contains(screen.insetBy(dx:1,dy:1)) {fills=true}
                        if case .panel(966,543,_,_,_,_)=ink {
                            precondition(safe.contains(v.viewRect(r)),"panel outside \(label) \(v.viewRect(r))")
                            precondition(abs(v.viewRect(r).midY-safe.midY)<max(14,top+bottom),"center \(label)")
                        }
                        guard let ctx else {return}
                        ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                        ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                        if plus {ctx.setBlendMode(.plusLighter)}
                        ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
                    }
                    g.render();g.draw=nil
                }
                if capture {
                    let image=canvas(g.w,g.h,0.63) {ctx,_ in paint(ctx)}
                    let url=URL(fileURLWithPath:"Preview/layout-\(width)-\(name).png")
                    let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
                    CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
                } else {paint(nil)}
                precondition(fills,"missing backdrop \(label)")
                for item in g.buttons {
                    let box=item.bounds
                    precondition(screen.contains(box),"outside \(label) \(item.action) \(box)")
                    if pad && box.width<g.w-1 {
                        precondition(safe.contains(v.viewRect(box)),"unsafe \(label) \(item.action) \(v.viewRect(box))")
                    }
                }
            }
            func tap(_ action:Action) {
                guard let hit=g.buttons.first(where:{$0.action==action}) else {fatalError("no \(action) on \(b.screen)")}
                let r=v.viewRect(hit.bounds)
                let point=v.gamePoint(CGPoint(x:r.midX,y:Double(height)-r.midY))
                precondition(hit.bounds.contains(point))
                g.touch(7,point,true);g.touch(7,nil)
            }
            print("checking",width,height)
            if pad {precondition(g.w>=1151 && g.h>600)}
            b.load(1);b.screen = .select
            render("select",shot:true)
            tap(.job(1));precondition(g.selected==1);g.selected=0
            g.entry=NameEntry(hero:0,creating:true,text:"Astra")
            render("name",shot:true)
            g.keyboardEdge=340
            render("keyboard",shot:true)
            let input=g.nameRect.offsetBy(dx:0,dy:g.panelOffset)
            precondition(v.viewRect(input).maxY<Double(height)-(340+g.panelOffset)*v.scale)
            g.entry=nil;g.keyboardEdge=0
            b.screen = .field
            render("field",shot:true)
            let saved=b.p
            for state in ["empty","partial","debt","full"] {
                b.p.level=state=="full" ? 100:28
                b.p.mastery.level=state=="full" ? 120:30
                b.p.baseXP=state=="partial" ? b.p.need/3:0
                b.p.expDebt=state=="debt" ? b.p.need/2:nil
                b.p.mastery.xp=state=="partial" ? b.p.mastery.need/2:0
                var ticks=[CGRect]()
                g.draw={ink,_,r,_,_,_,_ in
                    guard r.midY<g.barOffset+28 else {return}
                    if case let .label(value,_,_,_)=ink {precondition(!value.contains("%"))}
                    if case let .panel(4,4,0,color,_,_)=ink,color==g.white,r.height>r.width {
                        ticks.append(r.offsetBy(dx:0,dy:-g.barOffset))
                    }
                }
                g.render();g.draw=nil
                precondition(ticks.count==8,"\(width) \(state) \(ticks)")
                for y in [7.5,21.0] {
                    let row=ticks.filter{$0.minY>=y-6.51 && $0.maxY<=y}.sorted{$0.midX<$1.midX}
                    precondition(row.count==4)
                    for (i,tick) in row.enumerated() {
                        let fraction=(tick.midX-18)/(g.w-36)
                        precondition(abs(fraction-Double(i+1)*0.2)<0.0001)
                    }
                }
                if state=="partial" {render("ticks",shot:true)}
            }
            b.p=saved
            let stick=g.stickCenter
            g.touch(3,stick,true);g.touch(3,CGPoint(x:stick.x+60,y:stick.y));precondition(b.right)
            g.touch(3,nil);precondition(!b.right)
            func checkMore() {
                let shortcuts=g.buttons.filter{$0.bounds.midX>g.mapPanel.frame.maxX && abs($0.bounds.midY-559-g.hudRise)<1}
                    .sorted{$0.bounds.midX<$1.bounds.midX}
                precondition(shortcuts.map(\.action)==[.menu(.worldBoss),.menu(.atlas),.menu(.bag),.menu(.shop),.menu(.more)])
                let mapIcon=shortcuts[1].bounds
                precondition(mapIcon.minX>g.mapPanel.frame.maxX && !g.buttons.contains{$0.action == .menu(.events)})
                g.touch(7,CGPoint(x:mapIcon.midX,y:mapIcon.midY),true);g.touch(7,nil)
                precondition(b.screen == .atlas)
                render("mapIcon");tap(.resume);render("returnToField")
                let age=b.age
                tap(.menu(.more));render("more")
                b.tick(0.5);precondition(b.screen == .more && b.age>age)
                let items=g.buttons.filter{$0.action != .resume}
                precondition(items.map(\.action)==[.menu(.stats),.menu(.skills),.menu(.album),.menu(.events),
                                                 .menu(.friends),.menu(.ranking),.duel(.open),.menu(.bestiary),
                                                 .menu(.equipmentBook),.menu(.pets),.menu(.patches),.menu(.pause)])
                for (i,item) in items.enumerated() {
                    precondition(item.bounds.midX==items[i%4].bounds.midX)
                    precondition(item.bounds.midY==items[i/4*4].bounds.midY)
                    precondition(!g.buttons.contains{$0.action != item.action && $0.bounds.intersects(item.bounds)})
                }
                let stick=g.stickCenter
                g.touch(7,stick,true);g.touch(7,nil)
                precondition(b.screen == .field && g.stick==nil && !b.held)
                render("closeMore")
            }
            checkMore()
            tap(.menu(.more));render("more");tap(.menu(.pause));precondition(b.screen == .pause)
            render("pause",shot:true)
            tap(.resume);precondition(b.screen == .field)
            render("again");tap(.menu(.atlas));precondition(b.screen == .atlas)
            render("atlas",shot:true)
            for lang in [Language.th,.en] {
                g.language=lang;g.words=lang.resources(URL(fileURLWithPath:"Art",isDirectory:true))
                for screen in [Screen.stats,.skills,.bag,.shop,.studio,.events,.bestiary,.equipmentBook,.patches,.ranking,.friends,.quests,.daily,.album,.pause,.defeat,.clear] {
                    b.screen=screen
                    render("\(screen)-\(lang.rawValue)",shot:lang == .th)
                }
                b.screen = .stats;g.formulaPage=0;render("math",shot:true);g.formulaPage=nil
                b.screen = .bag;g.dressing=true;render("fashion",shot:true);g.dressing=false
                b.screen = .album;g.enlargedCard=0;render("card",shot:true)
                g.touch(4,CGPoint(x:g.mid,y:g.panelOffset+535),true)
                precondition(g.cardGesture.finger==4)
                g.cancelTouch(4);g.enlargedCard=nil
                g.lessonList=true;render("tutorial",shot:true);g.lessonList=false
            }
            g.language = .th;g.words=g.language.resources(URL(fileURLWithPath:"Art",isDirectory:true))
            b.screen = .field;g.beginLesson(.basics);render("walk",shot:true);g.coach(.skip)
            b.load(1)
            if let gate=b.gates.first(where:{$0.campMap==1}) {
                b.x=gate.foot.x;b.y=gate.foot.y;b.warp()
            }
            precondition(b.camp != nil)
            render("camp",shot:true);checkMore()
            let map=g.mapPanel.frame
            precondition(map.maxY>g.h-16-v.top)
            let playArea=g.buttons.filter{$0.action != .menu(.atlas) && $0.bounds.maxY>map.minY}
            precondition(!playArea.contains(where:{$0.bounds.intersects(map)}))
            g.duelAction(.open);render("lobby",shot:true)
            let room=g.duel!
            room.command(.fight);room.match!.frame.time=3
            render("pvp",shot:true)
            tap(.duel(.exit));precondition(room.confirmExit)
            render("quit",shot:true)
            g.duel=nil;g.clear()
            // Check real gates at both camera limits and on upper platforms.
            func stand(_ foot:Joint) {
                b.x=foot.x;b.y=foot.y;b.camY=max(0,b.y-71)
                b.cam=FieldCamera.left(at:b.x,viewWidth:g.w,worldWidth:b.worldWidth)
            }
            func prompt(_ action:Action,_ foot:Joint) {
                let matches=g.buttons.filter{$0.action==action}
                precondition(matches.count==1,"\(action) at \(foot) on \(width)")
                let r=matches[0].bounds
                precondition(r.width<=164 && r.height==48 && r.minY>145+foot.y-b.camY+108)
                precondition(abs(r.midX-(foot.x-b.cam))<92,"\(action) displaced from \(foot.x-b.cam) to \(r.midX) on \(width)")
                let overlapping=g.buttons.filter{$0.bounds.intersects(r)}
                precondition(overlapping.last?.action==action,"Blocked \(action) at \(foot) on \(width)")
                precondition(overlapping.dropLast().allSatisfy{action == .warp && $0.action == .toggleHunt})
                if action == .warp && foot.x==99 {
                    precondition(abs(r.minX-max(g.inset+4,foot.x-b.cam-r.width/2))<0.01 && r.midY==296)
                }
            }
            for field in [1,2,3,4,11,21,31,41] {
                b.load(field)
                for gate in b.gates {
                    stand(gate.foot)
                    render("gate-\(field)-\(gate.to)",shot:field==1)
                    prompt(.warp,gate.foot)
                }
            }
            if !pad {
                // Reproduce the left town gate with a dragon behind the hero.
                b.load(1)
                let auto=g.sidebarFrame(.hunt),previousPets=b.p.pets
                let gate=b.gates.first{$0.foot.x==99}!
                stand(gate.foot)
                b.x+=70;b.face=1
                render("gate-no-pet")
                let anchor=g.buttons.first{$0.action == .warp}!.bounds
                var pets=PetCollection()
                pets[.dragon]=1;pets.toggle(.dragon);b.p.pets=pets
                g.petTrail=PetTrail();g.petTrail.advance(b,1.0/120)
                render("gate-dragon",shot:true)
                let portal=g.buttons.first{$0.action == .warp}!.bounds
                let hunt=g.buttons.first{$0.action == .toggleHunt}!.bounds
                let dragon=g.buttons.first{$0.action == .petBreath(.dragon)}!.bounds
                precondition(portal==anchor && hunt==auto && abs(hunt.minX-g.inset)<0.01)
                let shared=portal.intersection(hunt).intersection(dragon)
                precondition(!shared.isEmpty,"No common touch area on \(width)")
                let point=CGPoint(x:shared.midX,y:shared.midY)
                g.touch(91,point,true);g.touch(91,nil)
                precondition(b.camp != nil && !b.hunter.enabled)
                b.p.pets=previousPets;g.petTrail=PetTrail()
                b.load(1);b.x=340
                render("away-from-gate")
                precondition(!g.buttons.contains{$0.action == .warp})
                tap(.toggleHunt);precondition(b.hunter.enabled);b.stopHunt()
            }
            b.load(1,visit:CampVisit(origin:1,viaGate:true))
            let resident=b.camp!.people[0]
            stand(resident.foot)
            render("npc",shot:true)
            prompt(.quest(.meet(g.nearbyQuest!.id)),resident.foot)
            let qa=Joint(b.camp!.qa.x,0)
            stand(qa)
            render("qa",shot:true)
            let overhead=g.buttons.last{$0.action == .daily(.meetQA)}!.bounds
            precondition(overhead.minY>145+TownSprite.humanHeight && abs(overhead.midX-qa.x+b.cam)<1)
        }
        // Fold, unfold and fold again with the hero standing behind the chat row.
        let folded=GameViewport(size:CGSize(width:678,height:466),side:84,bottom:34,displayScale:3,compactBoth:true)
        let open=GameViewport(size:CGSize(width:951,height:669),bottom:21,displayScale:3)
        let phone=GameViewport(size:CGSize(width:844,height:390),side:47,bottom:21,displayScale:3,compactBoth:true)
        // A size-class-only change must refresh the viewport, even before the bounds change.
        let regular=GameViewport(size:CGSize(width:678,height:466),side:84,bottom:34,displayScale:3)
        g.resize(regular)
        precondition(regular != folded && g.campBarY==regular.bottom+30)
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        for v in [folded,open,folded,phone] {
            g.resize(v)
            b.cam=0;b.camY=0;b.x=g.mid-100;b.y=0
            var title=CGRect.null
            g.draw={ink,_,r,_,_,_,_ in
                if case .panel(153,27,_,_,_,_)=ink,abs(r.midX-b.x)<0.01 {title=r}
            }
            g.render();g.draw=nil
            let chat=g.buttons.first{$0.action == .town(.chat)}!.bounds
            precondition(!title.isNull && chat.contains(CGPoint(x:title.midX,y:chat.midY)))
            for action in [Action.town(.chat),.town(.tray(0)),.town(.tray(1))] {
                let hit=g.buttons.first{$0.action==action}!.bounds
                precondition(hit.midY==chat.midY && hit.maxY+4<=title.minY && hit.minY>23)
            }
            if v != folded {precondition(chat.midY==max(48,v.bottom+30))}
            checks+=1
        }
        print("Checked",checks,"layouts")
    }
}
