import Foundation

// Pile indices are stable within a camp. Store the remaining stones, not
// screen coordinates, animation times, or a separate list of completed jobs.
struct CampStoneStock:Codable,Equatable {
    static let interval=10
    static let perWave=150
    var waves=0
    var piles=Array(repeating:UInt8(0),count:perWave)
    var valid:Bool {
        (1...3).contains(waves) && piles.count==Self.perWave && piles.allSatisfy{Int($0)<=waves}
    }
    var total:Int {piles.reduce(0){$0+Int($1)}}
}

extension QuestLog {
    func campCount(_ zone:Int)->Int {
        finished.reduce(0) {n,id in
            guard let giver=Quest.byID[id]?.giver,giver.map==nil,!giver.engineer,giver.zone==zone else {return n}
            return n+1
        }
    }
    func milestone(for q:Quest)->Int? {
        guard q.giver.map==nil,!q.giver.engineer else {return nil}
        let count=campCount(q.giver.zone)
        return count>0 && count%CampStoneStock.interval==0 ? count:nil
    }
}

// Runtime state exists only in the current town. Each wave sends one stone
// to every site, stacking on top of any uncollected earlier reward.
final class CampStoneRain {
    struct Flight {
        let origin:Joint,start:Double
        static let duration=0.28
    }
    struct Site {
        let foot:Joint
        let phase:Double
        let delay:Double
        let fall:Double
        init(_ foot:Joint,_ id:Int) {
            self.foot=foot
            phase=Double(id)*2.39996
            delay=Double((id*83)%CampStoneStock.perWave)*0.017
            fall=sqrt((790-foot.y)/832)
        }
    }

    let sites:[Site]
    var stock:CampStoneStock
    var earned:Int
    var remaining:Int
    var started:Double?
    var flights=[Flight]()
    var nextPickup=0.0
    var nextChime=0.0
    var lastPickup:Double?

    init(_ city:CityCamp,_ stock:CampStoneStock,_ earned:Int) {
        self.stock=stock;self.earned=earned;remaining=stock.total
        // Cover the whole street, then distribute the rest proportionally
        // across walkable ledges, including the shortest rooftop perches.
        var points=[Site]()
        func scatter(_ x:Double,_ y:Double,_ width:Double,_ count:Int) {
            let step=width/Double(count)
            for i in 0..<count {
                let id=points.count
                let drift=sin(Double(id*37+city.zone*11))*0.10
                let px=x-width/2+(Double(i)+0.5+drift)*step
                points.append(Site(Joint(px,y),id))
            }
        }
        let street=80
        scatter(CityCamp.width/2,0,CityCamp.width-100,street)
        let spare=CampStoneStock.perWave-street-city.ledges.count
        let span=city.ledges.reduce(0){$0+$1.w}
        var walked=0.0,assigned=0
        for roof in city.ledges {
            walked+=roof.w
            let share=Int((walked/span*Double(spare)).rounded())
            scatter(roof.x,roof.y,roof.w-28,1+share-assigned)
            assigned=share
        }
        precondition(points.count==CampStoneStock.perWave)
        sites=points
    }

    func begin(_ age:Double,_ reduced:Bool) {
        stock.waves+=1
        for i in stock.piles.indices {stock.piles[i]+=1}
        remaining+=CampStoneStock.perWave
        started=reduced ? nil:age
        nextPickup=age+0.12
    }
}

extension Battle {
    func updateCampStones(_ city:CityCamp) {
        guard let log=p.quests else {return}
        // A result dialog freezes field time. A delivery on another map
        // reaches this same code on the next visit to its originating camp.
        if city.checkedQuestCount != log.finished.count {
            city.checkedQuestCount=log.finished.count
            let earned=log.campCount(city.zone)/CampStoneStock.interval
            if let rain=city.stoneRain {rain.earned=earned}
            else if earned>0 {
                let stock=log.campStones?[city.zone] ?? CampStoneStock()
                if stock.waves<earned || stock.total>0 {
                    city.stoneRain=CampStoneRain(city,stock,earned)
                }
            }
        }
        guard let rain=city.stoneRain else {return}
        if let start=rain.started,p.reduced || age-start>=4 {rain.started=nil}
        if rain.started==nil,rain.stock.waves<rain.earned {
            rain.begin(age,p.reduced)
            if p.quests?.campStones==nil {p.quests?.campStones=[:]}
            p.quests?.campStones?[city.zone]=rain.stock
            save?(p)
            play(.cast)
        }
        rain.flights.removeAll{age-$0.start>=CampStoneRain.Flight.duration}
        guard rain.remaining>0,hp>0,age>=rain.nextPickup else {return}
        let room=StonePouch.limit-(p.stockStones?.stones ?? 0)
        guard room>0 else {return}
        // Gather adjacent stones in a single profile write, including any
        // partially collected stack when the enhancement pouch is nearly full.
        var taken=0
        for i in rain.sites.indices where rain.stock.piles[i]>0 {
            let site=rain.sites[i]
            guard abs(site.foot.x-x)<=84,abs(site.foot.y-y)<=57 else {continue}
            let falling=rain.started.map{age-$0<site.delay+site.fall+0.24} ?? false
            let count=min(room-taken,Int(rain.stock.piles[i])-(falling ? 1:0))
            guard count>0 else {continue}
            rain.stock.piles[i]-=UInt8(count)
            taken+=count
            if !p.reduced {rain.flights.append(.init(origin:site.foot+Joint(0,18),start:age))}
            if taken==room {break}
        }
        guard taken>0 else {return}
        rain.nextPickup=age+0.11;rain.lastPickup=age
        rain.remaining-=taken
        p.stones.add(taken)
        p.quests?.campStones?[city.zone]=rain.stock
        save?(p)
        if age>=rain.nextChime {play(.loot);rain.nextChime=age+0.24}
    }
}

