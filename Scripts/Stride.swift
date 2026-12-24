// Offline walk-cycle baker. Run from the project root against the shipped neutral poses.
import Foundation
import CoreGraphics
import ImageIO

// Each foot uses an individual four-point skin and hip socket.
// Units are hundredths of the unpadded character image, origin bottom left.
private struct Foot {
    var left,right,hip,y,width,floor,phase:Double
    init(_ l:Double,_ r:Double,_ x:Double,_ top:Double,_ w:Double,_ phase:Double,_ floor:Double=0) {
        left=l;right=r;hip=x;y=top;width=w;self.phase=phase;self.floor=floor
    }
}
private struct Skeleton {
    let skin:Int,step:Double,legs:[Foot]
    init(_ color:Int,_ travel:Double,_ legs:Foot...) {skin=color;step=travel;self.legs=legs}
}

private let rigs:[Int:Skeleton]=[
    0:Skeleton(0xffd0cc,7,Foot(12,26,24,12,9,0.5,1),Foot(49,80,65,13,17,0.5),Foot(25,45,39,14,16,0)),
    2:Skeleton(0xf3d7ab,8,Foot(12,32,24,11,15,0.5,2),Foot(56,72,66,11,10,0,4),Foot(71,98,84,16,17,0.5,3),Foot(34,53,47,14,18,0)),
    3:Skeleton(0xeabf9f,8.2,Foot(17,33,32,16,12,0.5,3),Foot(55,68,65,14,11,0,3),Foot(74,87,84,15,12,0.5,1),Foot(36,49,49,14,14,0)),
    4:Skeleton(0xf5c79f,7.4,Foot(11,27,22,10,13,0.5,1),Foot(47,60,54,7,11,0,2),Foot(63,80,71,12,15,0.5,1),Foot(27,41,39,13,14,0)),
    7:Skeleton(0xe5ceef,7,Foot(28,39,36,12,8,0.5,1),Foot(51,59,57,9,8,0,2),Foot(57,76,68,13,14,0.5),Foot(38,51,47,14,14,0)),
    9:Skeleton(0x562c61,8,Foot(14,30,29,17,12,0.5,3),Foot(44,57,56,19,11,0,5),Foot(59,76,71,17,10,0.5,2),Foot(28,45,42,17,12,0)),
    10:Skeleton(0xb75a28,8,Foot(17,44,37,16,19,0,1),Foot(57,79,62,13,16,0.5)),
    11:Skeleton(0xbd7424,9,Foot(26,38,37,23,9,0.5,10),Foot(-2,14,22,26,10,0,3),Foot(94,104,87,26,10,0.5,3),Foot(70,81,70,28,10,0,3),Foot(36,47,49,27,12,0.5)),
    12:Skeleton(0xc06c3c,7,Foot(11,35,26,17,20,0.5,3),Foot(73,92,84,17,22,0.5,2),Foot(33,56,49,18,21,0)),
    13:Skeleton(0x85502a,7.8,Foot(26,51,41,14,15,0),Foot(58,84,68,14,15,0.5)),
    14:Skeleton(0xc78d37,6.8,Foot(96,102,93,35,10,0.5,12),Foot(82,91,80,30,11,0,6),Foot(15,24,26,26,9,0.5,12),Foot(3,13,12,25,13,0,5),Foot(30,61,59,24,18,0.5)),
    15:Skeleton(0xe58b29,6,Foot(19,39,32,7,15,0,1),Foot(50,77,64,8,17,0.5)),
    16:Skeleton(0xc4daf6,8,Foot(13,21,25,16,9,0.5,2),Foot(35,47,47,17,13,0,2),Foot(55,73,64,17,12,0.5,1),Foot(20,31,32,20,13,0)),
    17:Skeleton(0x528d85,6.3,Foot(60,80,71,17,16,0,7),Foot(2,22,19,24,17,0.5,5),Foot(78,102,90,23,22,0.5,4),Foot(32,54,46,24,22,0)),
    18:Skeleton(0x6e8bd6,7,Foot(32,39,37,20,9,0.5,7),Foot(75,100,86,18,20,0.5,2),Foot(1,29,14,20,24,0,2),Foot(38,62,58,20,26,0)),
    21:Skeleton(0x9f62aa,8,Foot(5,33,26,17,22,0,3),Foot(45,69,57,18,22,0.5)),
    22:Skeleton(0x63283e,8,Foot(28,40,40,16,14,0,2),Foot(55,71,58,14,13,0.5)),
    25:Skeleton(0xac7764,6,Foot(25,40,39,18,11,0.5,7),Foot(71,95,79,19,14,0.5,6),Foot(-2,21,20,28,17,0,5),Foot(35,69,58,25,22,0)),
    27:Skeleton(0x774633,6,Foot(60,87,70,15,13,0.5,4),Foot(10,47,32,18,18,0))
]

// Vertical and sloped boundaries between adjacent feet, bottom to top.
// Shared edges eliminate slivers of the old pose between rotating joints.
private let cuts:[Int:(Double,[(Double,Double)])]=[
    0:(10,[(25,30),(49,51)]),2:(11,[(32,35),(55,55),(77,70)]),
    3:(15,[(33,40),(53,57),(71,74)]),4:(9,[(27,31),(46,48),(62,62)]),
    7:(10,[(38,41),(51,55),(60,60)]),9:(14,[(29,35),(45,49),(59,63)]),
    10:(11,[(52,49)]),11:(23,[(19,28),(34,42),(61,59),(89,80)]),
    12:(15,[(33,37),(62,65)]),13:(13,[(55,55)]),
    14:(21,[(16,19),(28,39),(72,70),(95,87)]),15:(6,[(46,46)]),
    16:(15,[(20,27),(33,40),(52,55)]),17:(15,[(27,30),(57,56),(77,76)]),
    18:(16,[(30,30),(39,43),(70,74)]),21:(15,[(36,34)]),22:(12,[(47,48)]),
    25:(17,[(22,29),(36,45),(70,68)]),27:(10,[(52,52)])
]

