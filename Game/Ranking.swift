import Foundation

enum PvPResult:Int {case win=10,loss=2,draw=5}
struct PvPRecord:Codable,Equatable {
    var wins=0,losses=0,draws=0
    var valid:Bool {[wins,losses,draws].allSatisfy{(0...999_999_999).contains($0)}}
    var games:Int {wins+losses+draws}
    var points:Int {wins*PvPResult.win.rawValue+losses*PvPResult.loss.rawValue+draws*PvPResult.draw.rawValue}
    func rate(_ n:Int)->String {games==0 ? "—":String(format:"%.1f%%",Double(n)*100/Double(games))}
    mutating func add(_ result:PvPResult) {
        switch result {
        case .win:wins=min(wins+1,999_999_999)
        case .loss:losses=min(losses+1,999_999_999)
        case .draw:draws=min(draws+1,999_999_999)
        }
    }
}

// The ranking API returns final numbers and six worn slots. No Profile decoding here.
struct RankedStats:Decodable {
    let str,dex,int,luk,hp,mp,accuracy,avoid,low,high,ap,bonus:Int
    let atk,magic,defense,mdef,speed,crit,criticalDamage:Double
}
struct ClassRates:Decodable {
    let job:Int,win:Double?,loss:Double?
    var valid:Bool {
        guard Job.all.indices.contains(job) else {return false}
        if let win,let loss {return (0...100).contains(win) && (0...100).contains(loss) && win+loss<=100.11}
        return win==nil && loss==nil
    }
}
struct RankAppearance:Decodable {
    let hair:Int,tone:Int,costume:[Int?]
    var classOutfit:Int?=nil
    var pet:PetKind?=nil,petStars:Int?=nil
    var look:Appearance {Appearance(hair:hair,tone:tone)}
    var outfit:Wardrobe {Wardrobe(owned:Set(costume.compactMap{$0}),wearing:costume,classOutfit:classOutfit)}
    var valid:Bool {look.valid && costume.count==3 && outfit.valid}
}
struct RankedHero:Decodable {
    let name:String,job:Int,level:Int,jobLevel:Int,maxLevel:Int
    let appearance:RankAppearance,others:[ClassRates]
    let unlockedClass:Int?
    var fame:Int?=nil
    var worldDamage:Int?=nil,worldJob:Int?=nil
    private var tier:Int {unlockedClass ?? Skill.legacyClass(level)}
    var model:Profile {
        var hero=Profile(job:job)
        hero.nickname=name;hero.level=level;hero.unlockedClass=tier;hero.mastery.level=jobLevel
        if let kind=appearance.pet,let stars=appearance.petStars,(0...6).contains(stars) {
            hero.kennel.counts[kind.rawValue]=stars+1;hero.kennel.active=kind
        }
        hero.worn=worn;hero.appearance=appearance.look;hero.looks=appearance.outfit
        return hero
    }
    let pvp:PvPRecord,stats:RankedStats,worn:[Gear]
    var shiningWeapon:Gear? {worn.first{$0.slot==0 && $0.weaponGlow != nil}}
    var valid:Bool {
        Job.all.indices.contains(job) && (1...100).contains(level) && (1...120).contains(jobLevel) &&
        (0...Skill.tierLimit(level)).contains(tier) && (level...100).contains(maxLevel) && appearance.valid && others.count<=3 &&
        Set(others.map(\.job)+[job]).count==others.count+1 && others.allSatisfy(\.valid) &&
        (fame ?? 0)>=0 && pvp.valid && name.utf8.count<=128 && worn.count<=6 && Set(worn.map(\.slot)).count==worn.count &&
        worn.allSatisfy{Gear.colors.indices.contains($0.rarity) && Species.bosses.contains($0.bossID ?? 25) && $0.validUpgrade}
    }
    var title:String {Skill.classes[job][tier]}
}
struct RankPage:Decodable {
    static let size=6
    let total:Int,heroes:[RankedHero]
    var valid:Bool {(0...600_000_000).contains(total) && heroes.count<=Self.size && heroes.allSatisfy(\.valid)}
}
enum RankingOrder:String,CaseIterable {case level,wins,fame,worldBoss}
enum RankAction:Equatable {case sort(RankingOrder),refresh,page(Int),view(Int)}
struct RankingMenu {
    var order=RankingOrder.level,page=0,focus:Int?
    var request:UUID?
    var results:RankPage?
}