extension Game {
    func campStones(_ rain:CampStoneRain,_ scroll:Double,_ base:Double) {
        guard rain.remaining>0 || !rain.flights.isEmpty else {return}
        let cyan=SmithArt.colors[0],t=b.age
        for i in rain.sites.indices where rain.stock.piles[i]>0 {
            let site=rain.sites[i],x=site.foot.x-scroll,y=base+site.foot.y+17
            guard x > -85,x<w+85,y<h+35 else {continue}
            var count=Int(rain.stock.piles[i])
            if let start=rain.started,!p.reduced {
                let a=t-start-site.delay
                if a<site.fall+0.24 {
                    count-=1
                    if a>=0 {
                        let u=min(1,a/site.fall),bounce=(a-site.fall)/0.24
                        let drift=sin(site.phase)*49*(1-u)
                        let lift=bounce>0 ? 48*bounce*(1-bounce):(790-site.foot.y)*(1-u*u)
                        let px=x+drift,py=y+lift
                        if py > -45,py<h+30 {
                            light("haze",cyan,px,py,56,0.68)
                            if u<1 {
                                light("haze",cyan,px,py+26,14,0.64,0,4.6)
                            } else {
                                light("ring",cyan,x,y-13,34+34*bounce,1-bounce,0,0.29)
                            }
                            send(.jewel(0),px,py,30,30,1,(1-u)*sin(site.phase)*3)
                        }
                    }
                }
            }
            guard count>0,y > -32 else {continue}
            let bob=p.reduced ? 0:sin(t*3+site.phase)*1.8
            light("haze",0x061831,x,y-13,34,0.78,0,0.24,false,false)
            light("haze",cyan,x,y,44,0.48)
            send(.jewel(0),x,y+bob,27,27)
            if count>1 {label("×\(count)",x+8,y-7,13,white,true,26)}
            if !p.reduced {
                let glint=sin(site.phase+t*2.3)
                if glint>0.86 {light("star",0xe3ffff,x-6,y+8+bob,19,(glint-0.86)*6,t)}
            }
        }
        for flight in rain.flights where !p.reduced {
            let u=(t-flight.start)/CampStoneRain.Flight.duration
            let point=flight.origin.toward(Joint(b.x,b.y+41),eased(u))
            let x=point.x-scroll,y=base+point.y+27*sin(.pi*u)
            light("haze",cyan,x,y,48,0.74)
            send(.jewel(0),x,y,27-13*u,27-13*u,1,u*3)
        }
    }

    func campStoneHUD(_ rain:CampStoneRain,_ mapX:Double) {
        guard rain.remaining>0 || (rain.lastPickup.map{b.age-$0<2} ?? false) else {return}
        let cyan=SmithArt.colors[0]
        // Reveal stragglers on the minimap without covering the quest pins.
        if rain.remaining<=30 {
            for i in rain.sites.indices where rain.stock.piles[i]>0 {
                let point=rain.sites[i].foot
                fill(mapX+point.x/CityCamp.width*250,470+point.y/CityCamp.top*37,4,4,cyan)
            }
        }
        let full=(p.stockStones?.stones ?? 0)==StonePouch.limit
        let caption=rain.remaining==0 ? tr("camp.stonesDone"):
            full ? tr("camp.stonesFull"):tr("camp.stonesLeft",rain.remaining)
        box(mid,440,177,33,15,0x1b4162,0x111938,cyan,0.94)
        send(.jewel(0),mid-66,440,26,26)
        label(caption,mid+13,440,17,full && rain.remaining>0 ? gold:white,false,132)
    }
}
