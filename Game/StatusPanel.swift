import Foundation

func statText(_ value:Double)->String {String(format:"%g",(value*100).rounded()/100)}
extension Profile {
    var powerLabel:String {job==1 ? "MAG "+statText(magic):"W.ATK "+displayedAttack}
    var powerFormula:String {
        ["(4.6 × STR × R + DEX) × ATK / 100",
         "((MAG × 0.058)² + 3.3 × MAG × R + INT / 2) × 0.55",
         "(3.4 × DEX × R + STR) × ATK / 100",
         "(3.6 × LUK × R + STR + DEX) × ATK / 100"][job]
    }
}
extension Game {
    func apSummary(_ before:Profile)->String {
        let changed=(0..<4).compactMap { i -> String? in
            let n=p.stat(i)-before.stat(i)
            return n==0 ? nil:Profile.perks[i]+String(format:" %+d",n)
        }
        var effects=[String]()
        let health=p.mainAPHealth-before.mainAPHealth
        if health != 0 {effects.append(String(format:"Max HP %+d",health))}
        if p.strikePower != before.strikePower {effects.append(tr("panel.power")+" "+statText(before.strikePower)+" → "+statText(p.strikePower))}
        if p.accuracy != before.accuracy {effects.append("ACC \(p.accuracy)")}
        if p.avoid != before.avoid {effects.append("AVOID \(p.avoid)")}
        if p.mdef != before.mdef {effects.append("MDEF "+statText(p.mdef))}
        return changed.joined(separator:"  ")+"    •    "+(effects.isEmpty ? tr("panel.floor"):effects.joined(separator:"  "))
    }
    func stats() {
        if showingTitles {titleMenu();return}
        if let n=formulaPage {formulas(n);return}
        let l=mid-225,r=mid+225
        frame(tr("stats.title"),"")
        label(p.classTitle+"   •   "+tr("stats.ap",p.points,p.totalAP),mid-65,518,18,pale,false,359)
        box(mid+253,519,231,49,16,0x354d76,0x162343,0xffd685)
        symbol("pencil",mid+166,519,23,gold)
        label(p.displayName,mid+269,529,18,white,false,169)
        label(tr("name.change"),mid+269,507,14,gold,false,170)
        button(.changeName,mid+253,519,231,56)
        func progress(_ name:String,_ level:Int,_ xp:Int,_ needed:Int,_ cap:Int,_ x:Double,_ color:Int) {
            let text=level>=cap ? "MAX":"\(xp.formatted()) / \(needed.formatted())"
            label(name+"  \(level)",x-150,454,18,color,false,118)
            label(text,x+53,454,17,xp<0 ? 0xff6679:white,false,284)
            bar(level>=cap ? 1:abs(Double(xp))/Double(max(1,needed)),x,432,420,10,xp<0 ? 0xff3047:color)
        }
        progress("Base",p.level,p.balanceXP,p.need,100,l,gold)
        progress("Job",p.mastery.level,p.mastery.xp,p.mastery.need,120,r,blue)
        box(l,382,431,66,15,0x49374e,0x24203a,0xbc8957)
        label(tr("stats.range"),l-102,396,15,pale,false,196)
        label(p.basicRange,l-102,369,24,gold,false,202)
        fill(l+10,382,1,41,0x796987)
        label(p.powerLabel,l+111,394,19,white,false,182)
        label(tr("hunt.title")+"  +\(p.bestiary?.attackPercent ?? 0)%",l+111,369,15,0x7fffe1,false,184)
        let cells=[("HP","\(Int(p.maxHP))"),("MP","\(Int(p.maxMP))"),("SPD",statText(p.speed)),
                   ("DEF",statText(p.defense)),("MDEF",statText(p.mdef)),("AVOID","\(p.avoid)"),
                   ("CRIT",statText(p.crit)+"%"),("C.DMG",statText(p.critFactor*100)+"%"),("ACC","\(p.accuracy)")]
        for (i,cell) in cells.enumerated() {
            let x=l+Double(i%3-1)*145,y=318-Double(i/3)*48
            box(x,y,139,44,10,0x263959,0x192744)
            label(cell.0,x-37,y,14,i==0 ? 0xff95aa:blue,false,56)
            label(cell.1,x+27,y,17,white,false,71)
        }
        for i in 0..<4 {
            let y=389-Double(i)*55,main=p.mainIndex==i,bonus=p.gearStat(i)
            box(r,y,433,51,13,main ? 0x4e4152:0x2b3d61,0x17233f,main ? 0xd79652:0x3d5178)
            label((main ? "★ ":"")+Profile.perks[i],r-168,y,19,main ? gold:white,false,78)
            label("\(p.stat(i))",r-102,y,21,white,false,54)
            label(tr("stats.tip.\(i)"),r-9,y+(bonus>0 ? 9:0),14,blue,false,123)
            if bonus>0 {label(tr("panel.gear",bonus),r-9,y-11,13,0x7bf6c2,false,124)}
            pill(.attribute(i,1),"+1",r+98,y,65,true,p.points>0,41)
            pill(.attribute(i,5),"+5",r+172,y,65,false,p.points>=5,41)
        }
        pill(.menu(.skills),tr("stats.skills",p.mastery.points),l-109,170,210,false,true,44)
        pill(.menu(.studio),tr("stats.look"),l+111,170,209,false,true,44)
        pill(.reset,tr("stats.reset"),r-117,170,196,false,p.attributes.reduce(0,+)>0,44)
        pill(.recommend,tr("stats.auto"),r+105,170,221,true,p.points>0,44)
        let hint=tr("panel.ap",Profile.perks[p.mainIndex],Profile.hpPerMainAP,p.mainAPHealth.formatted())
        let permanent=p.permanentCardHP>0 || p.permanentCardAP>0
        label(apFeedback ?? hint,mid,permanent ? 137:127,16,apFeedback==nil ? pale:0x88fcd4,false,871)
        if permanent {
            let text=tr("card.stats",p.permanentCardHP.formatted(),p.permanentCardAP.formatted())
            label(text,mid,115,15,0x81fadc,false,871)
        }
        let guideY=permanent ? 73.0:80.0
        let left=mid-334,right=mid+320
        box(left,guideY,212,54,17,0x39587e,0x1b3054,0x92ccea)
        symbol("book.fill",left-81,guideY,25,gold)
        label(tr("panel.title"),left+15,guideY,18,white,false,156)
        button(.formula(0),left,guideY,212,58)
        pvpSummary(p.pvp ?? PvPRecord(),mid-14,guideY,411)
        box(right,guideY,240,54,17,0x534267,0x221d3b,0xe0ad69)
        symbol("crown.fill",right-95,guideY,23,gold)
        titlePlate(p.equippedTitle,right+15,guideY,185,33)
        button(.titles,right,guideY,240,58)
    }
    private func formulas(_ page:Int) {
        let target=Foe(b.stage.boss ?? b.stage.pair[1],b.stage.id*2,0,0,0,map:b.stage.id)
        let spell=p.job==1,lv=target.level,foe=target.reference
        let width=min(1170,w-2*max(35,inset)),half=width/2
        send(.panel(4,300,0,0x1e3257,0x090f22,-1),mid,canvasCenter,w,h)
        orb(.formula(nil),"chevron.left",mid-half+31,550,52)
        label(tr("panel.title"),mid-half+230,550,26,gold,false,313)
        label(p.classTitle+"    •    "+p.powerLabel+"    •    DEF "+statText(p.defense),mid+half-248,550,18,pale,false,min(480,width-400))
        let tabWidth=half-8
        pill(.formula(0),tr("panel.out"),mid-(half+8)/2,481,tabWidth,page==0,true,51)
        pill(.formula(1),tr("panel.in"),mid+(half+8)/2,481,tabWidth,page==1,true,51)
        func block(_ y:Double,_ title:String,_ math:String,_ hint:String,_ tone:Int) {
            box(mid,y,width,119,16,0x263a5d,0x141f3a,0x415880)
            label(title,mid,y+37,19,tone,false,width-48)
            label(math,mid,y+1,24,white,false,width-48)
            label(hint,mid,y-35,18,pale,false,width-48)
        }
        let name=tr("panel.foe",b.stage.id,lv)
        if page==0 {
            let skill=p.skill(0).multiplier
            let ratio=1-0.01*Double(max(0,lv-p.level))
            let minRoll=statText(p.weaponMastery*0.9)
            block(381,tr("panel.base"),"P = "+p.powerFormula,tr(spell ? "panel.randMagic":"panel.rand",minRoll),gold)
            let defense=spell ? "MDEF":"DEF"
            let calc=spell ? "(P × K − MDEF × D) × (1 + C) × F":"(P × L − DEF × D) × (K + C) × F"
            block(251,tr("panel.after"),calc,tr("panel.crit",statText(p.critFactor-1),statText(b.powerBonus)),blue)
            func hit(_ roll:Double)->Int {
                Int(p.outgoing(foe,level:lv,skill:skill,critical:false,power:b.powerBonus,roll:roll,armorRoll:1-roll))
            }
            let against=name+"   •   "+defense+" \(spell ? foe.resistance:foe.armor)    •    K = "+statText(skill)
            block(121,against,tr("panel.range",hit(0),hit(1)),spell ? tr("panel.spell"):tr("panel.lvl",statText(ratio)),0x7dfcd0)
        } else {
            let terms=p.armorTerms(level:lv)
            let params=String(format:"A = %.4f    •    B = %.4f    •    S = %.0f",terms.a,terms.b,p.standardPDD)
            block(381,tr("panel.phys"),"0.0085 × ATK² − DEF × A − (DEF − S) × B",params+"    •    "+tr("panel.std"),gold)
            let mult=spell ? " × 1.2":""
            block(251,tr("panel.mag"),"MATK² × (0.0075–0.008) − "+statText(p.magicReduction),tr("panel.reduce")+" (MDEF/4 + STR/28 + DEX/24 + LUK/20)"+mult,blue)
            let taken=max(1,Int(floor(p.incoming(Double(foe.physical),level:lv,spell:false,roll:0)*b.protection)))
            block(121,name+"   •   ATK \(foe.physical)",tr("panel.taken",taken),tr("panel.guard",statText(b.protection)),0x7dfcd0)
        }
    }
}