extension Game {
    func refreshRanks() {
        ranking.results=nil;ranking.focus=nil
        guard let fetchRanking else {return}
        let id=UUID()
        ranking.request=id
        fetchRanking(ranking.order.rawValue,ranking.page){[weak self] result in
            guard let self,self.ranking.request==id else {return}
            self.ranking.request=nil
            guard let result,result.valid else {return}
            if result.heroes.isEmpty,self.ranking.page>0 {
                self.ranking.page=0;self.refreshRanks();return
            }
            self.ranking.results=result
        }
    }
    func rankingAction(_ action:RankAction) {
        guard b.screen == .ranking,ranking.focus==nil else {return}
        switch action {
        case .view(let i):
            guard let data=ranking.results,data.heroes.indices.contains(i) else {return}
            ranking.focus=i;clear();return
        case .sort(let order):
            guard ranking.order != order else {return}
            ranking.order=order;ranking.page=0
        case .page(let i):
            guard let data=ranking.results,i>=0,i<=(data.total-1)/RankPage.size else {return}
            ranking.page=i
        case .refresh:guard ranking.request==nil else {return}
        }
        clear();refreshRanks();b.play(.tap)
    }
    func pvpSummary(_ r:PvPRecord,_ x:Double,_ y:Double,_ width:Double) {
        box(x,y,width,54,14,0x314768,0x16223e,0x6188b3)
        let th=language == .th
        let count=th ? "ชนะ \(r.wins)    แพ้ \(r.losses)    เสมอ \(r.draws)":"W \(r.wins)    L \(r.losses)    D \(r.draws)"
        label("PvP  \(r.points.formatted())    •    "+count,x,y+11,16,gold,false,width-20)
        let rates=th ? "อัตราชนะ "+r.rate(r.wins)+"     อัตราแพ้ "+r.rate(r.losses):"Win "+r.rate(r.wins)+"     Loss "+r.rate(r.losses)
        label(rates,x,y-11,15,white,false,width-20)
    }
    func rankingMenu() {
        let th=language == .th
        if let i=ranking.focus,let data=ranking.results,data.heroes.indices.contains(i) {
            rankDetail(data.heroes[i],i+1+ranking.page*RankPage.size);return
        }
        let fame=ranking.order == .fame
        let world=ranking.order == .worldBoss
        let subtitle=world ? (th ? "ดาเมจสูงสุดใน 1 รอบ • Astra Number Nine Pro":"Best single run • Astra Number Nine Pro") : fame ? (th ? "ถูกยืมเข้า Duo แต่ละครั้ง รับชื่อเสียง +1":"Earn 1 fame each time someone borrows you for Duo"):
            (th ? "อันดับผู้เล่น  •  สถิติจากอาชีพที่มีอัตราชนะสูงสุด":"Player rankings  •  Best win rate per account")
        frame("Ranking",subtitle)
        orb(.rank(.refresh),"arrow.clockwise",mid+346,519,47,blue,enabled:ranking.request==nil && fetchRanking != nil)
        var tabs=th ? ["เลเวลสูงสุด","อัตราชนะสูงสุด","ชื่อเสียง"]:["Highest level","Highest win rate","Fame"]
        tabs.append("World Boss")
        for (i,order) in RankingOrder.allCases.enumerated() {
            let x=mid+(Double(i)-1.5)*222
            pill(.rank(.sort(order)),tabs[i],x,441,210,order==ranking.order,true,46)
            if order == .fame {symbol("heart.fill",x-(th ? 67:53),441,23,fame ? 0xc8375e:0xff7f9e)}
        }
        guard let data=ranking.results,!data.heroes.isEmpty else {
            symbol("trophy.fill",mid,323,64,gold)
            let message:String
            if fetchRanking==nil {message=th ? "เข้าสู่ระบบเพื่อดูอันดับตัวละคร":"Sign in to view the rankings"}
            else if ranking.request != nil {message=th ? "กำลังโหลดอันดับ…":"Loading rankings…"}
            else if ranking.results==nil {
                message=th ? "โหลดอันดับไม่สำเร็จ":"Could not load rankings"
                pill(.rank(.refresh),th ? "ลองอีกครั้ง":"Retry",mid,183,224,true)
            } else {message=th ? "ยังไม่มีตัวละครในเซิร์ฟเวอร์":"No heroes yet"}
            label(message,mid,247,24,pale,false,760)
            return
        }
        let columns:[Double]=[-403,-266,-94,26,159,288,367]
        let headers=th ? ["อันดับ","ชื่อผู้เล่น","Lv. สูงสุด","แต้ม PvP","ชนะ / แพ้ / เสมอ","ชนะ %","แพ้ %"]:["Rank","Player","Max Lv.","PvP pts","W / L / D","Win %","Loss %"]
        if fame || world {
            var headings=th ? ["อันดับ","ชื่อผู้เล่น","อาชีพ","Lv. สูงสุด","ชื่อเสียง"]:["Rank","Player","Class","Max Lv.","Fame"]
            if world {headings[4]=th ? "ดาเมจสูงสุด":"Best damage"}
            for (i,x) in [-403.0,-241,-37,128,300].enumerated() {
                label(headings[i],mid+x,392,16,i==4 ? 0xffa9c0:blue,false,150)
            }
        } else {
            for i in headers.indices {label(headers[i],mid+columns[i],392,16,i==(ranking.order == .wins ? 5:2) ? gold:blue,false,135)}
        }
        for (i,h) in data.heroes.enumerated() {
            let y=349-Double(i)*46,r=h.pvp,n=ranking.page*RankPage.size+i+1
            let medal=[gold,0xc5def4,0xffac7f]
            let tint=n<=3 ? medal[n-1]:pale
            box(mid,y,874,42,11,n==1 ? 0x524258:0x2c4165,0x192746,n<=3 ? tint:0x405680)
            if fame || world {
                let job=world ? max(0,min(3,h.worldJob ?? h.job)):h.job
                label(String(n),mid-403,y,17,tint,false,54)
                if let weapon=h.shiningWeapon {picture(weapon,mid-338,y,27,job:h.job)}
                label(h.name,mid-241,y,19,Job.all[h.job].hue,false,162)
                label(th ? Job.all[job].title:["Blade","Mage","Archer","Assassin"][job],mid-37,y,17,white,false,151)
                label(String(h.maxLevel),mid+128,y,17,white,false,96)
                if world {
                    label((h.worldDamage ?? 0).formatted(),mid+300,y,19,gold,true,181)
                } else {
                    symbol("heart.fill",mid+243,y,21,0xff698e)
                    label((h.fame ?? 0).formatted(),mid+313,y,19,0xffc2d3,true,112)
                }
            } else {
                let values=["\(n)",h.name,"\(h.maxLevel)",r.points.formatted(),"\(r.wins) / \(r.losses) / \(r.draws)",r.rate(r.wins),r.rate(r.losses)]
                for j in columns.indices {
                    let color=j==0 ? tint:j==1 ? Job.all[h.job].hue:j==5 ? 0x8bf6cd:j==6 ? 0xffb5bd:white
                    if j==1,let weapon=h.shiningWeapon {
                        // Use the represented class's equipped item, even when viewing a different job.
                        picture(weapon,mid+columns[j]-77,y,27,job:h.job)
                        label(values[j],mid+columns[j]+22,y,19,color,false,140)
                    } else {
                        label(values[j],mid+columns[j],y,j==1 ? 19:17,color,false,[54,190,108,100,148,77,77][j])
                    }
                }
            }
            symbol("chevron.right",mid+414,y,17,blue)
            button(.rank(.view(i)),mid,y,874,44)
        }
        let pages=(data.total+RankPage.size-1)/RankPage.size
        orb(.rank(.page(ranking.page-1)),"chevron.left",mid-403,71,44,ranking.page>0 ? white:pale,enabled:ranking.page>0)
        orb(.rank(.page(ranking.page+1)),"chevron.right",mid+403,71,44,ranking.page+1<pages ? white:pale,enabled:ranking.page+1<pages)
        let hint=th ? "แตะชื่อเพื่อดูอุปกรณ์และสเตตัส":"Tap a hero for gear and stats"
        label("\(ranking.page+1) / \(pages)     •     "+hint,mid,71,17,pale,false,704)
    }

