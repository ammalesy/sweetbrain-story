import Foundation
import CoreGraphics
import CoreText
import ImageIO
#if os(iOS)
import UIKit
#else
import AppKit
#endif

func rgb(_ value:Int,_ alpha:Double=1)->CGColor {
    CGColor(red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255,alpha:alpha)
}
func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->CGRect {
    CGRect(x:x-w/2,y:y-h/2,width:w,height:h)
}
enum FaceExpression:Hashable {case rest,jump,pain,laugh,cry,angry}
enum Ink:Hashable {
    case bridgeBay,skytrainBay,balconyNumber,skyRift,skyGrip,lanternCable
    case skyFracture(left:Bool,right:Bool)
    case snowflake,fujiShore(String)
    case breath(BreathArt)
    case water(WaterArt)
    case pet(PetKind,PetPart)
    case raidBanner,raidEye,raidImpact,raidFire,nine(NineFX)
    case oniBanner,dailyBox,dailyBottle,qa(QAPart,zone:Int)
    case danger(DangerMark)
    case monster(MonsterArt),wake(MonsterArt)
    case stickPlate,stickKnob
    case campSticker(CampSticker,Int)
    case focus(Int,Int)
    case cycle(CyclePart,dark:Bool,far:Bool,robot:Bool)
    case walkSignal(WalkSignal),crosswalk(Int)
    case resident(TownSprite,ResidentPart)
    case art(String),head(Appearance),forged(String,Int,Bool,Bool)
    indirect case radiance(Ink,WeaponGlow)
    case trim(String,Int,Int)
    indirect case armLining(Ink),pauldron(Ink),greave(Ink)
    case cardFrame(Int)
    case bossFace(Int,FaceLayer)
    case bow(Int),shaft,lids(Int),mouth(Int,FaceExpression)
    case panel(Int,Int,Int,Int,Int,Int)
    case nameplate(Int,Int,Int)
    case label(String,Int,Int,Bool)
    case glyph(String,Int)
    case flare(String,Int),swordDome
    case tool(ForgeTool),jewel(Int),anvil,brokenHammer,walkIcon(Int),walkBanner
}
func canvas(_ w:Double,_ h:Double,_ scale:Double=2,_ body:(CGContext,CGRect)->Void)->CGImage {
    let ctx=CGContext(data:nil,width:Int(ceil(w*scale)),height:Int(ceil(h*scale)),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x:scale,y:scale);ctx.interpolationQuality = .high
    body(ctx,CGRect(x:0,y:0,width:w,height:h))
    return ctx.makeImage()!
}
func gradient(_ a:CGColor,_ b:CGColor)->CGGradient {
    CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[a,b] as CFArray,locations:nil)!
}
final class Paint {
    var cache=[Ink:CGImage]()
    var weaponEdges=[Ink:[Joint]]()
    // Dynamic damage numbers have their own eviction budget. Permanent art
    // can exceed that count without invalidating the HUD on every draw.
    private var labels=[Ink]()
    // CoreText centers the painted glyphs in a larger transparent texture.
    // Keep their bounds, including the stroke and any Thai tone marks.
    private(set) var labelSizes=[Ink:CGSize]()
    private var cursor=0
    // The field and atlas may show different districts simultaneously.
    // Keep those two backdrops plus the previous one for quick travel.
    private var scenery=[Ink]()
    private var town=[Ink]()
    private var townZone:Int?
    // Release architecture textures on leaving the town or riverside.
    private var streetID:Int?
    var inOsaka:Bool {
        guard let streetID else {return false}
        return (24...26).contains(streetID) || (34...36).contains(streetID)
    }
    func showTown(_ zone:Int?,street:Int?=nil) {
        guard townZone != zone || streetID != street else {return}
        for key in town {cache[key]=nil;evicted?(key)}
        town.removeAll(keepingCapacity:true)
        townZone=zone;streetID=street
    }
    var evicted:((Ink)->Void)?
    func purge() {town.removeAll();weaponEdges.removeAll();cache.removeAll();labels.removeAll();labelSizes.removeAll();scenery.removeAll();cursor=0}
    var root:URL
    init(_ url:URL) {root=url}
    func fetch(_ ink:Ink)->CGImage {
        if case .art(let name)=ink, name.hasPrefix("vista") || name.hasPrefix("path") {
            if scenery.last != ink {
                if let index=scenery.firstIndex(of:ink) {scenery.remove(at:index)}
                scenery.append(ink)
                if scenery.count>6 {
                    let stale=scenery.removeFirst()
                    cache[stale]=nil;evicted?(stale)
                }
            }
        }
        if let i=cache[ink] {return i}
        switch ink {
        case .art(let name) where name.hasPrefix("camp") || name.hasPrefix("resident") || name.hasPrefix("river") || name.hasPrefix("neo") || name.hasPrefix("jp") || name.hasPrefix("sky"):town.append(ink)
        case .cycle,.resident,.qa,.walkSignal,.crosswalk,.bridgeBay,.skytrainBay,.balconyNumber,.lanternCable,.fujiShore:town.append(ink)
        default:break
        }
        let i=build(ink)
        if case .label=ink {
            if labels.count<320 {labels.append(ink)}
            else {
                let stale=labels[cursor]
                cache[stale]=nil;labelSizes[stale]=nil;evicted?(stale)
                labels[cursor]=ink;cursor=(cursor+1)%labels.count
            }
        }
        cache[ink]=i
        return i
    }
    private static func labelText(_ text:String,_ size:Int)->NSAttributedString {
        let thai=text.unicodeScalars.contains{ $0.value>=0x0e01 && $0.value<=0x0e5b }
        let font=CTFontCreateWithName((thai ? "Thonburi-Bold":"AvenirNext-Bold") as CFString,Double(size),nil)
        return NSAttributedString(string:text,attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String):true])
    }
    static func chatPreview(_ text:String,width:Double)->String {
        let value=labelText(text,16)
        let typesetter=CTTypesetterCreateWithAttributedString(value)
        let available=max(0,width-12)
        if CTTypesetterSuggestClusterBreak(typesetter,0,available)>=value.length {return text}
        let count=CTTypesetterSuggestClusterBreak(typesetter,0,max(0,available-18))
        let head=(text as NSString).substring(to:count)
        return head.trimmingCharacters(in:.whitespacesAndNewlines)+"…"
    }
    // Use the same fonts and padding as label rendering. CoreText handles Thai
    // word boundaries, combining marks, and emoji in the UTF-16 input.
    static func chatLines(_ text:String)->[String] {
        wrapped(String(text.prefix(160)),size:17,width:296)
    }
    static func wrapped(_ text:String,size:Int,width:Double)->[String] {
        let value=labelText(text,size)
        let typesetter=CTTypesetterCreateWithAttributedString(value)
        var start=0,lines=[String]()
        while start<value.length {
            let count=CTTypesetterSuggestLineBreak(typesetter,start,width)
            guard count>0 else {break}
            let line=(value.string as NSString).substring(with:NSRange(location:start,length:count))
            lines.append(line)
            start+=count
        }
        return lines
    }
    private func build(_ ink:Ink)->CGImage {
        switch ink {
        case .skytrainBay:return Skytrain.viaduct()
        case .snowflake:
            return canvas(16,16,1) {g,_ in
                let center=CGPoint(x:8,y:8)
                g.drawRadialGradient(gradient(rgb(0xffffff),rgb(0xd6edff,0)),
                    startCenter:center,startRadius:3,endCenter:center,endRadius:8,options:[.drawsBeforeStartLocation])
            }
        case .fujiShore(let name):
            // Reuse the near bank in the bottom-right quadrant of the panorama.
            // Outline follows the trees in each painting, measured from the top.
            let lake=fetch(.art(name))
            let edge:[(Double,Double)]=name=="vista8"
                ? [(523,146),(515,202),(499,206),(485,231),(470,234),(430,259),(381,292)]
                : [(535,146),(527,210),(516,225),(539,230),(512,253),(472,264),(431,292)]
            return canvas(358,146) {g,_ in
                g.move(to:CGPoint(x:358,y:146))
                for (x,y) in edge {g.addLine(to:CGPoint(x:x-358,y:292-y))}
                g.addLine(to:CGPoint(x:358,y:0))
                g.closePath();g.clip()
                g.draw(lake,in:CGRect(x:-358,y:0,width:716,height:292))
            }
        case .lanternCable:return OsakaLanterns.cable()
        case .balconyNumber:
            return fetch(.art("neoOak")).cropping(to:JapanStreet.balconyNumber)!
        case .cycle(let part,let dark,let far,let robot):return part.texture(dark,far,robot)
        case .walkSignal(let state):return state.texture()
        case .crosswalk(let theme):return WalkSignal.pavement(fetch(.art(Stage.terrainAsset(theme))),theme:theme)
        case .skyFracture(let left,let right):
            return SkyCitadel.fracturedRoad(fetch(.art("path13")),left:left,right:right)
        case .skyGrip:
            return canvas(14,20,3){g,_ in
                for i in 0..<4 {
                    let y=Double(i)*4.3+3.4
                    let box=rect(7,y,i==0 ? 9:12,5.5)
                    g.setFillColor(rgb(0xffc18e));g.fillEllipse(in:box)
                    g.setStrokeColor(rgb(0x582843));g.setLineWidth(1);g.strokeEllipse(in:box)
                }
            }
        case .skyRift:
            return canvas(98,112,3){g,_ in
                for side in [-1.0,1] {
                    g.saveGState();g.translateBy(x:49,y:0);g.scaleBy(x:side,y:1)
                    let path=CGMutablePath()
                    path.move(to:CGPoint(x:-1,y:1))
                    for (x,y) in [(18,19),(18,15),(34,35),(42,57),(31,71),(32,79),(9,92),(11,98),(0,111),(-1,111)] {
                        path.addLine(to:CGPoint(x:x,y:y))
                    }
                    path.closeSubpath();g.addPath(path);g.clip()
                    g.drawLinearGradient(gradient(rgb(0x0a061b),rgb(0x661ba3)),start:CGPoint(x:12,y:49),end:CGPoint(x:41,y:53),options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
                    g.addPath(path);g.setLineWidth(6);g.setStrokeColor(rgb(0xe6faff));g.strokePath()
                    g.setFillColor(rgb(0xc489ff))
                    g.move(to:CGPoint(x:30,y:75));g.addLine(to:CGPoint(x:19,y:80));g.addLine(to:CGPoint(x:9,y:92));g.fillPath()
                    g.restoreGState()
                }
                // Join the two halves in the shadow behind the face.
                g.setFillColor(rgb(0x0a061b));g.fillEllipse(in:rect(49,56,15,102))
            }
        case .bridgeBay:
            // One complete span, cut through the centres of two piles. This
            // lets the deck end at stone abutments without cutting a brace.
            let bridge=fetch(.art("pathBridge"))
            let bay=bridge.width/4
            return bridge.cropping(to:CGRect(x:bay,y:0,width:bay+2,height:bridge.height))!
        case .swordDome:return swordDomeTexture()
        case .qa(let part,let zone):
            let sheet=zone==1 ? "neonQA":zone==2 ? "jpQA":zone==3 ? "neoQA":"campQualityAssurance"
            return fetch(.art(sheet)).cropping(to:part.bounds)!
        case .resident(let sprite,let part):
            return sprite.layer(part,from:fetch(.art(sprite.asset)))
        case .campSticker(let icon,let phase):return icon.texture(phase)
        case .danger(let marker):return marker.texture()
        case .monster(let art):return art.texture()
        case .wake(let art):return art.trailTexture()
        case .stickPlate:return Self.stickPlate()
        case .stickKnob:return Self.stickKnob()
        case .focus(let width,let height):
            return canvas(Double(width),Double(height)) {g,bounds in
                let inset=bounds.insetBy(dx:3,dy:3)
                let radius=min(26,inset.height*0.32)
                let ring=CGPath(roundedRect:inset,cornerWidth:radius,cornerHeight:radius,transform:nil)
                g.addRect(bounds);g.addPath(ring);g.setFillColor(rgb(0x05091f,0.76));g.fillPath(using:.evenOdd)
                g.setShadow(offset:.zero,blur:9,color:rgb(0xffb843))
                g.setStrokeColor(rgb(0xffe389));g.setLineWidth(3);g.addPath(ring);g.strokePath()
            }
        case .breath(let art):return art.texture()
        case .water(let art):return art.texture()
        case .pet(let pet,let part):
            let atlas:String
            switch part {
            case .angus,.angusTail,.angusEyes:atlas="petAngus"
            default:atlas=pet == .wagyu ? "petWagyu":pet == .siamese ? "petSiamese":"petFamiliars"
            }
            return PetArt.texture(pet,part,fetch(.art(atlas)))
        case .tool(let tool):return SmithArt.tool(tool)
        case .jewel(let i):return SmithArt.jewel(i)
        case .anvil:return SmithArt.anvil()
        case .brokenHammer:return SmithArt.brokenHammer()
        case .dailyBottle:
            let vial=fetch(.walkIcon(WalkPrize.base.icon))
            let badge=fetch(.panel(108,47,15,0x603893,0x271346,0xecbbff))
            let percent=fetch(.label("10%",35,0xffffff,true))
            return canvas(180,180,1){g,b in
                g.draw(vial,in:b)
                g.draw(badge,in:rect(123,28,108,47))
                g.draw(percent,in:rect(123,28,Double(percent.width)/2,Double(percent.height)/2))
            }
        case .dailyBox:
            let chest=fetch(.walkIcon(2)),coins=fetch(.walkIcon(4))
            return canvas(180,180,1){g,_ in
                g.draw(chest,in:rect(83,96,156,156))
                g.draw(coins,in:rect(124,50,102,102))
            }
        case .walkIcon(6):
            let blade=fetch(.art("sword0")),gem=fetch(.jewel(1))
            return canvas(180,180,1) {g,_ in
                func plate(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ top:Int,_ base:Int) {
                    let path=CGPath(roundedRect:rect(x,y,w,h),cornerWidth:r,cornerHeight:r,transform:nil)
                    g.saveGState();g.addPath(path);g.clip()
                    g.drawLinearGradient(gradient(rgb(top),rgb(base)),start:CGPoint(x:x,y:y+h/2),end:CGPoint(x:x,y:y-h/2),options:[])
                    g.restoreGState();g.setLineWidth(4);g.setStrokeColor(rgb(0x381541));g.addPath(path);g.strokePath()
                }
                for sign in [-1.0,1] {
                    g.saveGState();g.translateBy(x:90,y:90);g.rotate(by:sign*0.78)
                    g.draw(blade,in:rect(0,0,78,212));g.restoreGState()
                }
                plate(90,66,140,105,18,0xffe485,0xe07116)
                plate(90,67,120,86,12,0xff7b9c,0x730c59)
                for x in [45.0,135] {plate(x,67,16,100,7,0xfff4ac,0xfb9418)}
                plate(90,72,148,18,7,0xfff7af,0xf99f1c)
                g.draw(gem,in:rect(90,69,58,58))
            }
        case .walkIcon(let id):
            let sheet=fetch(.art(id<3 ? "walkIcons":"walkMoney"))
            let w=sheet.width/3
            let icon=sheet.cropping(to:CGRect(x:(id%3)*w,y:0,width:w,height:sheet.height))!
            return canvas(180,180,1){g,b in g.draw(icon,in:b)}
        case .oniBanner:
            let image=fetch(.art("oniCheckIn"))
            return canvas(268,410) {g,b in
                g.addPath(CGPath(roundedRect:b,cornerWidth:16,cornerHeight:16,transform:nil));g.clip()
                g.draw(image,in:rect(134,205,274,411))
                g.drawLinearGradient(gradient(rgb(0x0d102a),rgb(0x100d30,0)),start:CGPoint(x:0,y:18),end:CGPoint(x:0,y:108),options:[.drawsBeforeStartLocation])
            }
        case .walkBanner:
            let scene=fetch(.art("walkBanner"))
            return canvas(896,213) {g,b in
                g.addPath(CGPath(roundedRect:b,cornerWidth:16,cornerHeight:16,transform:nil));g.clip()
                g.setFillColor(rgb(0x092240));g.fill(b)
                g.draw(scene,in:CGRect(x:257,y:0,width:639,height:213))
                g.drawLinearGradient(gradient(rgb(0x092240),rgb(0x092240,0)),start:CGPoint(x:258,y:0),end:CGPoint(x:543,y:0),options:[.drawsBeforeStartLocation])
            }
        case .radiance(let sprite,let level):return radiance(sprite,level)
        case .trim(let name,let j,let k):return trim(name,j,k)
        case .greave(let source):
            // Old shin sprites contain the upper part of the shoe. Only the
            // separate foot should rotate with the sole. Round the ankle seam.
            let image=fetch(source)
            let w=Double(image.width),h=Double(image.height)
            let cut=(h*0.21).rounded()
            return canvas(w,h-cut,1) { g,b in
                let edge=CGMutablePath()
                edge.move(to:CGPoint(x:0,y:b.height))
                edge.addLine(to:CGPoint(x:0,y:h*0.30))
                edge.addQuadCurve(to:CGPoint(x:w*0.44,y:0),control:CGPoint(x:w*0.12,y:0))
                edge.addQuadCurve(to:CGPoint(x:w,y:h*0.30),control:CGPoint(x:w*0.79,y:0))
                edge.addLine(to:CGPoint(x:w,y:b.height))
                edge.closeSubpath()
                g.addPath(edge);g.clip()
                g.draw(image,in:CGRect(x:0,y:-cut,width:w,height:h))
            }
        case .pauldron(let sleeve):
            // The isolated sleeve sprites include an empty dark opening at the
            // bottom. End at the rim so the articulated inner arm fills it.
            let image=fetch(sleeve)
            let h=Double(image.height)*Regalia.capFraction
            return image.cropping(to:CGRect(x:0,y:0,width:Double(image.width),height:h)) ?? image
        case .armLining(let glove):
            // Cache the cuff fabric without the fist. Only its length varies per pose.
            let image=fetch(glove)
            let w=Double(image.width),h=Double(image.height)
            return image.cropping(to:CGRect(x:0,y:h*0.14,width:w,height:h*0.45)) ?? image
        case .cardFrame(let zone):return CardMetal.realms[zone].frame(zone==5)
        case let .bossFace(id,layer):return faceLayer(id,layer)
        case .head(let look):return styledHead(look)
        case .forged(let name,let family,let star,let strung):return forge(name,family,star,strung)
        case .raidEye:
            // Mask the original iris and ivory eyelids in the 1254-point Nine atlas.
            let nine=fetch(.art("worldNine"))
            return canvas(96,96,3){g,_ in
                let eye=CGMutablePath()
                eye.move(to:CGPoint(x:171,y:610))
                eye.addCurve(to:CGPoint(x:550,y:390),control1:CGPoint(x:335,y:604),control2:CGPoint(x:418,y:402))
                eye.addQuadCurve(to:CGPoint(x:706,y:390),control:CGPoint(x:628,y:370))
                eye.addCurve(to:CGPoint(x:1085,y:610),control1:CGPoint(x:838,y:402),control2:CGPoint(x:921,y:604))
                eye.addCurve(to:CGPoint(x:706,y:800),control1:CGPoint(x:922,y:622),control2:CGPoint(x:834,y:788))
                eye.addQuadCurve(to:CGPoint(x:550,y:800),control:CGPoint(x:628,y:820))
                eye.addCurve(to:CGPoint(x:171,y:610),control1:CGPoint(x:422,y:788),control2:CGPoint(x:334,y:622))
                eye.closeSubpath()
                g.translateBy(x:48,y:48);g.scaleBy(x:0.098,y:-0.125);g.translateBy(x:-628,y:-595)
                g.setLineJoin(.round)
                for (color,width) in [(0x281530,56.0),(0xfffcfa,34.0)] {
                    g.addPath(eye);g.setStrokeColor(rgb(color));g.setLineWidth(width);g.strokePath()
                }
                g.addPath(eye);g.clip()
                g.translateBy(x:0,y:1254);g.scaleBy(x:1,y:-1)
                g.draw(nine,in:CGRect(x:0,y:0,width:1254,height:1254))
            }
        case .raidFire:
            // One cached texture, rotated by the HUD. Keep the bright core
            // behind the bezel so it never washes out the eye.
            return canvas(96,96,2){g,_ in
                g.translateBy(x:48,y:48)
                let orange=gradient(rgb(0xff7013),rgb(0xf01323,0))
                g.drawRadialGradient(orange,startCenter:.zero,startRadius:31,endCenter:.zero,endRadius:44,options:[])
                let heights=[13.0,7,10,5,12,7,5,11,6,9,5,12,7,10,5,8]
                for (index,height) in heights.enumerated() {
                    g.saveGState()
                    g.rotate(by:Double(index)*2 * .pi / Double(heights.count))
                    g.translateBy(x:0,y:30)
                    func flame(_ scale:Double,_ color:Int) {
                        g.saveGState()
                        g.scaleBy(x:scale,y:scale)
                        g.move(to:CGPoint(x:-10,y:-1))
                        g.addCurve(to:CGPoint(x:9,y:height),control1:CGPoint(x:-7,y:height),control2:CGPoint(x:3,y:height*0.4))
                        g.addCurve(to:CGPoint(x:10,y:-2),control1:CGPoint(x:5,y:height*0.6),control2:CGPoint(x:1,y:3))
                        g.closePath();g.setFillColor(rgb(color));g.fillPath()
                        g.restoreGState()
                    }
                    flame(1,0xff3716)
                    flame(0.78,0xff9413)
                    flame(0.50,0xffeb77)
                    if index%3==0 {
                        g.setFillColor(rgb(0xffde6a));g.fillEllipse(in:rect(-6,height+1,2.5,3.2))
                    }
                    g.restoreGState()
                }
                g.setStrokeColor(rgb(0xffed90));g.setLineWidth(3.8)
                g.strokeEllipse(in:rect(0,0,64,64))
            }
        case .nine(let layer):return layer.render()
        case .raidImpact:
            return canvas(122,48){g,_ in
                let rim=rect(61,24,106,34)
                g.setFillColor(rgb(0xe7092e,0.54));g.fillEllipse(in:rim)
                for (color,width) in [(0x530622,11.0),(0xff1836,7.0),(0xffbba1,2.0)] {
                    g.setLineWidth(width);g.setStrokeColor(rgb(color));g.strokeEllipse(in:rim)
                }
            }
        case .raidBanner:
            let bg=fetch(.art("worldRuin"))
            return canvas(886,192){g,r in
                g.addPath(CGPath(roundedRect:r,cornerWidth:17,cornerHeight:17,transform:nil));g.clip()
                g.draw(bg,in:CGRect(x:0,y:-80,width:886,height:362))
                g.drawLinearGradient(gradient(rgb(0x100c24,0.99),rgb(0x301537,0.05)),start:CGPoint(x:155,y:0),end:CGPoint(x:710,y:0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
        case .art(let name):
            let url=root.appendingPathComponent(name+".png")
            guard let s=CGImageSourceCreateWithURL(url as CFURL,nil),let im=CGImageSourceCreateImageAtIndex(s,0,name.hasPrefix("spell") ? [kCGImageSourceShouldCacheImmediately:true] as CFDictionary:nil) else {
                fatalError("Missing game texture \(name)")
            }
            if let vendor=JapanStreet.vendorArt(im,name) {return vendor}
            if StreetFoundation.facades.contains(name) {return StreetFoundation.render(im,name:name,paint:self)}
            if let staff=WeaponMount.Staff.design(name) {return staff.elongated(im)}
            return im
        case .bow(let asset):
            // Gear thumbnails retain the original chord. Only the character's
            // limbs need an independently animated string.
            let im=fetch(.art("arms\(asset)")),bow=Bow.types[asset-5]
            return canvas(Double(im.width),Double(im.height),1) {g,b in
                g.draw(im,in:b)
                let a=bow.lower.toward(bow.upper,0.041),z=bow.upper.toward(bow.lower,0.041)
                g.setBlendMode(.clear);g.setLineWidth(9)
                g.move(to:CGPoint(x:a.x,y:a.y));g.addLine(to:CGPoint(x:z.x,y:z.y));g.strokePath()
            }
        case .shaft:
            return canvas(100,16) {g,_ in
                g.setLineJoin(.round);g.setLineWidth(1.5);g.setStrokeColor(rgb(0x16344a))
                g.setFillColor(rgb(0xffdc87))
                g.fill(CGRect(x:1,y:5,width:86,height:6))
                g.stroke(CGRect(x:1,y:5,width:86,height:6))
                g.setFillColor(rgb(0xffffdb));g.fill(CGRect(x:2,y:8,width:84,height:2))
                for pts in [[(1,1),(19,1),(27,8),(19,15),(1,15),(8,8)],[(78,1),(99,8),(78,15),(83,8)]] {
                    for (n,pt) in pts.enumerated() {
                        let p=CGPoint(x:pt.0,y:pt.1)
                        if n==0 {g.move(to:p)} else {g.addLine(to:p)}
                    }
                    g.closePath();g.setFillColor(rgb(0x72efc7));g.drawPath(using:.fillStroke)
                }
                g.setFillColor(rgb(0xfffbe2));g.fill(CGRect(x:9,y:7,width:84,height:2))
            }
        case .mouth(let hair,let expression):
            let head=fetch(Appearance.asset(hair))
            let (ex,ey)=Appearance.eyes[hair]
            let original=[(167,190),(172,169),(199,168),(185,189)]
            let (cx,cy)=hair<4 ? original[hair]:(ex+24,ey+41)
            return canvas(Double(head.width),Double(head.height),1) {g,b in
                g.translateBy(x:CGFloat(cx),y:b.height-CGFloat(cy))
                g.scaleBy(x:hair==2 ? 0.8:hair<4 ? 1:1.18,y:hair==2 ? -0.8:hair<4 ? -1:-1.18)
                g.rotate(by:-0.12)
                g.setLineCap(.round)
                if hair<4 {
                    // The four original portraits have an open lip painted into the base.
                    g.setFillColor(rgb(0xffdfcf))
                    g.fillEllipse(in:rect(0,0,21,13.5))
                }
                switch expression {
                case .rest:
                    g.setLineWidth(1.95);g.setStrokeColor(rgb(0xae6053))
                    g.move(to:CGPoint(x:-5,y:0));g.addQuadCurve(to:CGPoint(x:5,y:0),control:CGPoint(x:0,y:2.6));g.strokePath()
                case .jump:
                    g.setFillColor(rgb(0x6d2339));g.fillEllipse(in:rect(0,0,14,13))
                    g.setFillColor(rgb(0xff8d86));g.fillEllipse(in:rect(0,2.8,9,5))
                case .laugh:
                    g.setFillColor(rgb(0x7f2543))
                    g.move(to:CGPoint(x:-13,y:-4));g.addLine(to:CGPoint(x:12,y:-4))
                    g.addQuadCurve(to:CGPoint(x:-13,y:-4),control:CGPoint(x:0,y:24));g.fillPath()
                    g.setFillColor(rgb(0xff8681));g.fillEllipse(in:rect(0,5,13,7))
                case .cry:
                    g.setFillColor(rgb(0x702138));g.fillEllipse(in:rect(0,1,18,13))
                    for x in [-24,14] {
                        g.setFillColor(rgb(0x64ceff));g.fillEllipse(in:rect(Double(x),-17,8,26))
                        g.setFillColor(rgb(0xebffff));g.fillEllipse(in:rect(Double(x),-10,3,6))
                    }
                case .angry:
                    g.setStrokeColor(rgb(0x651f2b));g.setLineWidth(4)
                    for x in [-1.0,1.0] {
                        g.move(to:CGPoint(x:8*x,y:-42));g.addLine(to:CGPoint(x:30*x,y:-53))
                        g.move(to:CGPoint(x:0,y:-4));g.addLine(to:CGPoint(x:10*x,y:3))
                    }
                    g.strokePath()
                case .pain:
                    g.setLineWidth(2.6);g.setStrokeColor(rgb(0x692739));g.setFillColor(rgb(0xfff6e9))
                    g.move(to:CGPoint(x:-9,y:4))
                    g.addQuadCurve(to:CGPoint(x:8,y:3),control:CGPoint(x:-1,y:-13))
                    g.addQuadCurve(to:CGPoint(x:-9,y:4),control:CGPoint(x:0,y:0))
                    g.closePath();g.drawPath(using:.fillStroke)
                    g.setLineWidth(2);g.setStrokeColor(rgb(0xe87568))
                    for dx in [-26,-21,-16] {
                        g.move(to:CGPoint(x:dx,y:-11));g.addLine(to:CGPoint(x:dx-3,y:-6));g.strokePath()
                    }
                }
            }
        case .lids(let job):
            // Local face coordinates, so the eyes follow head turn and hats.
            let head=fetch(Appearance.asset(job))
            return canvas(Double(head.width),Double(head.height),1) {g,b in
                g.translateBy(x:0,y:b.height);g.scaleBy(x:1,y:-1)
                func eye(_ contour:[(Int,Int)],_ from:CGPoint,_ to:CGPoint,_ depth:Double) {
                    g.saveGState()
                    for (i,pt) in contour.enumerated() {
                        let p=CGPoint(x:pt.0,y:pt.1)
                        if i==0 {g.move(to:p)} else {g.addLine(to:p)}
                    }
                    g.closePath();g.clip()
                    let far=to.x-from.x<18
                    let shadow=far ? 0xe5a48f:0xf7bfab
                    let skin=far ? 0xffdbc9:0xffd6c4
                    g.drawLinearGradient(gradient(rgb(shadow),rgb(skin)),start:CGPoint(x:0,y:from.y-17),
                                         end:CGPoint(x:0,y:to.y+8),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                    g.setLineCap(.round);g.setLineWidth(far ? 3.3:4.6)
                    g.setStrokeColor(rgb(0x44202e))
                    g.move(to:from)
                    g.addQuadCurve(to:to,control:CGPoint(x:(from.x+to.x)/2,y:to.y+depth))
                    g.strokePath();g.restoreGState()
                }
                switch job {
                case 0:
                    eye([(125,144),(136,138),(148,137),(156,139),(166,146),(168,162),(159,169),(149,170),(137,166),(130,157)],
                        CGPoint(x:131,y:153),CGPoint(x:161,y:158),7)
                    eye([(178,153),(190,144),(198,142),(194,153),(190,166),(186,169),(181,168)],
                        CGPoint(x:182,y:160),CGPoint(x:193,y:155),6)
                case 1:
                    eye([(121,122),(132,116),(140,111),(150,110),(169,116),(171,141),(161,147),(150,149),(134,143)],
                        CGPoint(x:130,y:130),CGPoint(x:162,y:135),9)
                    eye([(184,125),(191,118),(201,115),(206,115),(201,125),(198,140),(194,146),(188,145)],
                        CGPoint(x:189,y:136),CGPoint(x:201,y:129),6)
                case 2:
                    eye([(164,129),(182,121),(196,128),(197,146),(190,153),(176,151)],
                        CGPoint(x:173,y:137),CGPoint(x:192,y:140),6)
                    eye([(206,136),(218,127),(216,148),(210,150)],
                        CGPoint(x:209,y:142),CGPoint(x:216,y:137),5)
                case 3:
                    eye([(141,145),(157,136),(170,136),(184,144),(184,165),(173,169),(161,168),(149,162)],
                        CGPoint(x:149,y:151),CGPoint(x:180,y:157),7)
                    eye([(194,149),(204,141),(211,139),(204,161),(201,168),(196,166)],
                        CGPoint(x:198,y:158),CGPoint(x:207,y:152),6)
                default:
                    let (x,y)=Appearance.eyes[job]
                    eye([(x-39,y-16),(x-21,y-23),(x+15,y-14),(x+15,y+16),(x-15,y+17)],
                        CGPoint(x:x-25,y:y-3),CGPoint(x:x+10,y:y+3),9)
                    if job != 6 {
                        eye([(x+34,y-6),(x+56,y-20),(x+56,y+9),(x+48,y+21),(x+36,y+17)],
                            CGPoint(x:x+37,y:y+5),CGPoint(x:x+52,y:y-1),6)
                    }
                }
            }
        case let .nameplate(w,h,r):
            return canvas(Double(w),Double(h)) {g,b in
                g.addPath(CGPath(roundedRect:b,cornerWidth:Double(r),cornerHeight:Double(r),transform:nil))
                g.setFillColor(rgb(0));g.fillPath()
            }
        case let .panel(w,h,r,top,bottom,edge):
            let stroke=2.1
            return canvas(Double(w),Double(h)) {g,b in
                let k = edge<0 ? 0.0:stroke/2+0.05
                let shape=CGPath(roundedRect:b.insetBy(dx:k,dy:k),cornerWidth:Double(r),cornerHeight:Double(r),transform:nil)
                g.saveGState();g.addPath(shape);g.clip()
                g.drawLinearGradient(gradient(rgb(bottom),rgb(top)),start:.zero,end:CGPoint(x:0,y:h),options:[])
                g.restoreGState()
                if edge>=0 {g.addPath(shape);g.setStrokeColor(rgb(edge));g.setLineWidth(stroke);g.strokePath()}
            }
        case let .label(text,sz,hue,outline):
            let size=Double(sz)
            let line=CTLineCreateWithAttributedString(Self.labelText(text,sz))
            let bounds=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds,.excludeTypographicLeading])
            let stroke=max(3,size*0.157)
            let extra=outline ? stroke:0
            labelSizes[ink]=CGSize(width:bounds.width+extra,height:bounds.height+extra)
            let width=ceil(CTLineGetTypographicBounds(line,nil,nil,nil))+12
            return canvas(width,size*2+6) {g,b in
                let pos=CGPoint(x:b.midX-bounds.midX,y:b.midY-bounds.midY)
                g.textMatrix = .identity
                if outline {
                    g.setLineWidth(stroke);g.setLineJoin(.round);g.setStrokeColor(rgb(0x171327,0.93))
                    g.setTextDrawingMode(.stroke);g.textPosition=pos;CTLineDraw(line,g)
                }
                g.setTextDrawingMode(.fill);g.setFillColor(rgb(hue));g.textPosition=pos;CTLineDraw(line,g)
            }
        case let .glyph(name,hue):
            #if os(iOS)
            let config=UIImage.SymbolConfiguration(pointSize:52,weight:.bold)
let image=UIImage(systemName:name,withConfiguration:config)
let icon=image.flatMap { src in
    UIGraphicsImageRenderer(size:src.size).image { _ in
        src.withTintColor(.white,renderingMode:.alwaysOriginal).draw(at:.zero)
    }.cgImage
}

            #else
            let ns=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:52,weight:.bold))
            let icon=ns?.cgImage(forProposedRect:nil,context:nil,hints:nil)
            #endif
            return canvas(64,64) {g,b in
                if let im=icon {
                    let s=61/Double(max(im.width,im.height))
                    g.clip(to:rect(32,32,s*Double(im.width),s*Double(im.height)),mask:im)
                    g.setFillColor(rgb(hue));g.fill(b)
                } else {g.setFillColor(rgb(hue));g.fillEllipse(in:b.insetBy(dx:16,dy:16))}
            }
        case let .flare(type,c):
            return canvas(256,256,1.5) {g,b in
                let mid=CGPoint(x:128,y:128),pi=Double.pi
                g.setLineCap(.round);g.setLineJoin(.round)
                g.setStrokeColor(rgb(c));g.setFillColor(rgb(c))
                func glow(_ amount:Double) { g.setShadow(offset:.zero,blur:amount,color:rgb(c,0.98)) }
                if type=="ray" {
                    // Thin white core and a pair of curved plasma filaments.
                    for (width,alpha,color,offset) in [(19.0,0.36,c,0.0),(7.0,1.0,c,0.0),
                                                       (3.2,1.0,0xf6ffff,0.0),(2.0,0.85,c,41.0)] {
                        glow(width>4 ? 18:5)
                        g.setLineWidth(width);g.setStrokeColor(rgb(color,alpha))
                        g.move(to:CGPoint(x:0,y:128))
                        g.addCurve(to:CGPoint(x:256,y:128),control1:CGPoint(x:86,y:16+offset),
                                   control2:CGPoint(x:150,y:212+offset))
                        g.strokePath()
                    }
                } else if type=="fork" {
                    let branches=[[(178,260),(137,210),(145,207),(99,163),(129,174),(87,135),(98,135),(66,94),(88,102),(45,41),(52,42),(23,7)],
                                  [(137,210),(113,212),(91,196),(72,199),(40,172)],
                                  [(129,174),(147,142),(166,141),(176,111),(207,94),(224,62)],
                                  [(87,135),(62,130),(42,113),(23,110)]]
                    for (index,line) in branches.enumerated() {
                        for inner in [false,true] {
                            glow(inner ? 3:12)
                            g.setStrokeColor(rgb(inner ? 0xf0ffff:c,inner ? 1:0.49))
                            g.setLineWidth((index==0 ? 2.2:0.95)*(inner ? 1:3))
                            g.addLines(between:line.map{CGPoint(x:$0.0,y:$0.1)})
                            g.strokePath()
                        }
                    }
                } else if type=="glint" {
                    // Match the short rays and inner falloff to the weapon halo.
                    let red=c==WeaponGlow.crimson.color
                    let core=red ? 0xffaaa1:0xfff9d1,edge=red ? 0xff2130:0xffe58b
                    let short=red ? 0xff5a58:0xffeb98,long=red ? 0xffe4e0:0xfffdeb
                    g.drawRadialGradient(gradient(rgb(c,0.22),rgb(c,0)),startCenter:mid,startRadius:19,endCenter:mid,endRadius:126,options:[.drawsBeforeStartLocation])
                    g.drawRadialGradient(gradient(rgb(core,0.13),rgb(edge,0)),startCenter:mid,startRadius:4,endCenter:mid,endRadius:75,options:[.drawsBeforeStartLocation])
                    g.translateBy(x:128,y:128)
                    for i in 0..<8 {
                        let length=i%2==0 ? 47.0:114.0
                        g.setFillColor(rgb(i%2==0 ? short:long))
                        g.move(to:CGPoint(x:-6,y:0))
                        g.addLine(to:CGPoint(x:0,y:length))
                        g.addLine(to:CGPoint(x:6,y:0))
                        g.closePath();g.fillPath()
                        g.rotate(by:pi/4)
                    }
                    g.setFillColor(rgb(0xffffff));g.fillEllipse(in:rect(0,0,14,14))
                } else if type=="giftRays" {
                    // Bake the whole fan once. Its direction stays fixed as the light brightens.
                    let beam=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                        colors:[rgb(0xfffbe1,0.98),rgb(c,0.82),rgb(0xffb239,0)] as CFArray,
                        locations:[0,0.46,1])!
                    g.translateBy(x:128,y:128)
                    for i in 0..<24 {
                        let length=Double([125,101,114,94,120,99][i%6])
                        let width=i.isMultiple(of:2) ? 12.0:3.8
                        g.saveGState()
                        g.rotate(by:(Double(i)+0.45)*pi/12)
                        g.move(to:.zero)
                        g.addLine(to:CGPoint(x:-width,y:length))
                        g.addLine(to:CGPoint(x:width,y:length))
                        g.closePath();g.clip()
                        g.drawLinearGradient(beam,start:.zero,end:CGPoint(x:0,y:length),options:[])
                        g.restoreGState()
                    }
                } else if type=="haze" {
                    g.drawRadialGradient(gradient(rgb(c,0.98),rgb(c,0)),startCenter:mid,startRadius:0,endCenter:mid,endRadius:128,options:[])
                } else if type=="ring" || type=="sigil" {
                    glow(7);g.setLineWidth(type=="ring" ? 8:2.4)
                    g.strokeEllipse(in:b.insetBy(dx:13,dy:13))
                    if type=="sigil" {
                        g.strokeEllipse(in:b.insetBy(dx:22,dy:22));g.strokeEllipse(in:b.insetBy(dx:60,dy:60))
                        g.translateBy(x:128,y:128)
                        for i in 0..<16 {
                            g.rotate(by:pi/8);g.setLineWidth(2)
                            g.move(to:CGPoint(x:0,y:96));g.addLine(to:CGPoint(x:12,y:78));g.addLine(to:CGPoint(x:0,y:61))
                            g.addLine(to:CGPoint(x:-12,y:78));g.closePath();g.strokePath()
                            if i%2==0 {g.move(to:CGPoint(x:0,y:98));g.addLine(to:CGPoint(x:-70,y:-70));g.strokePath()}
                            g.fillEllipse(in:rect(0,110,6,6))
                        }
                    }
                } else if type.hasPrefix("cut") {
                    // Polar ribbon. Local angle zero always marks the advancing edge.
                    let span=Double(Int(type.dropFirst(3)) ?? 6)*0.255
                    g.translateBy(x:128,y:128)
                    for (radius,width,opacity,white) in [(108.0,31.0,0.45,false),(109,17,0.94,false),(110,6,1,true),(85,3,0.9,false),(116,1.5,0.86,true)] {
                        glow(white ? 3:9)
                        g.setFillColor(rgb(white ? 0xfff5df:c,opacity))
                        for i in 0...96 {
                            let u=Double(i>48 ? 96-i:i)/48
                            let theta=span*u
                            let v=radius-width*(i>48 ? 1:0)*pow(1-u,0.84)*min(1,0.36+u*5)
                            let p=CGPoint(x:cos(theta)*v,y:sin(theta)*v)
                            if i==0 {g.move(to:p)} else {g.addLine(to:p)}
                        }
                        g.closePath();g.fillPath()
                    }
                } else if type=="blade" {
                    for n in 0...2 {
                        glow(16);g.setFillColor(rgb(n==2 ? 0xfffbea:c,n==0 ? 0.47:1))
                        g.move(to:CGPoint(x:18,y:16))
                        g.addCurve(to:CGPoint(x:239,y:235),control1:CGPoint(x:168,y:11),control2:CGPoint(x:246,y:124))
                        let h=[111.0,71,40][n]
                        g.addCurve(to:CGPoint(x:18,y:16),control1:CGPoint(x:204,y:54+h),control2:CGPoint(x:139,y:5+h))
                        g.fillPath()
                    }
                } else if type=="bolt" {
                    for n in 0...1 {
                        glow(11);g.setStrokeColor(rgb(n==0 ? c:0xffffff));g.setLineWidth(n==0 ? 15:4)
                        let path=[(159,256),(110,188),(142,193),(93,130),(134,145),(118,98),(146,105),(92,5)]
                        for (i,pt) in path.enumerated() {
                            let p=CGPoint(x:pt.0,y:pt.1)
                            if i==0 {g.move(to:p)} else {g.addLine(to:p)}
                        }
                        g.strokePath()
                    }
                } else {
                    g.translateBy(x:128,y:128);glow(14)
                    let count=type=="sun" ? 12:4
                    for i in 0..<count {
                        g.rotate(by:2*pi/Double(count))
                        g.move(to:CGPoint(x:-16,y:0));g.addLine(to:CGPoint(x:0,y:i%2==0 ? 121:90))
                        g.addLine(to:CGPoint(x:16,y:0));g.closePath();g.fillPath()
                    }
                    g.setFillColor(rgb(0xffffee));g.fillEllipse(in:rect(0,0,27,27))
                }
            }
        }
    }
}
