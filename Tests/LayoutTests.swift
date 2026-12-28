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
            let stick=g.stickCenter
            g.touch(3,stick,true);g.touch(3,CGPoint(x:stick.x+60,y:stick.y));precondition(b.right)
            g.touch(3,nil);precondition(!b.right)
            tap(.menu(.pause));precondition(b.screen == .pause)
            render("pause",shot:true)
            tap(.resume);precondition(b.screen == .field)
            render("again");tap(.menu(.atlas));precondition(b.screen == .atlas)
            render("atlas",shot:true)
            for lang in [Language.th,.en] {
                g.language=lang;g.words=lang.resources(URL(fileURLWithPath:"Art",isDirectory:true))
                for screen in [Screen.stats,.skills,.bag,.shop,.studio,.events,.bestiary,.ranking,.friends,.quests,.album,.pause,.defeat,.clear] {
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
            render("camp",shot:true)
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
        }
        print("Checked",checks,"layouts")
    }
}