    private func rankedAvatar(_ h:RankedHero,_ x:Double) {
        let th=language == .th,color=Job.all[h.job].hue,t=p.reduced ? 0:b.clock
        box(x,326,258,270,19,0x3b426a,0x161832,0x677fa7)
        let caption=b.screen == .visitor ? (th ? "นักผจญภัยในแคมป์":"Camp visitor"):h.pvp.games==0 ? (th ? "เลเวลสูงสุด":"Highest level"):(th ? "อัตราชนะสูงสุด":"Best win rate")
        if b.screen == .ranking,let fame=h.fame {
            symbol("heart.fill",x-87,441,18,0xff759a)
            label((th ? "ชื่อเสียง ":"Fame ")+fame.formatted(),x+9,441,16,0xffbfd2,true,167)
        } else {label(caption,x,441,16,gold,false,224)}
        if b.screen == .ranking {
            label("World Boss  •  "+(h.worldDamage ?? 0).formatted(),x,418,15,gold,true,226)
        }
        let lit=h.shiningWeapon != nil
        light("haze",color,x,345,220,lit ? 0.19:0.4)
        light("sigil",color,x,341,166,lit ? 0.20:0.41,t*0.18)
        light("ring",color,x,269,188,lit ? 0.42:0.86,0,0.22)
        var hero=h.model
        hero.reduced=p.reduced
        let blink=t.truncatingRemainder(dividingBy:4.1)
        let motion=HeroMotion(idleTime:t,blinkEyes:blink>3.84 && blink<3.97)
        let height=hero.looks.wearing[1]==nil ? 131.0:116.0
        avatar(hero,x-(h.job==0 ? 11:0),269,height,1,1,motion,showcase:lit)
        label(h.title,x,237,21,white,true,238)
        label("Lv. \(h.level)    •    Job \(h.jobLevel)",x,211,16,color,false,230)
        if b.screen == .visitor {visitorButtons(x);return}
        let left=x-70,win=x+26,loss=x+91
        box(x,115,258,132,15,0x273954,0x121d37,0x495e87)
        label(th ? "อาชีพอื่น":"Other classes",left,162,15,gold,false,109)
        label(th ? "ชนะ":"Win",win,162,15,0x8bf6cd)
        label(th ? "แพ้":"Loss",loss,162,15,0xffb5bd)
        func rate(_ n:Double?)->String {n.map{String(format:"%.1f%%",$0)} ?? "—"}
        let jobs=Job.all.indices.filter{$0 != h.job}
        for (index,job) in jobs.enumerated() {
            let y=132-Double(index)*31
            let other=h.others.first{$0.job==job}
            fill(x,y+16,236,1,0x597399,0.43)
            let title=th ? Job.all[job].title:["Blade","Mage","Archer","Assassin"][job]
            label(title,left,y,15,Job.all[job].hue,false,104)
            label(rate(other?.win),win,y,15,white,false,62)
            label(rate(other?.loss),loss,y,15,white,false,62)
        }
    }

