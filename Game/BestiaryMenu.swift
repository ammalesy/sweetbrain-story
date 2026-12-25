import Foundation

enum GuideAction:Equatable {
    case page(Int),entry(Int),habitat(Int),drops(Bool)
}

struct GuideSelection {
    let foe:Foe,stage:Stage
    var showDrops=false
    var page:Int {foe.boss ? 5:foe.species/5}
    var sites:[(map:Int,level:Int)] {MonsterCard.sources[foe.species]}
    init(_ id:Int=0,_ map:Int=1) {
        let sites=MonsterCard.sources[id]
        let source=sites.first(where:{$0.map==map}) ?? sites[0]
        foe=Foe(id,source.level,0,0,0)
        stage=Stage(source.map)
    }
}

extension Game {
    func browse(_ action:GuideAction) {
        if b.screen == .atlas,case .entry(let id)=action {
            guard Species.all.indices.contains(id),MonsterCard.sources[id].contains(where:{$0.map==location}) else {return}
            guide=GuideSelection(id,location);last = .atlas;b.screen = .bestiary
        } else {
            guard b.screen == .bestiary else {return}
            let show=guide.showDrops
            switch action {
            case .entry(let id):
                guard Species.all.indices.contains(id) else {return}
                let sites=MonsterCard.sources[id]
                let map=sites.contains(where:{$0.map==guide.stage.id}) ? guide.stage.id:b.stage.id
                guide=GuideSelection(id,map)
            case .page(let page):
                guard (0...5).contains(page) else {return}
                let id=page==5 ? b.stage.boss ?? 25:page==b.stage.zone ? b.stage.pair[0]:page*5
                guide=GuideSelection(id,b.stage.id)
            case .habitat(let map):
                guard guide.sites.contains(where:{$0.map==map}) else {return}
                guide=GuideSelection(guide.foe.species,map)
            case .drops(let visible):
                guide.showDrops=visible;clear();b.play(.tap);return
            }
            guide.showDrops=show
        }
        clear();b.play(.tap)
    }

    func bestiaryMenu() {
        let log=p.bestiary ?? Bestiary(),f=guide.foe
        frame(tr("hunt.title"),"")
        label(tr("hunt.total")+"  "+log.total.formatted(),mid-124,518,19,pale,false,195)
        box(mid+82,518,196,42,21,0x304d67,0x19304b,0x4cbaa9)
        label(tr("hunt.power")+"   ATK +\(log.attackPercent)%",mid+82,518,19,0x89ffde,false,185)
        let page=f.boss ? b.stage.zone:5
        pill(.guide(.page(page)),tr(f.boss ? "hunt.ordinary":"hunt.boss"),mid+282,519,166,f.boss,true,49)
        if !f.boss {symbol("crown.fill",mid+232,520,24,gold)}
        speciesList(log)
        let c=mid+141
        label(f.info.name,c-209,439,24,f.boss ? gold:white,false,201)
        pill(.guide(.drops(false)),tr("hunt.stats"),c-8,440,196,!guide.showDrops,true,46)
        pill(.guide(.drops(true)),tr("hunt.loot"),c+202,440,193,guide.showDrops,true,46)
        if guide.showDrops {dropTable(f,c)}
        else {fieldNotes(f,c);huntMeters(log,f.species,c)}
    }

    private func speciesList(_ log:Bestiary) {
        let x=mid-320,first=guide.page*5
        for id in first..<min(Species.all.count,first+5) {
            let y=431.0-Double(id-first)*73,selected=id==guide.foe.species
            let color=Species.all[id].color
            box(x,y,265,67,16,selected ? 0x464675:0x273858,selected ? 0x272d53:0x111b35,selected ? gold:0x465b85)
            if selected {
                light("haze",color,x-86,y,108,0.33,0,0.54)
                fill(x-125,y,4,41,gold)
            }
            cardPortrait(id,x-89,y,53)
            label(Species.all[id].name,x+27,y+13,19,selected ? gold:white,false,171)
            label(log.counts[id].formatted(),x-6,y-14,17,pale,false,107)
            for prize in Bestiary.Prize.allCases {
                let won=log.counts[id]>=prize.target
                let mark=prize == .card ? "rectangle.portrait.on.rectangle.portrait":"diamond"
                symbol(mark+(won ? ".fill":""),x+63+Double(prize.rawValue)*20,y-14,15,won ? gold:0x657da1)
            }
            button(.guide(.entry(id)),x,y,265,70)
        }
        if guide.page==5 {
            symbol("crown.fill",x,158,31,gold)
            label("BOSS    •    04",x,128,17,gold)
        }
        orb(.guide(.page((guide.page+5)%6)),"chevron.left",x-105,78,46)
        orb(.guide(.page((guide.page+1)%6)),"chevron.right",x+105,78,46)
        let realm=guide.page==5 ? tr("hunt.boss"):guide.stage.area
        label(realm,x,88,16,white,false,149)
        for i in 0...5 {symbol("diamond.fill",x+Double(i)*16-40,64,i==guide.page ? 11:7,i==guide.page ? gold:0x607599)}
    }

