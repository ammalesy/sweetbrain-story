import Foundation
import CoreGraphics

extension SkyCitadel {
    // Cut the actual end tiles inside the outer columns. Never stroke a
    // closed shape over the floor, which would leave a vertical splice.
    static func fracturedRoad(_ tile:CGImage,left:Bool,right:Bool)->CGImage {
        let inset=108.0
        let w=Double(tile.width),h=Double(tile.height)
        let start=left ? inset:0,end=right ? w-inset:w
        return canvas(end-start,h,1) {g,r in
            g.draw(tile,in:CGRect(x:-start,y:0,width:w,height:h))
            for mirror in [false,true] where mirror ? right:left {
                g.saveGState()
                g.translateBy(x:mirror ? r.width:0,y:h)
                g.scaleBy(x:mirror ? -1:1,y:-1)
                let cut=CGMutablePath()
                cut.move(to:CGPoint(x:34,y:-1))
                let points=mirror
                    ? [(27,9),(39,16),(14,32),(16,45),(8,53),(12,67),(42,78),(35,89),(64,99),(50,121),(71,132),(60,149),(89,176)]
                    : [(13,15),(19,22),(6,37),(12,43),(9,54),(28,61),(19,69),(44,82),(37,95),(54,107),(45,117),(78,137),(69,146),(91,176)]
                for (x,y) in points {cut.addLine(to:CGPoint(x:x,y:y))}
                g.setLineJoin(.bevel)
                for (width,color) in [(11.0,0x121425),(6.0,0x344460),(2.0,0x91ddff)] {
                    g.setLineWidth(width);g.setStrokeColor(rgb(color,0.85))
                    g.addPath(cut);g.strokePath()
                }
                cut.addLine(to:CGPoint(x:-1,y:h+1))
                cut.addLine(to:CGPoint(x:-1,y:-1))
                g.setBlendMode(.clear);g.addPath(cut);g.fillPath()
                g.restoreGState()
            }
        }
    }
}

// The perspective skirting slopes up at the back, while the street and
// elevated terraces are flat. Bake a recessed footing into the cached art
// before mirroring it. Piers, open stalls and lookouts keep their open legs.
enum StreetFoundation {
    // Grade only the cached Osaka high-rises. Keep the light from amber
    // interiors, coloured signs and bright neon against charcoal cladding.
    private static func charcoal(_ pixels:UnsafeMutablePointer<UInt8>,_ w:Int,_ h:Int,_ stride:Int) {
        for y in 0..<h {
            var p=pixels.advanced(by:y*stride)
            for _ in 0..<w {
                let r=Int(p[0]),g=Int(p[1]),b=Int(p[2])
                let peak=max(r,g,b),chroma=peak-min(r,g,b)
                let warm=min((r-b)*4,(r-72)*3)
                let glow=min((peak-142)*3,(chroma-34)*4)
                let keep=min(256,max(0,warm,glow,(peak-224)*6))
                let luma=(3*r+6*g+b)/10
                let black=luma*(256-keep)/256
                p[0]=UInt8((r*keep+black*72)/256)
                p[1]=UInt8((g*keep+black*80)/256)
                p[2]=UInt8((b*keep+black*96)/256)
                p=p.advanced(by:4)
            }
        }
    }
    static let facades:Set<String>=Siam2126.solid.union(JapanStreet.solid).union(JapanStreet.futureSolid).union([
        "camp0House0","camp0House1","camp0House2",
        "riverPalm","riverLoft","riverBrick","riverBreeze","riverFern","riverSolar",
        "riverDuck","riverMango","riverCraft","riverSilk","riverBloom","riverBazaar",
        "riverCafe","riverRoast","riverHotel","riverLodge","riverCabin","riverGarden","riverVilla"
    ])

    static func render(_ art:CGImage,name:String,paint:Paint)->CGImage {
        let w=art.width,h=art.height,continuous=Siam2126.solid.contains(name) || JapanStreet.solid.contains(name) || JapanStreet.futureSolid.contains(name)
        return canvas(Double(w),Double(h),1) {g,bounds in
            g.draw(art,in:bounds)
            // Mount on the solid second-storey panel, below the camp NPC.
            if name==Siam2126.station.asset || name==Siam2126.metro.asset {
                let panel=name==Siam2126.station.asset ? rect(189,550-290,96,96):rect(235,413-142,106,106)
                g.draw(paint.fetch(.art("neonRailBadge")),in:panel)
            }
            HouseGlass.draw(name,g,bounds.height)
            guard let pixels=g.data?.assumingMemoryBound(to:UInt8.self) else {return}
            if paint.inOsaka && JapanStreet.osakaHighRises.contains(name) {
                charcoal(pixels,w,h,g.bytesPerRow)
            }
            // Only trace the plinth. Windows and overhanging eaves are higher
            // than this band. Bitmap rows run from the top, drawing from below.
            let band=min(w/10,h/5),stride=g.bytesPerRow
            var foot=[CGRect]()
            for x in 0..<w {
                // Neon counters have a projecting lip above a recessed plinth.
                // Back the whole lip to avoid a slit between the two edges.
                let rows=0..<band
                func solid(_ y:Int)->Bool {pixels[(h-1-y)*stride+4*x+3]>=160}
                if let y=continuous ? rows.last(where:solid):rows.first(where:solid) {
                    foot.append(CGRect(x:x,y:0,width:1,height:y+1))
                }
            }
            guard let left=foot.first?.minX,let right=foot.last?.maxX else {return}
            // Sample the solid face of the side trim, clear of its ink outline.
            // Wood, stone and painted walls each cast a different coloured shadow.
            let inset=max(1,w/42)
            guard let rim=foot.last(where:{$0.minX<=right-CGFloat(inset)}) else {return}
            let row=max(0,h-Int(rim.maxY)-inset/2)
            let sample=pixels.advanced(by:row*stride+Int(rim.minX)*4)
            func shade(_ light:Double)->CGColor {
                CGColor(red:Double(sample[0])*light/255,green:Double(sample[1])*light/255,
                        blue:Double(sample[2])*light/255,alpha:1)
            }
            let stone=gradient(shade(1.08),shade(0.55))
            g.setBlendMode(.destinationOver)
            g.clip(to:foot)
            g.setFillColor(rgb(0x211927))
            g.fill(CGRect(x:left,y:0,width:right-left,height:3))
            for edge in [left,right-2] {g.fill(CGRect(x:edge,y:0,width:2,height:CGFloat(band)))}
            // Fade from the lit outside corner towards the underside of the trim.
            g.drawLinearGradient(stone,start:CGPoint(x:right,y:0),end:CGPoint(x:rim.minX,y:rim.maxY),
                                 options:[.drawsAfterEndLocation])
        }
    }
}

// Glaze the furnished rooms once when the facade enters the texture cache.
// Coordinates follow the source artwork from the top left. Each row lists
// the jambs and mullions, stopping above foreground railings and furniture.
private enum HouseGlass {
    static func draw(_ name:String,_ g:CGContext,_ height:CGFloat) {
        let neon=name.hasPrefix("neon")
        func row(_ top:CGFloat,_ bottom:CGFloat,_ edges:[CGFloat]) {
            let h=bottom-top,y=height-bottom
            for (left,right) in zip(edges,edges.dropFirst()) {
                let pane=CGRect(x:left,y:y,width:right-left,height:h)
                g.saveGState()
                g.clip(to:pane)
                let tint=gradient(rgb(0x89deff,neon ? 0.19:0.11),rgb(0x80adf8,0.025))
                g.drawLinearGradient(tint,start:CGPoint(x:left,y:y+h),end:CGPoint(x:left,y:y),options:[])
                // A single sky reflection continues across neighbouring panes.
                let step:CGFloat=neon ? 171:215
                for x in stride(from:edges[0]+step*0.42,through:right+h*0.65,by:step) {
                    let a=CGPoint(x:x,y:y+h),b=CGPoint(x:x-h*0.65,y:y)
                    for (dx,width,light) in [(0.0,0.13,0.17),(0.109,0.028,0.22)] {
                        g.setStrokeColor(rgb(0xe0faff,light))
                        g.setLineWidth(step*width)
                        g.move(to:CGPoint(x:a.x+step*dx,y:a.y))
                        g.addLine(to:CGPoint(x:b.x+step*dx,y:b.y))
                        g.strokePath()
                    }
                }
                if neon {
                    // Two half-frames meet at each upright. The thin inner lip
                    // catches light without whitening the view into the room.
                    g.setStrokeColor(rgb(0x141926,0.92));g.setLineWidth(5)
                    g.stroke(pane)
                    g.setStrokeColor(rgb(0xd2f7ff,0.66));g.setLineWidth(1.3)
                    g.move(to:CGPoint(x:left+3,y:y+h-2))
                    g.addLine(to:CGPoint(x:left+3,y:y+3))
                    g.addLine(to:CGPoint(x:right-2,y:y+3))
                    g.strokePath()
                }
                g.restoreGState()
            }
        }
        switch name {
        case "neonHome":
            row(94,213,[89,182,244,306,397])
            row(275,404,[73,149,229,309,399])
        case "neonFlat":
            row(78,211,[115,161,199,281,365])
            row(275,404,[72,160,238,317,402])
        case "neonVilla":
            row(90,211,[77,174,245,317,401])
            row(273,414,[71,166,244,323,404])
        case "neonCondo":
            row(68,185,[125,171,222,273,302])
            row(237,353,[125,164,218,272,302])
            row(431,539,[93,126,164,218,273,302,324])
        case "neonHotel":
            for top:CGFloat in [66,240] {row(top,top+116,[130,201,273,302])}
            row(433,540,[95,134,210,286,323])
        case "neonLodge":
            row(65,188,[137,210,283,304])
            row(240,355,[136,164,224,283,304])
            row(434,542,[88,118,158,196,232,272,306,333])
        case "riverPalm":
            row(143,229,[72,155,242,291,348])
            row(143,229,[411,507])
            row(392,514,[164,240,313,380,508])
        case "riverLoft":
            row(143,229,[70,113,188,238,274])
            row(143,229,[321,375,427])
            row(392,515,[70,130,247,313,379,508])
        case "riverBreeze":
            row(167,221,[76,171,257])
            row(167,221,[300,373,449])
            row(394,554,[60,166,262])
            row(394,554,[304,381,461])
        case "riverBrick":
            row(89,221,[154,186,236,292,346,397,419])
            row(410,555,[358,392])
            row(425,555,[487,517])
        case "riverFern":
            row(168,260,[66,103,142,194,249,315,365,410,452])
            row(405,542,[66,98,187,247,315])
        case "riverSolar":
            row(172,265,[67,133,182,239,303,368,400])
            row(408,544,[72,133,195,244,303,353])
        case "riverCabin":
            row(106,236,[200,284,401,494,580])
            row(236,327,[308,401,494,580])
        case "riverVilla":
            row(126,191,[98,162,232,326,391,441,502])
            row(307,440,[100,162,185,286,373,503])
        case "riverGarden":
            row(89,176,[154,227,295,419,502,575])
            row(294,446,[163,245,356,482,534,581])
        case "riverHotel","riverLodge":
            let tops:[CGFloat]=name=="riverHotel" ? [150,320,486,649]:[169,342,506,669]
            for top in tops {
                for x:CGFloat in [81,286,486] {row(top,top+51,[x,x+144])}
            }
        default:break
        }
    }
}

