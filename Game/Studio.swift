import Foundation
import CoreGraphics
import ImageIO

struct Appearance:Codable,Hashable {
    var hair:Int
    var tone=0
    var photo:UUID?
    static let dyes=[0,0x422b4d,0xe9ebff,0xffb232,0xe43a48,0xff76c5,0x9054e6,0x3898ff,0x00c6b8,0x82d449]
    static let styles=["ซอยสั้น","บ็อบ","หางม้า","หูแมว",
        "สายฟ้า","คาดเพชร","ดาวตก","มงกุฎหยิก","จุกริบบิ้น","ช่อลอเรล","นักบิน","เปียข้าง","หมาป่า","ปีกไฟ",
        "ดังโงะคู่","เจ้าหญิง","โบพริ้ว","บ๊อบผีเสื้อ","เปียบุปผา","จันทร์เสี้ยว","กุหลาบ","แมวน้อย","ปีกภูต","ลอนโบคู่"]
    // Leave IDs 2 and 3 reserved so old saves and online profiles keep
    // the same IDs for all twenty optional hairstyles.
    static let groups=[[0,1],Array(4...13),Array(14...23)]
    static let selectable=groups.flatMap{$0}
    static func starter(_ job:Int)->Self {Appearance(hair:job==1 || job==2 ? 1:0)}
    func forJob(_ job:Int)->Self {
        guard hair==2 || hair==3 else {return resolved}
        var cut=Self.starter(job)
        cut.photo=photo
        return cut
    }
    var canDye:Bool {hair>=4}
    var resolved:Self {canDye || tone==0 ? self:Appearance(hair:hair,tone:0,photo:photo)}
    var group:Int {hair<4 ? 0:hair<14 ? 1:2}
    static func asset(_ id:Int)->Ink { .art(id<4 ? "unit\(id)_0":"style\(id)") }
    static let accents=[0,0xffde67,0x5239ae,0x387dff,0x23f5ed,0x36ef90,0xb6fa32,0xff992c,0xff4554,0xbd46f8]
    // Per-cut landmarks in source pixels. Hair volume and ponytails may extend
    // well beyond the skull so the texture centre is not the neck socket.
    static let eyes=[(147,154),(148,130),(184,139),(165,154),
        (177,184),(165,173),(164,168),(167,176),(179,185),(176,163),(164,180),(176,175),(167,193),(166,190),
        (180,165),(180,178),(206,172),(162,153),(164,155),(181,166),(183,172),(179,186),(200,159),(176,160)]
    func mount(_ im:CGImage)->(h:Double,u:Double,v:Double) {
        if hair==0 || hair==2 {return (49,hair==2 ? 0.61:0.5,0.5)}
        let (x,y)=Self.eyes[hair]
        // Fit the visible skull, excluding the cat ears and separate tail.
        // Rotate and mirror around the same neck point as the eyelids.
        let scale=hair==1 ? 0.202:hair==3 ? 49.0/217:0.198
        let socketX=Double(x)-(hair<4 ? 5.8:6.534)/scale
        let socketY=Double(y)-9.9/scale
        return (Double(im.height)*scale,socketX/Double(im.width),1-socketY/Double(im.height))
    }
    var valid:Bool {Self.styles.indices.contains(hair) && Self.dyes.indices.contains(tone)}
    static func file(_ id:UUID)->URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Portraits").appendingPathComponent(id.uuidString+".png")
    }
    // Coordinates in the native, top-left oriented hairstyle textures.
    static let contours:[[(Double,Double)]]=[
        [(104,172),(107,147),(119,145),(135,132),(134,140),(153,127),(166,137),(173,117),(181,141),(199,131),(195,178),(179,198),(164,209),(130,200),(107,184)],
        [(106,138),(104,127),(122,117),(137,106),(150,98),(168,116),(173,123),(180,95),(189,116),(204,104),(204,155),(195,173),(178,190),(148,185),(119,170)],
        [(151,150),(155,128),(170,122),(183,107),(196,112),(199,126),(207,113),(212,132),(219,124),(216,159),(203,178),(193,184),(168,180),(150,164)],
        [(119,165),(120,147),(133,137),(151,125),(164,122),(179,138),(184,146),(194,124),(199,147),(211,138),(204,177),(187,202),(177,207),(149,202),(123,187)]
    ]
    static let regions=[CGRect(x:115,y:120,width:85,height:90),CGRect(x:113,y:98,width:92,height:92),
                        CGRect(x:150,y:107,width:69,height:77),CGRect(x:125,y:125,width:86,height:83)]
}

