import Foundation

// Numerical reference only. The game retains its own names, artwork and behaviour.
// https://bbb.hidden-street.net/monster/list and /monster/boss-list
struct ClassicEnemy {
    let source:String
    let sourceLevel,hp,mp,exp,physical,magic,armor,resistance,accuracy,avoid:Int
    let speed:Int?
    init(_ slug:String,_ lv:Int,_ hp:Int,_ mp:Int,_ xp:Int,_ pa:Int,_ ma:Int,
         _ pd:Int,_ md:Int,_ speed:Int?,_ acc:Int,_ eva:Int) {
        source=slug;sourceLevel=lv;self.hp=hp;self.mp=mp;exp=xp;physical=pa;magic=ma
        armor=pd;resistance=md;self.speed=speed;accuracy=acc;avoid=eva
    }
    static func lookup(_ level:Int,boss:Bool)->Self {
        if boss,let row=bosses[level] {return row}
        return encounters[level-1]
    }
    // Encounter level is the map slot, sourceLevel records the archive level.
    // 13: exclude an event target with only 3 HP. 14/16/26/81: nearest normal.
    // lvl HP MP EXP PATK MATK WDEF MDEF speed ACC avoid
    static let encounters:[ClassicEnemy]=[
        .init("snail",1,8,0,3,22,0,0,0,-65,20,0), // 1
        .init("blue-snail",2,15,15,4,27,0,0,0,-50,20,0), // 2
        .init("tiv",3,25,0,7,22,0,0,0,-35,30,0), // 3
        .init("stump",4,40,30,8,40,0,3,10,-70,30,0), // 4
        .init("red-snail",5,45,30,8,35,0,3,10,-50,30,0), // 5
        .init("slime",6,50,35,10,42,0,5,10,-20,35,1), // 6
        .init("pig",7,75,40,15,52,0,5,20,0,40,0), // 7
        .init("orange-mushroom",8,80,45,15,52,0,0,10,0,42,1), // 8
        .init("tiguru",9,100,0,19,50,0,10,15,-30,40,1), // 9
        .init("ribbon-pig",10,120,45,20,70,0,10,30,5,40,2), // 10
        .init("yellow-eggy-popp",11,250,50,22,75,0,20,10,-15,42,8), // 11
        .init("octopus",12,200,50,24,82,0,10,40,0,40,4), // 12
        .init("octopus",12,200,50,24,82,0,10,40,0,40,4), // 13
        .init("green-mushroom",15,250,25,26,82,0,12,40,-20,45,5), // 14
        .init("green-mushroom",15,250,25,26,82,0,12,40,-20,45,5), // 15
        .init("green-mushroom",15,250,25,26,82,0,12,40,-20,45,5), // 16
        .init("axe-stump",17,300,30,30,85,0,30,10,-50,50,5), // 17
        .init("biner",18,280,30,30,85,0,30,10,-30,50,5), // 18
        .init("ghost-stump",19,330,35,33,90,0,40,15,-45,55,10), // 19
        .init("blue-mushroom",20,350,30,32,90,0,10,60,5,55,7), // 20
        .init("urban-fungus",21,350,30,37,90,0,10,60,nil,55,7), // 21
        .init("horny-mushroom",22,300,35,35,90,0,30,0,-20,55,7), // 22
        .init("wooden-mask",23,500,0,42,85,0,30,40,-30,55,10), // 23
        .init("zombie-mushroom",24,500,55,42,95,0,20,30,0,50,7), // 24
        .init("wild-boar",25,550,50,42,90,0,20,30,0,50,8), // 25
        .init("wild-boar",25,550,50,42,90,0,20,30,0,50,8), // 26
        .init("evil-eye",27,720,40,50,100,0,35,70,-10,60,10), // 27
        .init("green-trixter",28,780,0,55,105,0,75,75,0,115,12), // 28
        .init("scorpion",29,780,0,58,100,0,40,45,-15,60,10), // 29
        .init("sentinel",30,900,50,55,129,118,275,85,-20,75,12), // 30
        .init("chirppy",31,800,0,62,95,0,60,50,-60,70,10), // 31
        .init("fire-boar",32,1000,60,60,110,0,40,40,0,60,10), // 32
        .init("jr-grupin",33,1100,70,65,105,0,60,80,0,95,15), // 33
        .init("tick",34,1100,0,70,115,0,95,90,-70,90,14), // 34
        .init("jr-wraith",35,1200,80,70,110,0,90,90,0,100,17), // 35
        .init("helly",36,1350,0,77,115,9,85,105,-30,130,17), // 36
        .init("lupin",37,1500,100,77,110,125,35,40,25,100,20), // 37
        .init("king-bloctopus",38,1850,110,85,120,130,120,140,5,140,18), // 38
        .init("toy-trojan",39,1920,0,92,124,0,110,130,20,135,18), // 39
        .init("cold-eye",40,2000,50,85,130,0,80,80,5,70,15), // 40
        .init("platoon-chronos",41,2050,50,99,125,142,130,160,-15,145,22), // 41
        .init("iron-hog",42,2200,60,99,95,0,400,400,20,100,18), // 42
        .init("jr-cerebes",43,2300,20,102,132,0,290,150,0,155,25), // 43
        .init("master-robo",44,2450,0,105,140,0,210,195,-30,115,18), // 44
        .init("copper-drake",45,2700,150,105,150,0,100,100,10,70,18), // 45
        .init("master-chronos",46,2600,70,115,130,160,170,200,-10,155,24), // 46
        .init("dark-nependeath",47,2700,135,115,145,165,170,220,nil,165,15), // 47
        .init("wraith",48,2800,80,120,155,0,182,180,15,130,20), // 48
        .init("fancy-amplifier",49,3000,250,143,165,175,185,200,-20,145,23), // 49
        .init("jr-yeti",50,3700,20,135,150,0,170,180,-20,120,25), // 50
        .init("wooden-target-dummy",51,3200,40,142,170,0,200,160,-50,85,18), // 51
        .init("croco",52,3800,75,170,172,0,120,80,-30,80,20), // 52
        .init("cellion",53,4200,160,160,150,175,170,210,0,150,25), // 53
        .init("roid",54,4400,160,168,155,0,180,215,-40,150,18), // 54
        .init("stone-golem",55,4000,120,170,180,0,130,100,-70,85,15), // 55
        .init("grizzly",56,4800,150,185,165,0,180,200,-30,135,18), // 56
        .init("coolie-zombie",57,4500,110,190,165,185,165,180,0,135,25), // 57
        .init("white-fang",58,5800,100,220,195,205,200,220,0,150,25), // 58
        .init("mixed-golem",59,6000,150,210,200,0,160,220,0,100,20), // 59
        .init("red-drake",60,6000,120,220,200,220,190,220,0,150,22), // 60
        .init("buffy",61,7400,80,230,170,210,213,229,-30,130,23), // 61
        .init("wild-kargo",62,5500,100,240,210,0,180,130,30,80,20), // 62
        .init("soul-teddy",63,7600,100,245,190,220,190,215,-40,140,25), // 63
        .init("ice-drake",64,7700,130,250,210,230,200,230,0,150,25), // 64
        .init("yeti",65,11000,80,255,190,290,170,245,-50,110,24), // 65
        .init("lazy-buffy",66,9400,80,260,190,210,180,254,-30,140,26), // 66
        .init("master-soul-teddy",67,11000,100,265,210,220,210,250,-40,140,27), // 67
        .init("dark-drake",68,13000,140,265,220,250,205,250,0,170,27), // 68
        .init("cuzco",69,60000,1000,240,372,565,320,530,nil,170,40), // 69
        .init("tauromacis",70,15000,200,270,270,320,250,250,30,120,15), // 70
        .init("silver-slime",71,15100,100,346,260,320,260,263,0,170,30), // 71
        .init("cerebes",72,15200,220,295,272,315,320,265,nil,175,30), // 72
        .init("homunculus",73,15500,240,320,280,315,300,320,-35,160,28), // 73
        .init("buffoon",74,16000,120,340,290,320,340,330,-40,165,27), // 74
        .init("werewolf",75,16000,150,350,350,410,800,290,-10,165,25), // 75
        .init("dark-klock",76,18000,200,370,300,350,380,400,-40,140,27), // 76
        .init("deep-buffoon",77,19000,140,385,310,340,400,410,-40,170,28), // 77
        .init("yeti-pepe",78,20000,100,875,380,400,600,450,-20,130,30), // 78
        .init("ferocious-hoblin",79,36000,300,1000,360,400,590,590,-50,170,29), // 79
        .init("lycanthrope",80,27000,300,850,400,450,650,520,-30,140,28), // 80
        .init("lycanthrope",80,27000,300,850,400,450,650,520,-30,140,28), // 81
        .init("dark-yeti-pepe",82,29000,150,1415,410,460,700,500,-15,160,30), // 82
        .init("ghost-pirate",83,30000,160,1100,365,400,710,460,-30,150,27), // 83
        .init("prototype-lord",84,31000,170,1440,370,415,700,460,-40,155,25), // 84
        .init("death-teddy",85,32000,180,1300,375,430,700,465,-30,160,27), // 85
        .init("maverick-type-a",86,32000,180,1560,375,430,700,465,40,160,27), // 86
        .init("dual-ghost-pirate",87,35000,200,1500,385,425,775,470,-30,160,28), // 87
        .init("black-kentaurus",88,37000,200,1600,390,430,800,495,-20,170,28), // 88
        .init("master-death-teddy",89,40000,190,1720,400,450,750,480,-30,180,28), // 89
        .init("bain",90,45000,190,1800,425,465,835,505,nil,195,38), // 90
        .init("memory-monk",91,41000,195,1900,400,460,650,670,-70,190,37), // 91
        .init("bone-fish",92,48500,190,2000,420,460,840,540,-30,197,38), // 92
        .init("spirit-viking",93,50000,190,2100,430,480,830,530,-40,200,37), // 93
        .init("squid",94,46000,190,2200,430,485,830,525,-40,200,37), // 94
        .init("phantom-watch",95,53000,200,2300,450,500,835,530,-30,200,37), // 95
        .init("white-mama-monkey-2",96,49000,210,3000,445,0,830,550,-40,203,37), // 96
        .init("red-wyvern",97,53000,210,2500,450,500,830,550,-20,203,37), // 97
        .init("gigantic-spirit-viking",98,58000,220,2600,460,520,845,580,-50,205,38), // 98
        .init("grim-phantom-watch",99,60000,220,2800,465,530,850,570,-10,205,38), // 99
        .init("shark",100,56000,230,3000,490,530,850,570,-40,205,38), // 100
    ]
    // A boss shares the map's highest encounter level. Derive every
    // scaled value from that one regular enemy, never from a prior boss row.
    static let bossRewardScale=30
    static let bosses:[Int:ClassicEnemy]={
        let traits:[Int:(speed:Int,avoid:Int)]=[25:(-40,8),26:(-20,10),27:(5,27),28:(-30,30),Species.axiom:(0,38)]
        var rows=[Int:ClassicEnemy]()
        for map in 1...50 {
            let stage=Stage(map)
            guard let id=stage.boss,let trait=traits[id],let lv=stage.levels.max() else {continue}
            let mob=encounters[lv-1]
            rows[lv]=ClassicEnemy(mob.source,mob.sourceLevel,mob.hp*40,mob.mp*3,mob.exp*bossRewardScale,
                                  mob.physical*3,mob.magic*3,mob.armor*3,mob.resistance*3,
                                  trait.speed,mob.accuracy*3,trait.avoid)
        }
        return rows
    }()
}