// A signal is visual scenery. No contact volume or influence on auto travel.
enum WalkSignal:Int {
    case stop,walk,dark
    init(clock:Double) {
        let phase=clock.truncatingRemainder(dividingBy:12)
        if phase>=7 {self = .stop}
        else if phase>=4 && Int(phase*4)%2==0 {self = .dark}
        else {self = .walk}
    }

    // Paint into the asphalt once, in the same texture as the kerb and
    // drain covers. Perspective converges towards the rear of the sidewalk.
    static func pavement(_ path:CGImage,theme:Int)->CGImage {
        canvas(Double(path.width),Double(path.height),1) {g,r in
            g.draw(path,in:r)
            let sx=r.width/922,sy=r.height/241
            g.translateBy(x:r.midX,y:r.height)
            g.scaleBy(x:sx,y:-sy)
            // Wet granite reflects the lanterns under the paint. Keep the
            // stripes on the top plane, clear of the vertical kerb.
            let wet=theme==7 || theme==10
            if !wet {
                // Carry the bare aggregate across the break in the tactile strip.
                g.saveGState()
                g.clip(to:CGRect(x:-175,y:37,width:350,height:26))
                g.scaleBy(x:1,y:-1)
                g.draw(path,in:CGRect(x:-461,y:-273,width:922,height:241))
                g.restoreGState()
            }
            let front:Double=wet ? 88:81
            for lane in -4...4 {
                let x=Double(lane)*37
                g.move(to:CGPoint(x:(x-11)*0.91,y:6))
                g.addLine(to:CGPoint(x:(x+11)*0.91,y:6))
                g.addLine(to:CGPoint(x:x+12,y:front))
                g.addLine(to:CGPoint(x:x-12,y:front))
                g.closePath()
            }
            g.clip()
            g.setBlendMode(.screen)
            g.setFillColor(rgb(theme>=9 ? 0xbefaff:0xf5f2df,wet ? 0.63:0.72))
            g.fill(CGRect(x:-166,y:5,width:332,height:front-4))
            if wet {
                g.setBlendMode(.multiply)
                g.setAlpha(0.32)
                g.saveGState()
                g.scaleBy(x:1,y:-1)
                g.draw(path,in:CGRect(x:-461,y:-241,width:922,height:241))
                g.restoreGState()
                g.setAlpha(1)
            }
            // Flecks of weathered paint are fixed to the world, never the camera.
            g.setBlendMode(.normal)
            g.setFillColor(rgb(0x514f52,0.26))
            for i in 0..<440 {
                let x=Double((i*193)%653)/2-163
                let y=Double((i*113+i*i)%223)/3+6
                g.fillEllipse(in:rect(x,y,i%5==0 ? 1.8:0.85,1.4))
            }
        }
    }

    func texture()->CGImage {
        canvas(56,206,2) {g,_ in
            func housing(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ color:Int) {
                let path=CGPath(roundedRect:rect(x,y,w,h),cornerWidth:r,cornerHeight:r,transform:nil)
                g.addPath(path);g.setFillColor(rgb(color));g.fillPath()
            }
            housing(28,72,12,144,4,0x273042)
            housing(27,72,8,142,3,0x8194ac)
            housing(25,71,2,140,1,0xe4eef8)
            housing(28,6,23,12,3,0x364254)
            housing(28,13,16,7,2,0x526477)
            housing(28,150,53,107,7,0x202535)
            housing(28,151,49,102,5,0x7d90a4)
            for walk in [false,true] {
                let y=walk ? 126.0:176.0
                housing(28,y,45,47,5,0x0b1321)
                housing(28,y+21,47,5,2,0x354155)
                let lit=walk ? self == .walk:self == .stop
                let color=rgb(lit ? (walk ? 0x51ffbc:0xff5846):0x2b3848)
                g.saveGState()
                if lit {g.setShadow(offset:.zero,blur:5,color:color)}
                g.setFillColor(color);g.setStrokeColor(color)
                g.setLineWidth(3.6);g.setLineCap(.round);g.setLineJoin(.round)
                let x=walk ? 30.0:28.0
                g.fillEllipse(in:rect(x,y+12,7,7))
                func limb(_ points:[(Double,Double)]) {
                    g.beginPath()
                    for (i,p) in points.enumerated() {
                        let v=CGPoint(x:28+p.0,y:y+p.1)
                        if i==0 {g.move(to:v)} else {g.addLine(to:v)}
                    }
                    g.strokePath()
                }
                if walk {
                    limb([(-10,-1),(-6,5),(1,6),(5,1),(10,0)])
                    limb([(-10,-15),(-3,-5),(4,-8),(8,-15)])
                    g.setLineWidth(6);limb([(1,5),(-3,-5)])
                } else {
                    limb([(-7,-3),(-7,5),(7,5),(7,-3)])
                    limb([(-4,-15),(-4,-3),(4,-3),(4,-15)])
                    g.setLineWidth(7);limb([(0,5),(0,-4)])
                }
                g.restoreGState()
            }
        }
    }
}

