import Foundation
import CoreGraphics

enum WeaponGlow:Hashable {
    case standard,full,crimson,crimsonFull
    static let gold=0xffbd38
    var isCrimson:Bool {self == .crimson || self == .crimsonFull}
    private var fullPower:Bool {self == .full || self == .crimsonFull}
    var color:Int {isCrimson ? 0xff1423:Self.gold}
    var sizeScale:Double {fullPower ? 1:0.5}
    var intensity:Double {fullPower ? 1:0.7}
}

// Positions are measured from the sprite centre in the same 100-unit rig
// as the weapon. The live sprite transform carries its lights through each pose.
enum WeaponGlints {
    case sword,edge(Double,paired:Bool=false)

    private static let blade:[Joint] = {
        // Keep the sword's original spacing and phase as the reference.
        let m=WeaponMount.sword,end=m.reach-1
        let steps=Int(ceil((end-4)/5.5)),stride=(end-4)/Double(steps)
        let palm=Joint(0,(m.gripY-0.5)*m.height)
        return (0...steps).map { i in
            let offset=i==0 ? 0:4.3*sin(Double(i)*2.4+0.7)
            return palm+Joint(end-Double(i)*stride,offset).rotated(m.axis)
        }
    }()

    // Two edges or paired blades can have twice as many lights as the
    // sword. Shorten the bright part of the pulse as their paths fill up.
    func overlap(_ count:Int)->Double {
        guard case .edge(_,let paired)=self,count>0 else {return 0}
        let total=count*(paired ? 2:1)
        return (2*(1-Double(Self.blade.count)/Double(total))).clamped(0,1)
    }

    func points(_ paint:Paint,_ key:Ink,_ height:Double)->[Joint] {
        switch self {
        case .sword:return Self.blade
        case .edge(let axis,_):
            if let cached=paint.weaponEdges[key] {return cached}
            let points=Self.rim(paint.fetch(key),height,axis)
            paint.weaponEdges[key]=points
            return points
        }
    }

    // Trace both sides of the actual opaque artwork, including the staff's
    // focus and the curved bow limbs. The bow texture excludes its string.
    private static func rim(_ image:CGImage,_ height:Double,_ axis:Double)->[Joint] {
        let width=height*Double(image.width)/Double(image.height)
        let side=Int(ceil(hypot(width,height)))+2,half=Double(side)/2
        guard let mask=CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:0,
                                 space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let data=mask.data?.assumingMemoryBound(to:UInt8.self) else {return []}
        mask.translateBy(x:half,y:half)
        mask.rotate(by:-axis)
        mask.draw(image,in:rect(0,0,width,height))
        var top=[Joint](),bottom=[Joint]()
        for col in 0..<side {
            var lo=side,hi = -1
            for row in 0..<side where data[row*mask.bytesPerRow+4*col+3]>96 {
                lo=min(lo,row);hi=max(hi,row)
            }
            guard hi>=lo else {continue}
            let x=Double(col)+0.5-half,inset=min(3.4,Double(hi-lo)/2)
            top.append(Joint(x,half-Double(lo)-0.5-inset))
            bottom.append(Joint(x,half-Double(hi)-0.5+inset))
        }

        // Walk around the tip instead of jumping across a wide gem. Keep
        // neighbours touching even at the dimmest frame of a +15 glint.
        let spacing=8.2
        var points=[Joint]()
        for next in top+bottom.reversed() {
            if var last=points.last {
                while (next-last).length>=spacing {
                    last=last.toward(next,spacing/(next-last).length)
                    points.append(last)
                }
            } else {points.append(next)}
        }
        return points.map{$0.rotated(axis)}
    }
}

extension Gear {
    var weaponGlow:WeaponGlow? {
        guard slot==0,plus>=15 else {return nil}
        if royal && starred {return plus>=20 ? .crimsonFull:.crimson}
        return plus>=20 ? .full:.standard
    }

