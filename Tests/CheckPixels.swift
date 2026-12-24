import Foundation
import CoreGraphics
@main struct CheckPixels {
    static func main() {
        let key="PixelCheck."+UUID().uuidString
        let d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(d))
        let dims:[(Double,Double)]=[(78,84),(83,84),(98,88),(85,89),(102,106),(141,146)]
        let size=320
        func layer()->CGContext {
            let ctx=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.scaleBy(x:2,y:2)
            return ctx
        }
        let icon=layer(),marks=layer()
        var checked=0,bad=0
        for job in 0...3 {
            game.b.p=Profile(job:job)
            for slot in 0...(job==0 ? 5:0) {
                for tier in 1...10 {
                    let g=Gear(slot:slot,level:tier*10,rarity:0,star:true,bossID:27,upgrade:Upgrade(rank:20,socket:Affix(1,2),socket2:Affix(2,5),star10:Affix(0,2),star20:Affix(3,12)))
                    for (w,h) in dims {
                        icon.clear(CGRect(x:0,y:0,width:160,height:160))
                        marks.clear(CGRect(x:0,y:0,width:160,height:160))
                        game.draw={ink,im,r,rot,_,_,_ in
                            let ctx:CGContext
                            switch ink {
                            case .forged:ctx=icon
                            case .label,.jewel:ctx=marks
                            default:return
                            }
                            ctx.saveGState();ctx.translateBy(x:r.midX,y:r.midY);ctx.rotate(by:rot)
                            ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
                        }
                        game.gearCell(g,80,80,w,h);game.draw=nil
                        let a=icon.data!.assumingMemoryBound(to:UInt8.self)
                        let b=marks.data!.assumingMemoryBound(to:UInt8.self)
                        var n=0,pixA=0,pixB=0
                        for i in 0..<(size*size) {
                            if a[i*4+3]>16 {pixA+=1;if b[i*4+3]>16 {n+=1}}
                            if b[i*4+3]>16 {pixB+=1}
                        }
                        precondition(pixA>100 && pixB>100)
                        if n>0 {bad+=1;if bad<=20 {print(job,slot,tier,w,h,n)}}
                        checked+=1
                    }
                }
            }
        }
        print("Checked \(checked) item images with +20, two gems and level. Overlaps: \(bad)")
        if bad>0 {exit(1)}
    }
}