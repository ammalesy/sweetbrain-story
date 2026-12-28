import Foundation

struct Job {
    let hero, title, weapon, trait: String
    let hue: Int
    let speed, reach, delay: Double
    private static let agileSpeed=330.0
    static let all: [Job] = [
        Job(hero:"Roux", title:"นักดาบเพลิง", weapon:"ดาบ", trait:"เกราะหนา • ประชิดเป้าหมายเดียว", hue:0xff7143,
            speed:315,reach:155,delay:0.4),
        Job(hero:"Lumi", title:"จอมเวทดารา", weapon:"คทา", trait:"โจมตีหมู่ • มีสกิลฟื้น MP", hue:0xd695ff,
            speed:295,reach:390,delay:0.55),
        Job(hero:"Fern", title:"นักธนูวายุ", weapon:"ธนู", trait:"ยิงไกล • เคลื่อนที่ไว", hue:0x5bf8ad,
            speed:agileSpeed,reach:580,delay:0.3),
        Job(hero:"Nyx", title:"นักฆ่าสายฟ้า", weapon:"มีดคู่", trait:"คริติคอลสูง • หลบหลีกไว", hue:0x57dfff,
            speed:agileSpeed,reach:128,delay:0.15)
    ]
}

enum Pattern: Int, CaseIterable, Codable {
    case leap, bolt, rush, quake, fan, mine, rain, wave, ring, triple, beam
    var name:String { ["กระโดดทับ","ยิงพลัง","พุ่งชน","ทุบพื้น","ยิงกระจาย","ผนึกระเบิด","ฝนดาว","คลื่นพื้นดิน","วงแหวน","ศรต่อเนื่อง","ลำแสงพิพากษา"][rawValue] }
}
struct Species {
    // Stable IDs are shared by saves, the album, drops and the server.
    static let axiom=29
    static let bosses=25..<builtIn.count
    let name: String
    let attack: String
    let style: Pattern
    let color: Int
    let size: Double
    let pace: Double
    let air: Bool
    init(_ name:String,_ attack:String,_ style:Pattern,_ color:Int,_ size:Double,_ pace:Double,_ air:Bool=false) {
        self.name=name;self.attack=attack;self.style=style;self.color=color;self.size=size;self.pace=pace;self.air=air
    }
    static var all:[Species] {MonsterIndex.current?.species ?? builtIn}
    static let builtIn = [
        Species("Mali","Taxi Pounce",.leap,0xffad45,86,69),
        Species("Benja","Emerald Dart",.bolt,0x4effbd,72,83,true),
        Species("Kati","Mango Dash",.rush,0xff964c,80,105),
        Species("Bua","Lotus Stomp",.quake,0xffaacf,99,52),
        Species("Phayu","Tiger Claw",.fan,0xff9e22,80,67),
        Species("Tuk-09","Meter Mine",.mine,0x31f8ff,84,67,true),
        Species("Neonbill","Voltage Rain",.rain,0xff45ba,82,80,true),
        Species("Khlong Jaw","Circuit Surge",.wave,0x89ff37,94,58),
        Species("Plakad-X","Prism Current",.ring,0xff61dc,91,80,true),
        Species("Nila","Shadow Relay",.triple,0x26dbff,102,128),
        Species("Koban","Fortune Rush",.rush,0xffbf4c,91,75),
        Species("Mame","Leaf Volley",.triple,0x96f341,81,102),
        Species("Takomaru","Takoyaki Hop",.leap,0xff6560,101,83),
        Species("Suisui","Canal Slam",.quake,0x8afadd,110,54),
        Species("Akane","Foxfire",.fan,0xff543a,103,77),
        Species("Daruma-Q","Pulse Roll",.wave,0xff6544,88,84),
        Species("Shiba-8","Echo Mine",.mine,0x46bdff,91,119),
        Species("Kani Core","Pincer Wheel",.ring,0xff9b32,104,45),
        Species("Raiwolf","Ion Shards",.rain,0xfb4456,120,62),
        Species("Tsuru-Z","Feather Laser",.bolt,0xff71f0,99,108,true),
        Species("Nimbus","Sun Dive",.leap,0xffda79,83,118,true),
        Species("Aureon","Halo Seal",.mine,0x78ccff,95,75),
        Species("Voltrum","Storm Fist",.rush,0xffbf29,105,116),
        Species("Yuna","Starfall",.rain,0xc99aff,100,96,true),
        Species("Selene","Lunar Coil",.ring,0x907cff,119,91),
        Species("Phaya Sawet","Ivory Tremor",.quake,0x48f1bc,212,88),
        Species("Garuda X","Plasma Plumes",.fan,0x21e5ff,215,81,true),
        Species("Oni Kagan","Fuji Eruption",.wave,0xff582f,228,68),
        Species("Rift Ryujin","Eclipse Storm",.rain,0xec50ff,238,93,true),
        Species("AXIOM-Ω","Judgement Protocol",.beam,0xff3548,338,96)
    ]
    static var cycles:[[Pattern]] {MonsterIndex.current?.cycles ?? builtInCycles}
    static let builtInCycles:[[Pattern]] = [
        [.quake,.rush,.fan,.leap], [.fan,.mine,.ring,.triple],
        [.wave,.quake,.triple,.rush], [.rain,.fan,.wave,.mine],
        [.beam,.triple,.rush,.ring,.rain]
    ]
}
struct Ledge {
    let x,y,w: Double
    func supports(_ px:Double) -> Bool { abs(px-x) <= w/2 }
}
// Follow the player until the viewport reaches the end of the stage.
enum FieldCamera {
    static func left(at x:Double,velocity:Double=0,viewWidth:Double,worldWidth:Double)->Double {
        (x-viewWidth*0.42+velocity*0.12).clamped(0,max(0,worldWidth-viewWidth))
    }
    static func follow(_ current:Double,_ target:Double,_ dt:Double)->Double {
        current+(target-current)*(1-expDecay(8*dt))
    }
}
// One-way platforms use the same jump, midair jump and drop rules in both modes.
struct PlatformMotion:Codable {
    static let impulse=835.0,riseGravity=1780.0,fallGravity=2280.0
    static func verticalStep(_ dt:Double,y:inout Double,vy:inout Double) {
        vy-=dt*(vy>0 ? riseGravity:fallGravity)
        y=min(Stage.ceiling,y+vy*dt)
        if y>=Stage.ceiling && vy>0 {vy=0}
    }
    var grounded=true,grace=0.0,buffer=0.0,jumps=1
    var descentFrom:Double?