extension Paint {
    // The purple and gold ramps in the new art form two independent masks.
    // Keep dark linework, specular highlights and premultiplied coverage.
    private func dye(_ g:CGContext,_ look:Appearance) {
        guard let data=g.data else {return}
        let pixels=data.assumingMemoryBound(to:UInt8.self),style=look.hair
        let (ex,ey)=Appearance.eyes[style]
        let hair=Appearance.dyes[look.tone],accent=Appearance.accents[look.tone]
        func ramp(_ tint:Int,_ mid:Int)->[[UInt8]] {
            [16,8,0].map{shift in
                let c=(tint>>shift)&255
                return (0...255).map{i in
                    if i<=mid {return UInt8(c*i/mid)}
                    return UInt8(c+(255-c)*(i-mid)/(255-mid))
                }
            }
        }
        let h=ramp(hair,151),a=ramp(accent,216)
        for y in 0..<g.height {
            for x in 0..<g.width {
                let i=y*g.bytesPerRow+x*4,alpha=Int(pixels[i+3])
                if alpha<16 {continue}
                let r=Int(pixels[i])*255/alpha,gc=Int(pixels[i+1])*255/alpha,b=Int(pixels[i+2])*255/alpha
                let face=(x>ex-40 && x<ex+74 && y>ey-83) || (x>ex-83 && x<ex-32 && y>ey-21 && y<ey+38)
                let yellow=r>b+18 && gc>b+8 && (gc-b)*2>r-gc
                let trim=yellow && !face
                let strand=b>gc+6 && b>r
                if !trim && !strand {continue}
                let palette=trim ? a:h
                let brightness=(max(r,gc,b)*2+min(r,gc,b))/3
                let shade=min(255,trim ? (r+gc)/2:brightness)
                for c in 0...2 {pixels[i+c]=UInt8(Int(palette[c][shade])*alpha/255)}
            }
        }
    }
    // Original cuts are keyed to their own red / violet palettes. Preserve
    // skin, eyes and the star pin while remapping the highlights to charcoal.
    private func blackHair(_ g:CGContext,_ style:Int) {
        guard let data=g.data else {return}
        let p=data.assumingMemoryBound(to:UInt8.self)
        // The face photo crop includes the side locks and fringe. Trace
        // the visible skin here instead, including the small ear and pin.
        let short=style==0
        let skin:[(Int,Int)]=short
            ? [(121,144),(142,132),(136,140),(154,129),(169,139),(171,153),
               (187,143),(199,127),(198,159),(193,172),(193,183),(171,209),
               (143,205),(107,181),(105,166),(118,174),(114,164),(125,169),(119,158)]
            : [(118,124),(148,100),(165,111),(173,123),(187,115),(204,104),
               (202,133),(199,147),(196,158),(187,175),(168,191),(141,185),
               (123,171),(119,157),(134,159),(125,150),(118,139)]
        let ear:[(Int,Int)]=short
            ? [(79,149),(88,144),(99,147),(100,161),(110,171),(105,181),(91,177),(80,170),(78,162)]
            : [(68,126),(74,122),(85,126),(86,134),(84,142),(91,151),(93,161),(74,155),(66,142)]
        let pin=short ? CGRect(x:60,y:61,width:72,height:73):CGRect(x:37,y:28,width:73,height:72)
        let preserve=CGMutablePath()
        for polygon in [skin,ear] {
            preserve.addLines(between:polygon.map{CGPoint(x:$0.0,y:$0.1)})
            preserve.closeSubpath()
        }
        for y in 0..<g.height {
            for x in 0..<g.width {
                let i=y*g.bytesPerRow+x*4,alpha=Int(p[i+3])
                guard alpha>0 else {continue}
                let r=Int(p[i])*255/alpha,green=Int(p[i+1])*255/alpha,b=Int(p[i+2])*255/alpha
                let point=CGPoint(x:x,y:y)
                if pin.contains(point) && (!short || x<110 || y>83) &&
                    r>=green && green>b && green*2>r-12 {continue}
                if preserve.contains(point) {
                    let edge=short ? (y<141 || x<129 && y>153 || x>169 && y<152) && r>green*2 && r>b*2
                                   : b>green+12 && b>r && (x<123 || y<116 || x>200)
                    if !edge {continue}
                }
                let light=(r+2*green+b)/4
                let value=style==0 ? light:light*3/4
                let tone=10+value/2+max(0,value-108)/3
                p[i]=UInt8(tone*alpha/255)
                p[i+1]=UInt8((tone+tone/16)*alpha/255)
                p[i+2]=UInt8((tone+tone/7)*alpha/255)
            }
        }
    }
    func styledHead(_ option:Appearance)->CGImage {
        let look=option.resolved
        let style=look.hair,im=fetch(Appearance.asset(style))
        if look.tone==0 && look.photo==nil && style>=4 {return im}
        return canvas(Double(im.width),Double(im.height),1) {g,b in
            if style==0 {
                // The short cut includes a neck shadow below the jaw. Let the
                // outfit show through here, including when a portrait is fitted.
                func point(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:b.height-y)}
                g.addRect(b)
                g.move(to:point(101.5,194))
                g.addQuadCurve(to:point(108.5,181.8),control:point(103,186))
                g.addQuadCurve(to:point(135,202.6),control:point(119,196))
                g.addLine(to:point(153,210))
                g.addLine(to:point(115,209))
                g.closePath()
                g.clip(using:.evenOdd)
            }
            g.draw(im,in:b)
            if style<2 {blackHair(g,style)}
            else if look.tone>0 {dye(g,look)}
            guard let id=look.photo,let src=CGImageSourceCreateWithURL(Appearance.file(id) as CFURL,nil),
                  let photo=CGImageSourceCreateImageAtIndex(src,0,nil) else {return}
            let path=CGMutablePath(),points:[(Double,Double)],bounds:CGRect
            if style<4 {
                points=Appearance.contours[style];bounds=Appearance.regions[style]
            } else {
                let (ex,ey)=Appearance.eyes[style],x=Double(ex),y=Double(ey)
                let right=style==6 ? 29.0:52.0
                points=[(x-34,y-13),(x-13,y-20),(x+17,y-7),(x+right,y-12),(x+right,y+29),
                        (x+32,y+47),(x+15,y+60),(x-10,y+52),(x-31,y+38)]
                bounds=CGRect(x:x-34,y:y-20,width:86,height:80)
            }
            for (n,pair) in points.enumerated() {
                let point=CGPoint(x:pair.0,y:b.height-pair.1)
                if n==0 {path.move(to:point)} else {path.addLine(to:point)}
            }
            path.closeSubpath()
            let dest=CGRect(x:bounds.minX,y:b.height-bounds.maxY,width:bounds.width,height:bounds.height)
            g.clip(to:b,mask:im);g.addPath(path);g.clip()
            g.setFillColor(rgb(0xffd7c3));g.fill(path.boundingBox)
            g.draw(photo,in:dest.insetBy(dx:-6,dy:-4))
        }
    }
}

