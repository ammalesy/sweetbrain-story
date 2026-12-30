import Foundation

struct SkillPress {
    static let delay=0.40,zeroCooldownDisplay=5.0
    let action:Action,skill:Int,began:Double,immediate:Bool
}

extension Game {
    func cancelTouch(_ id:Int) {
        if stick?.finger==id {stick=nil;sync();return}
        if case .volume(let channel)=pressed[id] {finishVolume(id,channel,preview:false);return}
        if cardGesture.finger==id {resetCardGesture()}
        skillPress[id]=nil;pressed[id]=nil;sync()
    }
    func pressedSkill(_ action:Action)->Int? {
        switch action {
        case .hit:return duel?.local.slots[0] ?? b.slotID(0)
        case .skill(let i):return duel?.local.slots[i+1] ?? b.slotID(i+1)
        default:return nil
        }
    }
    var heldSkill:Int? {
        let now=duel?.clock ?? b.clock
        guard let press=skillPress.values.filter({now-$0.began>=SkillPress.delay})
            .max(by:{$0.began<$1.began}) else {return nil}
        // Expire the tooltip only. The input remains down for continuous attacks.
        let shown=now-press.began-SkillPress.delay
        if shown+1e-9>=SkillPress.zeroCooldownDisplay && p.skill(press.skill).cooldown==0 {return nil}
        return press.skill
    }
    // The shared immunity timer displays the skill with the longer protection.
    private var shieldSkill:Skill {p.skill(b.oathShield>b.shield ? 10:6)}

