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
struct RankedHero:Decodable {
    let name:String,job:Int,level:Int,jobLevel:Int
    let pvp:PvPRecord,stats:RankedStats,worn:[Gear]
    var valid:Bool {
        Job.all.indices.contains(job) && (1...100).contains(level) && (1...120).contains(jobLevel) &&
        pvp.valid && name.utf8.count<=128 && worn.count<=6 && Set(worn.map(\.slot)).count==worn.count &&
        worn.allSatisfy{Gear.colors.indices.contains($0.rarity) && (25...28).contains($0.bossID ?? 25) && $0.validUpgrade}
    }
    var title:String {Skill.classes[job][level>=100 ? 3:level>=70 ? 2:level>=30 ? 1:0]}
}
struct RankPage:Decodable {
    static let size=6
    let total:Int,heroes:[RankedHero]
    var valid:Bool {(0...600_000_000).contains(total) && heroes.count<=Self.size && heroes.allSatisfy(\.valid)}
}
enum RankAction:Equatable {case sort(Bool),refresh,page(Int),view(Int)}
struct RankingMenu {
    var wins=false,page=0,focus:Int?
    var request:UUID?
    var results:RankPage?
}

extension Game {
    func refreshRanks() {
        ranking.results=nil;ranking.focus=nil
        guard let fetchRanking else {return}
        let id=UUID()
        ranking.request=id
        fetchRanking(ranking.wins ? "wins":"level",ranking.page){[weak self] result in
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
        case .sort(let wins):
            guard ranking.wins != wins else {return}
            ranking.wins=wins;ranking.page=0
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
        frame("Ranking",th ? "อันดับตัวละคร  •  นับเฉพาะการดวลกับผู้เล่นจริง":"All heroes  •  Player duels only")
        orb(.rank(.refresh),"arrow.clockwise",mid+346,519,47,blue,enabled:ranking.request==nil && fetchRanking != nil)
        pill(.rank(.sort(false)),th ? "เลเวลสูงสุด":"Highest level",mid-221,441,426,!ranking.wins,true,46)
        pill(.rank(.sort(true)),th ? "อัตราชนะสูงสุด":"Highest win rate",mid+221,441,426,ranking.wins,true,46)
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
        let columns:[Double]=[-404,-290,-134,-14,111,239,358]
        let headers=th ? ["อันดับ","ชื่อตัวละคร","Lv. / Job","แต้ม PvP","ชนะ / แพ้ / เสมอ","ชนะ %","แพ้ %"]:["Rank","Hero","Lv. / Job","PvP pts","W / L / D","Win %","Loss %"]
        for i in headers.indices {label(headers[i],mid+columns[i],392,16,i==(ranking.wins ? 5:2) ? gold:blue,false,135)}
        for (i,h) in data.heroes.enumerated() {
            let y=349-Double(i)*46,r=h.pvp,n=ranking.page*RankPage.size+i+1
            let medal=[gold,0xc5def4,0xffac7f]
            let tint=n<=3 ? medal[n-1]:pale
            box(mid,y,874,42,11,n==1 ? 0x524258:0x2c4165,0x192746,n<=3 ? tint:0x405680)
            let values=["\(n)",h.name,"\(h.level) / \(h.jobLevel)",r.points.formatted(),"\(r.wins) / \(r.losses) / \(r.draws)",r.rate(r.wins),r.rate(r.losses)]
            for j in columns.indices {
                let color=j==0 ? tint:j==1 ? Job.all[h.job].hue:j==5 ? 0x8bf6cd:j==6 ? 0xffb5bd:white
                label(values[j],mid+columns[j],y,j==1 ? 19:17,color,false,[54,154,117,107,134,94,90][j])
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

    private func rankDetail(_ h:RankedHero,_ rank:Int) {
        let s=h.stats,th=language == .th,left=mid-230,right=mid+219
        frame("#\(rank)   "+h.name,h.title+"   •   Lv. \(h.level)    /    Job \(h.jobLevel)")
        label(th ? "อุปกรณ์สวมใส่":"Equipped gear",left,448,21,gold)
        for slot in 0..<6 {
            let y=400-Double(slot)*63
            let gear=h.worn.first{$0.slot==slot}
            box(left,y,419,59,12,0x293c60,0x182442,gear?.frameColor ?? 0x465478)
            let key=th ? Gear.slots[slot]:["Weapon","Head","Armor","Gloves","Boots","Ring"][slot]
            guard let g=gear else {label(key+"    —",left,y,17,pale);continue}
            picture(g,left-173,y,45,job:h.job)
            let name=g.bossID.map{Species.all[$0].name} ?? Gear.sets[g.set]
            let text=(g.starred ? "★ ":"")+name+" • "+key+"  +\(g.plus)    Lv. \(g.level)"
            label(text,left+28,y+16,16,g.color,false,342)
            let base=g.detailRows.map{$0.name+" "+statText($0.total)}.joined(separator:"   ")
            let options=g.options.map(\.caption).joined(separator:"   ")
            label(base,left+28,y+(options.isEmpty ? -8:0),14,white,false,338)
            if !options.isEmpty {label(options,left+28,y-17,13,0x96efdb,false,338)}
        }
        pvpSummary(h.pvp,right,439,436)
        let values:[(String,String)]=[
            ("HP",s.hp.formatted()),("MP",s.mp.formatted()),
            ("STR","\(s.str)"),("DEX","\(s.dex)"),("INT","\(s.int)"),("LUK","\(s.luk)"),
            ("ATK",statText(s.atk)),("MAG",statText(s.magic)),("DEF",statText(s.defense)),("MDEF",statText(s.mdef)),
            ("CRIT",statText(s.crit)+"%"),("C.DMG",statText(s.criticalDamage)+"%"),
            ("ACC","\(s.accuracy)"),("AVOID","\(s.avoid)"),("SPD",statText(s.speed)),("AP","\(s.ap) / \((h.level-1)*5)")
        ]
        for (i,row) in values.enumerated() {
            let x=right+(i%2==0 ? -111:111),y=382-Double(i/2)*38
            box(x,y,214,34,9,0x293d5e,0x192845)
            label(row.0,x-60,y,15,blue,false,75)
            label(row.1,x+39,y,17,white,false,123)
        }
        label(tr("stats.range")+"  \(s.low)–\(s.high)    •    "+tr("hunt.title")+"  +\(s.bonus)%",right,75,16,gold,false,432)
    }
}