// Two festoons share a centre post. Every lantern swings about its own
// attachment on the static cable, with a small delay along the span.
enum OsakaLanterns {
    static let span=390.0,drop=26.0
    static func pivot(_ i:Int)->Joint {
        let u=(Double(i%6)+0.5)/6
        return Joint((i<6 ? u-1:u)*span,154-4*drop*u*(1-u))
    }
    static func cable()->CGImage {
        canvas(820,182) { g,_ in
            g.setLineCap(.round)
            for start in [20.0,410] {
                for (dy,color,weight) in [(0.0,0x241026,4.0),(0.8,0xf4b95e,1.2)] {
                    g.move(to:CGPoint(x:start,y:154+dy))
                    g.addQuadCurve(to:CGPoint(x:start+span,y:154+dy),
                                   control:CGPoint(x:start+span/2,y:154+dy-2*drop))
                    g.setStrokeColor(rgb(color));g.setLineWidth(weight);g.strokePath()
                }
            }
            for x in [20.0,410,800] {
                func trim(_ y:Double,_ w:Double,_ h:Double,_ a:Int,_ b:Int) {
                    let path=CGPath(roundedRect:rect(x,y,w,h),cornerWidth:1.5,cornerHeight:1.5,transform:nil)
                    g.saveGState();g.addPath(path);g.clip()
                    g.drawLinearGradient(gradient(rgb(a),rgb(b)),start:CGPoint(x:x-w/4,y:0),
                                         end:CGPoint(x:x+w/2,y:0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                    g.restoreGState();g.addPath(path);g.setStrokeColor(rgb(0x371321));g.setLineWidth(1.3);g.strokePath()
                }
                trim(87,11,144,0xda3922,0x600e14)
                trim(28,18,34,0x893422,0x451223)
                for y in [44.0,151,158] {trim(y,17,5,0xffde72,0xb75d13)}
                g.setFillColor(rgb(0xffcc5e));g.setStrokeColor(rgb(0x55211e))
                g.addEllipse(in:rect(x,166,12,13));g.drawPath(using:.fillStroke)
            }
        }
    }
}

extension Game {
    private func crossing(_ x:Double,_ base:Double) {
        guard x > -205,x<w+205,base > -206 else {return}
        let state=WalkSignal(clock:p.reduced ? 0:b.clock)
        let foot=base+6
        for side in [-1.0,1] {
            let pole=x+side*181
            light("haze",0x0c1421,pole,foot,50,0.89,0,0.20,false,false)
            send(.walkSignal(state),pole,foot+103,56,206)
            if state != .dark {
                let green=state == .walk
                light("haze",green ? 0x29ffbc:0xff3424,pole,foot+(green ? 126:176),82,0.46)
            }
        }
    }
}

// One cached bay of the far-bank viaduct. The railhead is the top pixel.
// Draw the bearing, sloped pier cap and footing in the same local space so
// they stay connected while the camera moves between the road and rooftops.
enum Skytrain {
    static let pitch=294.0,rise=128.0
    static let interval=60.0,speed=172.0
    static func viaduct()->CGImage {
        canvas(pitch,rise) {g,_ in
            let x=pitch/2
            func strip(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:Int) {
                g.setFillColor(rgb(color));g.fill(CGRect(x:x,y:y,width:w,height:h))
            }
            func beam(_ inset:Double,_ bottom:Double,_ top:Double,_ shade:Int,_ lit:Int) {
                let path=CGMutablePath()
                path.move(to:CGPoint(x:x-inset,y:bottom))
                path.addLine(to:CGPoint(x:x+inset,y:bottom))
                path.addLine(to:CGPoint(x:x+inset+27,y:top))
                path.addLine(to:CGPoint(x:x-inset-27,y:top))
                path.closeSubpath()
                g.saveGState();g.addPath(path);g.clip()
                g.drawLinearGradient(gradient(rgb(shade),rgb(lit)),start:CGPoint(x:x-30,y:top),
                                     end:CGPoint(x:x+25,y:bottom),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                g.restoreGState()
            }
            strip(x-9,2,18,88,0x282540)
            strip(x-7,3,10,83,0x61608b)
            strip(x-7,5,2,80,0xb2bae0)
            strip(x+4,6,1,74,0x35f7fa)
            strip(x-15,0,30,7,0x36304b)
            strip(x-15,6,30,2,0xd9a75b)
            beam(9,78,108,0xbcc4ed,0x292943)
            beam(5,82,108,0x3a4669,0x171636)
            beam(1,86,108,0x5ccfd9,0x43577a)
            strip(x-37,104,74,6,0x2b2846)
            strip(x-37,108,74,2,0xffcf83)
            strip(0,110,pitch,18,0x231d42)
            strip(0,112,pitch,2,0x8c6198)
            strip(0,115,pitch,7,0x54557d)
            strip(0,118,pitch,2,0x57e4ff)
            for i in 0..<7 {
                let px=Double(i)*42+4
                strip(px,115,2,7,0x303250)
                strip(px+5,123,25,1,0xffc895)
            }
            strip(0,125,pitch,1,0x616988)
            strip(0,127,pitch,1,0xe5f9ff)
        }
    }
}

// Keep the original texture resolution for small Thai marks.
enum WorldPlate {
    static let scale=0.70,opacity=0.60
    static let nameWidth=184.0,nameHeight=27.0,nameOffset=16.0,font=16
    static func npc(_ foot:Joint)->CGRect {
        rect(foot.x,foot.y-nameOffset*scale,nameWidth*scale,nameHeight*scale)
    }
}

extension TownSprite {
    func nameplate(at foot:Joint)->CGRect { WorldPlate.npc(foot) }
}

extension Game {
    func characterName(_ name:String,_ x:Double,_ y:Double,_ color:Int) {
        worldName(name,x,y,WorldPlate.font,color,true,WorldPlate.nameWidth,WorldPlate.nameHeight,uniform:true)
    }
    // In the field every name shares one line box and one font scale. Thai marks
    // and Latin descenders change glyph bounds, not the size of the whole name.
    // Retain eight physical pixels per side, independent of texture margins.
    func worldName(_ text:String,_ x:Double,_ y:Double,_ size:Int,_ color:Int,_ outline:Bool,
                   _ maxWidth:Double,_ maxHeight:Double=27,uniform:Bool=false) {
        guard !text.isEmpty else {return}
        let key=Ink.label(text,size,color,outline),image=paint.fetch(key)
        guard let ink=paint.labelSizes[key],ink.width>0,ink.height>0 else {return}
        let inset=8*worldPixel
        let fit=uniform ? WorldPlate.scale:min(WorldPlate.scale,(maxWidth*WorldPlate.scale-2*inset)/ink.width,
                    (maxHeight*WorldPlate.scale-2*inset)/ink.height)
        guard fit>0 else {return}
        let width=ink.width*fit+2*inset
        let height=uniform ? WorldPlate.nameHeight*WorldPlate.scale:ink.height*fit+2*inset
        let radius=min(7,min(width,height)*0.35)
        let background=Ink.nameplate(Int(width.rounded()),Int(height.rounded()),Int(radius.rounded()))
        send(background,x,y,width,height,WorldPlate.opacity)
        send(key,x,y,Double(image.width)*fit/2,Double(image.height)*fit/2)
    }

    func plateLabel(_ text:String,_ x:Double,_ y:Double,_ size:Int,_ color:Int,_ outline:Bool,
                    _ maxWidth:Double,_ maxHeight:Double) {
        guard !text.isEmpty else {return}
        let key=Ink.label(text,size,color,outline),image=paint.fetch(key)
        let height=max(1,ceil(Double(paint.labelSizes[key]?.height ?? CGFloat(size))))
        let fit=min(1,2*maxWidth/Double(image.width),maxHeight/height)*WorldPlate.scale/2
        send(key,x,y,Double(image.width)*fit,Double(image.height)*fit)
    }

    // The scenery runs in world time and never touches the combat random stream.
    // One pass per map minute in both Japanese eras, including their camps.
    // Use the scene clock so pausing or reducing motion never queues actions.
    private func airTraffic(_ stage:Stage,_ altitude:Double) {
        guard !p.reduced else {return}
        let kind:Int
        switch stage.theme {
        case 6...8:kind=0
        case 9...11:kind=1
        case 12:kind=2
        case 14:kind=3
        default:return
        }
        let jet=kind<2
        let t=b.age.truncatingRemainder(dividingBy:60)
        let duration=[14.0,11,36,29][kind]
        guard t<duration else {return}
        let height=[46.0,49,135,144][kind]
        let name="skyFlight"+String(kind)
        let im=paint.fetch(.art(name))
        let width=height*Double(im.width)/Double(im.height)
        let progress=t/duration
        let x=(w+width+84)*progress-width/2-42
        let y=h*(jet ? 0.84:0.77)-altitude*66+(jet ? (progress-0.5)*48:sin(t*0.55)*9)
        send(.art(name),x,y,width,height,jet ? 0.87:0.96,jet ? 0.034:0.009*sin(t*0.55))
        if kind==1 || kind==3 {
            light("haze",kind==1 ? 0x42eaff:0xba84ff,x-0.46*width,y-3,height,0.54+0.14*sin(t*6),0,0.45)
        }
    }

    private func skyLandmarks(_ street:Riverside,_ scroll:Double,_ base:Double) {
        let stage=b.stage,time=p.reduced ? 0:b.age
        for plaza in street.skyPlazas {
            let x=plaza-scroll
            guard abs(x-mid)<mid+280 else {continue}
            if stage.id==50 {
                engineerRift(x,base+222)
            } else if stage.theme==13 {
                let statue=SkyCitadel.statue(plaza)
                let y=base+statue.bottom
                light("haze",0x83bdff,x,y+254,429,0.52)
                drawFacade(statue,x,y)
                light("haze",0xffda64,x-91,y+408,108,0.55+0.25*sin(time*3.5))
            } else {
                art("skyGate",x,base+228,468)
                light("haze",stage.theme==12 ? 0xffda90:0x9acfff,x,base+235,215,0.28+0.12*sin(time*2))
            }
        }
    }

    // A small, world-anchored tear. No effect objects, timers or hit boxes
    // survive the animation. It is never drawn in the secret room or raid.
    private func engineerRift(_ x:Double,_ y:Double) {
        guard !p.reduced else {return}
        let t=b.age.truncatingRemainder(dividingBy:60)-12
        guard t>=0,t<4.4 else {return}
        let open=eased(t,0,0.52)*(1-eased(t,3.91,4.40))
        let flash=eased(t,3.59,3.71)*(1-eased(t,3.71,4.00))
        let laugh=eased(t,2.40,2.62)
        let look=eased(t,1.34,1.58)
        let turn=(look*2-1)*(1-laugh)
        let lift=eased(t,0.33,0.66)
        let vanish=1-eased(t,3.66,3.76)
        let width=98*open
        light("haze",0x9a4dff,x,y,146,0.63*open)
        send(.skyRift,x,y,width,112*(0.54+open*0.46))
        let head=TownSprite(zone:0,role:TownSprite.engineerRole)
        let size=head.height*head.collar.y+2
        let nod=sin(t*16)*laugh
        if lift*vanish>0 {
            let cx=x+turn*6,cy=y+lift*13-11+nod*3
            let expression=laugh>0.5 ? 2:look>0.5 ? 1:0
            art("skyPeek"+String(expression),cx,cy,size,lift*vanish,0.08*turn+0.065*nod)
            for side in [-1.0,1] {
                send(.skyGrip,x+side*width*0.32,y-9+nod,14,20,lift*vanish,side*0.14,side>0)
            }
        }
        if flash>0 {
            light("haze",0xffffff,x,y,115,flash)
            light("haze",0x84eeff,x,y,172,flash,0,0.09)
        }
    }

    // A shattered viaduct with a conductive span in each missing bay.
    // Its light surface stays at y=0 for existing foot traffic and AUTO.
    private func thunderRoad(_ street:Riverside,_ scroll:Double,_ base:Double) {
        guard base > -24 else {return}
        let time=p.reduced ? 0:b.age
        func pavement(_ from:Double,_ end:Double) {
            let count=max(1,Int(((end-from)/825).rounded()))
            let length=(end-from)/Double(count)
            for i in 0..<count {
                let x=from+length*(Double(i)+0.5)-scroll
                guard abs(x-mid)<mid+length*0.55 else {continue}
                let left=i==0 && from>0,right=i==count-1 && end<b.stage.width
                let tile:Ink=left || right ? .skyFracture(left:left,right:right):.art("path13")
                send(tile,x,base-71.44,length+3,188)
            }
        }
        var left=0.0
        for gap in street.skyPlazas {
            let x=gap-scroll
            pavement(left,gap-160)
            left=gap+160
            if abs(x-mid)>mid+250 {continue}
            let pulse=0.78+0.15*sin(time*3.2)
            light("haze",0x157dff,x,base-6,446,pulse,0,0.21)
            for sign in [-1.0,1] {
                light("haze",0x80eaff,x+sign*171,base,81,pulse)
            }
            send(.flare("fork",0x52dfff),x,base-6,58,384,pulse,.pi/2,false,true)
        }
        pavement(left,b.stage.width)
    }

    func sky(_ stage:Stage,_ offset:Double,_ title:Bool=false) {
        let theme=stage.theme,variant=stage.variant
        let time=p.reduced ? 0:b.clock
        let altitude=title ? 0:b.camY/Stage.ceiling
        let zoom=[1.0,1.08,1.14,1.04][variant]
        // Frame the whole summit above the lake even on the closest variant.
        let sw=stage.fuji ? max(w+64,(h+12)*1120/457)*(1+(zoom-1)*0.2)
                          : max(1590,w+132,(h+48)*1120/457)*zoom
        let sh=sw*457/1120
        let pan=theme==1 || theme==4 ? 0.78-0.56*offset.clamped(0,1)
                         : [0.88,0.60,0.37,0.71][variant]-0.36*offset.clamped(0,1)
        // Bangkok shares the field's framing. Only the elevated railway
        // in the 2126 camp needs extra clearance above the street.
        let lift=theme==3 && b.camp != nil ? max(0,125-b.camY):0
        // The two lake horizons sit lower than Osaka's. Keep a strip of water
        // above the road, easing back to the normal framing as the player climbs.
        let bankFraction=stage.fuji ? (theme==11 ? 0.245:0.205):0.133
        let lakeLift=stage.fuji ? max(0,216+sh*bankFraction-midY(sh,0))*(1-eased(b.camY,0,110)):0
        let cx=mid+(sw-w)*(pan-0.5),cy=midY(sh,altitude)+lift+lakeLift
        send(.art(stage.backdrop),cx,cy,sw,sh)
        if let ship=stage.japanBoat,!title {
            riverTraffic(shore:cy-sh*bankFraction,time:p.reduced ? 0:b.age,japanBoat:ship)
            if stage.fuji {
                send(.fujiShore(stage.backdrop),cx+sw/4,cy-sh/4,sw/2,sh/2)
            }
        }
        if stage.riverBackdrop && !title {
            let shore=cy-sh*0.076
            if theme==3 {skytrain(cx-sw/2,shore,sh/800,time)}
            riverTraffic(shore:shore,time:time,neon:theme==3)
        }
        if (theme==1 || theme==4) && !title {
            riverTraffic(shore:cy-sh*0.094,time:time,market:true,neon:theme==4)
        }
        if (theme==2 || theme==5) && !title {mountainSky(time,offset,altitude)}
        let cast=[0x162651,0xff9d56,0x322572,0x911449][variant]
        cover(cast,[0.09,0.12,0.18,0.11][variant])
        send(.panel(4,140,0,0x2d457a,0x142347,-1),mid,canvasCenter,w,h,0.09+0.09*altitude)
        if title {return}
        // Second plane. Small moving details drift at a different speed from the skyline.
        let t=Double(stage.id)*0.77
        let speed=[13.0,4,6,52,6,5,9,4,17,86,23,34,16,5,12][theme]
        if theme>=6 {airTraffic(stage,altitude)}
        if stage.fuji {return} // Snow falls in front of the buildings.
        let amount=theme==0 ? [1,2,3,1][variant]:0
        for i in 0..<amount {
            let n=Double(i),distance=w+360
            let travel=(distance*(0.27+n/Double(amount))+time*speed-b.cam*0.17+t*112+distance*3).truncatingRemainder(dividingBy:distance)
            let x=travel-180
            let py=380+panelOffset+66*sin(t+n*9.2)+sin(time*0.77+t+n)*10-altitude*75
            let size=[66.0,59,58,62,55,68,43,64,39,56,64,56,80,99,77][theme]*(1-0.13*n)
            art("drift\(theme)",x,py,size,0.81,0.045*sin(time+t+n))
        }
        let tint=[0xffdb82,0xff9c70,0xcfff88,0xff67e9,0x67ffff,0xffdf65,0xffadc8,0xffba57,0xffefe2,0x85cfff,0xff6e3a,0xe67dfa,0xffeda6,0xa0ceff,0xffde9d][theme]
        let storm=theme==13
        if storm && !p.reduced {
            let period=5.7-Double(variant)*0.48
            let age=(time+Double(variant)*1.45).truncatingRemainder(dividingBy:period)
            if age<0.68 {
                let intensity=(1-eased(age,0.06,0.68))*eased(age,0,0.045)
                let cycle=Int((time+Double(variant)*1.45)/period)+variant
                let x=(0.16+Double((cycle*37)%67)*0.01)*w
                send(.flare("fork",0x60beff),x,414,340,472,intensity,0,cycle%2==0,true)
                light("haze",0xa2daff,x,414,512,0.32*intensity,0,1.6)
                cover(0xc8eaff,0.09*intensity)
            }
        }
        let rain=storm
        for i in 0..<(p.reduced ? 0:rain ? 46:22) {
            let phase=Double(i)*3.3+time
            let px=(Double(i*197)+time*Double(rain ? 85:7+i%13)+sin(phase)*10).truncatingRemainder(dividingBy:w)
            let py=h-(Double(i*87)+time*Double(rain ? 515+i%33:16+i%27)).truncatingRemainder(dividingBy:h)
            if rain {send(.panel(3,3,0,tint,tint,-1),px,py,18,1.35,0.52,-1.41)}
            else if theme==6 {
                send(.flare("haze",0xffb6ce),px,py,18,8,0.82,phase)
            } else {
                light(i%3==0 ? "star":"haze",tint,px,py,Double(8+i%8),0.56+0.27*sin(phase),phase)
            }
        }
    }
    // Centre each pass on the minute. The wrap half a minute later happens
    // offscreen, so wider views don't change the timetable or train speed.
    private func skytrain(_ origin:Double,_ shore:Double,_ scale:Double,_ time:Double) {
        let pitch=Skytrain.pitch*scale,rise=Skytrain.rise*scale
        let rail=shore+rise
        let first=origin+floor(-origin/pitch)*pitch
        for x in stride(from:first,to:w,by:pitch) {
            send(.skytrainBay,x+pitch/2,shore+rise/2,pitch+0.6,rise)
        }
        let length=410*scale,height=length*132/1120
        let elapsed=time.remainder(dividingBy:Skytrain.interval)
        let x=origin+0.56*w+(42+elapsed*Skytrain.speed)*scale
        guard x > -length/2-42,x < w+length/2+42 else {return}
        send(.art("neonExpress"),x,rail+height/2-0.5,length,height)
        light("haze",0xbcffff,x+length*0.484,rail+height*0.36,48*scale,0.83,0,0.38)
        light("haze",0xff467f,x-length*0.484,rail+height*0.34,17*scale,0.84)
    }

    // Two drifting cloud banks frame the valley. The small distant birds
    // reuse the articulated flight rig without entering the battle or pet list.
    private func mountainSky(_ time:Double,_ offset:Double,_ altitude:Double) {
        let valley=canvasCenter-altitude*85
        let shift=0.5-offset.clamped(0,1)
        send(.art("riverMist"),mid+shift*146+sin(time*0.055)*70,valley-46,
             w*1.46,h*0.37,0.68)
        send(.art("riverMist"),mid+shift*230+cos(time*0.093)*94,valley-173,
             w*1.57,h*0.48,0.90,0,true)
        func flock(_ count:Int,_ speed:Double,_ phase:Double,_ rise:Double,_ size:Double) {
            let span=w+580,dir=speed>0 ? 1.0 : -1.0
            let travel=span*phase+time*speed-b.cam*0.13
            let lead=travel-floor(travel/span)*span-290
            for i in 0..<count {
                let rank=Double((i+1)/2),side=i%2==0 ? 1.0 : -1.0
                let x=lead-dir*(rank*74+side*rank*13)
                guard x > -65,x<w+65 else {continue}
                let t=time+Double(i)*0.31
                let y=valley+rise+rank*side*29+sin(t*0.89+rank)*14+cos(t*0.43)*9
                drawPet(.hawk,x,y,size-rank*3,dir,t*0.82,opacity:0.82)
            }
        }
        flock(4,69,0.42,118,41)
        flock(2,-46,0.73,202,28)
    }

    // Both lanes move against the distant bank, independent of the foreground
    // camera shake and the combat clock's random stream. Wrap only off screen.
    private func riverTraffic(shore:Double,time:Double,market:Bool=false,neon:Bool=false,japanBoat:String?=nil) {
        let span=w+640
        func boat(_ asset:String,_ width:Double,_ height:Double,_ speed:Double,_ phase:Double,_ depth:Double) {
            let distance=phase*span+time*speed-b.cam*0.19
            let x=distance-floor(distance/span)*span-320
            guard x > -width,x < w+width else {return}
            let sign=speed>0 ? 1.0 : -1.0
            let wave=time*2.6+phase*10
            let water=shore-depth+sin(wave)*1.5
            light("haze",0x173560,x,water-2,width*1.2,0.65,0,0.09,false,false)
            if japanBoat != nil {
                let tint=asset=="neoSakuraCruise" ? 0xff68dd:(asset=="neoFujiFerry" ? 0x62edff:0xffb45a)
                for i in 0..<5 {
                    let n=Double(i)
                    light("haze",tint,x+sin(wave+n*2.3)*width*0.09,water-3-n*3,
                          width*(0.78-n*0.10),0.49-n*0.08,0,0.037)
                }
            }
            // Split the wake behind the stern into short sunlit crests.
            for i in 0..<6 {
                let n=Double(i),t=(time*0.62+n/6).truncatingRemainder(dividingBy:1)
                let px=x-sign*width*(0.28+0.48*t)
                light("haze",0xb5faff,px,water-1-t*7+sin(n*4+wave)*2,width*(0.39-0.2*t),
                      0.89*(1-t),sign*0.07,0.072)
            }
            send(.art(asset),x,water+height*0.48,width,height,0.97,sin(wave*0.72)*0.014,(neon || market || japanBoat != nil) && speed<0)
            light("haze",0xfff8ca,x+sign*width*0.37,water+1,49,0.84,sign*0.06,0.11)
        }
        if let ship=japanBoat {
            let hull=paint.fetch(.art(ship))
            let ratio=Double(hull.height)/Double(hull.width)
            boat(ship,142,142*ratio,-37,0.71,7)
            boat(ship,232,232*ratio,53,0.33,30)
            return
        }
        if neon {
            if market {
                boat("neonBoatFood",265,60,-35,0.67,9)
                boat("neonBoatFruit",297,72,43,0.38,64)
            } else {
                boat("neonFerry",306,59,-48,0.74,14)
                boat("neonLongtail",293,49,75,0.38,70)
            }
            return
        }
        if market {
            boat("riverFlowerBoat",248,47,-34,0.67,4)
            boat("riverFruitBoat",284,54,47,0.38,51)
            return
        }
        boat("riverFerry",181,59,-38,0.74,32)
        boat("riverLongtail",232,72,63,0.38,84)
    }

    private func fujiSnow(_ time:Double,_ base:Double) {
        // Deterministic layers drift independently of combat RNG and shake.
        func wrap(_ n:Double,_ span:Double)->Double {n-floor(n/span)*span}
        let count=min(78,max(36,Int(w*h/15400)))
        for i in 0..<count {
            let phase=Double(i)*2.39996,near=i%3==0
            let depth=near ? 0.74:0.36
            let fall=(near ? 35.0:19.0)+Double(i*7%13)
            let v=Double((i*337+i*i*43)%997)/997
            let y=h+6-wrap(v*(h+12)+time*fall+b.camY*depth,h+12)
            guard y>base-8 else {continue}
            let u=Double((i*613+i*i*19)%991)/991
            let wind=sin(time*0.84+phase)*14+time*(near ? 8:5)
            let x=wrap(u*(w+12)+wind-b.cam*depth,w+12)-6
            let size=(near ? 6.6:4.1)+sin(phase)*0.8
            let alpha=(near ? 0.86:0.63)*eased(y,base-8,base+47)
            send(.snowflake,x,y,size,size,alpha)
        }
    }

    func drawFacade(_ building:CampStreet.Building,_ x:Double,_ y:Double) {
        let asset=building.facade.asset
        send(.art(asset),x,y+building.height/2,building.width,building.height,1,0,building.mirrored)
        // Mirror the home and its balconies, but keep the illuminated digits legible.
        if building.mirrored && asset=="neoOak" {
            let sign=JapanStreet.balconyNumber,s=building.scale
            send(.balconyNumber,x+building.width/2-sign.midX*s,y+building.height-sign.midY*s,
                 sign.width*s,sign.height*s)
        }
    }

    private func riverStreet(_ street:Riverside,_ scroll:Double,_ base:Double) {
        let time=p.reduced ? 0:b.clock
        for (i,worldX) in street.cherries.enumerated() {
            let x=worldX-scroll,height=i%2==0 ? 347.0:307.0
            if x > -215,x<w+215 {art(street.futureJapan ? "neoCherry":"jpCherry",x,base+height/2,height,1,0,i%2==1)}
        }
        for building in street.buildings {
            let x=building.x-scroll,y=base+building.bottom
            let width=building.width,height=building.height
            guard x+width/2>0,x-width/2<w,y+height>0,y<h else {continue}
            let asset=building.facade.asset
            if !asset.hasPrefix("skyIsland") {
                light("haze",0x201430,x,y+4,width,0.72,0,0.12,false,false)
            }
            drawFacade(building,x,y)
            if asset==JapanStreet.tokyoTower.asset {
                let beacon=y+height-14
                let pulse=p.reduced ? 0.5:pow(max(0,cos(time*3.2)),4)
                if street.futureJapan {
                    for deck in building.surfaces {
                        light("haze",0x3fdaff,x,base+deck.y-12,deck.w*1.18,0.44+0.16*pulse,0,0.10)
                    }
                }
                light("haze",0xff3820,x,beacon,79,0.36+0.6*pulse)
                light("haze",0xffe1a3,x,beacon,26,0.48+0.5*pulse)
            }
            if asset.hasPrefix("neo") {
                let t=time*1.75+building.x
                let hue=asset=="neonGaruda" ? 0xff2450:0x34f4ff
                light("haze",hue,x,y+height*0.92,width*0.74,0.10+0.055*sin(t),0,0.16)
                if asset=="neonGaruda" {
                    light("haze",hue,x,y+height*0.32,width*0.67,0.34+0.12*cos(t*2))
                }
            }
            if asset=="riverShelter" || asset=="riverTerminal" {
                for offset in [-0.34,0,0.34] {
                    light("haze",0xffdc89,x+width*offset,y+height*0.85,103,0.46,0,0.6)
                }
            } else if !p.reduced && ["riverPadThai","riverSoup","riverSatay","riverGrill","riverCurry","neonNoodle","neonGrill","jpRamen","jpGrill","jpUdon","jpTako","neoGrill","neoRamen","neoUdon","neoTako"].contains(asset) {
                let stove=asset=="riverSoup" || asset=="riverCurry" || asset=="neonNoodle" ? -0.22 : 0.08
                let px=x+width*stove*(building.mirrored ? -1:1)
                for i in 0..<3 {
                    let t=(time*0.48+Double(i)/3+building.x).truncatingRemainder(dividingBy:1)
                    light("haze",0xfff6e3,px+sin(time*2+t*6)*12,y+height*(0.50+t*0.37),
                          26+40*t,0.24*sin(t * .pi),0.28,1.7)
                }
            }
        }
        // Push these detailed facades behind the player and the monsters.
        cover(0x201c3c,0.12)
    }

    // A vendor belongs to the shop, not to the randomized quest/monster pools.
    // Keep feet fixed while the vendor breathes or looks towards the customer.
    private func streetVendors(_ street:Riverside,_ scroll:Double,_ base:Double) {
        let height=TownSprite.humanHeight
        if (b.stage.theme==1 || b.stage.theme==4) && base > -height-3 && base<h {
            // The sightseers stroll at street level independently of quest NPCs.
            let time=p.reduced ? 0:b.clock
            let visitors=b.stage.theme==4 ? TownSprite.canalTourists:TownSprite.tourists
            for (i,sprite) in visitors.enumerated() {
                let phase=time*(i==0 ? 0.085:0.072)+(i==0 ? -0.6:2.65)
                let home=i==0 ? 865.0:b.worldWidth*0.53
                let px=home+sin(phase)*516,x=px-scroll
                guard x > -75,x<w+75 else {continue}
                let direction=cos(phase)<0 ? -1.0:1.0
                var gait=Gait()
                gait.phase=(direction*(px-home)/sprite.stride).truncatingRemainder(dividingBy:1)
                gait.weight=min(1,abs(cos(phase))*1.5)
                light("haze",0x170d20,x,base,74,0.75,0,0.18,false,false)
                residentArt(sprite,x,base,direction,time,gait)
            }
        }
        for seller in street.sellers {
            let x=seller.x-scroll,feet=base+seller.y
            guard x > -60,x<w+60,feet > -height-3,feet<h else {continue}
            let facing=abs(b.x-seller.x)<180 ? (b.x>seller.x ? 1.0:-1.0):seller.facing
            let phase=p.reduced ? 0:sin(b.age*2.1+seller.x)
            let size=height+phase*0.8
            light("haze",0x170d20,x,feet,88,0.91,0,0.18,false,false)
            art(seller.asset,x,feet+size/2,size,1,phase*0.009,facing<0)
        }
    }

    // One pair near the entrance. The camp is entered from the right
    // and its chat bar leaves less room below the kerb.
    func concreteTags(_ scroll:Double,_ base:Double) {
        let camp=b.camp != nil
        let x=(camp ? CityCamp.width-620:585)-scroll
        guard base>20,x > -110,x<w+110 else {return}
        let size=camp ? 26.0:34.0
        art("bkkTagBKK1",x-size,base-(camp ? 35:42),size,0.85,0.12)
        art("bkkTagGang",x+size,base-(camp ? 47:61),size,0.84,-0.08)
    }

    private func midY(_ height:Double,_ altitude:Double)->Double {
        canvasCenter+min(44,(height-h)/2-1)*(0.66-altitude*1.63)
    }
    private func groundGear(_ scroll:Double,_ base:Double) {
        for pile in p.piles {
            let x=pile.x-scroll,y=base+pile.y
            guard x > -50,x<w+50,y > -80,y<h,let gear=pile.items.last else {continue}
            let hue=gear.frameColor,dy=p.reduced ? 0:sin(b.age*3+pile.x)*2.5
            light("haze",0x201534,x,y+3,70,0.82,0,0.21,false,false)
            light("ring",hue,x,y+3,54,0.9,0,0.24)
            box(x,y+27+dy,38,38,11,0x39446b,0x10132a,hue,0.94)
            picture(gear,x,y+27+dy,32)
            if gear.starred {symbol("star.fill",x+15,y+42+dy,13,gold)}
            if pile.items.count>1 {label("×\(pile.items.count)",x,y+9+dy,14,white,true,48)}
        }
    }
    private func gearFlights(_ scroll:Double,_ base:Double) {
        for pickup in b.pickups {
            let t=((b.age-pickup.start)/GearPickup.duration).clamped(0,1)
            let at=pickup.origin.toward(Joint(b.x,b.y+45),eased(t))
            let x=at.x-scroll,y=base+at.y+(p.reduced ? 0:sin(.pi*t)*53)
            let size=36*(1-0.72*t*t)
            light("haze",pickup.gear.frameColor,x,y,size*2.1,1-t*t)
            picture(pickup.gear,x,y,size,1-t*t*t)
        }
    }
    // NPC plates stay anchored to their feet, behind player plates.
    private func npcNames(_ scroll:Double,_ base:Double) {
        func drawName(_ bounds:CGRect,_ name:String,_ tint:Int,qa:Bool=false) {
            let r=bounds.offsetBy(dx:-scroll,dy:base)
            guard r.intersects(CGRect(x:0,y:0,width:w,height:h)) else {return}
            characterName(name,r.midX,r.midY,qa ? 0xecd1ff:tint)
        }
        if let city=b.camp {
            for npc in city.people {
                drawName(npc.sprite.nameplate(at:npc.foot),tr(npc.sprite.nameKey),city.tint)
            }
            drawName(city.qa.plate,QualityAssurance.name,0xc18bf3,qa:true)
        } else if !b.inSecret {
            let npc=b.traveler
            drawName(npc.sprite.nameplate(at:npc.foot),tr(npc.sprite.nameKey),npc.tint)
        }
    }

    // Consecutive shore and bridge sections share the same walking height.
    // Place joins in world space so a camera pan cannot move them under a shop.
    private func marketGround(_ banks:[ClosedRange<Double>],_ scroll:Double,_ base:Double) {
        let top=base+19
        guard top>0 else {return}
        let width=b.stage.width
        // Continue the end material past both map limits during camera shake.
        let bleed=20.0
        func strip(_ ink:Ink,_ left:Double,_ right:Double,_ pitch:Double) {
            guard right>left else {return}
            let left=left==0 ? -bleed:left,right=right==width ? width+bleed:right
            guard right>=scroll,left<=scroll+w else {return}
            let count=max(1,Int(((right-left)/pitch).rounded()))
            let step=(right-left)/Double(count)
            for i in 0..<count {
                let x=left+(Double(i)+0.5)*step-scroll
                guard x+step/2 >= -1,x-step/2<=w+1 else {continue}
                send(ink,x,top-94,step+1.5,188)
            }
        }
        let neon=b.stage.theme==4
        let span:Ink=neon ? .art("neonBridge"):.bridgeBay
        let bankArt:Ink=neon ? .art("neonBank"):.art("riverBank")
        let pitch=neon ? 920.0:333.0
        var cursor=0.0
        for bank in banks {
            strip(span,cursor,bank.lowerBound,pitch)
            strip(bankArt,bank.lowerBound,bank.upperBound,neon ? 940:650)
            cursor=bank.upperBound
        }
        strip(span,cursor,width,pitch)
        // A stone abutment with a mooring ring closes each exposed shore.
        for bank in banks {
            for edge in [bank.lowerBound,bank.upperBound] where edge>0 && edge<width {
                let x=edge-scroll
                guard x >= -38,x<=w+38 else {continue}
                send(.art("riverAbutment"),x,top-91,72,197)
                if neon {light("haze",0x35faff,x,top-34,65,0.74,0,0.25)}
            }
        }
    }

    func drawTerrain(_ theme:Int,_ scroll:Double,_ base:Double,street:Riverside?=nil) {
        if let street {
            if theme>=12 {skyLandmarks(street,scroll,base)}
            riverStreet(street,scroll,base)
            if theme==13 {thunderRoad(street,scroll,base);return}
            if !street.banks.isEmpty {
                marketGround(street.banks,scroll,base)
                streetVendors(street,scroll,base)
                return
            }
        }
        let ground=Ink.art(Stage.terrainAsset(theme))
        let trim=[0.15,0.10,0.08,0.12,0.11,0.10,0.16,0.15,0.17,0.16,0.15,0.17,0.12,0.12,0.12][theme]
        // Anchor the top walkable strip to the physics floor. The open bays
        // between the bridge piles must show the same moving canal as above.
        let bridge=theme==1
        let step=bridge ? 1350.0 : theme==2 ? 1390.0 : theme==5 ? 1060.0:878.0
        let overlap=bridge ? 36.0 : theme==2 ? 2.0 : 44.0
        let canal=street?.lanternBridge.map{$0-scroll}
        // Keep the top strip until it has scrolled entirely below the screen.
        if base+trim*188>0 {
            if !bridge && base>10 {
                // Leave a window through the arch to the same parallax river.
                let left=canal.map{($0-step/2+29).clamped(0,w)} ?? w
                let right=canal.map{($0+step/2-29).clamped(0,w)} ?? w
                if left>0 {fill(left/2,(base-10)/2,left,base-10,0x171226)}
                if right<w {fill((right+w)/2,(base-10)/2,w-right,base-10,0x171226)}
            }
            let margin=canal==nil ? 0:overlap/2
            for i in Int(floor((scroll-margin)/step))...Int(floor((scroll+w+margin)/step)) {
                let center=(Double(i)+0.5)*step
                if center==street?.lanternBridge {continue}
                let crossing=street?.crossings.contains(center)==true
                send(crossing ? .crosswalk(theme):ground,center-scroll,base-94+trim*188,step+overlap,188)
            }
        }
        if let x=canal,abs(x-mid)<mid+step/2,base > -190 {
            send(.lanternCable,x,base+91,820,182)
            send(.art("jpLanternBridge"),x,base+16,step+6,330)
            let time=p.reduced ? 0:b.clock
            for i in 0..<12 {
                let pivot=Joint(x,base)+OsakaLanterns.pivot(i)
                let phase=Double(i)*0.51
                let turn=p.reduced ? 0:0.117*sin(time*2.4-phase)+0.047*sin(time*1.37+phase)
                let lamp=pivot+Joint(0,-31).rotated(turn)
                art("jpChochin",lamp.x,lamp.y,62,1,turn)
                let pulse=0.39+0.06*cos(time*2.3+phase)
                light("haze",0xff8126,lamp.x,lamp.y+3,79,pulse)
                light("haze",theme==10 ? 0x51e9ff:0xff7816,lamp.x,base,52,pulse,0,0.43)
            }
        }
        if theme==0 {concreteTags(scroll,base)}
        if let street {
            for x in street.crossings {crossing(x-scroll,base)}
            streetVendors(street,scroll,base)
            return
        }
        for l in b.ledges where base+l.y > -25 && base+l.y<h+82 && abs(l.x-scroll-mid)<mid+l.w {
            send(ground,l.x-scroll,base+l.y-24+trim*48,l.w+4,48)
        }
    }

    func world() {
        let st=b.stage, c=p.hero.hue, now=b.age
        let shake = p.reduced ? 0:b.shake
        let scroll=b.cam+sin(now*120)*shake,base=145-b.camY+cos(now*85)*shake*0.66
        let street=b.inSecret || b.camp != nil || b.raid != nil ? nil:st.street
        paint.showTown(b.camp?.zone,street:street==nil ? nil:st.id)
        if b.raid != nil {ruinScene(scroll,base)}
        else if let city=b.camp {campTown(city,scroll,base)}
        else {
            sky(st,b.cam/max(1,st.width-w))
            if b.burst>0 {cover(0x100b39,(p.reduced ? 0.22:0.66)*sin(b.burst/0.68*Double.pi))}
            drawTerrain(st.theme,scroll,base,street:street)
            if st.fuji && !p.reduced {fujiSnow(now,base)}
        }
        func drawGate(_ gate:Gate) {
            let tx=gate.foot.x-scroll,ty=base+gate.foot.y+62
            let forward=b.camp==nil ? gate.to>st.id:gate.to==st.id
            let secret=gate.passage == .entrance
            let color=secret ? 0xffd32b:(forward ? 0x5bf7ff:0xd39bff)
            if secret {light("haze",0xffbe18,tx,ty,152,0.48)}
            light("haze",0x162247,tx,ty,119,0.94,0,1.34,false,false)
            light("sigil",color,tx,ty,107,0.72,now*0.9)
            light("ring",color,tx,ty-59,140,0.82,0,0.2)
            for n in 0..<6 {
                let t=(Double(n)/6+now*0.44).truncatingRemainder(dividingBy:1)
                light("star",color,tx+sin(t*9)*35,ty-58+139*t,18,0.9)
            }
            if b.screen != .field || b.nearGate?.foot != gate.foot {
                label(secret ? tr("secret.enter"):gate.passage == .exit ? tr("secret.exit"):gate.campMap != nil ? tr("camp.gate"):"MAP "+gate.name,tx,ty+71,17,white,true)
            }
        }
        for gate in b.gates {drawGate(gate)}
        if let gate=b.revealedSecret {drawGate(gate)}
        for event in b.invocations where event.skill.wormhole {
            astralCollapse(event,event.target+Joint(-scroll,base),1)
        }
        for defeat in b.defeats {
            let px=defeat.foe.x-scroll,py=base+defeat.foe.y
            let pad=defeat.foe.boss ? 440.0:195.0
            if px > -pad && px<w+pad && py > -pad && py<h+pad {
                defeatedCreature(defeat,px,py)
            }
        }
        for f in b.enemies {
            if let raid=b.raid {drawNine(raid,f,scroll,base);continue}
            let px=f.x-scroll,py=base+f.y,sz=f.info.size,col=f.info.color
            let firing=f.pattern == .beam && f.duration>0
            let charge=f.cast>0 && f.charge>0 ? 1-f.cast/f.charge:0
            if !firing && (px < -230 || px>w+230 || py < -max(280,sz) || py>h+60) {
                // A visible player can be targeted from the next platform or beyond the camera.
                if f.cast>0 {danger(f,scroll,base,charge)}
                continue
            }
            light("haze",0x1e0d28,px,base+f.base,sz*1.16,0.67,0,0.22,false,false)
            if let arc=f.flight {
                let tail=sz*(0.7+1.7*arc.lift)
                light("haze",col,px-f.face*tail*0.47,py+sz*0.40,tail,0.68*arc.tuck,0,0.24)
                light("ring",col,px,py+28,sz,0.65*arc.tuck,0,0.28)
            }
            if f.fury && f.species != Species.axiom {light("sun",col,px,py+sz/2,sz*1.5,0.42,now)}
            if f.cast>0 {
                if f.motif==nil {
                    light("sigil",col,px,py+sz*0.5,sz*1.30,0.36+0.28*charge,p.reduced ? 0:-now*3)
                } else {
                    light("haze",col,px,py+sz*0.44,sz*1.55,(0.22+0.52*charge)*(p.reduced ? 0.46:1),0,0.85,false,false)
                }
                danger(f,scroll,base,charge)
                label("!",px,py+sz+39,31,0xff6256,true)
            }
            if f.duration>0,let art=f.motif {monsterRush(art,f,px,py)}
            creature(f,px,py,sz)
            if f.cast>0,let art=f.motif {monsterCharge(art,f,px,py,charge)}
            if firing {coreBeam(f,scroll,base)}
            if f.flash>0 {light("haze",0xffddb4,px,py+sz/2,sz*1.15,f.flash*(p.reduced ? 0.8:2.6),0,1,false,false)}
            if f.stun>0 {light("sigil",0x56ff8e,px,py+24,sz*1.74,0.9,now,0.42)}
            if !f.boss && (f.active || f.hp<f.full || abs(f.x-b.x)<233) {
                let ty=py+sz+19
                bar(f.hp/f.full,px,ty-10,75,10,0xff5d6a)
                label("Lv.\(f.level)  \(f.info.name)",px,ty+6,16,white,true,156)
            }
        }
        if let city=b.camp {
            qualityAssurance(city.qa,scroll,base)
            campPeople(city,scroll,base)
            if let rain=city.stoneRain {campStones(rain,scroll,base)}
        }
        else {
            if b.raid==nil && !b.inSecret {traveler(scroll,base)}
            if b.raid==nil {groundGear(scroll,base)}
        }
        let px=b.x-scroll,py=b.y+base
        light("haze",0x210a26,px,base+(b.grounded ? b.y:0),130,0.7,0,0.21,false,false)
        if b.burst>0 {light("sigil",c,px,py+49,302,0.94,now*2)}
        // Put ground glyphs behind the fighter and keep the sword silhouette clear.
        for e in b.effects where e.age>=0 && e.kind == .seal {effect(e,scroll,base)}
        for cast in b.invocations where !cast.skill.wormhole {
            let shift=Joint(-scroll,base)
            let source=cast.companion ? b.ally.map{Joint($0.x-scroll,base+$0.y+54)}:Joint(px,py+54)
            let start=cast.skill.buff ? (source ?? cast.origin+shift):cast.origin+shift
            invocation(cast,start,cast.target+shift)
        }
        if b.camp==nil && p.veiled {
            light("ring",0x66e9ff,px,py+4,134,0.92,0,0.29)
            light("sigil",0x7fc8ff,px,py+50,148,0.44,p.reduced ? 0:now)
        }
        if b.raid==nil {npcNames(scroll,base)}
        if b.camp != nil {townArt(scroll,base)}
        companionArt(scroll,base)
        petFollower(scroll,base)
        promotionArt(px,py,front:false)
        var pose=b.heroMotion
        if b.camp != nil {pose.emotion=town.speech?.motion}
        avatar(p,px,py,HeroPose.height,b.face,b.heroOpacity,pose)
        shieldArt(px,py,b.shieldTime)
        promotionArt(px,py,front:true)
        if let city=b.camp {
            campMarkers(city,scroll,base)
            if b.screen != .field || !b.nearQA {dailyMarker(city.qa.x-scroll,base+TownSprite.humanHeight)}
        }
        if b.camp != nil || (!b.concealed && !p.veiled) {
            characterName(p.displayName,px,py-WorldPlate.nameOffset*WorldPlate.scale,white)
            worldTitle(p.equippedTitle,px,py)
        }
        for shot in b.bullets where shot.delay<=0 {
            let x=shot.x-scroll,y=base+shot.y,angle=atan2(shot.vy,shot.vx)
            if b.raid != nil && shot.kind == .rain {
                fallingWarhead(x,y)
                continue
            }
            if let art=shot.motif {
                monsterShot(art,shot,x,y,angle)
                continue
            }
            let sz=shot.r*3.8
            light("haze",shot.color,x,y,sz*1.86,0.94,0,1,false,false)
            light(shot.kind == .wave ? "blade":shot.kind == .mine ? "sigil":"sun",shot.color,x,y,sz,1,shot.kind == .wave ? angle:now*5)
            light("star",0xffffff,x,y,sz*0.62,1,now*2)
        }
        for e in b.effects where e.age>=0 && e.kind != .seal {effect(e,scroll,base)}
        gearFlights(scroll,base)
        if b.blink>0.92 && !p.reduced {cover(0xff3151,0.12)}
    }
    func seekerPulse(_ x:Double,_ y:Double,_ dir:Double,_ t:Double) {
        let length=max(0,dir>0 ? w-x:x),alpha=(1-t*t)*(p.reduced ? 0.42:0.9)
        guard length>0,alpha>0 else {return}
        let center=x+dir*length*0.5
        fill(center,y,length,2,0xffea9b,alpha)
        for sign in [-1.0,1] {
            fill(center,y+sign*Skill.seekerHeight*t,length,1.4,0xff9551,alpha*0.66)
        }
        if !p.reduced {
            light("ring",0xffbd64,x+dir*length*t,y,151,alpha,.pi/2,0.28)
            light("star",0xffeab4,x+dir*length*t,y,85,alpha)
        }
    }
    func effect(_ e:Effect,_ scroll:Double,_ base:Double) {
        let x=e.x-scroll,y=e.y+base,k=e.t,s=e.size,c=e.color,a=1-k,ang=e.angle
        if x < -s || x>w+s {return}
        switch e.kind {
        case .monsterImpact(let art,let ground):
            monsterImpact(art,x,y,c,s,k,ang,ground:ground)
        case .portal:
            let span=s*(0.72+0.36*sin(k * .pi))
            let intensity=a*(p.reduced ? 0.39:0.92)
            light("haze",0x5442fe,x,y,span*1.5,intensity,0,0.7)
            light("ring",c,x,y,span,intensity,ang*0.14,0.41)
            light("ring",0xe2fcff,x,y,span*0.87,intensity,ang*0.14,0.38)
            light("sigil",0x994bff,x,y,span*0.68,intensity,k*2.2)
            if !p.reduced {
                for j in -2...2 {
                    light("blade",c,x-ang*s*k*0.62,y+Double(j)*19,s*1.47,intensity*0.6,0,0.023)
                }
            }
        case .echo: avatar(p,x,y,HeroPose.height,ang,a*0.32,HeroMotion(gait:b.gait,airborne:b.airBlend,dash:1))
        case .number: label(e.text,x,y,Int(s)+(k<0.1 ? 4:0),c,true,320,min(1,a*3.5))
        case .smoke:
            for n in -2...2 {light("haze",c,x+Double(n)*s*k*0.26,y+k*12,s*0.53,a*0.64,0,0.36)}
        case .spark:
            light("star",c,x,y-k*k*62,s*(1.08-k),a*0.85,ang,0.52)
        case .scan:seekerPulse(x,y,ang,k)
        case .wave:
            light("cut6",c,x,y,s,a*0.94,-ang*0.82,1,ang<0,false)
            light("cut6",c,x,y,s*0.84,a*0.43,-ang*0.96,1,ang<0)
        case .whirl,.seal:
            let radius=s*(0.68+0.35*sin(k*2.76))
            let power=e.kind == .seal ? (p.reduced ? 0.22:0.56):1
            light("sigil",c,x,y,radius,(1-k*k)*power,k*3.1)
            light("ring",c,x,y,radius*(1.53-0.6*k),a*0.66*power)
            if e.kind == .whirl {
                light("haze",0x19092d,x,y,radius,0.95*a,0,1,false,false)
                for i in 0..<4 {light("blade",c,x,y,radius*0.86,a,Double(i)*1.57-k*5)}
            }
        case .burst:
            let power=a*(p.reduced ? 0.36:0.85)
            light("haze",c,x,y,s*1.18,power*0.30)
            light("sun",c,x,y,s*(0.47+k),power*0.78,k*1.5,1,false,false)
            light("ring",c,x,y,s*(0.32+k),power*0.72)
        case .lightning:
            light("bolt",c,x,y+s*0.4,s*0.7,a,0,1.5)
            light("sun",c,x,y,s*0.51,a,k*2)
        case .columns,.root:
            light("sigil",c,x,y,s*1.16,a,0,0.37)
            for i in -3...3 {
                let offset=Double(i)*s*0.135
                let size=s*(0.5-abs(Double(i))*0.06)*sin(k*Double.pi)
                let tx=x+offset
                light(e.kind == .root ? "blade":"star",c,tx,y+size*0.46,s*0.21,1-k*k,-Double(i)*0.14,0.12+size*5/s)
                light("haze",c,tx,y+size*0.32,s*0.34,a,0,1.7)
            }
        case .hawk:
            light("haze",c,x,y,s,0.91)
            for i in 0...4 {
                let off=Double(i)
                light("blade",c,x-ang*off*27,y+off*21,s*(0.93-off*0.1),1-k*k,ang*(off*0.23-0.19),0.57+sin(k*9)*0.19,ang<0)
            }
            light("sun",c,x+ang*120,y,s*0.53,1,k*2)
        case .drop:
            let yy=y+sin(k*Double.pi)*112
            light("haze",c,x,yy,78)
            if e.text.isEmpty {symbol("circle.inset.filled",x,yy,s,c)}
            else if e.text.hasPrefix("stone"),let i=Int(e.text.dropFirst(5)) {send(.jewel(i),x,yy,s,s,1,k*3)}
            else if e.text.hasPrefix("card"),let id=Int(e.text.dropFirst(4)) {cardPortrait(id,x,yy,s*0.82)}
            else {art(e.text,x,yy,s)}
        case .arrow:
            let length=Bow.arrow*HeroPose.height/100
            light("haze",c,x-cos(ang)*s*0.48,y-sin(ang)*s*0.48,s*1.7,1,ang,0.12)
            send(.shaft,x-cos(ang)*length/2,y-sin(ang)*length/2,length,length*0.16,1,ang)
            light("star",c,x,y,s*0.42,1,ang,0.58)
        case .beam,.meteor,.star:
            light("haze",c,x-cos(ang)*s*0.48,y-sin(ang)*s*0.48,s*1.7,1,ang,0.42)
            light("sun",c,x,y,s,1,k*4.6,0.798)
        }
    }
}

extension Game {
    // All distances are in world units around the cast or hit point. Preview
    // and combat share this timeline, including reduced-motion behaviour.
    func invocation(_ cast:Invocation,_ start:Joint,_ end:Joint,_ zoom:Double=1) {
        if cast.skill.wormhole {astralCollapse(cast,end,zoom);return}
        if cast.skill.id==6 {masterArt(cast,start,zoom);return}
        guard let id=cast.skill.spell else {return}
        let t=cast.age/cast.duration,dir=cast.dir
        let fade=eased(t,0,0.095)*(1-eased(t,0.56,1))
        guard fade>0 else {return}
        let u=eased(t,0,0.21),impact=eased(t,0.05,0.29)
        let rise=eased(t,0,0.49),spin=p.reduced ? 0.0:t
        let scale=zoom*(p.reduced ? 0.78:1),opacity=fade*(p.reduced ? 0.70:1)
        let point=cast.skill.buff ? start:end
        let colors=[0x63edff,0xff414a,0xffbd42,0xffa131,0xff6042,
                    0x48efff,0xac92ff,0x9672ff,0xef5bff,0x5dffed,
                    0xffdf70,0x4dfba6,0x83ffbc,0xffb532,0x619eff,
                    0xbe6dff,0xfa335c,0x984dff,0xff3f6a,0xeb275b]
        let c=colors[id]
        func at(_ x:Double,_ y:Double)->Joint {point+Joint(x*dir,y)*scale}
        func glow(_ key:String,_ loc:Joint,_ size:Double,_ a:Double=1,_ angle:Double=0,_ ratio:Double=1) {
            light(key,c,loc.x,loc.y,scale*size,a*opacity,angle,ratio)
        }
        func image(_ loc:Joint,_ size:Double,_ angle:Double=0,_ a:Double=1,_ flip:Bool=false) {
            let d=scale*size
            light("haze",0x10082f,loc.x,loc.y,d*1.22,a*fade*0.78,0,1,false,false)
            send(.art("spell\(id)"),loc.x,loc.y,d,d,a*opacity,angle,flip,true)
        }
        func orbit(_ count:Int,_ radius:Double,_ cy:Double,_ depth:Double,_ velocity:Double,_ size:Double) {
            if p.reduced {return}
            for n in 0..<count {
                let a=Double(n)*2*Double.pi/Double(count)+spin*velocity
                let at=at(cos(a)*radius,cy+sin(a)*radius*depth)
                glow("star",at,size*(1+sin(a)*0.28),0.88,a)
            }
        }
        func streak(_ from:Joint,_ to:Joint,_ width:Double,_ a:Double=0.7) {
            let v=to-from,mid=(to+from)*0.5
            light("haze",c,mid.x,mid.y,v.length,opacity*a,v.angle,width*scale/max(1,v.length))
        }
        if cast.skill.id==9,let field=cast.field,!p.reduced {
            let sweep=field.supremeSweep(cast.skill.job)
            let x0=start.x+(sweep.start-field.origin.x)*zoom
            let x1=start.x+(sweep.end-field.origin.x)*zoom
            let bottom=start.y+(field.bottom-field.origin.y)*zoom
            let progress=eased(t,0,0.22)
            for i in 0..<7 {
                let n=Double(i)
                let a=Joint(x0,bottom+(56+n*80)*zoom),z=Joint(x1,a.y)
                if id==3 {
                    let col=Joint(a.x+(z.x-a.x)*(n+0.5)/7,bottom+587*zoom)
                    let tip=col-Joint(0,570*zoom*progress)
                    streak(col,tip,23,0.58);glow("star",tip,69)
                } else if id==13 {
                    let tail=Joint(x0+((n+0.5)*field.width/7+47)*zoom,bottom+590*zoom)
                    let head=tail-Joint(94,561)*(progress*zoom)
                    streak(tail,head,24,0.68);glow("blade",head,112,0.88,-1.74,0.32)
                } else {
                    let tip=a.toward(Joint(x1,bottom+(536-n*80)*zoom),progress)
                    streak(a,tip,23,0.74);glow("star",tip,47)
                }
            }
        }
        if cast.skill.buff {
            glow("sigil",at(0,-50),u*222,0.74,0,0.29)
            glow("ring",at(0,-50),u*(210+52*t),0.78,0,0.28)
        }
        switch id {
        case 0: // Iron Oath — ice bastion
            for sign in [-1.0,1] {
                for k in 0...2 {
                    let offset=sign*(79+Double(k)*27)
                    let h=(180-Double(k)*34)*eased(t,Double(k)*0.036,0.3)
                    streak(at(offset,-48),at(offset,h-48),34)
                    glow("star",at(offset,h-48),38,0.91)
                }
            }
            image(at(0,46*rise),267*u)
        case 2: // Solar Guard
            image(at(0,28),302*u,spin*1.72)
            glow("ring",at(0,28),240*u,0.94)
            orbit(8,123*u,28,1,-3.8,39)
        case 3: // Crown Splitter
            let loc=at(0,266-204*impact)
            streak(at(0,287),at(0,-42),75)
            image(loc,341*u)
            for side in [-1.0,1] {
                glow("blade",at(side*124*impact,-25),227*impact,0.8,side*0.24,0.31)
            }
            glow("ring",at(0,-43),487*impact,0.98,0,0.28)
        case 4: // Phoenix Oath
            image(at(0,28+37*rise),420*(u+0.06*sin(spin*10)))
            for n in -4...4 {
                let z=Double(n)
                glow("star",at(z*42,-36+spin*(232+20*z)+sin(z*7)*37),42,0.91,z+spin)
            }
        case 5: // Moon Well
            image(at(-29,34*rise),247*u,0.32*spin)
            for i in 0...2 {
                let phase=(spin+Double(i)/3).truncatingRemainder(dividingBy:1)
                glow("ring",at(0,phase*168-42),178-phase*79,1-phase,0,0.26)
            }
            orbit(5,94,57,0.72,4.6,34)
        case 7: // Nebula Ward
            image(at(0,34),309*u)
            orbit(6,123,20,0.57,-3.9,40)
            glow("ring",at(0,17),228*u,0.78,0,0.98)
        case 9: // Astral Crown
            image(at(0,46+57*rise),318*u)
            orbit(7,128,100,0.34,2.1,43)
            for n in -2...2 {
                let dx=Double(n)*49
                streak(at(dx,-21),at(dx,198-abs(dx)*0.82),23,0.55)
            }
        case 10: // Hawk Eye
            image(at(0,60+22*rise),303*u)
            glow("ring",at(0,84),148*u,0.76)
            streak(at(-194,84),at(194,84),13,0.95)
            glow("star",at(0,84),59,0.87,spin*3.4)
        case 12: // Swift Step
            image(at(0,5+44*rise),346*u)
            for n in -2...2 {
                let dy=Double(n)*22
                streak(at(-212+spin*83,dy-29),at(95,dy-12),16)
            }
        case 13: // Sky Piercer
            let v=end-start,angle=v.angle
            let loc=start.toward(end,eased(t,0.11,0.36))+Joint(1,0).rotated(angle)*(scale*(121*spin-43))
            streak(start,loc,53,0.86)
            image(loc,378*u,angle)
            glow("ring",end,189*impact,0.85,angle,1.35)
        case 14: // Storm Oath
            image(at(0,67),359*u)
            for side in [-1.0,1] {
                glow("bolt",at(side*113,64),118*u,0.95,side*0.27,1.86)
            }
            orbit(8,140,104,0.31,6.4,34)
        case 15: // Night Focus
            image(at(0,69*rise),281*u)
            orbit(3,113*u,47,0.8,-4.5,57)
            glow("blade",at(0,69),212*(1-rise),0.77,0,0.18)
        case 17: // Mist Walker
            for n in -2...2 {
                let z=Double(n)
                glow("haze",at(60*z,-15+sin(z*5+spin*7)*16),125,0.64,0,0.54)
            }
            image(at(0,17+34*rise),342*u)
            orbit(7,124,-23,0.2,-5,32)
        case 18: // Silent Requiem
            image(point,325*u,-spin*5.6)
            for i in 0...3 where cast.age>0.09+Double(i)*0.065 {
                let a=Double(i)*0.785+0.37
                let ray=Joint(184,0).rotated(a)*scale
                streak(point-ray,point+ray,23,0.95)
                glow("star",point+ray*impact,41,0.74,a)
            }
        default: // Blood Moon
            image(at(0,91*rise),317*u,spin*0.57)
            orbit(9,148,82,0.94,-2.7,32)
            for side in [-1.0,1] {
                glow("blade",at(side*91,8),158,0.81,side*(1.7+spin),0.44)
            }
        }
    }
}

extension Game {
    private func coreBeam(_ f:Foe,_ scroll:Double,_ base:Double) {
        let ray=CoreBeam(f,b.worldWidth),angle=ray.axis.angle
        let core=ray.start+Joint(-scroll,base)
        // Keep the strip centred on the visible part of the ray. Long,
        // steep shots can have an offscreen midpoint even while crossing the hero.
        func extent(_ start:Double,_ direction:Double,_ edge:Double)->Double {
            guard abs(direction)>1e-6 else {return .infinity}
            return max(0,((direction>0 ? edge+96 : -96)-start)/direction)
        }
        let length=min(ray.length,extent(core.x,ray.axis.x,w),extent(core.y,ray.axis.y,h))
        let center=core+ray.axis*(length/2)
        let t=f.moveAge/f.duration
        let strength=1-eased(t,0.52,1)
        func strip(_ width:Double,_ color:Int,_ opacity:Double) {
            send(.panel(4,4,0,color,color,-1),center.x,center.y,length,width,strength*opacity,angle)
        }
        let radius=ray.radius*(1-0.66*eased(t,0.45,1))
        strip(radius*2.5,0xff102c,0.21)
        strip(radius*2,0xff1737,0.79)
        strip(radius*1.55,0xff9229,0.94)
        strip(radius*1.04,0xffef89,1)
        strip(radius*0.77,0xffffff,1)
        if !p.reduced {
            for i in 0..<15 {
                let pos=(Double(i)*111.7+t*1640).truncatingRemainder(dividingBy:1600)
                guard pos<length else {continue}
                let point=core+Joint(pos,sin(Double(i)*47.1)*radius*1.16).rotated(angle)
                light("haze",0xffffcc,point.x,point.y,183,strength,angle,0.052)
            }
        }
        let size=154.0
        light("haze",0xff142d,core.x,core.y,size*1.52,strength)
        light("ring",0xffcf6b,core.x,core.y,size,strength,angle)
        light("sun",0xffffc0,core.x,core.y,size*0.83,strength,p.reduced ? 0:t*3)
    }
}

// One cached pair of radial masks. The rim stays fixed at the impact radius
// while the interior fills toward it, with no directional cues.
enum DangerMark:Hashable {
    case boundary,charge
    func texture()->CGImage {
        canvas(240,240,1.5) {g,r in
            let center=CGPoint(x:r.midX,y:r.midY)
            func rim(_ width:Double,_ color:Int,_ alpha:Double) {
                g.setStrokeColor(rgb(color,alpha));g.setLineWidth(width)
                g.strokeEllipse(in:r.insetBy(dx:20,dy:20))
            }
            let fill:CGGradient
            switch self {
            case .boundary:
                fill=gradient(rgb(0xc30b25,0.23),rgb(0xfa0928,0.58))
                rim(31,0xff0028,0.13)
                rim(18,0x63071d,0.68)
                rim(12,0xff1535,1)
                rim(4,0xffb6aa,1)
            case .charge:
                fill=gradient(rgb(0xff3942,0.08),rgb(0xff1431,0.65))
                rim(5,0xff6e68,0.97)
            }
            g.drawRadialGradient(fill,startCenter:center,startRadius:0,endCenter:center,endRadius:100,options:[])
        }
    }
}

extension Game {
    func danger(_ f:Foe,_ scroll:Double,_ base:Double,_ progress:Double) {
        guard f.boss || f.pattern.groundArea else {return}
        let t=progress.clamped(0,1)
        // Project the locked position onto the highest supporting floor. Never
        // follow the player after a dodge, even if the cast started mid-jump.
        func impact(_ x:Double,_ y:Double,_ radius:Double) {
            let px=x-scroll,width=2.4*radius
            guard px+width/2>=0,px-width/2<=w else {return}
            var floor=0.0
            for ledge in b.ledges where ledge.y<=y+0.01 && ledge.y>floor && ledge.supports(x) {
                floor=ledge.y
            }
            let py=base+floor+3,height=min(98,width*0.39)
            let scale=p.reduced ? 0.94:0.22+0.78*t
            send(.danger(.charge),px,py,width*scale,height*scale,0.34+0.61*t)
            send(.danger(.boundary),px,py,width,height,0.82+0.18*t)
        }
        let feet=f.aimY-44
        switch f.pattern {
        case .mine:
            for i in -f.mineSpread...f.mineSpread {impact(f.target+Double(i)*172,feet,f.mineRadius+22)}
        case .rain:
            for i in -f.rainSpread...f.rainSpread {impact(f.target+Double(i)*121,feet,f.rainRadius+22)}
        case .leap,.rush:impact(f.target,f.y,f.collisionWidth)
        case .quake:impact(f.x,f.y,f.quakeRadius)
        case .ring:impact(f.x,f.y,f.info.size*0.62)
        case .wave:impact(f.x,f.y,f.collisionWidth)
        case .beam:impact(f.target,feet,CoreBeam(f,b.worldWidth).radius+18)
        case .bolt,.triple,.fan:impact(f.target,feet,41)
        }
    }
}