extension Game {
    func changeFace(_ data:Data?) {
        let previous=p.appearance.photo
        if let bytes=data {
            let id=UUID(),url=Appearance.file(id)
            do {
                var folder=url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                var attrs=URLResourceValues();attrs.isExcludedFromBackup=true
                try folder.setResourceValues(attrs)
                #if os(iOS)
                try bytes.write(to:url,options:[.atomic,.completeFileProtection])
                #else
                try bytes.write(to:url,options:.atomic)
                #endif
                b.p.appearance.photo=id
            } catch {portraitError="บันทึกใบหน้าไม่ได้ ลองอีกครั้ง";return}
        } else {b.p.appearance.photo=nil}
        saves.write(p)
        if let prior=previous {try? FileManager.default.removeItem(at:Appearance.file(prior))}
        portraitError=""
        paint.cache=paint.cache.filter{ if case .head = $0.key {return false};return true}
        clearPortraits?()
        clear()
    }
    func studio() {
        let l=mid-255,r=mid+167,look=p.appearance
        frame("ห้องแต่งตัว","\(p.displayName)   •   เลือกทรงผม สีผม และใบหน้า")
        box(l,272,364,392,22,0x414270,0x111932,0x736899)
        light("haze",0xb584ff,l,295,338,0.49)
        light("sigil",0xf1c0ff,l,294,240,0.25,b.clock*0.12)
        light("ring",0xc7c2ff,l,163,228,0.77,0,0.19)
        var model=p;model.worn=[];model.looks.wearing[0]=nil
        avatar(model,l,163,223,fitting.facing)
        pill(.turnPreview,"กลับด้าน",l,114,165,false,true,42)
        label(Appearance.styles[look.hair],l,430,21,gold)
        for (i,text) in ["ดั้งเดิม","ชาย • 10","หญิง • 10"].enumerated() {
            pill(.hairGroup(i),text,r+Double(i-1)*153,442,144,hairGroup==i,true,41)
        }
        let group=Appearance.groups[hairGroup]
        for (n,i) in group.enumerated() {
            let x=r+(hairGroup==0 ? (Double(n)-0.5)*138:Double(n%5-2)*94)
            let y=hairGroup==0 ? 352.0:387.0-Double(n/5)*71
            let h=hairGroup==0 ? 121.0:66.0
            var option=look;option.hair=i;option.photo=nil;option=option.resolved
            let image=paint.fetch(.head(option)),ratio=Double(image.width)/Double(image.height)
            let w=hairGroup==0 ? 124.0:87.0
            let display=min(h-(hairGroup==0 ? 28:7),(w-8)/ratio)
            box(x,y,w,h,13,look.hair==i ? 0x986447:0x33446b,0x121c35,look.hair==i ? gold:0x53678e)
            send(.head(option),x,y+(hairGroup==0 ? 8:0),display*ratio,display)
            if hairGroup==0 {label(Appearance.styles[i],x,y-43,15,white)}
            button(.hair(i),x,y,w,h)
        }
        if !look.canDye || hairGroup==0 {
            box(r,247,448,53,14,0x242f51,0x141e38,0x435379)
            symbol("lock.fill",r-180,247,20,gold)
            label("ทรงดั้งเดิมใช้ผมสีดำเท่านั้น",r+5,256,17,gold)
            label("เลือกทรงจากหมวดชายหรือหญิงเพื่อย้อมสี",r+5,235,15,pale)
        } else {
            label("สีผม  •  เครื่องประดับ",r-123,266,16,gold)
            label("ซ่อนหมวกในตัวอย่าง",r+146,266,15,pale)
            for (i,color) in Appearance.dyes.enumerated() {
                let x=r+Double(i)*46-207
                if look.tone==i {send(.panel(44,44,22,gold,gold,white),x,233,42,42)}
                send(.panel(42,42,21,i==0 ? navy:color,i==0 ? navy:color,white),x,233,33,33)
                if i==0 {symbol("arrow.counterclockwise",x,233,20)}
                else {
                    let c=Appearance.accents[i]
                    send(.panel(18,18,9,c,c,navy),x+11,223,15,15)
                }
                button(.tint(i),x,233,45,45)
            }
        }
        fill(r,208,450,1,0x657194)
        label("ใบหน้าของฉัน",r-143,182,20,gold)
        label("เก็บเฉพาะส่วนที่ครอปไว้ในเครื่อง",r+95,182,15,pale)
        pill(.camera,"ถ่ายรูป",r-155,130,144,true,true,52)
        pill(.album,"เลือกรูป",r,130,141,false,true,52)
        pill(.removePhoto,"ลบใบหน้า",r+155,130,144,false,look.photo != nil,52)
        label(portraitError.isEmpty ? "แต่งเสร็จแล้วกด × เพื่อกลับเกม":portraitError,r,77,16,portraitError.isEmpty ? pale:0xff9696)
    }
}