    func buffStrip() {
        var left=inset
        let frame=sidebarFrame(.watch)
        var y=frame.midY
        if let watch=p.watch,watch.remaining>0 {
            box(frame.midX,y,frame.width,frame.height,14,0x1c4766,0x0e192f,0xddb973,0.96)
            art("engineerWatch",frame.midX-41,y,40)
            label("EXP ×\(watch.multiplier)",frame.midX+22,y+10,15,0x80ffde,true,78)
            label(watch.time,frame.midX+22,y-10,15,gold,true,78)
            left=frame.maxX+4
        }
        // Even with both elixirs and boss cards, keep every badge left of the minimap.
        let elixirs=(Supply.attack...Supply.armor).filter{p.elixirTime($0)>0 && p.supplies.counts[$0]==0}
        let healing=b.camp==nil && p.bossRank(25)>0 ? p.book.healing:nil
        let veil=b.camp==nil && p.bossRank(28)>0
        let count=b.buffs.filter{$0>0}.count+elixirs.count+(b.shieldTime>0 ? 1:0)+(healing==nil ? 0:1)+(veil ? 1:0)
        guard count>0 else {return}
        // Wrap beside Duo when a single row would squash three-digit timers.
        let space=mid-145-left
        let wrap=space/Double(count)<38
        let columns=wrap ? (count+1)/2:count
        // A wrapped row starts after Duo, even with no watch or a wider companion panel.
        let secondLeft=wrap ? sidebarFrame(b.raid==nil ? .duo:.hunt).maxX+4:left
        let step=min(55,space/Double(columns),(mid-145-secondLeft)/Double(max(1,count-columns)))
        let scale=step/55
        var x=left+step/2,index=0
        func advance() {
            index+=1
            if index==columns {x=secondLeft+step/2;y=sidebarFrame(.duo).midY}
            else {x+=step}
        }
        func badge(_ code:Int,_ duration:Double) {
            if code==25 || code==28 {cardPortrait(code,x,y,40*scale)}
            else {
                let skill=code==12 ? shieldSkill:p.skill(code)
                art("skill\(skill.icon)",x,y,43*scale)
            }
            let seconds=Int(ceil(duration-1e-9))
            let width=min(step,seconds>=100 ? 41.0:35.0),center=x+max(0,(step-41)/2)
            box(center,y-14,width,21,8,0x19223c,0x0c132b,0x7182a8)
            let waiting=(code==28 && !p.veiled) || (code==25 && (p.book.healing?.remaining ?? 0)<=1e-9)
            label("\(seconds)",center,y-14,15,waiting ? pale:gold,true,width-3)
            button(.inspectBuff(code),x,y,step-2,52)
            advance()
        }
        for i in b.buffs.indices where b.buffs[i]>0 {badge(i,b.buffs[i])}
        if b.shieldTime>0 {badge(12,b.shieldTime)}
        for id in elixirs {
            art("potion\(id)",x,y,40*scale)
            box(x,y-14,min(48,step),21,8,0x19223c,0x0c132b,Supply.colour(id))
            label(Supply.time(p.elixirTime(id)),x,y-14,14,gold,true,min(45,step-2))
            advance()
        }
        if let heal=healing {
            badge(25,heal.remaining>1e-9 ? heal.remaining:heal.wait)
        }
        if veil {badge(28,p.veiled ? p.book.veilTime:p.book.veilWait)}
    }
    func skillInspection() {
        let holding=heldSkill
        if b.clock>=inspectUntil {inspectID=nil}
        guard let code=holding ?? inspectID else {return}
        let fromBuff=holding==nil
        let name:String,description:String,detail:String,info:String
        let accent:Int,icon:Int
        if code==25 {
            let rank=p.bossRank(25)
            guard rank>0,let heal=p.book.healing else {inspectID=nil;return}
            name="\(Species.all[25].name)   •   \(rank)★"
            description=MonsterCard(id:25).ability(rank,20)
            detail=MonsterCard.healTrigger
            info=heal.remaining>1e-9 ? String(format:"ฟื้นอีก %.1f วิ  •  พร้อมอีก %.1f วิ",heal.remaining,heal.wait)
                :String(format:"พร้อมอีก %.1f วิ",heal.wait)
            accent=0x78ffbe;icon=0
        } else if code==28 {
            guard p.bossRank(28)>0 else {return}
            name="\(Species.all[28].name)   •   \(p.bossRank(28))★"
            description="คริติคอล 100%  •  ความเร็วเดิน ×2"
            detail=tr("rift.hide")
            info=String(format:p.veiled ? "ซ่อนตัวอีก %.1f วิ":"พร้อมอีก %.1f วิ",p.veiled ? p.book.veilTime:p.book.veilWait)+"  •  คูลดาวน์ 3 นาที"
            accent=blue;icon=0
        } else if fromBuff && code==12 {
            guard b.shieldTime>0 else {inspectID=nil;return}
            let skill=shieldSkill
            name=skill.name
            description="โล่ป้องกันความเสียหายทั้งหมด"
            detail=skill.id==10 ? skill.text:"เริ่มหลังการโจมตีครั้งที่สาม  •  อมตะ \(Int(Skill.tempestProtection)) วินาที"
            info=String(format:"เหลือ %.1f วิ",b.shieldTime);accent=blue;icon=skill.icon
        } else {
            let skill=p.skill(code)
            if fromBuff && (!b.buffs.indices.contains(code) || b.buffs[code]<=0) {inspectID=nil;return}
            name=skill.name+"   Lv. \(skill.rank)"
            let prefix=code==Skill.seeker ? "seek":"tele"
            description=Skill.card(code) ? tr(prefix+".range"):skill.text;detail=Skill.card(code) ? tr("tele.cool",skill.cooldown):skill.detail;icon=skill.icon
            accent=skill.color
            let cd=duel.flatMap { $0.match?.frame.players[$0.side].cooldown[code] } ?? b.remaining(code)
            if fromBuff {info=String(format:"บัฟเหลือ %.1f วิ",b.buffs[code])}
            else if cd>0 {info=String(format:"รออีก %.1f วิ",cd)}
            else {info=Skill.card(code) ? tr(prefix+".type"):skill.type}
        }
        let x=fromBuff ? inset+248:mid,y=fromBuff ? 352+hudRise:389+panelOffset
        box(x,y-3,491,146,21,0x090b21,0x090b21,-1,0.8)
        box(x,y,491,146,21,0x293d65,0x0b122b,accent,0.99)
        if code==25 || code==28 {cardPortrait(code,x-197,y,68)} else if !fromBuff && Skill.card(code) {skillIcon(p.skill(code),x-197,y,70)} else {art("skill\(icon)",x-197,y,70)}
        let r=x+39
        label(name,r,y+47,22,white,false,370)
        label(info,r,y+15,17,accent)
        label(description,r,y-15,18,white,false,375)
        label(detail,r,y-46,17,blue,false,375)
    }
}
