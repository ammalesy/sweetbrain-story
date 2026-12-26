import Foundation

// Rewards are credited before presentation. Group repeats of the same
// species during a burst. Boss rewards wait for an explicit close.
struct CardDrops {
    struct Notice {
        let id:Int,fresh:Bool
        var count=1,milestone=false
    }
    private(set) var queue=[Notice]()
    private(set) var age=0.0
    var held=false
    var current:Notice? {queue.first}
    var requiresClose:Bool {current.map{MonsterCard(id:$0.id).boss} ?? false}
    var lifetime:Double? {requiresClose ? nil:(queue.count>1 ? 2.8:4.0)}
    mutating func enqueue(_ id:Int,_ fresh:Bool,milestone:Bool=false) {
        if let i=queue.firstIndex(where:{$0.id==id}) {
            queue[i].count+=1
            if milestone {queue[i].milestone=true}
        } else {
            if queue.count==1 && !requiresClose {age=min(age,2.4)}
            queue.append(Notice(id:id,fresh:fresh,milestone:milestone))
        }
    }
    mutating func skip() {
        if !queue.isEmpty {queue.removeFirst()}
        age=0;held=false
    }
    mutating func advance(_ dt:Double) {
        guard current != nil,!held else {return}
        if let duration=lifetime {
            age+=dt
            if age>=duration {skip()}
        } else {
            // Only the entrance animates. There is no dismissal deadline.
            age=min(0.32,age+dt)
        }
    }
}

extension Game {
    private func ornament(_ x:Double,_ y:Double,_ half:Double,_ hue:Int) {
        for sign in [-1.0,1] {
            fill(x+sign*(half/2+6),y,half-12,1.3,hue,0.72)
            symbol("diamond.fill",x+sign*half,y,7,hue)
        }
        symbol("diamond.fill",x,y,12,hue)
    }

    func dropShowcase() {
        guard let notice=b.cardDrops.current else {return}
        cardViewer(notice.id,notice)
    }
    func fullCard(_ id:Int) {cardViewer(id,nil)}