    func rankDetail(_ h:RankedHero,_ rank:Int) {
        let s=h.stats,th=language == .th,left=mid-26,right=mid+286
        let header=th ? "รายละเอียดผู้เล่น":"Player profile"
        frame(header,rank==0 ? "":"#\(rank)     \(h.name)")
        if rank==0 {label(h.name,mid-45,517,22,white,true,338)}
        rankedAvatar(h,mid-312)
        label(th ? "อุปกรณ์สวมใส่":"Equipped gear",left,448,20,gold)
        for slot in 0..<6 {
            let y=400-Double(slot)*63
            let gear=h.worn.first{$0.slot==slot}
            box(left,y,292,59,12,0x293c60,0x182442,gear?.frameColor ?? 0x465478)
            let key=th ? Gear.slots[slot]:["Weapon","Head","Armor","Gloves","Boots","Ring"][slot]
            guard let g=gear else {label(key+"    —",left,y,17,pale);continue}
            picture(g,left-115,y,41,job:h.job)
            let text=g.name(for:h.job)+"   +\(g.plus)    Lv. \(g.level)"
            label(text,left+23,y+16,15,g.color,false,224)
            let base=g.detailRows.map{$0.name+" "+statText($0.total)}.joined(separator:"   ")
            let options=g.options.map(\.caption).joined(separator:"  ")
            label(base,left+23,y+(options.isEmpty ? -8:0),14,white,false,224)
            if !options.isEmpty {label(options,left+23,y-17,13,0x96efdb,false,224)}
        }
        pvpSummary(h.pvp,right,434,312)
        let values:[(String,String)]=[
            ("HP",s.hp.formatted()),("MP",s.mp.formatted()),
            ("STR","\(s.str)"),("DEX","\(s.dex)"),("INT","\(s.int)"),("LUK","\(s.luk)"),
            ("ATK",statText(s.atk)),("MAG",statText(s.magic)),("DEF",statText(s.defense)),("MDEF",statText(s.mdef)),
            ("CRIT",statText(s.crit)+"%"),("C.DMG",statText(s.criticalDamage)+"%"),
            ("ACC","\(s.accuracy)"),("AVOID","\(s.avoid)"),("SPD",statText(s.speed)),("AP","\(s.ap) / \((h.level-1)*5)")
        ]
        for (i,row) in values.enumerated() {
            let x=right+(i%2==0 ? -80:80),y=382-Double(i/2)*37
            box(x,y,151,33,9,0x293d5e,0x192845)
            label(row.0,x-42,y,14,blue,false,60)
            label(row.1,x+32,y,16,white,false,78)
        }
        label(tr("stats.range")+"  \(s.low)–\(s.high)",right,86,16,gold,false,306)
        label(tr("hunt.title")+"  +\(s.bonus)%",right,62,15,0x8bf6cd,false,306)
    }
}
