import Foundation
import ImageIO
import CoreGraphics

// Slow, repeatable playback of the in-game rig, with isolated save data.
@main struct Motion {
    static func bosses(_ game:Game,_ output:URL) {
        let frames=90
        let dest=CGImageDestinationCreateWithURL(output as CFURL,"com.compuserve.gif" as CFString,frames,nil)!
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        let actors=(0...3).map{Foe(25+$0,20+$0*20,0,0,0)}
        for frame in 0..<frames {
            autoreleasepool {
                let t=Double(frame)*0.04
                game.b.age=t
                let img=canvas(920,596,1) {g,_ in
                    game.draw={_,im,r,z,a,flip,plus in
                        g.saveGState();g.setAlpha(a);g.translateBy(x:r.midX,y:r.midY)
                        g.rotate(by:z)
                        if flip {g.scaleBy(x:-1,y:1)}
                        if plus {g.setBlendMode(.plusLighter)}
                        g.draw(im,in:rect(0,0,r.width,r.height));g.restoreGState()
                    }
                    defer {game.draw=nil}
                    game.fill(460,298,920,596,0x0b1024)
                    for (i,f) in actors.enumerated() {
                        let cx=234+452*Double(i%2),cy=445-294*Double(i/2),c=f.info.color
                        let charging=t>=0.32 && t<1.62
                        f.cast=charging ? 1.62-t:0;f.charge=1.30
                        f.strike=t>=1.62 ? max(0,1.90-t):0
                        f.flight=t>=2.16 && t<3.28 ? BossFlight(origin:.zero,destination:80,elapsed:t-2.16):nil
                        let lift=f.flight?.lift ?? 0
                        let size=[189.0,157,194,162][i]
                        let x=cx+16-38*lift,y=cy-82+44*lift
                        game.box(cx,cy,440,284,21,0x253459,0x13182e,0x405278)
                        game.light("haze",c,x,cy+9,274,0.29)
                        game.light("sigil",c,x,cy+12,210,charging ? (t-0.30)*0.6:0.14,-t*1.6)
                        game.light("ring",c,x,cy-82,181,0.68,0,0.15)
                        if let arc=f.flight {
                            game.light("haze",c,x+84,y+56,232,0.7*arc.tuck,0,0.23)
                        }
                        game.creature(f,x,y,size)
                        game.label(f.info.name,cx-94,cy-114,19,game.white,false,214)
                        game.label(f.info.attack,cx+106,cy-114,16,c,false,182)
                    }
                }
                let delay=frame==42 ? 0.16:frame==0 ? 0.35:0.05
                CGImageDestinationAddImage(dest,img,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
            }
        }
        precondition(CGImageDestinationFinalize(dest))
        let check=CGImageSourceCreateWithURL(output as CFURL,nil)!
        precondition(CGImageSourceGetCount(check)==frames)
        print("Rendered and checked all",frames,"boss motion preview frames.")
    }
    static func main() {
        let suite="Motion."+UUID().uuidString
        let defaults=UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(defaults))
        let output=URL(fileURLWithPath:CommandLine.arguments[1])
        if CommandLine.arguments.contains("--boss") {bosses(game,output);return}
        let swords=CommandLine.arguments.contains("--sword")
        let frames=40
        let dest=CGImageDestinationCreateWithURL(output as CFURL,"com.compuserve.gif" as CFString,frames*2,nil)!
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        let models=(0...3).map { j -> Profile in
            var p=Profile(job:j)
            p.worn=[Gear(slot:0,level:[24,1,73,45][j],rarity:1)]
            return p
        }
        for i in 0...1 {
            let styles:[[AttackStyle]]=[[.slash,.thrust,.shoot,.nearCut],[.thrust,.slash,.shoot,.farCut]]
            let names=[["ฟาด","แทง","ง้างยิง","ฟันมือหน้า"],["แทง","ฟาด","ง้างยิง","ฟันมือหลัง"]]
            for n in 0..<frames {
                autoreleasepool {
                    let t=Double(n)/Double(frames)
                    let img=canvas(swords ? 944:800,swords ? 418:552,1.25){g,_ in
                        game.draw={_,im,r,z,alpha,flip,plus in
                            g.saveGState()
                            g.setAlpha(alpha);g.translateBy(x:r.midX,y:r.midY)
                            g.rotate(by:z)
                            if flip {g.scaleBy(x:-1,y:1)}
                            if plus {g.setBlendMode(.plusLighter)}
                            g.draw(im,in:rect(0,0,r.width,r.height));g.restoreGState()
                        }
                        defer {game.draw=nil}
                        if swords {
                            game.fill(472,209,944,418,0x0b1024)
                            let dir=i==0 ? 1.0 : -1.0
                            var model=models[0]
                            model.worn=[Gear(slot:0,level:i==0 ? 1:95,rarity:1)]
                            for j in 0...1 {
                                let cx=240+464*Double(j),fx=cx-dir*(j==0 ? 25:65)
                                let color=j==0 ? 0xffcc77:0x63e2ec
                                game.box(cx,209,454,400,18,0x203052,0x10192f,0x405478)
                                game.light("haze",color,fx,173,266,0.23)
                                game.light("sigil",color,fx,164,206,0.12)
                                game.light("ring",color,fx,72,192,0.83,0,0.14)
                                game.label(j==0 ? "ฟาดสองมือ":"แทงมือเดียว",cx,37,23,color,true,280)
                                let m=HeroMotion(attack:t,style:j==0 ? .slash:.thrust)
                                game.previewAvatar(model,fx,72,174,dir,m)
                            }
                            return
                        }
                        game.fill(400,276,800,552,0x0b1024)
                        for (j,model) in models.enumerated() {
                            let c=model.hero.hue,cx=204+392*Double(j%2),cy=412-272*Double(j/2)
                            let fx=cx-(j<2 ? 26:12),fy=cy-78
                            game.box(cx,cy,384,264,17,0x203052,0x121b36,0x405478)
                            game.light("haze",c,fx,cy+10,200,0.26)
                            game.light("sigil",c,fx,cy+9,161,0.13)
                            game.light("ring",c,fx,fy,141,0.83,0,0.14)
                            game.label(model.hero.hero,cx-139,cy-104,20,0xfff2d5,true,96)
                            game.label(model.hero.weapon+"   /   "+names[i][j],cx+89,cy-104,16,c,false,166)
                            let m=HeroMotion(attack:t,style:styles[i][j],aim:i==0 ? 0:0.21)
                            game.previewAvatar(model,fx,fy,105,1,m)
                        }
                    }
                    if let check=CommandLine.arguments.dropFirst(2).first(where: { $0 != "--sword" }),[0,4,6,8,11,13,16,18,20,23,26,32,36].contains(n) {
                        let file=URL(fileURLWithPath:check+"/shot-\(i)-\(n).png")
                        let out=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
                        CGImageDestinationAddImage(out,img,nil);precondition(CGImageDestinationFinalize(out))
                    }
                    let delay=n==0 ? 0.53:n==8 || n==16 || n==24 ? 0.14:0.05
                    let options=[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]]
                    CGImageDestinationAddImage(dest,img,options as CFDictionary)
                }
            }
        }
        precondition(CGImageDestinationFinalize(dest))
        let src=CGImageSourceCreateWithURL(output as CFURL,nil)!
        precondition(CGImageSourceGetCount(src)==2*frames)
        print("Rendered",2*frames,"frames.")
    }
}