    mutating func jump() {buffer=0.14}
    mutating func drop(from height:Double,vy:inout Double) {
        descentFrom=height
        vy = -115;grounded=false;grace=0;buffer=0
    }
    mutating func step(_ dt:Double,x:Double,y:inout Double,vy:inout Double,
                       ledges:[Ledge],skip:Double?=nil)->(jumped:Bool,landedHard:Bool) {
        if grounded {grace=0.1;jumps=1} else {grace=max(0,grace-dt)}
        let jumped=buffer>0 && (grace>0 || jumps>0)
        if jumped {
            if grace<=0 {jumps-=1}
            descentFrom=nil;buffer=0;grace=0;grounded=false;vy=Self.impulse
        }
        buffer=max(0,buffer-dt)
        let old=y
        Self.verticalStep(dt,y:&y,vy:&vy)
        grounded=false
        if vy<0 {
            var floor=0.0
            for l in ledges where l.y != skip && l.y != descentFrom && l.supports(x) && old>=l.y && y<=l.y {
                floor=max(floor,l.y)
            }
            if y<=floor {
                let hard=vy < -480
                y=floor;vy=0;grounded=true;descentFrom=nil
                return (jumped,hard)
            }
        }
        return (jumped,false)
    }
}
struct Stage {
    let id:Int
    init(_ n:Int) { precondition((1...50).contains(n));id=n }
    var zone:Int { (id-1)/10 }
    // Three destinations per chapter. IDs stay stable across saves, loot and the bestiary.
    var district:Int {min(2,((id-1)%10)/3)}
    var theme:Int {3*zone+district}
    var variant:Int {(id-1)%10-district*3}
    var backdrop:String {"vista\(theme)"}
    var path:String {"path\(theme)"}
    var area:String {Self.areas[theme]}
    var bgm:String {Self.music[theme]}
    private static let music=["bkk_new","market","mountain",
                              "bkk100year","market100year","mountain100year",
                              "tokyo","osaka","fuji",
                              "tokyo100year","osaka100year","fuji100year",
                              "Citi_Clouds","Citi_Clouds_thunder","Citi_Clouds_god"]
    static let areas=["Bangkok","Floating Market","Thai Highlands",
                      "Bangkok 2126","Canals 2126","Highlands 2126",
                      "Tokyo","Osaka","Mount Fuji",
                      "Tokyo 2126","Osaka 2126","Fuji 2126",
                      "Sky Citadel","Storm Citadel","Moon Citadel"]
    static let chapters=["ประเทศไทย","ไทย 2126","ญี่ปุ่น","ญี่ปุ่น 2126","นครลอยฟ้า"]
    var name:String { Self.names[id-1] }
    var levels: [Int] { [id*2-1,id*2] }
    var boss:Int? { id%10==0 && Species.bosses.contains(24+id/10) ? 24+id/10:nil }
    var pair:[Int] {
        let i=(id-1)%10/2
        return [zone*5+i,zone*5+(i+1)%5]
    }
    // Keep the original Moon Citadel width so existing ground loot remains reachable.
    var originalWidth:Double {boss != nil && id != 50 ? 1770:1910+Double((id*73)%6)*88+Double(zone)*50}
    var width:Double {3*originalWidth}
    static let ceiling=4.0*374
    var summit:Double {
        let route=Self.routes[(id-1)%10]
        let original=route.enumerated().map { i,h in h+(zone*17+i*id)%21-10 }
        return Double(original.max()!)*4
    }
    static let enemyLimit=40
    // The last slot stays reserved while a defeated boss is on cooldown.
    var count:Int { Self.enemyLimit-(boss == nil ? 0:1) }
    // The last map has a campaign objective instead of a forward gate.
    var hasNext:Bool {id<50}
    static let finalKillGoal=25
    // Staggered climbing routes have an overlapping landing strip at every
    // transition. No speed buff or double jump is needed to reach a summit.
    var platforms:[Ledge] {
        let route=Self.routes[(id-1)%10]
        let count=Int(width/550),peak=(id*7+3)%count
        let high=summit,steps=Int(ceil(high/158))
        var result=[Ledge]()
        for col in 0..<count {
            let center=(Double(col)+0.5)*width/Double(count)
            let pattern=route[(col+id)%route.count]
            let rows=col==peak ? steps:3+(pattern+col*5+id)%(steps-3)
            for row in 1...rows {
                let sign=(col+row+id)%2==0 ? 1.0 : -1.0
                let offset=sign*Double(72+(row*13+col*7+id)%29)
                let height=Double(row)*high/Double(steps)
                let span=Double(282+(col*31+row*17+id*11)%62)
                result.append(Ledge(x:center+offset,y:height,w:span))
            }
        }
        return result
    }
    static let routes:[[Int]] = [
        [149,258,150,225],[238,131,254,149,269],[123,213,295,174],
        [173,268,134,250,165],[266,155,228,290],[145,277,202,122,244],
        [189,130,245,172],[152,249,143,229,303],[132,250,164,260,133],[154,279,158]
    ]
    static let names = [
        "กรุงเทพฯ ริมเจ้าพระยา","บางกอกยามเช้า","สะพานพระนคร",
        "ท่าน้ำอัมพวา","ตลาดน้ำกลางคลอง","คลองเรือดอกไม้",
        "ไร่ขั้นบันได","ดอยทะเลหมอก","ทางขึ้นอินทนนท์","ยอดดอยช้างเผือก",
        "บางกอก 2126","สถานีมหานคร","เจ้าพระยานีออน",
        "ตลาดน้ำโฮโลแกรม","ท่าเรือแสงบัว","คลองพลาสมา",
        "สันเขาวงแหวน","ดอยม่านพลัง","เจดีย์เหนือเมฆ","รังครุฑจักรกล",
        "โตเกียวบานสะพรั่ง","รางรถไฟยามเช้า","หอคอยโตเกียว",
        "โอซาก้ายามเย็น","คลองโดทงโบริ","สะพานโคมแดง",
        "ทะเลสาบคาวากุจิ","เจดีย์ใต้เงาฟูจิ","ไหล่เขาซากุระ","ประตูโอนิแห่งฟูจิ",
        "โตเกียว 2126","รางรถไฟโฟตอน","หอคอยแสงแดง",
        "โอซาก้า 2126","โดทงโบรินีออน","สะพานโฮโลแกรม",
        "ฟูจิวงโคจร","ทะเลสาบม่วงคราม","โทริอิรอยแยก","ฟูจิมังกรคราส",
        "ท่าเรือเมฆา","สวนลอยฟ้า","วังเหนือเมฆ",
        "แนวเมฆพายุ","สะพานสายฟ้า","หอคอยอัสนี",
        "ท่าเรือแสงจันทร์","ทางช้างเผือก","ปราสาทแสงดาว","บัลลังก์จันทรา"
    ]
}