// Growth ranges from Southperry thread 270. Only a level-up rolls the dice.
// Rebuilding old or DEBUG levels uses a reproducible midpoint, never new rolls.
struct VitalGrowth:Codable,Equatable {
    var level=1,hp=50,mp=5
    var valid:Bool {(1...100).contains(level) && (50...30000).contains(hp) && (5...30000).contains(mp)}
    mutating func advance(job:Int,intellect:Int,roll:(ClosedRange<Int>)->Int) {
        let first=job==1 ? 8:10
        if level<first {hp+=roll(12...16);mp+=roll(10...12)}
        else if job==0 {hp+=roll(24...28);mp+=roll(4...6)}
        else if job==1 {hp+=roll(10...14);mp+=roll(22...24)}
        else {hp+=roll(20...24);mp+=roll(14...16)}
        mp+=intellect/10
        level+=1
        if level==first {
            if job==0 {hp+=roll(200...250)}
            else if job==1 {mp+=roll(100...150)}
            else {hp+=roll(100...150);mp+=roll(25...50)}
        } else if level==30 {
            if job==1 {mp+=roll(450...500)}
            else {hp+=roll(300...350);if job != 0 {mp+=roll(150...200)}}
        }
        // Permanent INT can keep growing after five stars.
        mp=min(30000,mp)
    }
    static let historical:[[VitalGrowth]]=(0..<4).map { job in
        var step=VitalGrowth(),rows=[step,step]
        for n in 1..<100 {
            step.advance(job:job,intellect:job==1 ? 13+(n-1)*4:4) {($0.lowerBound+$0.upperBound)/2}
            rows.append(step)
        }
        return rows
    }
}

