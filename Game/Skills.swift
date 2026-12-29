import Foundation

struct Mastery:Codable {
    var level=1, xp=0
    var ranks=[1]+Array(repeating:0,count:11)
    static let slotCount=5
    var slots=[0,-1,-1,-1,-1]
    init() {}
    init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        level=try c.decode(Int.self,forKey:.level)
        xp=try c.decode(Int.self,forKey:.xp)
        ranks=try c.decode([Int].self,forKey:.ranks)
        slots=try c.decode([Int].self,forKey:.slots)
        // Keep all four legacy bindings, even a full loadout with no basic.
        if slots.count==4 {slots.append(slots.contains(0) ? -1:0)}
    }
    var points:Int {level-ranks.reduce(0,+)}
    var need:Int {level==120 ? 0:Experience.job[level]}
    @discardableResult mutating func gain(_ amount:Int)->Bool {
        let old=level
        xp+=amount
        while level<120 && xp>=need {xp-=need;level+=1}
        if level==120 {xp=0}
        return level>old
    }
    func valid(_ base:Int,legacy:Bool=false)->Bool {
        guard (1...120).contains(level), xp>=0, xp<max(1,legacy && level<120 ? LegacyExperience.job[level]:need),
              ranks.count==12, ranks[0]>0, slots.count==Self.slotCount, slots.contains(0),
              ranks.allSatisfy({(0...10).contains($0)}),points>=0 else {return false}
        for id in ranks.indices where ranks[id]>0 && base<Skill.gates[id/3] {return false}
        let active=slots.filter{$0 != -1}
        return Set(active).count==active.count && active.allSatisfy {
            Skill.card($0) || (ranks.indices.contains($0) && ranks[$0]>0 && Skill.active($0))
        }
    }
    mutating func learn(_ id:Int,base:Int) {
        guard ranks.indices.contains(id),base>=Skill.gates[id/3],points>0,ranks[id]<10 else{return}
        ranks[id]+=1
        if ranks[id]==1 && Skill.active(id),let empty=slots.firstIndex(of:-1) {slots[empty]=id}
    }
    // Drag-equivalent swap for bound skills. An unbound skill may displace
    // Basic only if there is a spare slot to keep Basic on the HUD.
    func canAssign(_ id:Int,slot:Int,teleportRank:Int=0,seekerRank:Int=0)->Bool {
        guard slots.indices.contains(slot),Skill.active(id) else {return false}
        guard id==Skill.seeker ? seekerRank>0:id==Skill.teleport ? teleportRank>0:(ranks.indices.contains(id) && ranks[id]>0) else {return false}
        return slots[slot] != 0 || slots.contains(id) || slots.contains(-1)
    }
    mutating func assign(_ id:Int,slot:Int,teleportRank:Int=0,seekerRank:Int=0) {
        guard canAssign(id,slot:slot,teleportRank:teleportRank,seekerRank:seekerRank) else {return}
        if let old=slots.firstIndex(of:id) {slots.swapAt(old,slot)}
        else {
            if slots[slot]==0,let spare=slots.firstIndex(of:-1) {slots[spare]=0}
            slots[slot]=id
        }
    }
    mutating func reset() {ranks=Mastery().ranks;slots=Mastery().slots}
}