// Avoid moving parts of the silhouette below the hip (staff, cape, tail, gauntlets).
private let edges:[Int:(Double,Double,Double,Double)] = [
    0:(0,0,78,77), 4:(0,0,83,80), 9:(0,0,77,77),
    10:(11,23,84,65), 13:(24,24,85,81), 15:(18,18,77,72),
    16:(0,0,74,73), 22:(28,32,74,69),25:(0,0,94,88),27:(0,0,88,79)
]

private func bake(_ id:Int,_ src:CGImage,_ rig:Skeleton,_ frame:Int,_ H:Double)->CGImage {
    let W=round(Double(src.width)*H/Double(src.height)),pad=ceil(H*0.13)
    let bounds=CGRect(x:0,y:0,width:W,height:H)
    let time=Double(frame)/12.0
    // In local space the creature faces left. Stance travels backwards at
    // constant speed, then the leg swings through, landing toe-first.
    return canvas(W+pad*2,H,1){ g,_ in
        g.translateBy(x:pad,y:0)
        let (level,seams)=cuts[id]!
        let (minBase,minTop,maxBase,maxTop)=edges[id] ?? (0,0,100,100)
        let boundaries=[(minBase,minTop)]+seams+[(maxBase,maxTop)]
        let order=rig.legs.indices.sorted{rig.legs[$0].left<rig.legs[$1].left}
        let top=H*level/100
        precondition(seams.count==rig.legs.count-1)
        for (i,leg) in rig.legs.enumerated() {
            let x=W*leg.hip/100,y=min(top,H*leg.y/100),half=W*leg.width/200
            let l=leg.left*W/100,r=leg.right*W/100
            let path=CGMutablePath()
            let rank=order.firstIndex(of:i)!
            let (lb,lt)=boundaries[rank],(rb,rt)=boundaries[rank+1]
            path.move(to:CGPoint(x:lb*W/100,y:-1));path.addLine(to:CGPoint(x:lt*W/100,y:top+2))
            path.addLine(to:CGPoint(x:rt*W/100,y:top+2));path.addLine(to:CGPoint(x:rb*W/100,y:-1));path.closeSubpath()
            let t=(time+leg.phase).truncatingRemainder(dividingBy:1)
            let travel=rig.step*H/100
            let swing=max(0,2*t-1)
            let horizontal=t<0.5 ? 4*t-1:cos(swing*Double.pi)
            let dx=travel*horizontal, lift=sin(swing*Double.pi)*travel*1.15
            let base=H*leg.floor/100
            let turn=horizontal*0.18-0.11*sin(2*Double.pi*swing)
            let toe=(l+r)/2
            let land=base+lift+abs(sin(turn))*(r-l)*0.24
            let ax=toe+dx+(x-toe)*cos(turn)-(y-base)*sin(turn)
            let ay=land+(x-toe)*sin(turn)+(y-base)*cos(turn)
            // Articulated joint behind the painted foot. It fills the bend
            // between an anchored socket, a flexing knee and the moving ankle.
            for outer in [true,false] {
                g.setLineWidth(half*1.57+(outer ? H*0.019:0))
                g.setLineCap(.round)
                g.setStrokeColor(rgb(outer ? 0x24152d:rig.skin))
                g.move(to:CGPoint(x:x,y:y))
                g.addQuadCurve(to:CGPoint(x:ax,y:ay),control:CGPoint(x:(x+ax)/2-travel*0.25,y:(y+ay)/2+lift*0.3))
                g.strokePath()
            }
            g.saveGState()
            g.translateBy(x:toe+dx,y:land);g.rotate(by:turn);g.translateBy(x:-toe,y:-base)
            g.addPath(path);g.clip();g.draw(src,in:bounds)
            g.restoreGState()
        }
        let keep=CGMutablePath()
        keep.addRect(bounds)
        keep.move(to:CGPoint(x:minBase*W/100,y:-1))
        keep.addLine(to:CGPoint(x:minTop*W/100,y:top-0.8))
        keep.addLine(to:CGPoint(x:maxTop*W/100,y:top-0.8))
        keep.addLine(to:CGPoint(x:maxBase*W/100,y:-1))
        keep.closeSubpath()
        g.addPath(keep);g.clip(using:.evenOdd)
        g.draw(src,in:bounds)
    }
}

@main struct Stride {
    static func main() {
        let root=URL(fileURLWithPath:"Art",isDirectory:true)
        let paint=Paint(root)
        for id in rigs.keys.sorted() {
            let im=paint.fetch(.art("mob\(id)"))
            for n in 0..<12 {
                let f=bake(id,im,rigs[id]!,n,id>24 ? 320:164)
                let url=root.appendingPathComponent("walk\(id)_\(n).png")
                let dest=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
                CGImageDestinationAddImage(dest,f,nil);precondition(CGImageDestinationFinalize(dest))
            }
        }
        print("Baked",rigs.count*12,"poses")
    }
}
