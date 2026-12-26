import Foundation
import ImageIO
import CoreGraphics

@main struct DefeatTests {
    static func battle(_ g:Game) {
        for id in 0..<29 {
            var hero=Profile(job:0)
            hero.level=100;hero.recommend()
            hero.debugRates=Array(repeating:0,count:LootKind.allCases.count)
            let b=Battle(hero,seed:221)
            g.b=b
            let f=Foe(id,1,401,0,0)
            f.face=id%2==0 ? 1:-1;f.hp=1;f.spawnID=id>=25 ? b.stage.count:0
            f.cast=0.5;f.charge=1
            b.enemies=[f]
            let strike=Strike(id:2,x:400,y:50,direction:-f.face,delay:0,factor:100,phase:0,targets:[f])
            b.resolve(strike);b.resolve(strike)
            precondition(b.killed==1 && b.enemies.isEmpty && b.defeats.count==1 && b.waiting.count==(f.boss ? 0:1))
            let d=b.defeats[0],coins=b.p.coins,seed=b.seed
            var poses=[CGRect]()
            for phase in [0.0,0.21,0.47,0.68,0.93,1.0] {
                b.age=d.began+d.duration*phase
                var count=0,head:CGRect?
                g.draw={ink,_,r,turn,alpha,_,_ in
                    precondition(turn.isFinite && r.midX.isFinite && r.midY.isFinite && alpha>0 && alpha<=1)
                    if ink == .art("foe\(id)_0") || ink == .bossFace(id,.head) {head=r}
                    count+=1
                }
                g.defeatedCreature(d,510,155+f.y)
                if let head {poses.append(head)}
                precondition((count>0)==(phase<1))
            }
            precondition(poses.count==4 && poses[0] != poses[2] && b.p.coins==coins && b.seed==seed)
            b.p.reduced=true;b.age=0.01
            g.draw={key,_,_,_,_,_,_ in if case .flare(let name,_)=key {precondition(name=="haze")}}
            g.defeatedCreature(d,510,150);g.draw=nil
            b.age=d.duration;b.tick(1/120.0)
            precondition(b.defeats.isEmpty && b.waiting.count==(f.boss ? 0:1) && b.enemies.isEmpty)
            b.defeats=[d];b.load(1);precondition(b.defeats.isEmpty)
        }
        print("All 29 death poses, independent motion, particle cleanup, hit deduplication, RNG, reduced effects and map reset passed")
    }
    static func controls(_ g:Game) {
        var p=Profile(job:0)
        p.level=100;p.unlockedClass=3;p.mastery.level=100;p.lessons=LessonRecord(muted:true)
        for id in [1,2,3,6] {p.mastery.learn(id,base:100)}
        p.mastery.assign(6,slot:0)
        let b=Battle(p);g.b=b
        func press(_ slot:Int) {
            g.render()
            let action:Action=slot==0 ? .hit:.skill(slot-1)
            let r=g.buttons.first{$0.action==action}!.bounds
            g.touch(91,CGPoint(x:r.midX,y:r.midY),true)
        }
        for slot in 0...4 {
            b.p.bindSkill(6,to:slot)
            b.cooldowns[6]=0.1
            let mp=b.mp
            press(slot)
            precondition(g.skillPress[91]==nil && !b.held)
            b.timers(0.11);b.clock+=0.12;g.touch(91,nil)
            precondition(b.swing==0 && b.mp==mp && b.attack==0 && b.queue.isEmpty)
            b.mp=0;b.activate(slot);b.mp=mp
            precondition(b.attack==0 && b.swing==0)
            let basic=b.p.mastery.slots.firstIndex(of:0)!
            press(basic)
            b.clock+=0.41;precondition(g.heldSkill==0 && b.held)
            b.clock+=4.98;precondition(g.heldSkill==0)
            b.clock+=0.011;precondition(g.heldSkill==nil && b.held)
            b.clock+=6;precondition(g.heldSkill==nil && b.held)
            g.touch(91,nil);precondition(!b.held)
            b.attack=0;b.swing=0;b.queue=[]
            press(slot);b.clock+=5.6;precondition(g.heldSkill==6);g.touch(91,nil)
        }
        for _ in 0..<5 {b.p.book.collect(27,60)}
        for _ in 1..<5 {precondition(b.p.book.upgrade(27))}
        b.p.book.toggle(27)
        precondition(b.p.skill(1).cooldown==0)
        press(b.p.mastery.slots.firstIndex(of:1)!)
        b.clock+=0.41;precondition(g.heldSkill==1)
        b.clock+=5;precondition(g.heldSkill==nil)
        g.touch(91,nil)
        print("All 5 cooldown buttons reject taps and delayed releases. Normal attack continues past 5 s. Reduced-to-zero and nonzero tooltip timers passed")
    }
    static func preview(_ game:Game,_ output:URL) {
        let frames=66
        let dest=CGImageDestinationCreateWithURL(output as CFURL,"com.compuserve.gif" as CFString,frames,nil)!
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        game.w=1280
        let cast=[25,26,27,28,0,1,10,12,17,24,8,16]
        let actors=cast.enumerated().map { i,id -> Foe in
            let f=Foe(id,MonsterCard(id:id).minimum,0,0,0)
            f.home=Double(i*137)
            return f
        }
        let stage=Stage(50)
        for frame in 0..<frames {
            autoreleasepool {
                let time=Double(frame)*0.04
                game.b.age=time
                let image=canvas(1280,600,0.8){ c,_ in
                    game.draw={_,im,r,z,a,flip,plus in
                        c.saveGState();c.setAlpha(a);c.translateBy(x:r.midX,y:r.midY)
                        c.rotate(by:z);if flip {c.scaleBy(x:-1,y:1)}
                        if plus {c.setBlendMode(.plusLighter)}
                        c.draw(im,in:rect(0,0,r.width,r.height));c.restoreGState()
                    }
                    defer {game.draw=nil}
                    game.sky(stage,0.33,true)
                    game.fill(640,300,1280,600,0x071131,0.65)
                    for y in [68.0,273] {
                        for x in [320.0,960] {game.send(.art(stage.path),x,y-37,656,98)}
                    }
                    for (i,f) in actors.enumerated() {
                        let x=f.boss ? 156+Double(i)*318:79+Double(i-4)*158
                        let y=(f.boss ? 273.0:68)+f.y
                        if f.boss {
                            c.saveGState();c.translateBy(x:x,y:273);c.scaleBy(x:0.80,y:0.80);c.translateBy(x:-x,y:-273)
                        }
                        let start=f.boss ? 0.36+Double(i)*0.12:0.43+Double(i-4)*0.165
                        if time<start {game.creature(f,x,y,f.info.size)}
                        else {game.defeatedCreature(DefeatMotion(f,start,1),x,y)}
                        if f.boss {c.restoreGState();game.label(f.info.name,x,567,24,0xffedc5,true,253)}
                    }
                }
                CGImageDestinationAddImage(dest,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:frame==0 ? 0.35:0.04]] as CFDictionary)
                if [20,32,42].contains(frame) {
                    let u=URL(fileURLWithPath:"Preview/Defeat\(frame).png")
                    let still=CGImageDestinationCreateWithURL(u as CFURL,"public.png" as CFString,1,nil)!
                    CGImageDestinationAddImage(still,image,nil);precondition(CGImageDestinationFinalize(still))
                }
            }
        }
        precondition(CGImageDestinationFinalize(dest))
        let source=CGImageSourceCreateWithURL(output as CFURL,nil)!
        precondition(CGImageSourceGetCount(source)==frames)
        print("Checked \(frames) frames of in-game defeat motion")
    }
    static func main() {
        setbuf(stdout,nil)
        let suite="DefeatTests."+UUID().uuidString,d=UserDefaults(suiteName:suite)!
        defer {d.removePersistentDomain(forName:suite)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(d))
        battle(game);controls(game)
        if let path=CommandLine.arguments.dropFirst().first {preview(game,URL(fileURLWithPath:path))}
    }
}
