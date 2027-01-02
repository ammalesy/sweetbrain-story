import Foundation

struct Job {
    let hero, title, weapon, trait: String
    let hue: Int
    let speed, reach, delay: Double
    private static let agileSpeed=330.0
    static let all: [Job] = [
        Job(hero:"Roux", title:"นักดาบ", weapon:"ดาบ", trait:"เกราะหนา • ประชิดเป้าหมายเดียว", hue:0xff7143,
            speed:315,reach:155,delay:0.4),
        Job(hero:"Lumi", title:"นักเวทย์", weapon:"คทา", trait:"โจมตีหมู่ • มีสกิลฟื้น MP", hue:0xd695ff,
            speed:295,reach:390,delay:0.55),
        Job(hero:"Fern", title:"นักล่า", weapon:"ธนู", trait:"ยิงไกล • เคลื่อนที่ไว", hue:0x5bf8ad,
            speed:agileSpeed,reach:580,delay:0.3),
        Job(hero:"Nyx", title:"จอมโจร", weapon:"มีดคู่", trait:"คริติคอลสูง • หลบหลีกไว", hue:0x57dfff,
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
// A guide can press jump again in midair, but only on a high step. Trigger
// before the apex to avoid overshooting a balcony and hitting the next roof.
struct ClimbStep {
    let x:Double
    let secondJumpAt:Double?
    init(_ x:Double,_ height:Double,from floor:Double) {
        self.x=x
        secondJumpAt=height-floor>PlatformMotion.singleRise ? max(floor+112,height-148):nil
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

    // Conservative rise limits at 30 FPS.
    static let singleRise=182.0, doubleRise=320.0
    mutating func jump() {buffer=0.14}
    mutating func continueClimb(_ step:ClimbStep?,y:Double,vy:Double) {
        guard let trigger=step?.secondJumpAt,!grounded,jumps>0,vy>0,y>=trigger else {return}
        jump()
    }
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
// Coordinates are measured on the finished cutouts. Share both the scale
// and collision edges with the camp. Only the open pier and observation
// arch allow the sky to show through below their decks.
enum Siam2126 {
    typealias Facade=CampStreet.Facade
    private static func face(_ name:String,_ w:Double,_ h:Double,_ rows:[Double],
                             inset:Double=0.07,right:Double=0.90)->Facade {
        Facade(asset:"neon"+name,size:Joint(w,h),hook:Joint(w*inset,rows.last!+10),
               edges:rows.map{(w*inset,w*right,$0)})
    }
    static let home=face("Home",493,413,[214,8])
    static let flat=face("Flat",494,413,[213,8])
    static let metro=face("Metro",494,413,[209,9])
    static let craft=face("Craft",494,422,[213,8])
    static let villa=face("Villa",493,421,[212,7])
    static let arcade=face("Arcade",496,422,[212,7])
    static let condo=face("Condo",399,550,[354,185,2])
    static let station=face("Station",397,550,[354,186,2])
    static let silk=face("Silk",401,550,[354,185,2])
    static let hotel=face("Hotel",399,551,[356,187,2])
    static let lodge=face("Lodge",399,551,[356,187,2])
    static let garuda=face("Garuda",399,551,[356,187,2])
    static let noodle=face("Noodle",574,301,[19])
    static let grill=face("Grill",575,297,[14])
    static let fruit=face("Fruit",573,297,[15])
    static let cafe=face("Cafe",571,297,[16])
    static let pier=face("Pier",588,289,[4],inset:0.10)
    static let view=face("View",576,289,[49],inset:0.04,right:0.96)
    static let steps=face("Steps",1243,250,[3],inset:0.03,right:0.97)
    static let rock=face("Rock",1243,207,[3],inset:0.03,right:0.97)
    static let solid=Set([home,flat,metro,craft,villa,arcade,condo,station,silk,hotel,lodge,
                          garuda,noodle,grill,fruit,cafe].map(\.asset))
}

// Each silhouette contributes only its painted roof, balcony or pier deck.
// The renderer, navigation and spawn points share those same surfaces.
struct Riverside {
    typealias Building=CampStreet.Building
    typealias Facade=CampStreet.Facade
    static let buildingScale=0.75
    enum Vendor:Int {
        case grill,chef,barista,noodles
        case skewers,soup,coffee,juice,rail,gifts
        var isCart:Bool {self == .skewers || self == .soup || self == .juice}
        var asset:String {
            switch self {
            case .skewers:return "neonGriller"
            case .soup:return "neonChef"
            case .coffee:return "neonBarista"
            case .juice:return "neonJuicer"
            case .rail:return "neonConductor"
            case .gifts:return "neonMerchant"
            default:return "riverVendor\(rawValue)"
            }
        }
    }
    struct Seller {
        let vendor:Vendor,x:Double,y:Double,facing:Double
        init(_ vendor:Vendor,_ shop:Building,side:Double) {
            self.vendor=vendor
            x=shop.x+side*shop.width*0.32
            y=shop.bottom;facing = -side
        }
    }
    let buildings:[Building],ledges:[Ledge],patrols:[Ledge],sellers:[Seller]
    let summit:Double
    let banks:[ClosedRange<Double>]

    // The heavy waterfront structures share land. Measure their actual
    // footprints, including the full deck under raised cafes. Adjacent
    // properties form a block rather than a string of tiny canals.
    private static func marketBanks(_ blocks:[Building],stalls:Set<Double>,width:Double)->[ClosedRange<Double>] {
        let apron=52.0,minCrossing=160.0
        var banks=[ClosedRange<Double>]()
        for block in blocks.sorted(by:{$0.x<$1.x}) where block.bottom==0 && !stalls.contains(block.x) {
            let half=block.width/2+apron
            var lo=block.x-half,hi=block.x+half
            if lo<minCrossing {lo=0}
            if hi>width-minCrossing {hi=width}
            if let previous=banks.last,lo-previous.upperBound<minCrossing {
                banks.removeLast()
                lo=previous.lowerBound
                hi=max(previous.upperBound,hi)
            }
            banks.append(lo...hi)
        }
        return banks
    }
    static let streets=(1...20).map{Riverside($0)}

    private init(_ id:Int) {
        var blocks=[Building](),vendors=[Seller]()
        func face(_ name:String,_ w:Double,_ h:Double,_ edges:[(Double,Double,Double)])->Facade {
            Facade(asset:"river"+name,size:Joint(w,h),hook:Joint(0,0),edges:edges)
        }
        @discardableResult
        func add(_ facade:Facade,_ x:Double,_ height:Double,_ flip:Bool=false,bottom:Double=0)->Building {
            let block=Building(facade,x,height*Self.buildingScale,flip,bottom:bottom)
            blocks.append(block)
            return block
        }
        // The side returns recede behind the playable front edge. Only the
        // horizontal part of each balcony or roof is a landing surface.
        let duck=face("Duck",605,565,[(38,534,265),(38,534,6)])
        let mango=face("Mango",619,566,[(39,546,268),(39,546,6)])
        let palm=face("Palm",602,578,[(38,531,304),(38,531,20)])
        let loft=face("Loft",608,577,[(38,536,305),(38,536,21)])
        let breeze=face("Breeze",611,584,[(38,539,287),(38,539,21)])
        let brick=face("Brick",603,587,[(38,532,295),(38,532,20)])
        let fern=face("Fern",610,575,[(38,538,322),(38,538,87)])
        let solar=face("Solar",597,579,[(38,527,324),(38,527,78)])
        let landing=face("Landing",742,211,[(19,723,5)])
        var stallCenters=Set<Double>()
        func stall(_ name:String,_ w:Double,_ h:Double,_ x:Double,_ height:Double,_ vendor:Vendor,_ flip:Bool=false) {
            let roof=face(name,w,h,[(28,w-28,10)])
            stallCenters.insert(x)
            let shop=add(roof,x,height,flip)
            vendors.append(Seller(vendor,shop,side:flip ? 1:-1))
        }
        func pier(_ x:Double,_ ticketed:Bool=false) {
            let base=ticketed ? landing:face("Jetty",736,251,[(18,718,6)])
            let roof=ticketed ? face("Terminal",749,351,[(24,725,6)])
                              : face("Shelter",748,393,[(24,724,7)])
            let deck=add(base,x,ticketed ? 224:308)
            add(roof,x,ticketed ? 350:376,bottom:deck.surfaces[0].y-18*Self.buildingScale)
        }
        // Footprints below use the final world scale of the original streets.
        // The walkable rows are the top faces of awnings, balconies and eaves.
        let craft=face("Craft",590,581,[(37,520,346),(37,520,181),(37,520,17)])
        let bazaar=face("Bazaar",608,562,[(38,536,248),(38,536,20)])
        let silk=face("Silk",592,582,[(37,522,346),(37,522,183),(37,522,17)])
        let bloom=face("Bloom",625,547,[(39,551,337),(39,551,180),(39,551,16)])
        let roast=face("Roast",597,563,[(38,527,235),(38,527,20)])
        let cafe=face("Cafe",732,444,[(46,651,21)])
        let cabin=face("Cabin",743,385,[(47,654,23)])
        let villa=face("Villa",682,476,[(43,602,254),(43,602,73)])
        let garden=face("Garden",735,481,[(46,632,231),(46,632,25)])
        let lookout=face("View",603,378,[(25,578,121)])
        let hotel=face("Hotel",729,997,[(46,656,733),(46,656,578),(46,656,414),(46,656,247),(46,656,55)])
        let lodge=face("Lodge",724,1017,[(46,652,754),(46,652,598),(46,652,434),(46,652,270),(46,652,77)])
        let quay=face("Walkway",1016,372,[(21,995,5)])
        let stone=face("Granite",1016,307,[(18,998,5)])
        let cliff=face("Rock",1017,307,[(18,999,5)])
        @discardableResult
        func place(_ facade:Facade,_ x:Double,_ height:Double,_ flip:Bool=false,
                   on base:Facade?=nil,span:Double=650,steps:Int=1)->Building {
            var ground=0.0
            if let base {
                for level in 0..<steps {
                    let wall=level==0 || base.asset==Siam2126.rock.asset ? base:stone
                    let deck=Building(wall,x,level==0 ? 171:153,flip,bottom:ground,
                                      span:span-Double(level)*176)
                    blocks.append(deck)
                    ground=deck.surfaces[0].y-3
                }
            }
            let building=Building(facade,x,height,flip,bottom:ground)
            blocks.append(building)
            return building
        }
        switch id {
        case 1:
            // Riverside food lane, central ferry, then the residential block.
            stall("Satay",732,392,320,278,.grill)
            stall("Soup",744,410,765,308,.noodles,true)
            stall("PadThai",730,410,1220,286,.chef,true)
            stall("Tea",732,395,1660,282,.barista)
            vendors.append(Seller(.chef,add(duck,2130,606),side:1))
            vendors.append(Seller(.barista,add(mango,2640,602),side:-1))
            pier(3350)
            add(palm,4490,600,true)
            add(loft,5110,620,true)
        case 2:
            // Keep the residential lane together with the gate on its central roof.
            add(breeze,520,498)
            add(palm,1060,550)
            add(brick,1610,535)
            add(fern,2545,621)
            add(loft,3129,638)
            add(solar,3710,625)
            add(palm,4630,576,true)
            add(breeze,5150,526,true)
            add(fern,5680,558,true)
        case 3:
            // Passenger and loading docks give way to a continuous food market.
            pier(545,true)
            add(landing,1300,202,true)
            pier(2075)
            stall("Grill",728,395,3000,274,.grill)
            stall("Curry",736,397,3500,277,.chef,true)
            stall("PadThai",730,410,3990,271,.noodles,true)
            stall("Coffee",734,400,5015,289,.barista)
            stall("Dessert",729,395,5510,252,.barista)
            stall("Tea",732,395,6000,262,.barista,true)
        case 4:
            // Hawkers and a coffee terrace, then a ferry and the gift arcade.
            stall("Satay",732,392,375,282,.grill)
            stall("Grill",728,395,832,286,.grill,true)
            stall("PadThai",730,410,1290,290,.chef,true)
            stall("Soup",744,410,1755,297,.noodles,true)
            stall("Curry",736,397,2225,282,.chef)
            stall("Tea",732,395,2680,270,.barista)
            place(cafe,3340,224,on:quay,span:680)
            pier(4430,true)
            place(craft,5530,550)
            place(bazaar,6100,403)
        case 5:
            place(bazaar,480,406)
            place(bloom,1030,557)
            place(silk,1650,551)
            add(landing,2630,216,true)
            pier(3360)
            place(roast,4290,409,on:quay,span:730)
            place(cafe,4910,223)
            stall("Dessert",729,395,5390,278,.barista)
            stall("PadThai",730,410,6040,282,.chef)
            stall("Grill",728,395,6520,282,.grill,true)
        case 6:
            pier(475,true)
            pier(1250)
            stall("Curry",736,397,2180,285,.chef,true)
            place(cafe,2835,227,on:quay,span:660)
            place(silk,3735,544)
            place(bazaar,4290,405)
            place(craft,4810,563)
            place(bloom,5410,540)
        case 7:
            place(cabin,480,221,on:stone)
            place(villa,1190,422)
            place(lookout,1920,242,on:cliff,span:795,steps:2)
            place(cabin,2700,216,true,on:stone)
            place(cafe,3420,230,on:stone,span:720)
            place(garden,4170,451)
            place(lodge,4890,839)
            place(lookout,5600,250)
        case 8:
            place(lookout,445,243,on:stone)
            place(roast,1170,413)
            place(hotel,1900,882)
            place(cabin,2710,222,on:cliff,span:800,steps:2)
            place(villa,3490,431,true,on:stone,span:696)
            place(lookout,4210,252)
            place(lodge,4920,837,on:stone,span:820)
            place(cafe,5750,230,on:stone)
        case 9:
            place(garden,435,451)
            place(lodge,1250,845,on:stone,span:810)
            place(hotel,2110,879)
            place(cabin,2940,218,on:cliff,span:790,steps:2)
            place(villa,3710,436,on:stone,span:682)
            place(hotel,4530,894,true,on:stone,span:820)
            place(lodge,5360,832,true)
            place(cabin,6080,222,true,on:stone)
        case 10:
            // Keep a low, open middle section for Phaya Sawet.
            place(cafe,510,228,on:stone)
            place(lookout,1250,251)
            place(roast,1995,411)
            place(lookout,3060,238,true)
            place(cafe,3970,224,true)
            place(lookout,4760,252,on:cliff,span:738)
        default:
            typealias S=Siam2126
            // Place the tenant and its attendant together. Only light street
            // carts can stand on an open span. Upper shops rest on real decks.
            func shop(_ facade:Facade,_ x:Double,_ h:Double,_ vendor:Vendor,
                      _ flip:Bool=false,on base:Facade?=nil) {
                let block=place(facade,x,h,flip,on:base,span:628)
                vendors.append(Seller(vendor,block,side:flip ? 1:-1))
                if vendor.isCart {stallCenters.insert(x)}
            }
            func ferry(_ x:Double,_ flip:Bool=false) {
                place(S.pier,x,255,flip,on:S.steps,span:678)
            }
            func terrace(_ facade:Facade,_ x:Double,_ h:Double,_ flip:Bool=false,_ levels:Int=1) {
                place(facade,x,h,flip,on:S.rock,span:608+Double(levels-1)*176,steps:levels)
            }
            switch id {
            case 11: // Chao Phraya night kitchens → river transit → homes
                shop(S.noodle,340,214,.soup)
                shop(S.grill,825,224,.skewers,true)
                shop(S.fruit,1290,207,.juice)
                shop(S.cafe,1775,223,.coffee,true)
                ferry(2740)
                shop(S.metro,3600,353,.rail)
                place(S.arcade,4110,359,true)
                place(S.flat,5070,348)
                place(S.condo,5540,508,true)
                place(S.home,6010,360)
                place(S.flat,6500,348,true)
            case 12: // Apartment blocks flanking the approach to the interchange
                place(S.home,326,348)
                place(S.flat,811,356,true)
                place(S.condo,1280,505)
                place(S.home,1770,366,true)
                place(S.condo,2250,490)
                place(S.flat,2710,348,true)
                place(S.arcade,3590,367)
                shop(S.metro,4120,358,.rail,true)
                shop(S.station,4620,512,.rail)
                shop(S.metro,5125,350,.rail,true)
            case 13: // Ferry terminal → piers → food promenade
                shop(S.station,335,510,.rail)
                shop(S.metro,815,355,.rail,true)
                ferry(1620)
                place(S.pier,2315,260,true)
                ferry(3020,true)
                shop(S.grill,4010,221,.skewers)
                shop(S.noodle,4490,218,.soup,true)
                shop(S.fruit,4955,211,.juice)
                shop(S.cafe,5495,230,.coffee,true)
            case 14: // Hologram market, long hawker lane on the bridge
                shop(S.grill,330,215,.skewers)
                shop(S.noodle,802,222,.soup,true)
                shop(S.fruit,1270,210,.juice)
                shop(S.noodle,1850,212,.soup)
                shop(S.grill,2320,219,.skewers,true)
                shop(S.cafe,3020,229,.coffee,on:S.steps)
                ferry(4120,true)
                shop(S.craft,5210,368,.gifts)
                shop(S.silk,5700,517,.gifts,true)
            case 15: // Lotus pier, craft arcade and canal-side coffee
                shop(S.craft,365,350,.gifts)
                shop(S.silk,850,505,.gifts,true)
                place(S.arcade,1350,365)
                ferry(2340)
                place(S.pier,3060,262,true)
                shop(S.cafe,4060,231,.coffee,true,on:S.steps)
                shop(S.fruit,4860,207,.juice)
                shop(S.grill,5330,223,.skewers,true)
                shop(S.noodle,5810,216,.soup)
            case 16: // Working docks, then a whole block of souvenir halls
                ferry(495)
                place(S.pier,1190,260,true)
                ferry(1910,true)
                shop(S.noodle,2830,217,.soup)
                shop(S.cafe,3530,227,.coffee,true,on:S.steps)
                shop(S.silk,4560,514,.gifts)
                shop(S.craft,5060,362,.gifts,true)
                shop(S.silk,5550,502,.gifts)
                place(S.arcade,6050,351,true)
            case 17: // Stepped hillside villas → café terrace → ring overlooks
                place(S.villa,375,354)
                terrace(S.home,1030,355,true)
                terrace(S.villa,1825,368,false,2)
                terrace(S.flat,2650,351,true)
                place(S.hotel,3260,517)
                shop(S.cafe,4100,222,.coffee,on:S.steps)
                shop(S.fruit,4770,206,.juice,true)
                terrace(S.view,5620,252,false,2)
                place(S.view,6560,248,true)
            case 18: // Power curtain viewpoint → café → upper resort
                terrace(S.view,510,257)
                place(S.view,1240,244,true)
                shop(S.cafe,2170,227,.coffee,true,on:S.steps)
                terrace(S.villa,3100,368,false,2)
                place(S.home,3780,355,true)
                terrace(S.lodge,4480,512)
                terrace(S.hotel,5310,505,true,2)
            case 19: // Suites climbing up to the pagoda overlook
                place(S.flat,385,352)
                terrace(S.villa,1020,364,true)
                terrace(S.home,1820,346,false,2)
                terrace(S.hotel,2790,505)
                terrace(S.lodge,3560,518,false,2)
                terrace(S.hotel,4360,515,true)
                place(S.lodge,4960,503,true)
                terrace(S.view,5660,251)
            case 20: // Leave the central arena open for Garuda X
                shop(S.cafe,419,228,.coffee,on:S.steps)
                place(S.view,1200,252)
                place(S.view,2040,240,true)
                place(S.view,3350,252)
                terrace(S.view,4150,243,true)
                place(S.garuda,4890,504)
            default:preconditionFailure("Missing city plan")
            }
        }
        buildings=blocks
        banks=[1,4].contains(Stage(id).theme) ? Self.marketBanks(blocks,stalls:stallCenters,width:Stage(id).width):[]
        sellers=vendors
        let floors=blocks.flatMap(\.surfaces)
        ledges=floors
        summit=floors.map(\.y).max()!
        // Keep 22 ground monsters and reserve the boss slot on the summit map.
        // On tall streets keep each roof staffed, then distribute the remaining
        // patrols among the lower balconies. Split long ranges on low streets.
        let target=Stage(id).count-22
        if floors.count>target {
            let columns=Dictionary(grouping:floors.indices,by:{floors[$0].x})
            var chosen=Set(columns.values.compactMap{column in
                column.max{floors[$0].y<floors[$1].y}
            })
            precondition(chosen.count<=target)
            let others=floors.indices.filter{!chosen.contains($0)}
            let slots=target-chosen.count
            for i in 0..<slots {chosen.insert(others[(2*i+1)*others.count/(2*slots)])}
            patrols=floors.indices.filter{chosen.contains($0)}.map{floors[$0]}
        } else {
            var ranges=floors
            while ranges.count<target {
                let i=ranges.indices.max{ranges[$0].w<ranges[$1].w}!
                let floor=ranges[i]
                ranges.replaceSubrange(i...i,with:[-0.25,0.25].map{
                    Ledge(x:floor.x+floor.w*$0,y:floor.y,w:floor.w/2)
                })
            }
            patrols=ranges
        }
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
    var street:Riverside? {id<=Riverside.streets.count ? Riverside.streets[id-1]:nil}
    // Bangkok's camp uses the same skyline as the first field of its zone.
    var riverBackdrop:Bool {theme==0 || theme==3}
    var backdrop:String {theme==0 ? "vistaRiver":"vista\(theme)"}
    var path:String {Self.terrainAsset(theme)}
    static func terrainAsset(_ theme:Int)->String {
        switch theme {
        case 1:return "pathBridge"
        case 2:return "pathEarth"
        case 5:return "neonRock"
        default:return "path\(theme)"
        }
    }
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
        if let street {return street.summit}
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
        if let street {return street.ledges}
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