struct Skill {
    static let teleport=12,seeker=13
    static let cardSkills=[teleport,seeker]
    static func card(_ id:Int)->Bool {id==teleport || id==seeker}
    static func seekerDelay(_ stars:Int)->Double {Double(31-stars.clamped(1,5))}
    static let seekerHeight=74.0
    static let travelFraction=0.70
    static func teleportDelay(_ stars:Int)->Double {7-Double(stars.clamped(1,5)-1)*0.5}
    static let gates=[1,20,45,80]
    // Only saves from before Engineer trials infer an earned class from level.
    static func legacyClass(_ level:Int)->Int {level>=100 ? 3:level>=70 ? 2:level>=30 ? 1:0}
    static func tierLimit(_ level:Int)->Int {gates.lastIndex(where:{$0<=level}) ?? 0}
    static let classes=[
        ["Novice Blade","Advanced Blade","Master Blade","Supreme Blade"],
        ["Novice Staff","Magician Staff","Magician Master","Supreme Wizard"],
        ["Novice Hunter","Advanced Hunter","Master Hunter","Supreme Hunter"],
        ["Novice Assassin","Advanced Assassin","Master Assassin","Supreme Assassin"]
    ]
    static func active(_ id:Int)->Bool { (0...seeker).contains(id) && ![4,5,8,11].contains(id) }
    let job,id,rank:Int
    var active:Bool {Self.active(id)}
    static let tempestProtection=5.0, maxOathProtection=20.0
    var oathProtection:Double {
        guard job==0,id==10,rank>0 else {return 0}
        return rank<=5 ? 10:Self.maxOathProtection
    }
    static let vanishOpacity=0.70
    private var vanish:Bool {job==3 && id==2}
    var buff:Bool {[3,7,10].contains(id) || vanish}
    var auto:Bool {id==8 || id==11}
    var type:String {id==Self.seeker ? "Card • Reveal":id==Self.teleport ? "Card • Movement":auto ? "Passive • Auto Spell":!active ? "Passive":buff ? "Active • Buff":"Active • ATK"}
    var mp:Int {Self.card(id) ? 0:[0,3,6,6,0,0,24,23,0,36,29,0][id]}
    var reduction=0.0
    private var baseCooldown:Double {
        if buff {return vanish ? 15:60}
        switch id {
        case 1:return 2.6
        case 2:return 5.8
        case 6:return 7.5
        case 9:return 13
        case Self.teleport:return Self.teleportDelay(rank)
        default:return 0
        }
    }
    var cooldown:Double {id==Self.seeker ? Self.seekerDelay(rank):max(0,baseCooldown-reduction)}
    var duration:Double {
        guard buff else {return 0}
        // Rank one gets the full base duration. Each upgrade keeps its old increment.
        let upgrades=Double(max(0,rank-1))
        return vanish ? 10+0.15*upgrades:120+0.32*upgrades
    }
    var name:String { id==Self.seeker ? "Seeker":id==Self.teleport ? "Teleport":Self.names[job][id] }
    var color:Int { id==Self.seeker ? 0xffbd64:id==Self.teleport ? 0x68ffef:[0xffb36a,0x69d9fa,0xd293ff,0xffcc70][id/3] }
    var icon:Int {id==Self.seeker ? 49:id==Self.teleport ? 48:job*12+id}
    var spell:Int? {
        switch id {
        case 3:return job*5
        case 6:return job*5+1
        case 7:return job*5+2
        case 9:return job*5+3
        case 10:return job*5+4
        default:return nil
        }
    }
    // The field uses an animation index separate from the hotbar ID.
    var strikeID:Int {id==0 ? -1:id==1 ? job*3:id==2 ? job*3+1:id==6 ? job*3+2:12+job}
    var swingTime:Double {id==0 ? min(0.40,Job.all[job].delay-0.01):strikeID==9 ? 0.36:0.34}
    func bowAim(_ dx:Double,_ dy:Double)->Double {
        guard job==2,id==1 || id==2 else {return 0}
        return atan2(dy-5,max(1,abs(dx))).clamped(-0.45,0.54)
    }
    func contactTime(_ phase:Int=0)->Double {
        if strikeID==9 {return swingTime*(AttackStyle.contact+Double(phase))*0.5}
        return swingTime*AttackStyle.contact
    }
    var projectile:Bool {(job==1 || job==2) && (id==0 || id==1 || (id==2 && job==2))}
    var meteor:Bool {job==1 && id==6}
    var wormhole:Bool {job==1 && id==9}
    var impactCount:Int {id==6 ? 3:id==9 ? [1,3,1,4][job]:1}
    var impactInterval:Double {id==6 ? 0.20:wormhole ? 0.22:0.065}
    var spellImpact:Double {meteor ? 0.60:0.32}
    var masterMultiplier:Double {[9.6,6.3,7.8,14.4][job]*(1+0.065*Double(rank-1))}
    var multiplier:Double {
        if Self.card(id) {return 0}
        if id==6 || id==9 {return masterMultiplier*(id==9 ? 2:1)}
        let factor=[1.0,2.25,3.2,0,0,0,0,0,0.54,0,0,0.86][id]
        return factor*(job==3 && active && id>0 ? 1.85:1)*(1+Double(rank-1)*(id==0 ? 0.024:0.065))
    }
    var text:String {
        if id==Self.seeker {return "เปิดเผยเฉพาะ Vanish ด้านหน้าในแนวราบ"}
        if id==Self.teleport {return "วาร์ปไปข้างหน้า 70% ของความกว้างจอ"}
        let note=Self.notes[job][id]
        return oathProtection>0 ? note+" • อมตะ \(Int(oathProtection)) วิ":note
    }
    var detail:String {
        if id==Self.seeker {return String(format:"Daruma-Q  •  0 MP  •  รอ %g วิ",cooldown)}
        if id==Self.teleport {return String(format:"Takomaru  •  0 MP  •  รอ %g วิ",cooldown)}
        if id==6 || id==9 {
            return String(format:"%d HIT รวม %g%% ATK  •  %d MP  •  รอ %g วิ",impactCount,multiplier*100,mp,cooldown)
        }
        if auto {return "ทุก \(id==8 ? 5:9) ครั้งที่โจมตีถูก • \(Int((multiplier*100).rounded()))% ATK"}
        if buff {return String(format:(oathProtection>0 ? "ฟื้น HP ":"")+"นาน %g วิ   •   %d MP   •   รอ %g วิ",duration,mp,cooldown)}
        if !active {return "\(id==4 ? "พลังเสริม":"ความเชี่ยวชาญ")   +\(rank*(id==4 ? [2,3,2,1][job]:[2,2,1,2][job]))%"}
        return String(format:"%.0f%% ATK   •   %d MP   •   รอ %g วิ",multiplier*100,mp,cooldown)
    }
    static let names=[
        ["Blade Rhythm","Flare Cut","Sunbreak","Iron Oath","Titan Heart","Steel Skin","Crimson Tempest","Solar Guard","Ember Echo","Crown Splitter","Phoenix Oath","Royal Reprisal"],
        ["Astral Pulse","Nova Bolt","Event Horizon","Moon Well","Star Vessel","Arcane Study","Meteor Storm","Nebula Ward","Falling Star","Astral Collapse","Astral Crown","Binary Nova"],
        ["Windshot","Triple Leaf","Wild Roots","Hawk Eye","High Tension","Deadeye","Gale Barrage","Swift Step","Tailwind","Sky Piercer","Storm Oath","Moon Volley"],
        ["Twin Fang","Rift Slash","Vanish","Night Focus","Keen Edge","Venom Lore","Shadow Sweep","Mist Walker","Shade Bite","Silent Requiem","Blood Moon","Last Whisper"]
    ]
    static let notes=[
        ["ฟาดหรือแทงเป้าหมายด้านหน้าระดับเดียวกัน","ฟันเพลิงใส่เป้าหมายตรงหน้า","ทุบศัตรูระยะใกล้ ฟื้น 5% HP","ลดความเสียหายที่รับ 24%","เพิ่ม HP สูงสุด","เพิ่มพลังป้องกัน","ปาคลื่นดาบถึงขอบจอ 3 ครั้ง แล้วอมตะ \(Int(tempestProtection)) วิ","เพิ่ม ATK 20% และลดดาเมจ 10%","เปลวไฟซ้ำเป้าหมายเดิม","ฟันทุกชั้นข้างหน้า 50% จอ ฟื้น HP 8% ครั้งเดียว","ฟื้น HP 2% ต่อวินาที","ดาบแสงซ้ำพร้อมฟื้น 1% HP"],
        ["ดาวเวทกระจายแนวราบด้านหน้า","ระเบิดดาวกลางกลุ่มศัตรู","ดึงศัตรูเข้าศูนย์กลาง 4 จังหวะ","ฟื้น MP 18.4 ต่อวินาทีขณะบัฟทำงาน","เพิ่ม MP สูงสุด","เพิ่มพลังเวท","อุกกาบาตยักษ์ลูกเดียวถล่มทั้งจอ 3 ครั้ง","ลดความเสียหายที่รับ 30%","ดาวตกใส่ศัตรูใกล้จุดปะทะ","รูหนอนปล่อยแสงใส่ศัตรูทั้งจอ 3 ครั้ง","เพิ่มพลังเวท 32%","โนวาระเบิดรอบเป้าหมาย"],
        ["ยิงศรแนวราบด้านหน้า","ยิงสามดอกซ้อนใส่จุดเดียว","ตรึงศัตรูในวงเล็ก 2 วินาที","เพิ่มโอกาสคริติคอล 16%","เพิ่มพลังโจมตี","เพิ่มโอกาสคริติคอล","ยิงศรกระจายเป็นสามเหลี่ยมด้านหน้า 3 ครั้ง","เพิ่มความเร็วเคลื่อนที่ 25%","ศรลมซ้ำจุดปะทะ","ยิงศรแสงโจมตีศัตรูทุกตัวบนจอ","เพิ่ม ATK 30%","ฝนศรในวงเล็ก"],
        ["ฟันสลับมือใส่เป้าหมายด้านหน้าระดับเดียวกัน","ฟันสองครั้งต่อเนื่องระยะประชิด","ซ่อนตัวจนกว่าจะโจมตีหรือถูกโจมตีโดน","เพิ่มโอกาสคริติคอล 15%","เพิ่มโอกาสคริติคอล","เพิ่มพลังโจมตี","ปาดเงาแนวราบถึงขอบจอ 3 ครั้ง","เพิ่มความเร็วเคลื่อนที่ 30%","เงามีดฟันเป้าหมายซ้ำ","เฉือนทุกชั้นข้างหน้า 50% จอ 4 ครั้ง","ATK +22% ดูดเลือด 4% สูงสุด 0.5% HP ต่อครั้ง","มีดเงาสายฟ้าปิดท้าย"]
    ]
}

extension Profile {
    var classIndex:Int {unlockedClass ?? Skill.legacyClass(level)}
    var trainingLevel:Int {Skill.gates[classIndex]}
    var classTitle:String {Skill.classes[job][classIndex]}
    var teleportRank:Int {cardBook?.rank(MonsterCard.takomaru) ?? 0}
    var seekerRank:Int {cardBook?.rank(MonsterCard.daruma) ?? 0}
    func skillRank(_ id:Int)->Int {
        if id==Skill.seeker {return seekerRank}
        if id==Skill.teleport {return teleportRank}
        return mastery.ranks.indices.contains(id) ? mastery.ranks[id]:0
    }
    func skill(_ id:Int)->Skill {
        Skill(job:job,id:id,rank:Skill.card(id) ? skillRank(id):max(1,skillRank(id)),
              reduction:MonsterCard.reduction(bossRank(27)))
    }
    mutating func bindSkill(_ id:Int,to slot:Int) {
        mastery.assign(id,slot:slot,teleportRank:teleportRank,seekerRank:seekerRank)
    }
    func passive(_ id:Int)->Double {Double(mastery.ranks[id])*0.01}
}
