import Foundation

extension Game {
    func cardHint(_ id:Int,_ rank:Int)->String? {
        switch id {
        case MonsterCard.takomaru:return tr("tele.short",Skill.teleportDelay(rank))
        case MonsterCard.daruma:return tr("seek.short",Skill.seekerDelay(rank))
        default:return nil
        }
    }
    func skillIcon(_ skill:Skill,_ x:Double,_ y:Double,_ size:Double,_ alpha:Double=1) {
        if skill.id==Skill.seeker {
            send(.panel(92,92,46,0xa5384a,0x281235,skill.color),x,y,size,size,alpha)
            send(.flare("sigil",0xff8748),x,y,size*0.93,size*0.93,alpha*0.75,0,false,true)
            send(.glyph("eye.fill",0xfff3bd),x,y,size*0.65,size*0.65,alpha)
            return
        }
        if skill.id==Skill.teleport {
            send(.panel(92,92,46,0x4831a1,0x14173d,0x67f7fb),x,y,size,size,alpha)
            send(.flare("ring",0x64fff4),x,y,size*0.97,size*0.78,alpha,0.52,false,true)
            send(.flare("sigil",0xbba2ff),x,y,size*0.79,size*0.79,alpha*0.81,0.4,false,true)
            send(.glyph("chevron.forward.2",0xf4ffff),x,y,size*0.59,size*0.59,alpha)
            return
        }
        art("skill\(skill.icon)",x,y,size,alpha)
        if skill.id>=3 {
            let symbolName=skill.auto ? "bolt.fill":skill.buff ? "shield.fill":skill.active ? "flame.fill":"infinity"
            let d=size*0.33
            send(.panel(40,40,20,0x1b2341,0x11132c,skill.color),x+size*0.31,y+size*0.31,d,d,alpha)
            symbol(symbolName,x+size*0.31,y+size*0.31,d*0.61,skill.color)
        }
    }
    func skillMenu() {
        let progress=p.mastery,cards=Skill.cardSkills.filter{p.skillRank($0)>0}
        let hasCard = !cards.isEmpty
        if Skill.card(selectedSkill) && !cards.contains(selectedSkill) {selectedSkill=0}
        let card=Skill.card(selectedSkill),skill=p.skill(selectedSkill)
        let prefix=selectedSkill==Skill.seeker ? "seek":"tele"
        let rank=p.skillRank(selectedSkill)
        if let start=previewStart,skill.spell != nil {
            spellPreview(skill,b.clock-start)
            return
        }
        let gate=card ? 1:Skill.gates[selectedSkill/3],open=card || selectedSkill/3<=p.classIndex
        frame("ทักษะอาชีพ","\(p.classTitle)   •   Job \(progress.level)   •   \(progress.points) แต้ม")
        let l=mid-207,r=mid+254
        for row in 0..<4 {
            let y=hasCard ? 431-Double(row)*73:414-Double(row)*88,ready=row<=p.classIndex
            let hue=ready ? [0xffb36a,0x69d9fa,0xd293ff,0xffcc70][row]:0x91a0bf
            box(l,y,482,hasCard ? 70:82,15,row==p.classIndex ? 0x33446a:0x263658,0x141e38,row==p.classIndex ? hue:0x35496b)
            label(Skill.classes[p.job][row],l-144,y+12,19,hue,false,174)
            label("CLASS \(row+1)   •   Lv. \(Skill.gates[row])",l-144,y-15,14,pale)
            for col in 0..<3 {
                let id=row*3+col,x=l-4+Double(col)*94,entry=p.skill(id)
                let pick=selectedSkill==id
                box(x,y,83,hasCard ? 64:73,14,pick ? 0x866445:0x233050,0x101832,pick ? gold:0x465882)
                skillIcon(entry,x,y+7,hasCard ? 43:49,ready ? 1:0.77)
                if !ready {symbol("lock.fill",x-26,y+21,14)}
                label("\(progress.ranks[id]) / 10",x,y-23,14,ready ? white:pale,true)
                button(.pickSkill(id),x,y,86,hasCard ? 71:78)
            }
        }
        for (i,id) in cards.enumerated() {
            let narrow=cards.count>1,width=narrow ? 237.0:482.0
            let x=narrow ? l+(i==0 ? -122.5:122.5):l,y=140.0
            let item=p.skill(id),pick=id==selectedSkill
            let source=MonsterCard(id:id==Skill.seeker ? MonsterCard.daruma:MonsterCard.takomaru)
            box(x,y,width,65,14,pick ? 0x275166:0x253e62,0x121633,pick ? item.color:0x447d98)
            if !narrow {
                cardPortrait(source.id,x-204,y,48)
                label(source.name,x-112,y+11,18,white)
                stars(item.rank,x-112,y-12,18)
            }
            let center=x+(narrow ? 29:119)
            skillIcon(item,x-(narrow ? 85:2),y,49)
            label("\(item.name)  Lv. \(item.rank)",center,y+11,20,item.color,false,159)
            label(tr("tele.cool",item.cooldown),center,y-12,15,pale,false,159)
            button(.pickSkill(id),x,y,width,65)
        }
        pill(.refund,"คืนแต้มสกิล",l-152,83,166,false,progress.ranks.reduce(0,+)>1,44)
        label("อัป 1 ขั้น ใช้ 1 แต้มจาก Job",l+84,82,17,pale)
        box(r,303,389,315,20,0x30456a,0x11182f,0x52688e)
        light("haze",skill.color,r-126,403,136,0.39)
        skillIcon(skill,r-127,401,77)
        label(skill.name,r+41,425,23,white,false,237)
        label(card ? tr(prefix+".type"):skill.type,r+41,396,17,skill.color)
        label(card ? "Lv. \(rank) / 5":"Lv. \(rank) / 10",r+41,369,16,gold)
        fill(r,342,336,1,0x607490)
        label(card ? tr(prefix+".range"):skill.text,r,313,18,white,false,355)
        label(card ? tr("tele.cool",skill.cooldown):(rank==0 ? "ขั้น 1   ":"")+skill.detail,r,278,17,blue,false,351)
        let btn = !open ? tr("advance.lock",selectedSkill/3+1,gate):rank>=10 ? "อัปเต็มแล้ว":rank==0 ? "เรียนสกิล  •  1 แต้ม":"เพิ่มเป็นขั้น \(rank+1)  •  1 แต้ม"
        if card {
            box(r,226,335,51,14,0x17425b,0x132b45,0x5bcfca)
            label(tr(prefix+".stars"),r,226,17,0x86ffef,false,313)
        } else {pill(.upgrade,btn,r,226,324,true,open && rank<10 && progress.points>0,52)}
        if skill.spell != nil {
            pill(.previewSpell,"▶  ดูเอฟเฟกต์",r-100,172,150,false,true,39)
            label("แตะช่องด้านล่างเพื่อติดตั้ง",r+78,172,15,pale,false,183)
        } else {
            let full = !progress.slots.contains(-1) && !progress.slots.contains(selectedSkill)
            let tip=selectedSkill==0 ? "slots.move":full && rank>0 ? "slots.full":"slots.pick"
            label(skill.active ? tr(tip):"ติดตัวอัตโนมัติเมื่อเรียนแล้ว",r,172,16,pale,false,360)
        }
        for i in progress.slots.indices {
            let x=r+Double(i-2)*77,id=progress.slots[i]
            let basic=id==0,selected=id==selectedSkill
            let edge=basic ? gold:selected ? 0x64ffef:0x7283a9
            box(x,95,72,87,14,basic ? 0x73502e:selected ? 0x255263:0x303f64,0x101930,edge)
            if id>=0 {skillIcon(p.skill(id),x,106,47)}
            else {symbol("plus",x,107,22,pale)}
            label(basic ? tr("slots.basic"):i==0 ? tr("slots.main"):"\(i+1)",x,66,14,basic ? gold:white,false,65)
            if progress.canAssign(selectedSkill,slot:i,teleportRank:p.teleportRank,seekerRank:p.seekerRank) {
                button(.assignSkill(i),x,95,76,89)
            } else if open && rank>0 && skill.active && basic {
                symbol("lock.fill",x+24,122,17,gold)
            }
        }
    }
    func spellPreview(_ skill:Skill,_ elapsed:Double) {
        let meleeArea=skill.id==9 && (skill.job==0 || skill.job==3)
        let zoom=meleeArea ? 0.56:skill.id==6 ? 0.64:1
        let reach=skill.buff ? 0.0:(skill.job==2 || skill.job==1 ? 226.0:132.0)
        let start=Joint(mid-(meleeArea || skill.id==6 ? 158:reach*0.54),259)
        var end=Joint(start.x+reach,259)
        var field:MasterField?
        if meleeArea {
            let preview=MasterField(origin:start,dir:1,left:mid-404/zoom,bottom:65,width:808/zoom)
            let sweep=preview.supremeSweep(skill.job)
            end=Joint(start.x+(sweep.end-sweep.start)*zoom*0.5,start.y+(preview.bottom+268-start.y)*zoom)
            field=preview
        }
        var event=Invocation(skill:skill,origin:start,target:end,dir:1,field:field)
        event.age=elapsed.truncatingRemainder(dividingBy:event.duration+0.46)
        box(mid,305,881,504,26,0x25244b,0x0a1226,0x87739f)
        light("haze",skill.color,mid,265,558,0.15)
        light("ring",skill.color,mid,203,589,0.42,0,0.17)
        if skill.wormhole {invocation(event,start,Joint(mid,311),0.67)}
        else {invocation(event,start,end,zoom)}
        let phase=event.age/0.34
        let style=AttackStyle.slash
        let motion=HeroMotion(attack:skill.buff || phase>1 ? nil:phase,style:style.forJob(p.job))
        avatar(p,start.x,205,HeroPose.height,1,1,motion)
        if skill.oathProtection>0 {
            shieldArt(start.x,205,skill.oathProtection-event.age)
        } else if skill.job==0 && skill.id==6 {
            let sinceLastHit=event.age-(skill.contactTime()+0.20+2*skill.impactInterval)
            if sinceLastHit>=0 {shieldArt(start.x,205,Skill.tempestProtection-sinceLastHit)}
        }
        skillIcon(skill,mid-162,509,58)
        label(skill.name,mid+30,517,25,white,true,293)
        label("CLASS \(skill.id/3+1)   •   \(skill.type)",mid+30,488,15,skill.color)
        pill(.previewSpell,"กลับหน้าสกิล",mid,100,245,false,true,48)
        button(.previewSpell,mid,canvasCenter,w,h)
    }
}
