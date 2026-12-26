import Foundation
import CoreGraphics
import ImageIO

@main struct WorldTour {
    static let starts=[1,4,7,11,14,17,21,24,27,31,34,37,41,44,47,51]
    static func inspect(_ game:Game) {
        let b=game.b
        b.p.highest=50
        var names=Set<String>(),inhabitants=Set<Int>()
        var layers=Set<Ink>()
        game.draw={key,_,_,_,_,_,_ in layers.insert(key)}
        for t in 0..<15 {
            for n in starts[t]..<starts[t+1] {
                b.load(n)
                let st=b.stage
                precondition(st.id==n && st.theme==t && st.variant==n-starts[t])
                precondition(names.insert(st.name).inserted)
                let boss=[10:25,20:26,30:27,40:28][n]
                precondition(st.boss==boss && st.pair.count==2 && st.pair[0] != st.pair[1])
                let normal=b.enemies.filter{!$0.boss}
                precondition(b.enemies.count==40 && normal.count==st.count && Set(normal.map{$0.species})==Set(st.pair))
                precondition(b.enemies.filter{$0.boss}.map{$0.species}==[boss].compactMap{$0})
                inhabitants.formUnion(b.enemies.map{$0.species})
                let drift=game.paint.fetch(.art("drift\(t)"))
                precondition(drift.width>70 && drift.height>70)
                for w in [1067.0,1300,1450] {
                    game.w=w
                    b.p.reduced=false
                    b.clock=5.7-Double(st.variant)*0.48-Double(st.variant)*1.45+0.15
                    layers.removeAll()
                    game.render()
                    precondition(layers.contains(.art("vista\(t)")) && layers.contains(.art("path\(t)")))
                    precondition(layers.contains(.flare("fork",0x60beff)) == (44...46).contains(n))
                    b.p.reduced=true
                    layers.removeAll()
                    game.sky(st,1)
                    precondition(!layers.contains(.flare("fork",0x60beff)))
                }
            }
        }
        precondition(inhabitants==Set(0...28) && Set(Species.all.map{$0.name}).count==29)
        for i in inhabitants {
            let image=game.paint.fetch(.art("portrait\(i)"))
            precondition(image.width==image.height && image.width>=400)
            layers.removeAll()
            game.cardPortrait(i,300,300,240)
            precondition(layers.contains(.art("portrait\(i)")))
        }
        precondition(game.paint.cache.keys.filter{key in
            if case .art(let n)=key {return n.hasPrefix("path") || n.hasPrefix("vista")}
            return false
        }.count<=6)
        game.draw=nil
        game.w=1300
        b.p.reduced=false
        print("50 mapped stages at 3 widths, 15 scenery sets, 40 spawns per stage, 25 species, 4 bosses and 29 portraits passed.")
        print("Lightning on stages 44–46 only, reduced motion and scenery eviction passed.")
    }

    static func board(_ game:Game,_ maps:Bool) {
        let w=1700.0,h=maps ? 1480.0:2310.0
        let image=canvas(w,h,1) {g,bounds in
            g.drawLinearGradient(gradient(rgb(0x14142c),rgb(0x080f24)),start:.zero,end:CGPoint(x:w,y:h),options:[])
            func text(_ s:String,_ x:Double,_ y:Double,_ size:Int,_ color:Int,_ alignment:Double=0.5) {
                let img=game.paint.fetch(.label(s,size,color,false))
                let width=Double(img.width)*0.5
                g.draw(img,in:rect(x+(0.5-alignment)*width,h-y,width,Double(img.height)*0.5))
            }
            func tile(_ name:String,_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ color:Int,_ border:Double) {
                let frame=CGRect(x:x,y:h-y-height,width:width,height:height)
                let shape=CGPath(roundedRect:frame,cornerWidth:17,cornerHeight:17,transform:nil)
                g.saveGState()
                g.addPath(shape);g.clip()
                g.draw(game.paint.fetch(.art(name)),in:frame)
                g.restoreGState()
                g.setStrokeColor(rgb(color));g.setLineWidth(border);g.addPath(shape);g.strokePath()
            }
            let gold=0xffda92,white=0xebf4ff
            text(Game.gameTitle.uppercased(),35,51,38,gold,0)
            text(maps ? "เส้นทางผจญภัย   /   50 ด่าน":"สมุดการ์ด   /   25 มอนสเตอร์   +   4 บอส",1665,51,31,white,1)
            g.setFillColor(rgb(0x38415c));g.fill(CGRect(x:36,y:h-92,width:1628,height:2))
            if maps {
                for t in 0..<15 {
                    let x=36+Double(t%3)*548,y=119+Double(t/3)*271
                    let n=starts[t],stage=Stage(n)
                    tile(stage.backdrop,x,y,532,217,0x475473,2)
                    text(String(format:"%02d – %02d",n,starts[t+1]-1),x+1,y+239,23,gold,0)
                    text(stage.area,x+534,y+239,24,white,1)
                }
            } else {
                for i in 0...28 {
                    let boss=i>=25
                    let x=boss ? 39+Double(i-25)*412:36+Double(i%5)*328
                    let y=boss ? 1865.0:117+Double(i/5)*346
                    let size=boss ? 386.0:304.0
                    let species=Species.all[i]
                    tile("portrait\(i)",x,y,size,size,boss ? gold:species.color,boss ? 6:2)
                    text(boss ? "MAP \((i-24)*10)   /   \(species.name)":species.name,x+size/2,y+size+20,24,boss ? gold:white)
                }
            }
        }
        let file=URL(fileURLWithPath:"Preview/"+(maps ? "WorldTour":"WorldCards")+".png")
        let dest=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,image,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
    static func main() {
        let name="SBS.Test.Tour."+UUID().uuidString
        let defaults=UserDefaults(suiteName:name)!
        defer {defaults.removePersistentDomain(forName:name)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(defaults))
        game.play(0)
        inspect(game)
        board(game,true)
        board(game,false)
    }
}