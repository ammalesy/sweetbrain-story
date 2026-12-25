import Foundation
import CoreGraphics

extension Gear {
    func texture(_ art:String,_ bow:Int?=nil)->Ink {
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
    // The original alpha and anchor are shared by the inventory, grip and
    // combat sprites. A separate finish for each boss adds engraved facets.
    func forge(_ name:String,_ family:Int,_ star:Bool,_ strung:Bool)->CGImage {
        let source:Ink=strung ? .bow(Int(name.dropFirst(4))!):.art(name)
        let im=fetch(source)
        let tint=family==0 ? 0x53eeff:Wardrobe.colors[family-25]
        let metal=family>0 ? [0xffd759,0xff4839,0xffcf73,0xcabbfa][family-25]:star ? 0xffdd71:0xe6d8ff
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
                let blade=name.hasPrefix("sword")
                let cx=b.midX,cy=blade ? b.height*0.36:b.midY
                let staff=WeaponMount.Staff.design(name)
                let span=staff.map{min($0.source.x,$0.source.y)} ?? min(b.width,b.height)
                let r=span*(blade ? 0.16:0.105)
                g.translateBy(x:cx,y:cy)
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
                let crest=fetch(.art("look\((family-25)*3)"))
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
    func picture(_ g:Gear,_ x:Double,_ y:Double,_ size:Double,_ opacity:Double=1) {
        let blade=g.slot==0 && p.job==0
        let name=g.slot>0 ? "gear\(g.set/2*5+g.slot-1)":blade ? "sword\(g.set)":"arms\((p.job-1)*5+g.set/2)"
        let k=g.texture(name),im=paint.fetch(k)
        let height=size*(blade ? 1.13:0.93)
        if g.royal || g.starred {light("haze",g.color,x,y,size*1.52,0.37*opacity)}
        send(k,x,y,height*Double(im.width)/Double(im.height),height,opacity,blade ? -0.73:0)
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
            if g.plus>0 {
                let rank="+\(g.plus)"
                let tint=g.locked ? 0xff7b88:0xffea8f
                let width=Double(paint.fetch(.label(rank,13,tint,false)).width)*0.5
                let px=left+4+width/2,py=y+h/2-10.5
                label(rank,px,py-1,13,0x0c1328,false,width,0.85)
                label(rank,px,py,13,tint,false,width)
            }
            let step=13.0,stoneSize=12.0
            if let first=g.upgrade?.socket {
                send(.jewel(first.stat+1),left+11,footer,stoneSize,stoneSize)
            }
            if let second=g.upgrade?.socket2 {
                send(.jewel(second.stat+1),left+11+step,footer,stoneSize,stoneSize)
            }
            let reserved=step*Double(g.socketCount)
            label("Lv. \(g.level)",x+reserved/2,footer,14,g.level>p.level ? 0xff869b:col,true,w-reserved-8)
            if g.locked {
                box(x+w/2-15,y-12,25,25,9,0xf63955,0x700817,0xff859f)
                symbol("lock.fill",x+w/2-15,y-12,14,white)
            }
            let right=x+w/2-13,top=y+h/2-13
            if g.starred {symbol("star.fill",right,top,17,gold)}
            if royal {symbol("crown.fill",right,g.starred ? top-17:top,16,0xf4bdff)}
        } else if let slot=slot {
            picture(Gear(slot:slot,level:1,rarity:0),x,y+9,43,0.3)
            label(Gear.slots[slot],x,y-26,14,pale)
        } else {symbol("diamond",x,y,14,0x364769)}
    }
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
        pill(.fashion,"แฟชั่น  \(p.looks.owned.count)/12",l-107,73,198,false,true,46)
        pill(.menu(.studio),"ผมและใบหน้า",l+105,73,198,false,true,46)
        let lastPage=max(0,p.bag.count-1)/12
        orb(.page(max(0,page-1)),"chevron.left",r-185,434,47)
        orb(.page(min(lastPage,page+1)),"chevron.right",r+185,434,47)
        label("ช่อง \(p.bag.count)/\(Profile.bagLimit)    •    หน้า \(page+1)/\(lastPage+1)",r,435,18,gold)
        for n in 0..<12 {
            let x=r+Double(n%4)*108-162,y=354-Double(n/4)*96,k=n+12*page
            let gear=p.bag.indices.contains(k) ? p.bag[k]:nil
            gearCell(gear,x,y,98,88)
            if gear != nil {button(.gear(k),x,y,103,92)}
        }
        label(p.bag.isEmpty ? "ยังไม่มีไอเทมในกระเป๋า":"แตะไอเทมเพื่อดูรายละเอียดและเทียบค่าสถานะ",r,102,15,pale)
        pill(.bulk(.open),tr("sell.open"),r-107,63,207,false,p.bag.contains{!$0.invested},43)
        pill(.best,"ใส่ของดีที่สุด",r+108,63,205,true,true,43)
        guard detailOpen else{return}
        let item=chosenSlot.flatMap{slot in p.worn.first{$0.slot==slot}} ?? (p.bag.indices.contains(index) ? p.bag[index]:nil)
        if let item=item {details(item)}
    }
}