    func texture(_ art:String,_ bow:Int?=nil)->Ink {
        if bossID==Species.axiom && slot>0 {return .art("axiom\(slot)")}
        if let bossID,slot==0 {
            // Normal and Rare share one sprite. Only the cached halo varies.
            if art.hasPrefix("sword") {return .forged("sword9",bossID,false,false)}
            if art.hasPrefix("arms"),let n=Int(art.dropFirst(4)) {
                let key=n<5 ? "arms0":n<10 ? "arms\(Bow.royal.asset)":"arms10"
                return .forged(key,bossID,false,bow != nil)
            }
        }
        if starred || royal {return .forged(art,bossID ?? 0,starred,bow != nil)}
        return bow.map{Ink.bow($0)} ?? .art(art)
    }
}
extension WeaponMount.Staff {
    // Stretch only a narrow section of the shaft in its own coordinate
    // system. Neither the focus nor the pommel is scaled. Paint caches the
    // result once per design, before star and boss finishes are applied.
    func elongated(_ image:CGImage)->CGImage {
        let bounds=CGRect(x:0,y:0,width:source.x,height:source.y)
        let half=6.0,split=half+Self.extra/2,span=source.length+Self.extra
        return canvas(size.x,size.y,1) {ctx,_ in
            ctx.translateBy(x:center.x,y:center.y)
            ctx.rotate(by:axis)
            func slice(_ lo:Double,_ hi:Double,_ offset:Double,_ scale:Double) {
                ctx.saveGState()
                ctx.clip(to:CGRect(x:lo,y:-span,width:hi-lo,height:2*span))
                ctx.translateBy(x:offset,y:0)
                ctx.scaleBy(x:scale,y:1)
                ctx.rotate(by:-axis)
                ctx.translateBy(x:-grip.x,y:-grip.y)
                ctx.draw(image,in:bounds)
                ctx.restoreGState()
            }
            // Overlap by one pixel so diagonal seams cannot leak light.
            slice(-split-1,split+1,0,split/half)
            slice(-span,-split,-Self.extra/2,1)
            slice(split,span,Self.extra/2,1)
        }
    }
}

extension Paint {
    // Register each section between painted landmarks, independent of the
    // image margins. Both inventory and held weapons use these same sprites.
    private func axiomBands(_ art:String,_ w:Double,_ h:Double,_ axis:Double,_ sx:Double,
                            _ rows:[(source:Double,target:Double)])->CGImage {
        let im=fetch(.art(art))
        return canvas(w,h,1) {g,b in
            for (a,z) in zip(rows,rows.dropFirst()) {
                let sy=(z.target-a.target)/(z.source-a.source)
                g.saveGState()
                g.clip(to:CGRect(x:0,y:h-z.target,width:w,height:z.target-a.target))
                let top=h-a.target+a.source*sy
                let frame=CGRect(x:axis,y:top-Double(im.height)*sy,width:Double(im.width)*sx,height:Double(im.height)*sy)
                g.draw(im,in:frame)
                g.restoreGState()
            }
        }
    }

    // Source coordinates measured from the upper left of royalBows.png.
    // Keep the carved heads and gems in their own colours, with both
    // string hooks and the wrapped grip registered to the same mount.
    private func royalBow(_ boss:Int,_ held:Bool)->CGImage {
        let mounts:[(left:Int,right:Int,grip:Double,hook:Double,top:Double,bottom:Double)]=[
            (0,369,287,42,57,795), (369,716,627,401,73,785),
            (716,1057,977,748,31,822), (1057,1411,1317,1081,31,813),
            (1411,1774,1693,1442,56,791)
        ]
        let m=mounts[boss-Species.bosses.lowerBound],bow=Bow.royal
        let sprite:CGImage
        if boss==Species.axiom {
            // Keep the former 81-row wrap, the grip centre and both nocks.
            let sx=(m.grip-m.hook)/598
            sprite=axiomBands("axiomBow",363,887,m.grip-Double(m.left)-638*sx,sx,
                              [(-1,10),(97,56),(798,383),(1006,464),(1706,791),(1814,841)])
        } else {
            let sheet=fetch(.art("royalBows"))
            let crop=CGRect(x:m.left,y:0,width:m.right-m.left,height:sheet.height)
            sprite=sheet.cropping(to:crop)!
        }
        let sx=(bow.lower.x-bow.grip.x)/(m.grip-m.hook)
        let sy=(bow.upper.y-bow.lower.y)/(m.bottom-m.top)
        let mid=(m.top+m.bottom)/2
        return canvas(held ? 128:260,held ? 320:260,1) {g,b in
            if !held {
                // Fill the square inventory slot on the diagonal. The live
                // string is drawn by the character, never baked into that art.
                g.translateBy(x:b.midX,y:b.midY)
                g.rotate(by:-Double.pi/4)
                g.translateBy(x:-64,y:-160)
                g.move(to:CGPoint(x:bow.lower.x,y:bow.lower.y))
                g.addLine(to:CGPoint(x:bow.upper.x,y:bow.upper.y))
                g.setStrokeColor(rgb(0xffdf96));g.setLineWidth(3);g.strokePath()
            }
            g.translateBy(x:bow.grip.x,y:bow.grip.y)
            g.scaleBy(x:-sx,y:sy)
            let frame=CGRect(x:Double(m.left)-m.grip,y:mid-Double(sprite.height),width:Double(sprite.width),height:Double(sprite.height))
            g.draw(sprite,in:frame)
        }
    }

