import Foundation
import CoreGraphics
import ImageIO

@main struct PatchTests {
    static func main() throws {
        let key="Patch."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var hero=Profile(job:0)
        hero.lessons=LessonRecord(muted:true)
        saves.write(hero)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0)
        var requests=[(Int,Language,(PatchPage?)->Void)]()
        game.fetchPatches={requests.append(($0,$1,$2))}
        func tap(_ action:Action) {
            game.render()
            guard let button=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing button: \(action)")}
            game.touch(1,CGPoint(x:button.bounds.midX,y:button.bounds.midY),true)
            game.touch(1,nil)
        }
        func open(){tap(.menu(.more));tap(.menu(.patches))}
        func bounds() {
            game.render()
            for (index,item) in game.buttons.enumerated(){
                precondition(item.bounds.minX>=0 && item.bounds.maxX<=game.w && item.bounds.minY>=0 && item.bounds.maxY<=game.h)
                for next in game.buttons.dropFirst(index+1) {precondition(!item.bounds.intersects(next.bounds),"\(item) vs \(next)")}
            }
        }
        let original=PatchEntry(version:"1.0.6",body:"# World Boss\n"+String(repeating:"ระบบออกผจญภัย \n",count:14))
        let note:PatchEntry
        if let path=ProcessInfo.processInfo.environment["PATCH_FIXTURE"] {
            note=try JSONDecoder().decode(PatchEntry.self,from:Data(contentsOf:URL(fileURLWithPath:path)))
        } else {note=original}
        let feed=PatchPage(items:[note],more:false)
        open();bounds()
        precondition(game.patches.request != nil && requests.count==1)
        tap(.resume);open()
        requests[0].2(feed)
        precondition(game.patches.request != nil && game.patches.feed==nil)
        requests[1].2(nil);bounds()
        tap(.patch(.refresh));requests.last!.2(PatchPage(items:[],more:false));bounds()
        tap(.patch(.refresh));requests.last!.2(feed)
        bounds();precondition(game.patches.pages.count>1)
        for i in game.patches.pages.indices {
            if i>0 {tap(.patch(.read(i)))}
            precondition(game.patches.page==i)
            capture(game,"Patches-\(i)")
            bounds()
        }
        if note.version=="1.0.6" && note.body != original.body {
            precondition(game.patches.pages.allSatisfy{$0.count<=9 && $0.first!.heading})
        }
        tap(.patch(.refresh))
        let entries=(0..<5).map{PatchEntry(version:"1.0.\(10-$0)",body:"# Patch\nDetails "+String(repeating:"A",count:3900))}
        requests.last!.2(PatchPage(items:entries,more:true))
        tap(.patch(.select(3)));bounds()
        precondition(game.patches.selected==3 && game.patches.page==0)
        tap(.patch(.list(1)));precondition(requests.last!.0==1)
        requests.last!.2(feed);bounds()
        tap(.patch(.list(0)));precondition(requests.last!.0==0)
        requests.last!.2(feed)
        tap(.resume);precondition(game.b.screen == .field)
        game.language = .en
        open();precondition(requests.last!.1 == .en)
        var policy=LiveRules()
        policy.minimum="1.0.6"
        precondition(policy.requiresUpdate("1.0.5") && !policy.requiresUpdate("1.0.6") && !policy.requiresUpdate("1.0.10"))
        print("Patch reader, pagination, network recovery, stale responses and version gate passed")
    }
    static func capture(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render()
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