extension Profile {
    static let perks=["STR","DEX","INT","LUK"]
    var mainIndex:Int {[0,2,1,3][job]}
    var totalAP:Int {5*(level-1)}
    var points:Int {totalAP-attributes.reduce(0,+)}
    func gearStat(_ index:Int)->Int {
        func value(_ a:Affix?)->Int {guard let a,a.stat==index else {return 0};return a.value}
        return worn.reduce(0){total,item in
            let base=total+item.allAP
            guard let u=item.upgrade else {return base}
            return base+value(u.socket)+value(u.socket2)+value(u.star10)+value(u.star20)
        }
    }
    func stat(_ index:Int)->Int {4+(index==mainIndex ? 9:0)+attributes[index]+gearStat(index)+petAP+permanentCardAP+MonsterCard.axiomAP(bossRank(Species.axiom))}
    var str:Int {stat(0)}
    var dex:Int {stat(1)}
    var int:Int {stat(2)}
    var luk:Int {stat(3)}
    var growth:VitalGrowth {
        if let vitality, vitality.level==level {return vitality}
        return VitalGrowth.historical[job][level]
    }
    mutating func raise(_ index:Int,by amount:Int=1) {
        guard attributes.indices.contains(index),points>0,amount>0 else {return}
        attributes[index]+=min(points,amount)
    }
    // Manual choices always take priority. Account for early evasive targets.
    mutating func recommend() {
        let support=[1,3,0,1][job]
        let target=job==0 ? min(155,(level-1)*2):job==3 ? min(100,(level-1)*2):level-1
        raise(support,by:target-attributes[support])
        raise(mainIndex,by:points)
    }
    // Only spent AP counts. Apply after set/passive multipliers and the
    // legacy health cap so every main point contributes exactly 100 HP.
    static let hpPerMainAP=100
    var mainAPHealth:Int {attributes[mainIndex]*Self.hpPerMainAP}
    var maxHP:Double {
        let basic=bonus(.hp)+Double(growth.hp)+worn.reduce(0.0){$0+$1.hp}
        let base=min(30000,(basic*(maxSet>=4 ? 1.12:1)*(job==0 ? 1+2*passive(4):1)).rounded())
        return base+Double(mainAPHealth+permanentCardHP)
    }
    var maxMP:Double {
        min(30000,((Double(growth.mp)+bonus(.mana))*(job==1 ? 1+3*passive(4):1)).rounded())
    }
    var atk:Double {
        let gear=worn.reduce(0.0){$0+$1.atk}
        let stones=worn.reduce(0){$0+$1.stoneBonus(Affix.attack)}
        let mod=job==0 ? 1:1+2*passive(job==2 ? 4:5)
        let power=((bonus(.attack)+max(1,gear))*(maxSet>=2 ? 1.08:1)*mod).rounded()
        return min(1999,power*(1+Double(bestiary?.attackPercent ?? 0)/100)+Double(stones)+petPower)+((attackTime ?? 0)>0 ? Supply.boost:0)
    }
    var magic:Double {min(1999,Double(int)+atk)}
    var defense:Double {
        let armor=bonus(.armor)+worn.reduce(0.0){$0+$1.def}
        let stones=worn.reduce(0){$0+$1.stoneBonus(Affix.defense)}
        return min(1999,armor*(job==0 ? 1+2*passive(5):1)+Double(stones)+petPower)+((armorTime ?? 0)>0 ? Supply.boost:0)
    }
    var mdef:Double {min(1999,defense+Double(int))}
    var accuracy:Int {
        if job==1 {return min(999,(int/10+luk/10)*5)}
        let base=job==0 ? (8*dex+5*luk)/10:(6*dex+3*luk)/10
        return min(999,base+(level>=30 ? 20:0))
    }
    var avoid:Int {min(999,(dex+luk*2)/4)}
    var weaponMastery:Double {job==1 || level>=30 ? 0.60:0.10}
    var displayedAttack:String {String(format:"%g",(atk*100).rounded()/100)}
    func hitRate(_ target:ClassicEnemy,level targetLevel:Int)->Double {
        if target.avoid==0 {return 1}
        guard accuracy>0 else {return 0}
        let penalty=Double(target.avoid)*(25.5+Double(max(0,targetLevel-level)))/Double(accuracy)
        return (job==1 ? (12-penalty)/7:(13-penalty)/6).clamped(0,1)
    }