    // Each sprite has its own shaft centre. Register it in the same
    // 400 x 836 coordinate system used by the character's weapon mount.
    private func royalLongWeapon(_ sword:Bool,_ boss:Int)->CGImage {
        if !sword && boss==Species.axiom {
            // Original focus at 67, shaft between 227 and 332, tip at 415.
            return axiomBands("axiomStaff",200,418,4,192.0/846,
                              [(0,0),(299,67),(977,227),(1406,332),(1846,415)])
        }
        if sword && boss==Species.axiom {
            let blade=fetch(.art("axiomSword"))
            return canvas(200,418,1) {g,b in
                // Bottom-up sprite rows. Match the other swords' 38 px wrap
                // without moving the hand, pommel, Ω emblem or tip.
                func band(_ bottom:Double,_ top:Double,from lo:Double,to hi:Double) {
                    let scale=(top-bottom)/(hi-lo)
                    g.saveGState()
                    g.clip(to:CGRect(x:0,y:bottom,width:b.width,height:top-bottom))
                    g.draw(blade,in:CGRect(x:0,y:bottom-lo*scale,width:b.width,height:b.height*scale))
                    g.restoreGState()
                }
                band(0,91,from:0,to:91)         // pommel and lower wrap
                band(91,189,from:120,to:218)    // lower the guard by 29 px
                band(189,272,from:218,to:272)   // extend only the plain channel
                band(272,418,from:272,to:418)
            }
        }
        let sheet=fetch(.art(sword ? "royalSwords":"royalStaffs"))
        let cuts=sword ? [0,388,758,1125,1493,1881]:[0,390,756,1127,1494,1881]
        let axes=sword ? [196,572,941,1310,1687]:[202,575,942,1310,1693]
        let i=boss-Species.bosses.lowerBound
        let frame=CGRect(x:cuts[i],y:0,width:cuts[i+1]-cuts[i],height:sheet.height)
        let im=sheet.cropping(to:frame)!
        return canvas(200,418,1) {g,_ in
            g.scaleBy(x:0.5,y:0.5)
            g.draw(im,in:frame.offsetBy(dx:Double(200-axes[i]),dy:0))
        }
    }

    private func royalWeapon(_ name:String,_ boss:Int,_ held:Bool)->CGImage {
        let asset=Int(name.dropFirst(4)) ?? 0
        if name.hasPrefix("sword") {return royalLongWeapon(true,boss)}
        if asset<5 {return royalLongWeapon(false,boss)}
        if asset<10 {return royalBow(boss,held)}
        // Register the point over the grip in the cached texture. Each blade
        // has a different curve but both hands can use the same swing axis.
        let (grip,tip)=[(200,246),(570,619),(938,977),(1301,1336),(1678,1695)][boss-Species.bosses.lowerBound]
        let sheet=fetch(.art("royalDaggers"))
        let sprite=sheet.cropping(to:CGRect(x:grip-140,y:0,width:280,height:sheet.height))!
        typealias Dagger=WeaponMount.BossDagger
        let angle=atan2(Double(tip-grip),626)
        return canvas(Dagger.extendedWidth,Dagger.extendedHeight,1) {g,b in
            let base=Dagger.bladeBase
            func bladeBand(_ y:Double,_ height:Double,_ sx:Double,_ sy:Double) {
                g.saveGState()
                g.clip(to:CGRect(x:0,y:y,width:b.width,height:height))
                if sy != 1 {
                    g.translateBy(x:b.midX,y:base)
                    g.scaleBy(x:sx,y:sy)
                    g.translateBy(x:-b.midX,y:-base)
                }
                g.translateBy(x:b.midX,y:Dagger.grip)
                g.rotate(by:angle)
                g.draw(sprite,in:CGRect(x:-Dagger.width/2,y:-Dagger.grip,width:Dagger.width,height:Dagger.height))
                g.restoreGState()
            }
            bladeBand(0,base,1,1)
            // Ease the width out above the gems so the curved edges have
            // no step where the larger blade meets the unchanged guard.
            let taper=32.0
            for y in stride(from:base,to:base+taper,by:1) {
                let t=eased(y+0.5,base,base+taper)
                bladeBand(y,1,1+(Dagger.scale-1)*t,Dagger.scale)
            }
            bladeBand(base+taper,b.height-base-taper,Dagger.scale,Dagger.scale)
        }
    }