    private func sites(_ c:Double,_ y:Double,_ width:Double) {
        let sites=guide.sites,step=width/Double(sites.count)
        for (i,site) in sites.enumerated() {
            let x=c-width/2+step*(Double(i)+0.5),chosen=site.map==guide.stage.id
            let text=tr("hunt.map")+String(format:" %02d",site.map)+"  •  Lv.\(site.level)"
            box(x,y,step-6,39,12,chosen ? 0x337078:0x293858,chosen ? 0x143e54:0x1c2747,chosen ? 0x79f5e7:0x485d83)
            label(text,x,y,17,chosen ? 0x9effea:pale,false,step-13)
            if sites.count>1 {button(.guide(.habitat(site.map)),x,y,step-2,45)}
        }
    }

    private func fieldNotes(_ f:Foe,_ c:Double) {
        let reward=Experience.reward(f.level,boss:f.boss)
        box(c,313,618,187,17,0x192649,0x101932,0x415781)
        sites(c,380,598)
        cardPortrait(f.species,c-233,290,119)
        let x=c+65
        let row=f.reference
        let hit=Int((p.hitRate(row,level:f.level)*100).rounded())
        label("HP \(row.hp.formatted())    MP \(row.mp)    ATK \(row.physical)    MATK \(row.magic)",x,341,17,0xffc4b2,false,438)
        label("DEF \(row.armor)    MDEF \(row.resistance)    ACC \(row.accuracy)    AVOID \(row.avoid)",x,317,16,white,false,438)
        label("EXP +\(reward.base)    JOB +\(reward.job)    \(f.goldReward.formatted()) G    HIT \(hit)%    SPD \(Int(f.pace))",x,294,16,gold,false,440)
        fill(x,280,428,1,0x40527b)
        if f.boss {
            let moves=Species.cycles[f.species-25].map{tr("hunt.pattern.\($0.rawValue)")}.joined(separator:"   ›   ")
            label(moves,x,266,17,blue,false,433)
            label(tr("hunt.fury"),x,238,16,gold,false,432)
        } else {
            label(f.info.attack+"    •    "+tr("hunt.pattern.\(f.info.style.rawValue)"),x,264,18,blue,false,429)
            let map=language == .th ? guide.stage.name:guide.stage.area
            label(tr(f.info.air ? "hunt.air":"hunt.land")+"    •    "+map,x,238,16,pale,false,427)
        }
    }
}

extension Game {
    private func huntMeters(_ log:Bestiary,_ id:Int,_ c:Double) {
        let n=log.counts[id]
        label(tr("hunt.progress"),c-220,197,20,gold,false,175)
        label(tr("hunt.kills")+"   "+n.formatted(),c-2,197,19,white,false,231)
        label("ATK +\(log.attack(id))%",c+240,197,19,0x81f6d5)
        for prize in Bestiary.Prize.allCases {
            let row=prize.rawValue,y=156.0-Double(row)*42,target=prize.target
            let done=n>=target,ratio=min(Double(n)/Double(target),1)
            let hi=[0x70fff1,0xb29aff,0xffe47c][row],lo=[0x068e96,0x5e4cde,0xd46624][row]
            let left=c-125.0,width=315.0,center=left+width/2
            box(c,y,618,39,12,0x22345b,0x16203d,done ? 0x638c82:0x34476a)
            send(.panel(34,34,17,hi,lo,hi),c-282,y,30,30)
            symbol(done ? "checkmark":prize == .card ? "rectangle.portrait.on.rectangle.portrait.fill":"bolt.fill",c-282,y,18,0x131933)
            let caption=prize == .card ? tr("hunt.card"):"ATK +\(prize.bonus)%"
            label(caption,c-202,y,18,hi,false,124)
            box(center,y,width,26,13,0x080d22,0x111b35,0x415677)
            if ratio>0 {
                let fillWidth=max(4,(width-6)*ratio),px=left+3+fillWidth/2
                send(.panel(315,20,10,hi,lo,-1),px,y,fillWidth,20)
                fill(px,y+5,fillWidth*0.96,2,white,0.34)
                for i in 1...9 {
                    let tick=(width-6)*Double(i)/10
                    if tick<fillWidth-2 {fill(left+3+tick,y,1.6,17,navy,0.18)}
                }
                if !p.reduced {
                    let wave=(sin(b.clock*2.7+Double(row))+1)*0.5
                    light("star",hi,left+3+fillWidth-2,y,25+wave*9,0.76+wave*0.23,b.clock*0.65)
                }
            }
            label(min(n,target).formatted()+"   /   "+target.formatted(),center,y,17,white,true,width-15)
            let pct=done ? "100%":n==0 ? "0%":ratio<0.001 ? "<0.1%":String(format:"%.1f%%",floor(ratio*1000)/10)
            label(pct,c+247,y,18,done ? 0x87ffcf:hi,false,98)
        }
    }