    // https://www.southperry.net/printthread.php?tid=1033
    // All rolls are unit intervals so tests can pin both ends independently.
    var weaponCoefficient:Double {[4.6,0,3.4,3.6][job]}
    var secondary:Int {job==0 ? dex:job==2 ? str:str+dex}
    func rawPower(_ roll:Double)->Double {
        let low=weaponMastery*0.9, scale=low+(1-low)*roll
        if job==1 {
            let m=magic
            return (pow(m*0.058,2)+m*3.3*scale+Double(int)*0.5)*0.55
        }
        let primary=weaponCoefficient*Double(stat(mainIndex))
        return (primary*scale+Double(secondary))*atk/100
    }
    var strikePower:Double {rawPower(1)}
    var basicRange:String {
        let factor=skill(0).multiplier
        return "\(Int(rawPower(0)*factor).clamped(1,199999))–\(Int(strikePower*factor).clamped(1,199999))"
    }
    func outgoing(_ target:ClassicEnemy,level enemyLevel:Int,skill:Double,critical:Bool,
                  power:Double,roll:Double,armorRoll:Double)->Double {
        let spell=job==1
        let ratio=spell ? skill:1-0.01*Double(max(0,enemyLevel-level))
        let block=Double(spell ? target.resistance:target.armor)*(0.5+0.1*armorRoll)
        let factor=(spell ? 1:skill)+(critical ? critFactor-1:0)
        return floor(((rawPower(roll)*ratio-block)*factor*power).clamped(1,199999))
    }
    // Standard PDD breakpoints from the historical community calculator.
    private static let pdd:[[(Int,Double)]]=[
        [(1,7),(5,17),(8,19)],
        [(10,54),(12,57),(15,83),(20,106),(22,109),(25,129),(30,154),(35,179),(40,203),(47,208),(50,261),(55,267),(60,305),(65,308),(70,359),(75,356),(80,382),(85,388),(90,440),(95,446),(100,494)],
        [(8,25),(10,31),(13,40),(15,49),(18,54),(20,56),(25,60),(28,64),(30,75),(33,91),(35,98),(40,99),(48,107),(50,131),(55,134),(58,142),(60,159),(65,162),(68,170),(70,184),(75,190),(78,198),(80,212),(85,218),(88,226),(90,240),(95,246),(98,254),(100,266)],
        [(10,32),(15,49),(20,65),(25,80),(30,95),(35,110),(40,125),(50,145),(55,148),(60,177),(65,180),(70,206),(75,212),(80,238),(85,244),(90,270),(95,276),(100,298)],
        [(10,42),(15,60),(20,76),(22,85),(25,100),(30,115),(32,116),(35,131),(37,132),(40,147),(50,184),(55,187),(60,220),(65,223),(70,257),(75,263),(80,291),(85,297),(90,325),(95,331)]
    ]
    var standardPDD:Double {
        Self.pdd[job+1].last(where:{$0.0<=level})?.1 ?? Self.pdd[0].last(where:{$0.0<=level})!.1
    }
    // Community reconstruction, Southperry thread 16100. Contact keeps its
    // guaranteed flinch. Only hostile attacks use this evasion check.
    func dodgeRate(level enemyLevel:Int,boss:Bool,accuracy:Int?=nil)->Double {
        // Only player accuracy is capped at 999. Use the full enemy ACC shown in the field guide.
        let acc=max(1,accuracy ?? ClassicEnemy.lookup(enemyLevel,boss:boss).accuracy)
        let effective=avoid-max(0,enemyLevel-level)/2
        let rate=Double(effective)/(Double(acc)*4.5)
        return job==3 ? rate.clamped(0.05,0.95):rate.clamped(0.02,0.80)
    }
    var magicReduction:Double {
        (mdef/4+Double(str)/28+Double(dex)/24+Double(luk)/20)*(job==1 ? 1.2:1)
    }
    func armorTerms(level enemyLevel:Int)->(a:Double,b:Double) {
        let s=Double(str),d=Double(dex),l=Double(luk),i=Double(int)
        let c=s/(job==0 ? 2800:2000)+d/(job==0 ? 3200:2800)+i/7200+l/3200
        let k=level>=enemyLevel ? 13/Double(13+level-enemyLevel):1.3
        let def=defense, standard=standardPDD,lv=Double(level)
        let b=def>=standard ? c*28/45+lv*7/13000+0.196:k*(c+lv/550+0.28)
        return (c+0.28,b)
    }
    func incoming(_ attack:Double,level enemyLevel:Int,spell:Bool,roll:Double)->Double {
        if spell {return attack*attack*(0.0075+0.0005*roll)-magicReduction}
        let terms=armorTerms(level:enemyLevel),def=defense
        return attack*attack*0.0085-def*terms.a-(def-standardPDD)*terms.b
    }
}
