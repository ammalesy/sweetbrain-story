// Import the original texture sheets. Coordinates use a 1254-unit square.
import Foundation
import CoreGraphics
import ImageIO

let fm=FileManager.default
let dest=URL(fileURLWithPath:"SweetBrainStory/Art")
let files=try! fm.contentsOfDirectory(at:URL(fileURLWithPath:"generated_images"),includingPropertiesForKeys:nil)
func save(_ img:CGImage,_ key:String) {
    let url=dest.appendingPathComponent(key+".png")
    let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(out,img,nil);precondition(CGImageDestinationFinalize(out))
}
func read(_ prefix:String)->CGImage {
    let url=files.first{$0.lastPathComponent.hasPrefix("exec-"+prefix)}!
    return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL,nil)!,0,nil)!
}
func crop(_ source:CGImage,_ l:Int,_ t:Int,_ r:Int,_ bottom:Int)->CGImage {
    let s=Double(source.width)/1254
    return source.cropping(to:CGRect(x:Double(l)*s,y:Double(t)*s,width:Double(r-l)*s,height:Double(bottom-t)*s))!
}
func trim(_ img:CGImage)->CGImage {
    let w=img.width,h=img.height,n=w*h
    let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img,in:CGRect(x:0,y:0,width:w,height:h))
    let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
    var seen=[Bool](repeating:false,count:n),keep=seen, largest=[Int]()
    for i in 0..<n where !seen[i] && bytes[4*i+3]>92 {
        var points=[i],j=0;seen[i]=true
        while j<points.count {
            let at=points[j];j+=1
            for k in [at-1,at+1,at-w,at+w] where k>=0 && k<n && !seen[k] && abs(k%w-at%w)<=1 && bytes[4*k+3]>92 {
                points.append(k);seen[k]=true
            }
        }
        if points.count>largest.count {largest=points}
    }
    for i in largest {keep[i]=true}
    for _ in 0..<3 {
        var next=keep
        for i in 0..<n where keep[i] {
            for k in [i-1,i+1,i-w,i+w] where k>=0 && k<n && abs(k%w-i%w)<=1 && bytes[4*k+3]>8 {next[k]=true}
        }
        keep=next
    }
    var l=w,t=h,r=0,b=0
    for i in 0..<n {
        if !keep[i] {for c in 0...3 {bytes[4*i+c]=0}}
        else {l=min(l,i%w);t=min(t,i/w);r=max(r,i%w);b=max(b,i/w)}
    }
    return ctx.makeImage()!.cropping(to:CGRect(x:l,y:t,width:r-l+1,height:b-t+1))!
}
func sheet(_ source:CGImage,_ x:[[Int]],_ y:[Int],_ key:String,_ start:Int=0) {
    var num=start
    for i in 0..<(y.count-1) {
        let bounds=x[i%x.count]
        for j in 0..<(bounds.count-1) {
            let im=trim(crop(source,bounds[j],y[i],bounds[j+1],y[i+1]))
            print(key,num,im.width,im.height)
            save(im,key+String(num));num+=1
        }
    }
}
func scenery(_ prefix:String,_ start:Int,_ div:[Int]) {
    let s=read(prefix)
    for i in 0..<3 {save(crop(s,1,div[i]+4,1253,div[i+1]-4),"bg\(i+start)")}
}
@main struct Import {
static func main(){
    scenery("1b8b",0,[0,417,835,1254])
    sheet(read("bf4a"),[[0,243,478,730,985,1254],[0,232,478,730,984,1254],[0,247,485,722,993,1254],[0,246,478,740,995,1254],[0,236,458,729,989,1254]],[0,256,500,731,978,1254],"strike")
    sheet(read("1c5c"),[[0,634,1254],[0,623,1254]],[0,606,1254],"strike",25)
    sheet(read("60d19"),[[0,300,603,893,1254],[0,305,619,907,1254],[0,280,598,895,1254],[0,282,602,889,1254]],[0,292,619,939,1254],"hero")
    sheet(read("cbd64"),[[0,247,490,743,996,1254],[0,242,476,735,991,1254],[0,242,493,731,992,1254],[0,240,481,735,989,1254],[0,256,477,736,990,1254]],[0,256,499,742,990,1254],"mob")
    sheet(read("c49a2"),[[0,1254]],[0,282,533,731,972,1254],"ground")
    let icons=read("80353")
    for i in 0..<16 {
        let x=Int(Double(i%4)*313.5), y=Int(Double(i/4)*313.5)
        let im=crop(icons,x+6,y+6,x+307,y+307)
        let round=canvas(160,160,1.6){g,b in g.addEllipse(in:b);g.clip();g.draw(im,in:b)}
        save(round,"skill\(i)")
    }
    let ctx=CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
    let bg=read("1b8b")
    ctx.draw(bg,in:CGRect(x:-1328,y:-2048,width:3072,height:3072))
    let head=trim(crop(read("60d19"),0,0,300,292))
    ctx.draw(head,in:CGRect(x:-327,y:-598,width:1610,height:1640))
    save(ctx.makeImage()!,"AppIcon")
    if CommandLine.arguments.count>=3 {
        sheet(read(CommandLine.arguments[1]),[[0,627,1254]],[0,627,1254],"mob",25)
        scenery(CommandLine.arguments[2],3,[0,418,836,1254])
    }
}
}