    private func dropTable(_ f:Foe,_ c:Double) {
        sites(c,382,616)
        let card=MonsterCard(id:f.species)
        box(c,326,615,53,14,0x343961,0x1b2545,0x5f678e)
        cardPortrait(f.species,c-276,326,41)
        label(tr("drop.\(card.dropKind.rawValue)"),c-175,326,17,white,false,149)
        label(b.dropLabel(card.dropKind),c-55,326,19,gold,false,92)
        fill(c+4,326,1,33,0x647699)
        label(tr("hunt.gold")+"  \(f.goldReward.formatted()) G",c+113,326,18,white,false,197)
        label("100%",c+253,326,19,gold)

        box(c,230,615,125,14,0x222f52,0x101a33,0x415780)
        let tiers:[LootKind]=f.boss ? [.bossGear,.bossStar]:[.gear,.star]
        for (i,kind) in tiers.enumerated() {
            let y=274.0-Double(i)*37
            let line=tr("drop.\(kind.rawValue)")+"   "+b.dropLabel(kind)
            label(line,c-192,y,18,i==0 ? white:gold,false,221)
            let chance=Double(b.odds(kind))/600
            let value=String(format:"%.4g%%",chance)
            label(value+" "+tr("hunt.equal"),c-10,y,16,pale,false,140)
            for slot in 0..<6 {
                let g=Gear(slot:slot,level:f.level,rarity:0,star:i==1,bossID:f.boss ? f.species:nil)
                let x=c+81+Double(slot)*40
                box(x,y,36,36,8,0x303d61,0x10162b,g.frameColor)
                picture(g,x,y,30)
                if i==1 {symbol("star.fill",x+11,y+11,12,gold)}
            }
        }
        fill(c,216,571,1,0x3e5072)
        let ores:[LootKind]=f.boss ? [.stoneTen,.bossOption]:[.stoneOne,.optionStone]
        for (i,kind) in ores.enumerated() {
            let x=c+(i==0 ? -151.0:151.0)
            send(.jewel(i==0 ? 0:3),x-121,193,30,30)
            label(tr("drop.\(kind.rawValue)"),x-12,193,16,white,false,177)
            label(b.dropLabel(kind),x+107,193,17,gold,false,67)
        }
        for i in 0...5 {
            let x=c+Double(i%3-1)*206,y=143.0-Double(i/3)*39
            let kind=Supply.kinds[i],color=Supply.colour(i)
            box(x,y,201,36,11,0x283658,0x151e39)
            art("potion\(i)",x-79,y,33)
            label(tr("drop.\(kind.rawValue)"),x-11,y,16,white,false,103)
            label(b.dropLabel(kind),x+66,y,17,color,false,59)
        }
        if f.boss {
            fashionOdds(f,c)
        } else {
            label(f.info.name+"   •   "+tr("hunt.copy"),c,64,17,blue,false,601)
        }
    }

    private func fashionOdds(_ f:Foe,_ c:Double) {
        let missing=f.unownedFashion(p.looks)
        let rate=b.dropLabel(.fashion)
        let y=62.0
        box(c,y,615,40,13,0x493555,0x251d3a,0x956985)
        if missing.isEmpty {
            label(tr("hunt.full"),c,y,18,gold)
            return
        }
        label(tr("drop.12")+" "+rate,c-232,y,16,gold,false,140)
        let percent=String(format:"%.4g%%",Double(b.odds(.fashion))/100/Double(missing.count))
        label(tr("hunt.outfit")+"  •  "+percent+" "+tr("hunt.item"),c-48,y,16,pale,false,214)
        for (i,id) in missing.enumerated() {
            let x=c+87+Double(i)*79
            let wing=id%3==1
            art("look\(id)",x,y,wing ? 21:28)
            let slot=["hatLook","wingLook","suitLook"][id%3]
            label(tr("hunt."+slot),x+34,y,14,white,false,38)
        }
    }
}