    private func cardViewer(_ id:Int,_ reward:CardDrops.Notice?) {
        let card=MonsterCard(id:id),book=p.book,rank=book.ranks[id]
        let level=rank>0 ? book.levels[id]:card.minimum
        let metal=CardMetal.realms[card.region],edge=metal.light,accent=metal.face
        let x=mid,y=300.0,drops=b.cardDrops
        let offset=cardGesture.displacement(b.clock)
        var scale=1.0,angle=p.reduced ? 0:-offset.x*0.0018
        if reward==nil {
            buttons.removeAll()
            button(.closeCard,mid,y,w,600)
        } else {
            let rise=eased(drops.age,0,0.32)
            let fade=drops.lifetime.map{1-eased(drops.age,$0-0.23,$0)} ?? 1
            if !p.reduced && !drops.held {
                scale=0.70+rise*0.30+sin(rise * .pi)*0.055
                angle+=(1-rise)*0.11
                groupOpacity=(0.3+0.7*rise)*fade
            }
        }
        defer {cardPose=nil;groupOpacity=1}
        fill(mid,y,w,600,0x070b20,reward==nil ? 0.93:card.boss ? 0.81:0.57)
        let t=p.reduced ? 0:b.clock
        light("haze",accent,x,y,840,0.48)
        light("sigil",edge,x,y,616,0.15,t*0.08)
        for i in 0..<20 {
            let r=Double(i)*2.4,dy=(Double(i*97)+t*15).truncatingRemainder(dividingBy:510)
            light("star",i%2==0 ? edge:white,x+cos(r)*398,dy+45,12+12*abs(sin(t+r)),0.58,r+t*0.3)
        }
        cardPose=CardPose(x:x,offset:offset,scale:scale,angle:angle)
        send(.cardFrame(card.region),x,y,396,552)
        label(card.boss ? "BOSS":"MONSTER",x,539,19,edge)
        if let reward {
            let badge=(reward.fresh ? "ได้การ์ดใหม่":"ได้การ์ดซ้ำ")+(reward.count>1 ? " ×\(reward.count)":"")
            label(String(format:"№ %02d",id+1),x-126,539,17,edge)
            label(badge,x+116,539,16,edge,false,115)
        }
        cardPortrait(id,x,363,301)
        // The small fixed diamond inlays belong to the original metalwork.
        // Sparkles stay in the background, behind the single opaque frame.
        for sign in [-1.0,1] {
            for v in [207.0,519] {symbol("diamond.fill",x+sign*157,v,15,edge)}
        }
        if !p.reduced {
            light("haze",edge,x+offset.x*3.5,398+offset.y*8,204,0.17,-0.58,0.38)
        }
        box(x,209,189,36,18,metal.inner,metal.base,edge)
        stars(rank,x,209,30)
        label(card.name,x,reward==nil ? 154:165,29,white,false,332)
        if reward != nil {label("MAP \(card.maps)    •    Lv. \(level)",x,136,16,pale,false,331)}
        ornament(x,118,150,edge)
        label((rank==0 ? "1★   ":"")+card.ability(rank,level),x,98,22,edge,false,334)
        if rank==5 {
            let count=book.extra(id)
            let text=tr("card.permanent",count.formatted())+"  •  "+card.bonusValue(count)
            let note=cardHint(id,rank) ?? (id==25 ? MonsterCard.healTrigger:id==28 ? "คริติคอล 100%  •  ความเร็วเดิน ×2":
                card.boss ? "STR / DEX / INT / LUK":"ใช้ใบซ้ำ 1 ใบในสมุดเพื่อเพิ่ม Max HP 100")
            label(note,x,76,15,pale,false,325)
            label(text,x,56,16,0x7affdf,false,326)
        } else if let hint=cardHint(id,rank) {
            label(hint,x,76,16,pale,false,325)
            label(tr(book.active.contains(id) ? "tele.see":"tele.enable"),x,56,16,blue,false,325)
        } else if id==25 {
            label(MonsterCard.healTrigger,x,76,17,white,false,327)
            label("เพิ่ม 1 วินาทีต่อดาว สูงสุด 9 วินาที",x,57,15,pale,false,325)
        } else if id==Species.axiom {
            label(tr("axiom.stars"),x,67,16,pale,false,327)
        } else if id==28 {
            label("คริติคอล 100%  •  ความเร็วเดิน ×2",x,76,16,white)
            label("การโจมตีหรือถูกโจมตีไม่ยกเลิกการซ่อนตัว",x,57,15,pale,false,325)
        } else {
            let text=rank==0 ? "แสดงความสามารถเมื่อได้ใบแรก":"ดาวถัดไป   "+card.ability(rank+1,level)
            label(text,x,65,17,pale,false,327)
        }
        cardPose=nil
        if reward?.milestone == true {
            let limit=Bestiary.Prize.card.target.formatted()
            box(x-326,302,202,114,19,0x67475d,0x241c3d,gold)
            symbol("crown.fill",x-326,336,30,gold)
            label(tr("hunt.prize"),x-326,302,20,gold,false,188)
            label(limit+"  •  "+tr("hunt.card"),x-326,272,17,white,false,189)
        }
        if reward != nil {
            guard let duration=drops.lifetime else {
                buttons.removeAll(keepingCapacity:true)
                orb(.skipDrop,"xmark",x+299,529,58,edge)
                pill(.skipDrop,tr("card.close"),x+347,285,175,true,true,56)
                return
            }
            orb(.skipDrop,"xmark",x+299,529,58)
            let width=134.0,progress=1-drops.age/duration
            box(x+340,282,170,68,19,metal.inner,metal.base,metal.face)
            let next=drops.queue.count>1 ? "ถัดไป  +\(drops.queue.count-1)":"แตะเพื่อปิด"
            label(drops.held ? "กำลังดูการ์ด":next,x+340,291,18,edge,false,150)
            fill(x+340,268,width,4,metal.shadow)
            fill(x+340-width*(1-progress)/2,268,width*progress,4,edge)
            button(.skipDrop,x+340,282,170,68)
            return
        }
        orb(.closeCard,"xmark",x+299,529,59)
        if walking.resultCard != nil {return}
        let ids=albumTab==2 ? book.active:Array((albumTab==1 ? 25:0)..<Species.all.count)
        if let i=ids.firstIndex(of:id),ids.count>1 {
            orb(.viewCard(ids[(i+ids.count-1)%ids.count]),"chevron.left",x-272,y,67,edge)
            orb(.viewCard(ids[(i+1)%ids.count]),"chevron.right",x+272,y,67,edge)
        }
    }
}