    // Cache the glow at the weapon's native resolution. Only the light
    // spreads at +20, so the grip and the silhouette stay registered.
    func radiance(_ source:Ink,_ glow:WeaponGlow)->CGImage {
        let im=fetch(source),w=Double(im.width),h=Double(im.height)
        let radius=h*0.27*glow.sizeScale
        let margin=ceil(radius*1.35)
        return canvas(w+2*margin,h+2*margin,1) {g,b in
            let stops=glow.isCrimson
                ? [(1.0,0xc40014),(0.78,glow.color),(0.52,0xff0818),
                   (0.34,0xff2433),(0.20,0xff453a),(0.10,0xff9681)]
                : [(1.0,0xff9824),(0.78,glow.color),(0.52,0xffd359),
                   (0.34,0xffe890),(0.20,0xfff2af),(0.10,0xfffceb)]
            for (width,tint) in stops {
                g.setShadow(offset:.zero,blur:radius*width,color:rgb(tint))
                g.draw(im,in:rect(b.midX,b.midY,w,h))
            }
            // Only the glow should remain behind translucent or hidden heroes.
            g.setShadow(offset:.zero,blur:0,color:nil)
            g.setBlendMode(.destinationOut)
            g.draw(im,in:rect(b.midX,b.midY,w,h))
        }
    }

    func forge(_ name:String,_ family:Int,_ star:Bool,_ strung:Bool)->CGImage {
        if family>0 && (name.hasPrefix("sword") || name.hasPrefix("arms")) {
            return royalWeapon(name,family,strung)
        }
        let source:Ink=strung ? .bow(Int(name.dropFirst(4))!):.art(name)
        let im=fetch(source)
        let tint=family==0 ? 0x53eeff:Wardrobe.colors[family-25]
        let metal=family>0 ? [0xffd759,0xff4839,0xffcf73,0xcabbfa,0xffdb91][family-25]:star ? 0xffdd71:0xe6d8ff
        return canvas(Double(im.width),Double(im.height),1) {g,b in
            g.draw(im,in:b);g.saveGState();g.clip(to:b,mask:im)
            g.setBlendMode(.color);g.setFillColor(rgb(star && family>0 ? metal:tint,0.90));g.fill(b)
            g.setBlendMode(.screen)
            g.drawLinearGradient(gradient(rgb(metal,0.37),rgb(tint,0.12)),start:.zero,end:CGPoint(x:b.maxX,y:b.maxY),options:[])
            if family>0 {
                let d=b.height/6
                for i in -3...9 {
                    let x=Double(i)*d
                    g.move(to:CGPoint(x:x,y:0));g.addLine(to:CGPoint(x:x+b.height*0.38,y:b.height))
                    g.addLine(to:CGPoint(x:x+b.height*0.38+2,y:b.height));g.closePath()
                    g.setFillColor(rgb(metal,0.72));g.fillPath()
                }
            }
            g.restoreGState()
            if family>0 {
                let r=min(b.width,b.height)*0.105
                g.translateBy(x:b.midX,y:b.midY)
                g.setLineWidth(1.4);g.setStrokeColor(rgb(0x3e2448))
                g.saveGState()
                for _ in 0..<(family-21) {
                    g.rotate(by:2 * .pi/Double(family-21))
                    g.move(to:.zero);g.addLine(to:CGPoint(x:-r*0.32,y:r*0.66))
                    g.addLine(to:CGPoint(x:0,y:r*1.52));g.addLine(to:CGPoint(x:r*0.32,y:r*0.66))
                    g.closePath();g.setFillColor(rgb(metal));g.drawPath(using:.fillStroke)
                }
                g.restoreGState()
                // The headdress forms the crest on both equipped and stored gear.
                let crest=fetch(.art(family==Species.axiom ? "axiom1":"look\((family-25)*3)"))
                let width=r*4.4
                let height=width*Double(crest.height)/Double(crest.width)
                g.draw(crest,in:rect(0,height*0.18,width,height))
                for (scale,color) in [(0.65,0x371e59),(0.51,tint),(0.24,0xffffff)] {
                    g.setFillColor(rgb(color));g.fillEllipse(in:rect(0,0,r*scale*2,r*scale*2))
                }
            }
        }
    }
}

