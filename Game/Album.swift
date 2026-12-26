import Foundation

extension Game {
    // Album, loot, buffs and field guide all use the same illustrated card.
    func cardPortrait(_ id:Int,_ x:Double,_ y:Double,_ size:Double) {
        let card=MonsterCard(id:id),metal=CardMetal.realms[card.region]
        let edge=Int(size*0.095)
        box(x,y,size*1.04,size*1.04,edge,metal.light,metal.face,metal.shadow)
        send(.art("portrait\(id)"),x,y,size,size)
        if card.boss && cardPose==nil {
            for sign in [-1.0,1] {
                light("star",0xfffdb0,x+sign*size*0.38,y+sign*size*0.38,size*0.30,1)
            }
        }
    }
    func stars(_ rank:Int,_ x:Double,_ y:Double,_ gap:Double) {
        for j in 0..<5 {
            symbol(j<rank ? "star.fill":"star",x+Double(j-2)*gap,y,gap*0.91,j<rank ? gold:0x8795b7)
        }
    }
    func album() {
        let book=p.book
        frame("สมุดการ์ด","")
        let captions=["ทั้งหมด","บอส","ใช้งาน \(book.active.count)/10"]
        for i in 0...2 {
            pill(.albumTab(i),captions[i],mid+[-154.0,-18,139][i],520,[133.0,117,171][i],albumTab==i,true,47)
        }
        label("สะสม \(book.collected)/\(Species.all.count)",mid+309,530,19,blue)
        label(tr(saves.isPractice(p.job) ? "card.trial":"card.shared"),mid+309,508,15,pale,false,154)
        if albumTab==2 {activeCards(book);return}
        let bossOnly=albumTab==1
        let ids=bossOnly ? Array(Species.bosses):Array((albumPage*10)..<min(Species.all.count,albumPage*10+10))
        for (i,id) in ids.enumerated() {
            if bossOnly {
                let x=mid-167,y=429-Double(i)*74
                bossTile(id,x,y,book)
            } else {
                let x=mid-399+Double(i%5)*116,y=375-Double(i/5)*185
                miniCard(id,x,y,book)
            }
        }
        if !bossOnly {
            let l=mid-167
            if albumPage>0 {orb(.cardPage(albumPage-1),"chevron.left",l-110,72,47)}
            if albumPage<2 {orb(.cardPage(albumPage+1),"chevron.right",l+110,72,47)}
            label("หน้า  \(albumPage+1) / 3",l,72,20,pale)
        } else {label("บอสใช้การ์ด 1 ใบต่อดาว  •  ดรอป \(b.dropLabel(.bossCard))",mid-168,74,18,pale)}
        cardDetail(book)
    }
    private func miniCard(_ id:Int,_ x:Double,_ y:Double,_ book:CardBook) {
        let card=MonsterCard(id:id),chosen=id==cardPick,active=book.active.contains(id)
        let rank=book.ranks[id],owns=rank>0
        let metal=CardMetal.realms[card.region]
        let top=metal.inner
        let border=chosen ? gold:active ? 0x4dffca:metal.face
        if chosen {box(x,y,114,178,16,0xffedb3,0xf09b44,gold)}
        box(x,y,108,172,13,top,0x111930,border)
        cardPortrait(id,x,y+29,93)
        if !owns {box(x,y+29,95,95,8,0x0a1228,0x141930,-1,0.40)}
        box(x-31,y+64,35,23,8,0x1d2447,0x14182d,-1,0.95)
        label(String(format:"%02d",id+1),x-31,y+64,14,card.boss ? gold:white,true)
        if active {symbol("checkmark.seal.fill",x+34,y+64,28,0x42ffbb)}
        else if !owns {symbol("lock.fill",x+34,y+63,19,white)}
        label(card.name,x,y-33,16,owns ? white:pale,false,103)
        stars(rank,x,y-53,18)
        let value=owns ? card.ability(rank,book.levels[id]):card.boss ? "บอส":"ยังไม่พบ"
        label(value,x,y-72,14,owns ? 0x87edd9:pale,false,96)
        button(.pickCard(id),x,y-51,111,74)
        button(.viewCard(id),x,y+29,94,94)
    }
    private func bossTile(_ id:Int,_ x:Double,_ y:Double,_ book:CardBook) {
        let card=MonsterCard(id:id),rank=book.ranks[id],chosen=id==cardPick
        let active=book.active.contains(id)
        let edge=chosen ? gold:active ? 0x4dffca:0x916377
        box(x,y,570,68,14,chosen ? 0x634465:0x382942,0x171632,edge)
        cardPortrait(id,x-248,y,58)
        label(card.name,x-135,y+12,18,white,false,150)
        label("MAP \(card.maps)",x-135,y-13,15,gold)
        stars(rank,x+4,y+13,20)
        label(rank==0 ? "ยังไม่พบ":active ? "ใช้งานอยู่":"มีแล้ว",x+164,y+13,15,rank==0 ? pale:0x69ffe0)
        label(card.ability(rank,1),x+110,y-13,17,blue,false,311)
        symbol(chosen ? "checkmark.circle.fill":"chevron.right",x+262,y+11,chosen ? 22:15,edge)
        button(.pickCard(id),x+34,y,500,68)
        button(.viewCard(id),x-248,y,63,65)
    }
    private func cardDetail(_ book:CardBook) {
        let x=mid+290,id=cardPick,card=MonsterCard(id:id)
        let rank=book.ranks[id],copies=book.copies[id],active=book.active.contains(id)
        let level=rank>0 ? book.levels[id]:card.minimum
        let full=book.active.count>=CardBook.limit
        box(x,256,318,416,18,0x111c39,0x0b1126,0x586c92)
        cardPortrait(id,x-78,383,126)
        box(x-33,339,32,32,12,0x243761,0x101630,gold)
        symbol("plus.magnifyingglass",x-33,339,20,gold)
        button(.viewCard(id),x-78,383,129,129)
        let r=x+69
        label(card.boss ? "BOSS":"Lv. \(level)",r,427,17,card.boss ? gold:blue)
        label(card.name,r,398,21,white,false,154)
        stars(rank,r,369,24)
        label(rank==0 ? "ยังไม่พบ":"ใบซ้ำ  ×\(copies)",r,341,17,pale)
        label("แมป \(card.maps)   •   ดรอป \(b.dropLabel(card.dropKind))",x,294,17,pale,false,301)
        fill(x,275,284,1,0x45577a)
        label((rank==0 ? "1★   ":"")+card.ability(rank,level),x,rank==5 ? 257:252,21,gold,false,298)
        let cost=card.cost(rank+1)
        if rank==5 {
            let steps=book.extra(id)
            let accent=card.boss ? gold:0x79fada
            let caption=card.boss ? "STR / DEX / INT / LUK อย่างละ +\(MonsterCard.extraAll)":"Max HP +\(MonsterCard.extraHP) ต่อใบซ้ำ"
            let hint=cardHint(id,rank) ?? (id==25 ? MonsterCard.healTrigger:id==28 ? "คริติคอล 100% • ความเร็วเดิน ×2":caption)
            label(hint,x,231,16,pale,false,293)
            box(x,192,285,48,12,0x223951,0x102039,card.boss ? 0xc79855:0x358679)
            label(tr("card.permanent",steps.formatted()),x,202,15,white,false,271)
            label(card.bonusValue(steps),x,182,19,accent,false,273)
            let title=tr("card.spend",card.bonusValue(1))
            pill(.starCard(id),title,x,136,283,copies>=cost,copies>=cost,45)
        } else {
            if let hint=cardHint(id,rank) {
                label(hint,x,224,16,0x6dffdb,false,294)
                label(tr(active ? "tele.see":"tele.enable"),x,202,16,pale,false,294)
            } else if id==25 {
                label(MonsterCard.healTrigger,x,224,17,white,false,293)
                label("เพิ่ม 1 วินาทีต่อดาว สูงสุด 9 วินาที",x,202,16,pale,false,293)
            } else if id==Species.axiom {
                label(tr("axiom.stars"),x,214,16,pale,false,294)
            } else if id==28 {
                label("คริติคอล 100%  •  ความเร็วเดิน ×2",x,224,16,white)
                label("โจมตีหรือถูกโจมตียังซ่อนตัวอยู่",x,202,16,pale)
            } else {
                let detail=rank==0 ? "ได้ใบแรกแล้วเปิด 1 ดาวทันที":active ? "กำลังใช้งาน":"เปิดใช้เพื่อรับความสามารถ"
                label(detail,x,224,16,active ? 0x6dffdb:pale)
                label(card.boss ? "การ์ดบอสใช้ใบซ้ำดาวละ 1 ใบ":"ยึดเลเวลสูงสุดที่เคยดรอปการ์ดนี้",x,202,16,pale)
            }
            let nextRank=rank==0 ? 5:rank+1
            let next="\(nextRank)★   "+card.ability(nextRank,level)
            label(next,x,177,17,blue,false,299)
            let caption=rank==0 ? "รอการ์ดใบแรก":"อัปดาว  •  \(copies) / \(cost) ใบ"
            pill(.starCard(id),caption,x,136,283,false,rank>0 && copies>=cost,45)
        }
        let activate=active ? "ปิดการใช้งาน":full ? "เต็ม 10 ใบแล้ว":"เปิดใช้งาน"
        pill(.toggleCard(id),activate,x,81,283,!active,rank>0 && (active || !full),46)
    }
    private func activeCards(_ book:CardBook) {
        for index in 0..<CardBook.limit {
            let x=mid+(index/5==0 ? -222:222),y=428-Double(index%5)*77
            box(x,y,432,70,14,0x293c62,0x121d39,0x485b81)
            guard index<book.active.count else {
                label("ช่อง \(index+1) ว่าง",x,y,17,0x91a2c1)
                button(.albumTab(0),x,y,432,70)
                continue
            }
            let id=book.active[index],card=MonsterCard(id:id)
            cardPortrait(id,x-175,y,56)
            label(card.name,x-70,y+14,17,white,false,132)
            stars(book.ranks[id],x+52,y+14,17)
            label(card.ability(book.ranks[id],book.levels[id]),x-15,y-14,17,card.boss ? gold:blue,false,246)
            button(.pickCard(id),x-45,y,335,71)
            button(.viewCard(id),x-175,y,69,69)
            pill(.toggleCard(id),"ถอด",x+158,y,89,false,true,44)
        }
        label("แตะการ์ดเพื่อดูรายละเอียดและอัปดาว  •  แตะช่องว่างเพื่อเลือกการ์ด",mid,67,17,pale)
    }
}