extension Game {
    func weaponGlints(_ points:[Joint],_ overlap:Double,_ level:WeaponGlow,_ center:Joint,_ turn:Double,
                      _ flip:Bool,_ scale:Double,_ opacity:Double) {
        let time=duel?.clock ?? b.clock
        let size=28*scale*level.sizeScale
        let axis=Joint(scale,0).rotated(turn)
        let cross=Joint(-axis.y,axis.x)
        for (i,point) in points.enumerated() {
            let phase=Double(i)*2.4,wave=0.5+0.5*sin(time*4.2+phase)
            let pos=center+axis*(flip ? -point.x:point.x)+cross*point.y
            // Both envelopes peak at 0.96, at the same diameter and time.
            let pulse=wave*wave
            let alpha=(0.36+0.60*pulse)*(1-overlap)+0.96*pulse*pulse*overlap
            light("glint",level.color,pos.x,pos.y,size*(0.68+0.32*wave),
                  opacity*level.intensity*alpha,0.28*sin(time*2+phase))
        }
    }
    func glow(_ key:Ink,_ level:WeaponGlow,_ x:Double,_ y:Double,_ width:Double,_ height:Double,
              _ opacity:Double,_ turn:Double,_ flip:Bool,bloom:Bool=false) {
        let halo=Ink.radiance(key,level),image=paint.fetch(key),rim=paint.fetch(halo)
        let pulse=p.reduced ? 0.90:0.94+0.06*sin((duel?.clock ?? b.clock)*3)
        let spread=bloom ? 1.065:1.0
        send(halo,x,y,spread*width*Double(rim.width)/Double(image.width),spread*height*Double(rim.height)/Double(image.height),
             pulse*opacity*level.intensity,turn,flip,bloom)
    }
    func picture(_ g:Gear,_ x:Double,_ y:Double,_ size:Double,_ opacity:Double=1,job:Int?=nil) {
        let owner=job ?? p.job
        let blade=g.slot==0 && owner==0
        let upright=blade || (g.slot==0 && owner != 2 && g.royal)
        let arm=g.royal && owner==2 ? Bow.royal.asset:(owner-1)*5+g.set/2
        let name=g.slot>0 ? "gear\(g.set/2*5+g.slot-1)":blade ? "sword\(g.set)":"arms\(arm)"
        let k=g.texture(name),im=paint.fetch(k)
        let height=size*(upright ? 1.13:0.93)*(g.bossID==Species.axiom && g.slot>0 ? min(1,Double(im.height)/Double(im.width)):1)
        let width=height*Double(im.width)/Double(im.height),angle=upright ? -0.73:0
        if let level=g.weaponGlow {
            glow(k,level,x,y,width,height,opacity,angle,false)
        } else if g.royal || g.starred {
            let tint=g.slot==0 ? g.bossID.map{Wardrobe.colors[$0-25]} ?? g.color:g.color
            light("haze",tint,x,y,size*1.52,0.37*opacity)
        }
        send(k,x,y,width,height,opacity,angle)
    }
    func gearRank(_ g:Gear,_ left:Double,_ top:Double,scale:Double=1) {
        guard g.plus>0 || g.locked else {return}
        let rank="+\(g.plus)",tint=g.locked ? 0xff8790:0xffea8f
        let font=Int((13*scale).rounded())
        let width=Double(paint.fetch(.label(rank,font,tint,false)).width)*0.5
        let px=left+4+width/2,py=top-10.5*scale
        label(rank,px,py-1,font,0x0c1328,false,width,0.85)
        label(rank,px,py,font,tint,false,width)
        if g.locked {send(.brokenHammer,px,py-20*scale,20*scale,20*scale)}
    }
    func gearCell(_ item:Gear?,_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ slot:Int?=nil) {
        let col=item?.frameColor ?? 0x465478
        let royal=item?.royal==true
        let top=royal ? (item?.starred==true ? 0x743447:0x674e37):
            item==nil ? 0x182342:item?.starred==true ? 0x523478:0x324667
        box(x,y,w,h,13,top,0x111930,col)
        if royal || item?.starred==true {box(x,y,w-5,h-5,11,top,0x111930,col,0.48)}
        if let g=item {
            // Keep the art centered between the rank and the stone/level row.
            let left=x-w/2,footer=y-h/2+10.5
            let artSize=min(min(w,h)*0.61,(h-38)/0.93)
            picture(g,x,y,artSize)
            gearRank(g,left,y+h/2)
            let step=13.0,stoneSize=12.0
            if let first=g.upgrade?.first {
                send(.jewel(first.stat+1),left+11,footer,stoneSize,stoneSize)
            }
            if let second=g.upgrade?.second {
                send(.jewel(second.stat+1),left+11+step,footer,stoneSize,stoneSize)
            }
            let reserved=step*Double(g.socketCount),lockWidth=g.isProtected ? 18.0:0.0
            label("Lv. \(g.level)",x+(reserved-lockWidth)/2,footer,14,g.level>p.level ? 0xff869b:col,true,w-reserved-lockWidth-8)
            if g.isProtected {symbol("lock.fill",x+w/2-12,footer+2,16,gold)}
            let right=x+w/2-13,top=y+h/2-13
            if g.starred {symbol("star.fill",right,top,17,gold)}
            if royal {symbol("crown.fill",right,g.starred ? top-17:top,16,0xf4bdff)}
        } else if let slot=slot {
            picture(Gear(slot:slot,level:1,rarity:0),x,y+9,43,0.3)
            label(Gear.slots[slot],x,y-26,14,pale)
        } else {symbol("diamond",x,y,14,0x364769)}
    }
    static let gearPerPage=12
    static let lastGearPage=(Profile.bagLimit-1)/gearPerPage
    func bag() {
        if let forge=workshop {forgeMenu(forge);return}
        if let sale=sale {saleMenu(sale);return}
        if dressing {wardrobeMenu();return}
        bagHeader()
        if consumables {itemBag();return}
        let l=mid-239,r=mid+222
        box(l,282,420,358,20,0x283c65,0x101730,0x495e89)
        label(p.classTitle,l,430,21,gold,false,231)
        light("haze",p.hero.hue,l,301,261,0.47)
        light("sigil",p.hero.hue,l,303,193,0.2,b.clock*0.16)
        light("ring",p.hero.hue,l,224,181,0.72,0,0.16)
        avatar(p,l-(p.looks.wearing[1] != nil ? 0:p.job==0 ? 35:10),225,p.looks.wearing[1] != nil ? 119:146)
        for n in 0..<6 {
            let x=l+(n<3 ? -153:153),y=374-Double(n%3)*94
            let gear=p.worn.first{$0.slot==n}
            gearCell(gear,x,y,83,84,n)
            if gear != nil {button(.off(n),x,y,88,89)}
        }
        label("\(p.powerLabel)    DEF \(statText(p.defense))",l,191,17,white,false,211)
        label("HP \(Int(p.maxHP))    เซต \(p.maxSet)/6",l,165,16,blue)
        label("2 ชิ้น ATK +8%   •   4 ชิ้น HP +12%   •   6 ชิ้น CRIT +10%",l,125,14,pale,false,394)
        pill(.fashion,"แฟชั่น  \(p.looks.owned.count)/\(Wardrobe.names.count)",l-107,73,198,false,true,46)
        pill(.menu(.studio),"ผมและใบหน้า",l+105,73,198,false,true,46)
        let lastPage=Self.lastGearPage,first=page*Self.gearPerPage
        orb(.page(page-1),"chevron.left",r-185,434,47,white,page>0 ? 0.87:0.35,enabled:page>0)
        orb(.page(page+1),"chevron.right",r+185,434,47,white,page<lastPage ? 0.87:0.35,enabled:page<lastPage)
        label("ช่อง \(p.bag.count)/\(Profile.bagLimit)    •    หน้า \(page+1)/\(lastPage+1)",r,435,18,gold)
        let end=min(first+Self.gearPerPage,Profile.bagLimit)
        for k in first..<end {
            let n=k-first,x=r+Double(n%4)*108-162,y=354-Double(n/4)*96
            let gear=p.bag.indices.contains(k) ? p.bag[k]:nil
            gearCell(gear,x,y,98,88)
            if gear != nil {button(.gear(k),x,y,103,92)}
        }
        let hint=first>=p.bag.count ? tr("bag.emptySlots",first+1,end):"แตะไอเทมเพื่อดูรายละเอียดและเทียบค่าสถานะ"
        label(hint,r,102,15,pale)
        pill(.bulk(.open),tr("sell.open"),r-107,63,207,false,p.bag.contains{!$0.invested && !$0.isProtected},43)
        pill(.best,"ใส่ของดีที่สุด",r+108,63,205,true,true,43)
        guard detailOpen else{return}
        let item=chosenSlot.flatMap{slot in p.worn.first{$0.slot==slot}} ?? (p.bag.indices.contains(index) ? p.bag[index]:nil)
        if let item=item {details(item)}
    }
}
